--!strict
-- ProgressionService (RPG, 2026-11-09): nível de CONTA + nível/XP SEPARADO por classe, árvores de talento e o
-- sistema central de atributos (Shared.Stats). Tudo no perfil pessoal (PlayerDataService, Data.Progress, schema v3):
-- mesmo lock de sessão / UpdateAsync / BindToClose. O mundo da equipe continua em outro DataStore.
-- Cliente só PEDE (remote "Progression": Buy/Respec); servidor valida tipo, classe, nível, pré-requisito, pontos,
-- rank esperado (anti clique duplo), rate limit. XP só nasce de eventos reais do servidor, com teto anti-farm.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local B = require(ReplicatedStorage.Shared.BalanceConfig)
local Trees = require(ReplicatedStorage.Shared.SkillTrees)
local StatsLib = require(ReplicatedStorage.Shared.Stats)
local Islands = require(ReplicatedStorage.Shared.IslandDefinitions)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Util = require(script.Parent.Parent.Util)
local Targets = require(script.Parent.Parent.TargetRegistry) :: any

local Service = {}
Service.LevelUp = Util.Signal() -- (player, scope "Account"|classId, newLevel)

local Data: any, ClassSvc: any, Purify: any, Campaign: any, World: any, Crafting: any, Premium: any, Enemy: any, MatchEnd: any
local P = B.Progression
local REVIVE_SHARD_COST = 45
local downedToken: { [Player]: number } = {}
local vipReviveUsed: { [Player]: boolean } = {}

type ClassProg = { L: number, X: number, T: { [string]: number }, R: number }
type Prog = { v: number, Account: { L: number, X: number }, Classes: { [string]: ClassProg } }

local statCache: { [Player]: { [string]: number } } = {}
local flagCache: { [Player]: { [string]: boolean } } = {}
local temps: { [Player]: { { key: string, value: number, untilT: number } } } = {}
local farm: { [Player]: { start: number, total: number, kinds: { [string]: number }, harvest: number, support: number, craft: number } } = {}

----------------------------------------------------------------------------- perfil
local function newClass(): ClassProg
	return { L = 1, X = 0, T = {}, R = 0 }
end

local function num(v: any, lo: number, hi: number, d: number): number
	if type(v) ~= "number" or v ~= v then return d end
	return math.clamp(math.floor(v), lo, hi)
end

-- migração/saneamento (v2 -> v3): nunca apaga nada fora de Progress; talentos inválidos são removidos e o
-- excesso de pontos (ex.: árvore rebalanceada) é devolvido zerando a árvore daquela classe.
local function sanitize(d: any): Prog
	local pr = d.Progress
	if type(pr) ~= "table" then pr = {} end
	pr.v = 1
	if type(pr.Account) ~= "table" then pr.Account = { L = 1, X = 0 } end
	pr.Account.L = num(pr.Account.L, 1, P.MaxAccountLevel, 1)
	pr.Account.X = num(pr.Account.X, 0, 1e9, 0)
	if type(pr.Classes) ~= "table" then pr.Classes = {} end
	for _, c in P.Classes do
		local cp = pr.Classes[c]
		if type(cp) ~= "table" then cp = newClass() end
		cp.L = num(cp.L, 1, P.MaxClassLevel, 1)
		cp.X = num(cp.X, 0, 1e9, 0)
		cp.R = num(cp.R, 0, 1e6, 0)
		local clean: { [string]: number } = {}
		if type(cp.T) == "table" then
			for id, r in cp.T do
				local n = Trees.Get(id)
				if n and Trees.ClassOf(id) == c and type(r) == "number" and r >= 1 then clean[id] = math.min(math.floor(r), n.MaxRank) end
			end
		end
		if Trees.Spent(clean) > (cp.L - 1) * P.PointsPerLevel then clean = {} end
		cp.T = clean
		pr.Classes[c] = cp
	end
	for k in pr.Classes do
		if not table.find(P.Classes, k) then pr.Classes[k] = nil end
	end
	d.Progress = pr
	return pr :: Prog
end

local function prog(player: Player): Prog?
	local d = Data and Data.Get(player)
	if not d then return nil end
	if type(d.Progress) ~= "table" or d.Progress.v ~= 1 then return sanitize(d) end
	return d.Progress :: Prog
