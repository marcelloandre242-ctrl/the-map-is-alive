--!nonstrict
-- DungeonService: caverna INFECTED ROOTS (mesmo Place, área isolada). Entrada: HOLLOW ROOT no coração da INFECTED FOREST
-- (Diretriz 8.0: movida da Fenda da Scar; a masmorra em si não mudou).
-- Salas: Combat1 (limpar -> G1), Resource (esporos), Objective (3 válvulas -> G2; parede quebrável -> Tesouro),
-- Combat2 (inimigos + mini-ninho -> G3), Arena (Spore Matriarch; porta fecha durante a luta), Exit (portal após vitória).
-- Recompensas (DungeonReward embutido): 1ª vitória do MUNDO = Núcleo Vital (campanha, sem duplicar);
-- por jogador: bônus de 1ª vitória pessoal (perfil) e recompensa de repetição com cooldown.
-- Sem jogadores na caverna por 90 s => salas reiniciam (progresso permanente fica).
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Util = require(script.Parent.Parent.Util)
local Targets = require(script.Parent.Parent.TargetRegistry)
local Analytics = require(script.Parent.Analytics)

local Service = {}
local ID = "InfectedRoots"
local Enemy, Boss, Campaign, Inventory, Data, Corruption, TeamWorld
local folder: Folder?
local rooms = {}
local valvesOn = 0
local emptySince = nil
local repeatCooldown: { [number]: number } = {}
local REPEAT_CD = 600

local function tagged(tag: string): { Instance }
	local out = {}
	if not folder then return out end
	for _, i in CollectionService:GetTagged(tag) do
		if i:IsDescendantOf(folder) then table.insert(out, i) end
	end
	return out
end

local function first(tag: string, attr: string?, val: any?): Instance?
	for _, i in tagged(tag) do
		if not attr or i:GetAttribute(attr) == val then return i end
	end
	return nil
end

local function inDungeon(p: Player): boolean
	return p:GetAttribute("InDungeon") == ID
end

local function dungeonPlayers(): { Player }
	local out = {}
	for _, p in Players:GetPlayers() do
		if inDungeon(p) then table.insert(out, p) end
	end
	return out
end

local function setGate(id: string, open: boolean)
	local g = first("DungeonGate", "GateId", id)
	if not g then return end
	for _, d in { g, unpack(g:GetDescendants()) } do
		if d:IsA("BasePart") then
			if d:GetAttribute("BaseT") == nil then d:SetAttribute("BaseT", d.Transparency) end
			d.Transparency = open and 1 or d:GetAttribute("BaseT")
			d.CanCollide = (not open) and d == g
		end
	end
	g:SetAttribute("Open", open)
	if open then Util.FX("GateOpen", { Position = g.Position }) end
end