end

local function classId(player: Player): string
	local c = player:GetAttribute("Class")
	return (type(c) == "string" and table.find(P.Classes, c)) and c or ""
end

local function points(cp: ClassProg): number
	return (cp.L - 1) * P.PointsPerLevel - Trees.Spent(cp.T)
end

local function respecCost(cp: ClassProg, player: Player?): number
	if player and player:GetAttribute("Pass_VIP") == true then return 0 end
	if P.Respec.FirstFree and cp.R == 0 then return 0 end
	return P.Respec.Base + P.Respec.PerLevel * cp.L
end

----------------------------------------------------------------------------- atributos
local function tempTable(player: Player): { [string]: number }
	local out = {}
	local list = temps[player]
	if not list then return out end
	local now = os.clock()
	for i = #list, 1, -1 do
		local t = list[i]
		if now >= t.untilT then
			table.remove(list, i)
		else
			out[t.key] = (out[t.key] or 0) + t.value
		end
	end
	return out
end

local function applyCharacter(player: Player)
	local st = statCache[player]
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not st or not hum or hum.Health <= 0 then return end
	local frac = hum.MaxHealth > 0 and hum.Health / hum.MaxHealth or 1
	if math.abs(hum.MaxHealth - st.MaxHealth) > 0.5 then
		hum.MaxHealth = st.MaxHealth
		hum.Health = math.max(1, st.MaxHealth * frac)
	end
	local speed = 16 * st.MoveSpeed
	hum:SetAttribute("BaseWalkSpeed", speed)
	if hum:GetAttribute("WalkSpeedBeforeBlock") == nil and math.abs(hum.WalkSpeed - speed) > 0.05 and hum.WalkSpeed >= 10 then
		hum.WalkSpeed = speed
	elseif hum:GetAttribute("WalkSpeedBeforeBlock") ~= nil then
		hum:SetAttribute("WalkSpeedBeforeBlock", speed)
	end
end

local function recompute(player: Player)
	local pr = prog(player)
	local c = classId(player)
	local cp = pr and c ~= "" and pr.Classes[c] or nil
	local t = tempTable(player)
	if player:GetAttribute("Pass_MasterHarvester") == true then
		t.HarvestPower = (t.HarvestPower or 0) + 2
	end
	local st = StatsLib.Compute(c ~= "" and c or nil, cp and cp.L or 1, cp and cp.T or nil, nil, t)
	statCache[player] = st
	flagCache[player] = cp and Trees.Flags(cp.T) or {}
	player:SetAttribute("Stats", HttpService:JSONEncode(st))
	applyCharacter(player)
end

local function publish(player: Player)
	local pr = prog(player)
	if not pr then return end
	local c = classId(player)
	player:SetAttribute("AccountLevel", pr.Account.L)
	player:SetAttribute("AccountXP", pr.Account.X)
	player:SetAttribute("AccountXPNext", pr.Account.L >= P.MaxAccountLevel and 0 or B.XPToNext(pr.Account.L))
	local levels = {}
	for _, k in P.Classes do levels[k] = pr.Classes[k].L end
	player:SetAttribute("ClassLevels", HttpService:JSONEncode(levels))
	local cp = c ~= "" and pr.Classes[c] or nil
	if cp then
		player:SetAttribute("ClassLevel", cp.L)
		player:SetAttribute("ClassXP", cp.X)
		player:SetAttribute("ClassXPNext", cp.L >= P.MaxClassLevel and 0 or B.XPToNext(cp.L))
		player:SetAttribute("TalentPoints", points(cp))
		player:SetAttribute("Talents", HttpService:JSONEncode(cp.T))
		player:SetAttribute("RespecCost", respecCost(cp, player))
	else
		player:SetAttribute("ClassLevel", 0)
		player:SetAttribute("ClassXP", 0)
		player:SetAttribute("ClassXPNext", 0)
		player:SetAttribute("TalentPoints", 0)
		player:SetAttribute("Talents", "{}")
		player:SetAttribute("RespecCost", 0)
	end
	recompute(player)
end

function Service.Stats(player: Player): { [string]: number }
	local st = statCache[player]
	if not st then
		recompute(player)
		st = statCache[player]
	end
	return st or StatsLib.Compute(nil, 1)
end

function Service.Stat(player: Player, key: string): number
	local v = Service.Stats(player)[key]
	if v ~= nil then return v end
	local cap = B.StatCaps[key]
	return cap and cap[1] or 0
end

function Service.HasFlag(player: Player, flag: string): boolean
	local f = flagCache[player]
	return f ~= nil and f[flag] == true
end

-- modificador temporário (buff/debuff) com duração; recalcula na hora e quando expira
function Service.AddTemp(player: Player, key: string, value: number, duration: number)
	if not B.StatCaps[key] or type(value) ~= "number" or type(duration) ~= "number" then return end
	temps[player] = temps[player] or {}
	table.insert(temps[player], { key = key, value = value, untilT = os.clock() + duration })
	recompute(player)
	task.delay(duration + 0.05, function()
		if player.Parent then recompute(player) end
	end)
end

----------------------------------------------------------------------------- XP
local function farmBucket(player: Player)
	local now = os.clock()
	local f = farm[player]
	if not f or now - f.start > B.AntiFarm.Window then
		f = { start = now, total = 0, kinds = {}, harvest = 0, support = 0, craft = 0 }
		farm[player] = f
	end
	return f
end

local function gainLevels(player: Player, node: { L: number, X: number }, cap: number, scope: string): boolean
	local up = false
	while node.L < cap and node.X >= B.XPToNext(node.L) do
		node.X -= B.XPToNext(node.L)
		node.L += 1
		up = true
		Service.LevelUp:Fire(player, scope, node.L)
	end
	if node.L >= cap then node.X = 0 end
	return up
end

-- concede XP à classe ativa e à conta. source: "Kill"|"Quest"|"Harvest"|"Support"|... kind: subtipo p/ anti-farm.
-- Retorna o XP realmente concedido.
function Service.Award(player: Player, amount: number, source: string, kind: string?): number
	if typeof(player) ~= "Instance" or not player.Parent then return 0 end
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 then return 0 end
	local pr = prog(player)
	if not pr then return 0 end
	local f = farmBucket(player)
	local A = B.AntiFarm
	if source == "Harvest" then
		amount = math.min(amount, math.max(0, A.HarvestXPPerWindow - f.harvest))
		f.harvest += amount
	elseif source == "Support" then
		amount = math.min(amount, math.max(0, A.SupportXPPerWindow - f.support))
		f.support += amount
	elseif source == "Craft" then
		amount = math.min(amount, math.max(0, A.CraftXPPerWindow - f.craft))
		f.craft += amount
	elseif source == "Kill" and kind then
		f.kinds[kind] = (f.kinds[kind] or 0) + 1
		if f.kinds[kind] > A.SameKindKills then amount *= A.SameKindRate end
	end
	if f.total >= A.MaxXPPerWindow then amount *= A.DiminishedRate end
	if player:GetAttribute("Pass_VIP") == true then
		amount *= 1.5
	end
	amount = math.floor(amount + 0.5)
	if amount <= 0 then return 0 end
	f.total += amount
	local acc = pr.Account
	acc.X += amount
	local upA = gainLevels(player, acc, P.MaxAccountLevel, "Account")
	local c = classId(player)
	local upC = false
	if c ~= "" then
		local cp = pr.Classes[c]
		cp.X += amount
		upC = gainLevels(player, cp, P.MaxClassLevel, c)
	end
	Data.MarkDirty(player)
	publish(player)
	Util.FX("XPGain", { Amount = amount, Source = source }, player)
	if upC or upA then
		local root = Util.Root(player)
		Util.FX("LevelUp", {
			UserId = player.UserId, Position = root and root.Position or nil,
			Class = upC and c or nil, Level = upC and pr.Classes[c].L or nil, Account = upA and acc.L or nil,
		})
	end
	return amount
end

-- crédito de suporte: kind = "Heal" | "Shield" | "Repair" | "CC"; amount = HP curado/absorvido ou segundos de CC
function Service.Support(player: Player, kind: string, amount: number)
	local S = B.XP.Support
	local rate = (kind == "Heal" and S.PerHealHP) or (kind == "Shield" and S.PerShieldHP) or (kind == "Repair" and S.PerRepairHP) or (kind == "CC" and S.PerCCSecond) or 0
	if rate > 0 and type(amount) == "number" and amount > 0 then Service.Award(player, amount * rate, "Support", kind) end