local function scaleHp(): number
	return 1 + 0.35 * (math.clamp(#dungeonPlayers(), 1, 8) - 1)
end

local function spawnAt(marker: BasePart, roomName: string)
	local kind = marker:GetAttribute("Kind") or "Crawler"
	local m = Enemy.Spawn(kind, marker.Position, { context = ID, room = roomName, home = marker.Position, leash = 70, hpScale = scaleHp() })
	if m then table.insert(rooms[roomName].enemies, m) end
end

local function roomAlive(name: string): number
	local r = rooms[name]
	local n = 0
	for i = #r.enemies, 1, -1 do
		if r.enemies[i].Parent then n += 1 else table.remove(r.enemies, i) end
	end
	return n
end

----------------------------------------------------------------------------- objetos especiais
local function setupWall()
	local w = first("BreakableWall")
	if not w then return end
	for _, d in { w, unpack(w:GetDescendants()) } do
		if d:IsA("BasePart") then
			if d:GetAttribute("BaseT") == nil then d:SetAttribute("BaseT", d.Transparency) end
			d.Transparency = d:GetAttribute("BaseT")
			d.CanCollide = d == w
		end
	end
	Targets.Register(w, {
		maxHp = w:GetAttribute("HP") or 150, kind = "Wall", radius = 6, context = ID, part = w, barHeight = 7, barColor = Color3.fromRGB(170, 120, 80),
		onDeath = function(player)
			for _, d in { w, unpack(w:GetDescendants()) } do
				if d:IsA("BasePart") then d.Transparency = 1 d.CanCollide = false end
			end
			Util.FX("NestBurst", { Position = w.Position })
			if player then Util.Notify(player, "A hidden passage!", "good", 3) Analytics.Milestone(player, "SecretPassageFound") end
		end,
	})
end

local function setupNest()
	local n = first("DungeonNest")
	if not n or not n:IsA("Model") then return end
	for _, d in n:GetDescendants() do
		if d:IsA("BasePart") then
			if d:GetAttribute("BaseT") == nil then d:SetAttribute("BaseT", d.Transparency) end
			d.Transparency = d:GetAttribute("BaseT")
		end
	end
	rooms.Combat2.nestDead = false
	Targets.Register(n, {
		maxHp = math.floor(260 * scaleHp()), kind = "Nest", radius = 4, context = ID, part = n:FindFirstChild("Core") or n.PrimaryPart, barWidth = 100, barHeight = 4, barColor = Color3.fromRGB(200, 80, 255),
		onDeath = function()
			rooms.Combat2.nestDead = true
			for _, d in n:GetDescendants() do if d:IsA("BasePart") then d.Transparency = 1 end end
			Util.FX("NestBurst", { Position = n:GetPivot().Position })
		end,
	})
end

local function setValve(v: BasePart, on: boolean)
	v:SetAttribute("On", on)
	local orb = v:FindFirstChild("Orb")
	if orb then orb.Color = on and Color3.fromRGB(110, 255, 170) or Color3.fromRGB(255, 70, 90) end
	local pp = v:FindFirstChildOfClass("ProximityPrompt")
	if pp then pp.Enabled = not on end
end

local function exitPortal(victory: boolean): BasePart?
	for _, e in tagged("DungeonExit") do
		if e:GetAttribute("Victory") == victory then return e end
	end
	return nil
end

local function setVictoryPortal(on: boolean)
	local e = exitPortal(true)
	if not e then return end
	e.Transparency = on and 0.25 or 1
	local l = e:FindFirstChildOfClass("PointLight")
	if l then l.Enabled = on end
	local pp = e:FindFirstChildOfClass("ProximityPrompt")
	if pp then pp.Enabled = on end
end

----------------------------------------------------------------------------- reset
function Service.Reset()
	Enemy.Despawn(function(e) return e.context == ID end)
	if Boss.Active() then Boss.Abort() end
	rooms = {
		Combat1 = { state = "Idle", enemies = {} },
		Objective = { state = "Idle", enemies = {} },
		Combat2 = { state = "Idle", enemies = {}, nestDead = false },
		Arena = { state = "Idle", enemies = {} },
	}
	valvesOn = 0
	for _, id in { "G1", "G2", "G3", "G5" } do setGate(id, false) end
	setGate("ArenaDoor", true)
	for _, v in tagged("PurifyValve") do setValve(v, false) end
	setupWall()
	setupNest()
	setVictoryPortal(false)
end

----------------------------------------------------------------------------- entrada / saída
local function startPos(): Vector3?
	local s = first("DungeonStart")
	return s and s.Position or nil
end

-- nível do chão da caverna (o DungeonStart pode estar no alto do poço de descida; a posição original fica em OrigCFrame)
local function floorY(): number
	local s = first("DungeonStart")
	if not s then return 200 end
	local o = s:GetAttribute("OrigCFrame")
	return typeof(o) == "CFrame" and o.Position.Y or s.Position.Y
end

function Service.Enter(player: Player): boolean
	local root = Util.Root(player)
	local sp = startPos()
	if not root or not sp or inDungeon(player) then return false end
	player:SetAttribute("InDungeon", ID)
	player:SetAttribute("DungeonVisited", true)
	Util.Teleport(player, CFrame.new(sp + Vector3.new(math.random(-3, 3), 0, math.random(-3, 3))) * CFrame.Angles(0, -math.pi / 2, 0))
	Util.Notify(player, "INFECTED ROOTS  -  find the source of the spores", "big", 3)
	if TeamWorld then TeamWorld.MarkObjective("RootsFound") end
	Analytics.Milestone(player, "FirstDungeonEntered")
	emptySince = nil
	return true
end

local function riftPos(): Vector3
	for _, e in CollectionService:GetTagged("DungeonEntrance") do
		if e:GetAttribute("DungeonId") == ID and e.PrimaryPart then
			return (e.PrimaryPart.CFrame * CFrame.new(0, 0, -7)).Position
		end
	end
	return Vector3.new(463, 16, 20)
end

local function beaconPos(): Vector3
	local b = CollectionService:GetTagged("VitalBeacon")[1]
	return b and b.PrimaryPart and (b.PrimaryPart.Position + Vector3.new(0, 3, 12)) or Vector3.new(52, 18, 215)
end

function Service.Leave(player: Player, toFortress: boolean)
	if not inDungeon(player) then return end
	player:SetAttribute("InDungeon", "")
	local ch = player.Character
	if ch then Util.Teleport(player, CFrame.new(toFortress and beaconPos() or riftPos())) end
end

----------------------------------------------------------------------------- recompensas do chefe
local function reward(contrib: { Player })
	local firstWorld = Campaign.Complete("ForestCore")
	for _, p in contrib do
		local prof = Data.Get(p)
		local kills = prof and prof.BossKills
		local firstPersonal = kills and not kills.SporeMatriarch
		if kills then
			kills.SporeMatriarch = (kills.SporeMatriarch or 0) + 1
			Data.MarkDirty(p)
		end
		local now = os.clock()
		if firstPersonal then
			Inventory.Add(p, "PureCrystal", 5)
			Inventory.Add(p, "Crystal", 15)
			Inventory.Add(p, "CorruptedCrystal", 5)
			Data.AddShards(p, 100, "boss")
			Util.Notify(p, "MATRIARCH DEFEATED!  +5 Pure Crystal  +15 Crystal  +100 Dream Shards", "good", 6)
		elseif now - (repeatCooldown[p.UserId] or -1e9) >= REPEAT_CD then
			repeatCooldown[p.UserId] = now
			Inventory.Add(p, "PureCrystal", 2)
			Inventory.Add(p, "Crystal", 8)
			Data.AddShards(p, 25, "boss")
			Util.Notify(p, "Matriarch defeated again!  +2 Pure Crystal  +8 Crystal", "good", 5)
		else
			Util.Notify(p, "Matriarch defeated! (repeat reward on cooldown)", "info", 4)
		end
		Analytics.Milestone(p, "BossDefeated")
		Analytics.Event(p, "DungeonCompleted", 1)
	end
	local _ = firstWorld
end

----------------------------------------------------------------------------- laço das salas
local function triggerRoomFor(pos: Vector3): string?
	for _, z in tagged("DungeonTrigger") do
		if z:IsA("BasePart") and Util.InZone(z, pos) then return z:GetAttribute("Room") end
	end
	return nil
end

local function activate(name: string)
	local r = rooms[name]
	if not r or r.state ~= "Idle" then return end
	r.state = "Active"
	if name == "Arena" then
		local bs = first("BossSpawn")
		if bs then
			setGate("ArenaDoor", false)
			Util.Notify(nil, "THE SPORE MATRIARCH AWAKENS!", "big", 3)
			Boss.Begin(bs.Position)
		end
		return
	end
	for _, m in tagged("DungeonSpawn") do
		if m:GetAttribute("Room") == name and name ~= "Objective" then spawnAt(m, name) end
	end
end

local function tick()
	local players = dungeonPlayers()
	if #players == 0 then
		emptySince = emptySince or os.clock()
		if os.clock() - emptySince > 90 and (rooms.Combat1.state ~= "Idle" or Boss.Active()) then Service.Reset() end
		return
	end
	emptySince = nil
	for _, p in players do
		local root = Util.Root(p)
		if root then
			local room = triggerRoomFor(root.Position)
			if room then activate(room) end
			-- queda para fora da caverna: volta para a entrada
			if root.Position.Y < floorY() - 40 then
				local sp0 = startPos()
				if sp0 then Util.Teleport(p, CFrame.new(sp0)) end
			end
		end
	end
	if rooms.Combat1.state == "Active" and roomAlive("Combat1") == 0 then
		rooms.Combat1.state = "Cleared"
		setGate("G1", true)
		Util.Notify(nil, "The roots recede... the path is open.", "good", 3)
	end
	if rooms.Combat2.state == "Active" and roomAlive("Combat2") == 0 and rooms.Combat2.nestDead then
		rooms.Combat2.state = "Cleared"
		setGate("G3", true)
		Util.Notify(nil, "The nest is gone. The way to the heart of the roots is open.", "good", 3)
	elseif rooms.Combat2.state == "Active" and roomAlive("Combat2") == 0 and not rooms.Combat2.nestDead and not rooms.Combat2.hinted then
		rooms.Combat2.hinted = true
		Util.Notify(nil, "Destroy the ROOT NEST to open the gate!", "warn", 3)
	end
end

-- ventosas de esporos: aviso 1,2 s e depois rajada (só com jogadores na caverna)
local function ventLoop()
	while true do
		task.wait(4.5)
		if #dungeonPlayers() > 0 then
			for _, v in tagged("SporeVent") do
				local r = v:GetAttribute("Radius") or 6
				Util.FX("Telegraph", { Position = v.Position, Radius = r, Time = 1.2, Color = Color3.fromRGB(150, 230, 90) })
			end
			task.wait(1.2)
			for _, v in tagged("SporeVent") do
				local r = v:GetAttribute("Radius") or 6
				Util.FX("SporeCloud", { Position = v.Position, Radius = r, Duration = 1.5 })
				Enemy.DamagePlayersAt(v.Position, r, 8, ID, "SporeVent")
			end
		end
	end
end

function Service.UseValve(p: Player, v: BasePart)
	if not v or not v:IsDescendantOf(folder) or not v:HasTag("PurifyValve") then return end
	if not Util.WithinRange(p, v.Position, 12) then return end
	if not inDungeon(p) or v:GetAttribute("On") then return end
	setValve(v, true)
	valvesOn += 1
	rooms.Objective.state = "Active"
	Util.FX("Purify", {}, p)
	Util.Notify(nil, "Purification valve " .. valvesOn .. "/3", "info", 2.5)
	-- cada válvula atrai parasitas
	local markers = {}
	for _, m in tagged("DungeonSpawn") do if m:GetAttribute("Room") == "Objective" then table.insert(markers, m) end end
	for k = 1, 2 do
		local m = markers[((valvesOn + k) % #markers) + 1]
		if m then spawnAt(m, "Objective") end
	end
	if valvesOn >= 3 then
		rooms.Objective.state = "Cleared"
		setGate("G2", true)
		Util.Notify(nil, "All valves purified! The root gate opens.", "good", 3.5)
	end
end

function Service.Init(d)
	Enemy = d.EnemyService
	Boss = d.BossService
	Campaign = d.CampaignService
	Inventory = d.InventoryService
	Data = d.PlayerDataService
	Corruption = d.CorruptionService
	TeamWorld = d.TeamWorldService
end

function Service.Start()
	local root = workspace:FindFirstChild("Dungeons")
	folder = root and root:FindFirstChild(ID)
	if not folder then
		warn("[Dungeon] Infected Roots não encontrada (rode o DungeonBuilder).")
		return
	end
	-- entrada na Fenda
	for _, e in CollectionService:GetTagged("DungeonEntrance") do
		if e:GetAttribute("DungeonId") == ID and e:GetAttribute("Status") == "Open" and e.PrimaryPart then
			local pp = Instance.new("ProximityPrompt")
			pp.ActionText = "Enter"
			pp.ObjectText = "Infected Roots"
			pp.HoldDuration = 0.6
			pp.MaxActivationDistance = 12
			pp.RequiresLineOfSight = false
			pp.Parent = e.PrimaryPart
			pp.Triggered:Connect(function(p) Service.Enter(p) end)
		end
	end
	-- portais de saída
	for _, ex in tagged("DungeonExit") do
		local victory = ex:GetAttribute("Victory") == true
		local pp = Instance.new("ProximityPrompt")
		pp.ActionText = victory and "Return to Fortress" or "Leave"
		pp.ObjectText = victory and "Root Portal" or "Back to the Forest"
		pp.HoldDuration = 0.4
		pp.MaxActivationDistance = 10
		pp.RequiresLineOfSight = false
		pp.Parent = ex
		pp.Triggered:Connect(function(p) Service.Leave(p, victory) end)
	end
	-- válvulas de purificação (qualquer classe; o Druida não é necessário)
	for _, v in tagged("PurifyValve") do
		local pp = Instance.new("ProximityPrompt")
		pp.ActionText = "Purify"
		pp.ObjectText = "Purification Valve"
		pp.HoldDuration = 2.5
		pp.MaxActivationDistance = 9
		pp.RequiresLineOfSight = false
		pp.Parent = v
		pp.Triggered:Connect(function(p) Service.UseValve(p, v) end)
	end
	Boss.Ended:Connect(function(reason)
		if reason == "Victory" then
			rooms.Arena.state = "Cleared"
			setGate("ArenaDoor", true)
			setGate("G5", true)
			setVictoryPortal(true)
		else
			-- derrota/reset: a luta pode recomeçar; porta reabre
			rooms.Arena.state = "Idle"
			setGate("ArenaDoor", true)
			if reason == "Wipe" then Util.Notify(nil, "The Matriarch retreats into the roots... try again!", "warn", 4) end
		end
	end)
	Boss.Defeated:Connect(reward)
	-- morrer na caverna: renasce na vila (o personagem novo não está mais na caverna)
	local function hook(p: Player)
		p.CharacterAdded:Connect(function() p:SetAttribute("InDungeon", "") end)
		if p:GetAttribute("InDungeon") == nil then p:SetAttribute("InDungeon", "") end
	end
	Players.PlayerAdded:Connect(hook)
	for _, p in Players:GetPlayers() do hook(p) end
	Service.Reset()
	task.spawn(ventLoop)
	task.spawn(function()
		while true do
			task.wait(0.5)
			local ok, err = pcall(tick)
			if not ok then warn("[Dungeon] " .. tostring(err)) end
		end
	end)
end

return Service