end

local function islandXP(pos: Vector3?, context: string?): number
	if context then return B.Islands.Cave.XP end
	local isl = pos and Islands.At(pos)
	local row = isl and B.Islands[isl.Id]
	return row and row.XP or 1
end

-- abate (TargetRegistry.OnKilled): quem causou dano recebe XP cheio; aliados perto sem dano, uma fração
local function onKilled(model: Instance, spec: any, killer: Player?)
	if spec.kind == "Wall" then return end
	local base = B.XP.Kill[spec.kind]
	if not base then
		base = (spec.kind == "Nest" and spec.context) and B.XP.Kill.DungeonNest or B.XP.KillDefault
	end
	local pos = spec.part and spec.part:IsA("BasePart") and spec.part.Position or nil
	local xp = base * islandXP(pos, spec.context)
	local got: { [Player]: boolean } = {}
	for _, p in Targets.Contributors(spec, 30) do
		got[p] = true
		Service.Award(p, xp * B.XP.AssistShare, "Kill", spec.kind)
	end
	if killer and not got[killer] then
		got[killer] = true
		Service.Award(killer, xp, "Kill", spec.kind)
	end
	if pos then
		for _, p in Players:GetPlayers() do
			local r = Util.Root(p)
			local ctx = p:GetAttribute("InDungeon")
			ctx = (type(ctx) == "string" and ctx ~= "") and ctx or nil
			if not got[p] and r and ctx == spec.context and (r.Position - pos).Magnitude <= B.XP.NearbyRange then
				Service.Award(p, xp * B.XP.NearbyShare, "Kill", spec.kind)
			end
		end
	end
end

-- XP para todos os jogadores do servidor (marcos coletivos da equipe)
function Service.AwardAll(amount: number, source: string, near: Vector3?, range: number?)
	for _, p in Players:GetPlayers() do
		local r = Util.Root(p)
		if not near or (r and (r.Position - near).Magnitude <= (range or 120)) then Service.Award(p, amount, source) end
	end
end

----------------------------------------------------------------------------- talentos
local busy: { [Player]: boolean } = {}

function Service.Buy(player: Player, id: any, expectedRank: any): (boolean, string?)
	if type(id) ~= "string" or #id > 40 then return false, "invalid" end
	if busy[player] then return false, nil end
	-- clique duplo: no máximo 1 compra a cada 0,4 s (mesmo com latência ~0 o 2º clique é ignorado)
	if not Util.Cooldown(player.UserId .. ":talentbuy", 0.4) then return false, nil end
	local pr = prog(player)
	if not pr then return false, "Seu perfil ainda está carregando" end
	local c = classId(player)
	if c == "" then return false, "Escolha uma classe primeiro" end
	local cp = pr.Classes[c]
	local cur = cp.T[id] or 0
	-- anti clique duplo: o cliente diz qual rank viu; se já mudou, a compra repetida é ignorada
	if type(expectedRank) == "number" and expectedRank ~= cur then return false, nil end
	local ok, why = Trees.CanBuy(c, cp.T, id, cp.L, points(cp))
	if not ok then return false, why end
	busy[player] = true
	cp.T[id] = cur + 1
	Data.MarkDirty(player)
	publish(player)
	busy[player] = nil
	local n = Trees.Get(id)
	Util.FX("TalentBought", { Id = id, Rank = cur + 1 }, player)
	return true, n and n.Name or nil
end

function Service.Respec(player: Player): (boolean, string?)
	local pr = prog(player)
	if not pr then return false, "Seu perfil ainda está carregando" end
	local c = classId(player)
	if c == "" then return false, "Escolha uma classe primeiro" end
	local cp = pr.Classes[c]
	if next(cp.T) == nil then return false, "Nenhum talento para redistribuir" end
	local cost = respecCost(cp, player)
	local d = Data.Get(player)
	if cost > 0 then
		if type(d.Shards) ~= "number" or d.Shards < cost then return false, "Precisa de " .. cost .. " fragmentos" end
		d.Shards -= cost
		player:SetAttribute("Shards", d.Shards)
	end
	cp.T = {}
	cp.R += 1
	Data.MarkDirty(player)
	publish(player)
	return true, nil
end

----------------------------------------------------------------------------- ganchos de combate
-- dano CAUSADO por jogadores (todas as fontes passam pelo TargetRegistry)
local ELITE = { Boss = true, Colossus = true, RootGuardian = true, Aberration = true }
local function damageMod(player: Player, amount: number, info: any, spec: any): number
	local st = Service.Stats(player)
	local kind = info.kind
	local src = info.source
	if src == "turret" then
		amount *= st.TurretDamage
	elseif kind == "Ability" then
		amount *= st.AbilityDamage
	elseif kind == "Ranged" then
		amount *= st.RangedDamage
	elseif kind == "Melee" then
		amount *= st.MeleeDamage
	end
	if ELITE[spec.kind] then amount *= 1 + st.BonusVsElite end
	if spec.kind == "Nest" or spec.kind == "Boss" then amount *= 1 + st.BonusVsCorrupt end
	if spec.markedUntil and os.clock() < spec.markedUntil then amount *= 1.15 end
	if src ~= "turret" and (kind == "Melee" or kind == "Ranged") then
		local chance = st.CritChance
		if spec.vulnerable and kind == "Ranged" and Service.HasFlag(player, "EagleEye") then chance = 1 end
		if math.random() < chance then
			amount *= st.CritMult
			info.crit = true
		end
	end
	return amount
end

-- dano RECEBIDO por um jogador (inimigos, fauna, chefe): redução própria + aura de Guardião Protetor perto
function Service.Incoming(player: Player, dmg: number): number
	if type(dmg) ~= "number" or dmg <= 0 then return 0 end
	local st = Service.Stats(player)
	local dr = st.DamageReduction
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if hum and Service.HasFlag(player, "LastStand") and hum.Health / math.max(1, hum.MaxHealth) < 0.3 then dr += 0.2 end
	local root = Util.Root(player)
	if root then
		local aura = 0
		for _, g in Players:GetPlayers() do
			if g ~= player and classId(g) == "Guardian" then
				local gr = Util.Root(g)
				local a = Service.Stat(g, "AllyAura")
				if gr and a > aura and (gr.Position - root.Position).Magnitude <= 22 then aura = a end
			end
		end
		dr += aura
	end
	dr = math.clamp(dr, 0, B.StatCaps.DamageReduction[3] + 0.15)
	return dmg * (1 - dr)
end

local function clearDownedVisuals(player: Player, restoreMove: boolean)
	downedToken[player] = (downedToken[player] or 0) + 1
	player:SetAttribute("HeldDown", false)
	player:SetAttribute("Downed", false)
	player:SetAttribute("DownedUntil", 0)
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid") :: Humanoid?
	if ch then
		local ff = ch:FindFirstChild("DownedShield")
		if ff then ff:Destroy() end
	end
	if restoreMove and hum and hum.Health > 0 then
		hum.Health = hum.MaxHealth
		local baseSpd = tonumber(hum:GetAttribute("BaseWalkSpeed")) or 16
		hum.WalkSpeed = baseSpd
		hum.JumpPower = 50
	end
end

local function rescueToVillage(player: Player)
	clearDownedVisuals(player, true)
	player:SetAttribute("InDungeon", "")
	local spawnPart = workspace:FindFirstChild("World")
		and workspace.World:FindFirstChild("Village")
		and workspace.World.Village:FindFirstChild("VillageSpawn")
	if spawnPart and spawnPart:IsA("BasePart") then
		Util.Teleport(player, spawnPart.CFrame + Vector3.new(0, 4, 0))
	end
	Util.Notify(player, "Você caiu em combate e foi resgatado de volta para a Vila.", "warn", 4)
end

function Service.IsAnyStanding(exceptPlayer: Player?): boolean
	for _, p in Players:GetPlayers() do
		if p ~= exceptPlayer and Data and Data.IsLoaded(p) then
			local ch = p.Character
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 and p:GetAttribute("Downed") ~= true then
				return true
			end
		end
	end
	return false
end

function Service.ReleaseHeldDown(player: Player)
	if player:GetAttribute("HeldDown") == true or player:GetAttribute("Downed") == true then
		rescueToVillage(player)
	end
end

function Service.ClearDownedAll()
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("Downed") == true or p:GetAttribute("HeldDown") == true then
			clearDownedVisuals(p, false)
		end
	end
end

local function finishDownedDeath(player: Player)
	if Util.State():GetAttribute("MatchEnded") == true then
		clearDownedVisuals(player, false)
		return
	end
	if MatchEnd and MatchEnd.OnPlayerDownedExpired then
		local decision = MatchEnd.OnPlayerDownedExpired(player)
		if decision == "wipe" then
			clearDownedVisuals(player, false)
			return
		elseif decision == "hold" then
			downedToken[player] = (downedToken[player] or 0) + 1
			player:SetAttribute("HeldDown", true)
			player:SetAttribute("DownedUntil", 0)
			Util.Notify(player, "Você caiu! Aguardando outro aliado conseguir se levantar...", "warn", 4)
			return
		end
	end
	rescueToVillage(player)
end

local function enterDownedState(player: Player, hum: Humanoid)
	if Util.State():GetAttribute("MatchEnded") == true then return end
	downedToken[player] = (downedToken[player] or 0) + 1
	local myToken = downedToken[player]
	hum.Health = 1
	hum.WalkSpeed = 0
	hum.JumpPower = 0
	local ch = player.Character
	if ch and not ch:FindFirstChild("DownedShield") then
		local ff = Instance.new("ForceField")
		ff.Name = "DownedShield"
		ff.Visible = false
		ff.Parent = ch
	end
	local vipFree = (player:GetAttribute("Pass_VIP") == true) and not vipReviveUsed[player]
	player:SetAttribute("VipReviveAvailable", vipFree)
	player:SetAttribute("HeldDown", false)
	player:SetAttribute("DownedUntil", workspace:GetServerTimeNow() + 8)
	player:SetAttribute("Downed", true)
	if MatchEnd and MatchEnd.OnPlayerDownedChanged then
		MatchEnd.OnPlayerDownedChanged(player)
	end
	task.delay(8.2, function()
		if player.Parent and downedToken[player] == myToken and player:GetAttribute("Downed") == true and player:GetAttribute("HeldDown") ~= true then
			finishDownedDeath(player)
		end
	end)
end

function Service.HandleRevive(player: Player, action: any)
	if Util.State():GetAttribute("MatchEnded") == true then return end
	if player:GetAttribute("Downed") ~= true or player:GetAttribute("HeldDown") == true then return end
	if action == "GiveUp" then
		finishDownedDeath(player)
		return
	end
	if action ~= "Revive" then return end
	local vipFree = (player:GetAttribute("Pass_VIP") == true) and not vipReviveUsed[player]
	if vipFree then
		vipReviveUsed[player] = true
		player:SetAttribute("VipReviveUsed", true)
		player:SetAttribute("VipReviveAvailable", false)
		Util.Notify(player, "★ RENASCIMENTO VIP GRÁTIS! Você se ergueu com força total!", "good", 4)
	else
		local prof = Data and Data.Get(player)
		local curShards = prof and math.floor(tonumber(prof.Shards) or 0) or 0
		if not prof or curShards < REVIVE_SHARD_COST then
			Util.Notify(player, string.format("Dream Shards insuficientes (precisa de ◆ %d)! Desbloqueie o VIP para ter 1 Revive Grátis por partida!", REVIVE_SHARD_COST), "warn", 4)
			return
		end
		prof.Shards = curShards - REVIVE_SHARD_COST
		Data.MarkDirty(player)
		player:SetAttribute("Shards", prof.Shards)
		Util.Notify(player, string.format("⚡ LEVANTAMENTO HEROICO! (-◆ %d Dream Shards)", REVIVE_SHARD_COST), "good", 4)
	end
	downedToken[player] = (downedToken[player] or 0) + 1
	player:SetAttribute("HeldDown", false)
	player:SetAttribute("Downed", false)
	player:SetAttribute("DownedUntil", 0)
	if MatchEnd and MatchEnd.OnPlayerDownedChanged then
		MatchEnd.OnPlayerDownedChanged(player)
	end
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid") :: Humanoid?
	if hum then
		hum.Health = hum.MaxHealth
		local baseSpd = tonumber(hum:GetAttribute("BaseWalkSpeed")) or 16
		hum.WalkSpeed = baseSpd
		hum.JumpPower = 50
	end
	local root = Util.Root(player)
	if root then
		Util.FX("HealRing", { Position = root.Position, Radius = 14 })
		Util.FX("Slam", { Position = root.Position, Radius = 12 })
		local ctx = player:GetAttribute("InDungeon")
		local ctxFilter = (type(ctx) == "string" and ctx ~= "") and ctx or nil
		if Enemy then
			for _, t in Targets.Query(root.Position, 14, ctxFilter) do
				if t.spec.kind ~= "Boss" and t.spec.kind ~= "Nest" then
					Enemy.Stun(t.model, 2.5)
				end
			end
		end
	end
	if ch then
		local ff = ch:FindFirstChild("DownedShield")
		if ff then
			task.delay(5, function()
				if ff.Parent then ff:Destroy() end
			end)
		end
	end
end

-- aplica dano recebido com os modificadores (atalho para os serviços de inimigos)
function Service.DamagePlayer(player: Player, hum: Humanoid, dmg: number): number
	if Util.State():GetAttribute("MatchEnded") == true then return 0 end
	if player:GetAttribute("Downed") == true then return 0 end
	local final = Service.Incoming(player, dmg)
	if hum.Health - final <= 0 then
		enterDownedState(player, hum)
		return final
	end
	hum:TakeDamage(final)
	return final
end

----------------------------------------------------------------------------- QA (DevQA)
function Service.QAAddXP(player: Player, n: number): number
	farm[player] = nil
	return Service.Award(player, n, "QA")
end
function Service.QASummary(player: Player): string
	local pr = prog(player)
	if not pr then return "no profile" end
	local c = classId(player)
	local cp = c ~= "" and pr.Classes[c] or nil
	return string.format("Acc L%d X%d | %s L%d X%d pts=%s talents=%s | MaxHP=%s DR=%.3f", pr.Account.L, pr.Account.X, c, cp and cp.L or 0, cp and cp.X or 0,
		cp and points(cp) or 0, cp and HttpService:JSONEncode(cp.T) or "-", tostring(Service.Stat(player, "MaxHealth")), Service.Stat(player, "DamageReduction"))
end
function Service.QASetLevel(player: Player, level: number)
	local pr = prog(player)
	local c = classId(player)
	if not pr or c == "" then return end
	pr.Classes[c].L = math.clamp(math.floor(level), 1, P.MaxClassLevel)
	pr.Classes[c].X = 0
	Data.MarkDirty(player)
	publish(player)
end
Service._sanitize = sanitize
-- dano real pelo TargetRegistry em execução (o command bar tem outro cache de módulos)
function Service.QADamage(player: Player, model: Instance, amount: number, kind: string?): (number, boolean, boolean, number)
	local info = { source = "player", kind = kind or "Melee" }
	local done, died = Targets.Damage(model, player, amount, info)
	local spec = Targets.Get(model)
	return done, died, info.crit == true, spec and spec.maxHp or 0
end
function Service.QATarget(model: Instance): number
	local spec = Targets.Get(model)
	return spec and spec.maxHp or 0
end

function Service.Init(d: any)
	Data = d.PlayerDataService
	ClassSvc = d.ClassService
	Purify = d.IslandPurificationService
	Campaign = d.CampaignService
	World = d.WorldService
	Crafting = d.CraftingService
	Premium = d.PremiumService
	Enemy = d.EnemyService
	MatchEnd = d.MatchEndService
	Targets.DamageMod = damageMod
	Targets.OnKilled(onKilled)
end

function Service.Start()
	Data.Loaded:Connect(function(player: Player)
		publish(player)
	end)
	if ClassSvc and ClassSvc.Changed then
		ClassSvc.Changed:Connect(function(player: Player) publish(player) end)
	end
	if Premium and Premium.Unlocked then
		Premium.Unlocked:Connect(function(player: Player)
			if player:GetAttribute("Pass_VIP") == true and not vipReviveUsed[player] then
				player:SetAttribute("VipReviveAvailable", true)
			end
			publish(player)
		end)
	end
	Remotes.Get("Revive").OnServerEvent:Connect(function(player: Player, action: any)
		if not Util.RateLimit(player, "Revive", 0.3, 3) then return end
		Service.HandleRevive(player, action)
	end)
	Players.PlayerRemoving:Connect(function(p: Player)
		downedToken[p] = nil
		vipReviveUsed[p] = nil
	end)
	local function hook(p: Player)
		p.CharacterAdded:Connect(function(ch)
			local hum = ch:WaitForChild("Humanoid", 5)
			if hum then task.defer(function() recompute(p) end) end
		end)
		p:GetAttributeChangedSignal("Class"):Connect(function() publish(p) end)
		p:GetAttributeChangedSignal("Pass_VIP"):Connect(function() publish(p) end)
		p:GetAttributeChangedSignal("Pass_MasterHarvester"):Connect(function() publish(p) end)
	end
	Players.PlayerAdded:Connect(hook)
	for _, p in Players:GetPlayers() do hook(p) end
	-- fontes coletivas de XP (eventos reais do servidor; carregar o mundo salvo NÃO dispara estes sinais)
	if Purify then
		Purify.SectorPurified:Connect(function(_id: string, _sector: number, activator: Player?)
			local root = activator and Util.Root(activator)
			Service.AwardAll(B.XP.Shrine, "Shrine", root and root.Position or nil, 140)
		end)
		Purify.IslandPurified:Connect(function() Service.AwardAll(B.XP.IslandPurified, "Purified") end)
	end
	if Campaign and Campaign.Completed then
		Campaign.Completed:Connect(function() Service.AwardAll(B.XP.CampaignFlag, "Campaign") end)
	end
	if World and World.PhaseChanged then
		-- evento: quem estava no servidor durante a noite e está vivo ao amanhecer
		local nightCrew: { [Player]: boolean } = {}
		World.PhaseChanged:Connect(function(phase: string)
			if phase == "Night" then
				nightCrew = {}
				for _, p in Players:GetPlayers() do nightCrew[p] = true end
			elseif phase == "Day" then
				for p in nightCrew do
					if p.Parent and Util.Root(p) then Service.Award(p, B.XP.NightSurvived, "Event") end
				end
				nightCrew = {}
			end
		end)
	end
	if Crafting and Crafting.Crafted then
		Crafting.Crafted:Connect(function(p: Player) Service.Award(p, B.XP.Craft, "Craft") end)
	end
	-- descoberta de ilha (1ª visita na SESSÃO do perfil: Visited_<Ilha> é por sessão; o perfil guarda as já premiadas)
	local function watchVisits(p: Player)
		p.AttributeChanged:Connect(function(attr: string)
			local isl = string.match(attr, "^Visited_(%a+)$")
			if not isl or p:GetAttribute(attr) ~= true then return end
			local d = Data.Get(p)
			if not d then return end
			local pr = prog(p) :: any
			pr.Visits = type(pr.Visits) == "table" and pr.Visits or {}
			if pr.Visits[isl] then return end
			pr.Visits[isl] = true
			Service.Award(p, B.XP.IslandVisit, "Discovery")
		end)
	end
	Players.PlayerAdded:Connect(watchVisits)
	for _, p in Players:GetPlayers() do watchVisits(p) end
	Players.PlayerRemoving:Connect(function(p)
		statCache[p], flagCache[p], temps[p], farm[p], busy[p] = nil, nil, nil, nil, nil
	end)
	Remotes.Get("Progression").OnServerEvent:Connect(function(player: Player, action: any, id: any, expected: any)
		if not Util.RateLimit(player, "Progression", 4, 4) then return end
		if action == "Buy" then
			local ok, msg = Service.Buy(player, id, expected)
			if ok then
				Util.Notify(player, "Talento aprendido: " .. tostring(msg), "good", 2.5)
			elseif msg and msg ~= "invalid" then
				Util.Notify(player, msg, "warn", 2.5)
			end
		elseif action == "Respec" then
			local ok, msg = Service.Respec(player)
			if ok then
				Util.Notify(player, "Talentos redistribuídos. Pontos devolvidos!", "good", 3)
			elseif msg then
				Util.Notify(player, msg, "warn", 3)
			end
		end
	end)
end

return Service
