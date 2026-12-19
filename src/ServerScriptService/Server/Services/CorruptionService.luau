--!nonstrict
-- CorruptionService: intensidade da infecção no MUNDO (0-100). NÃO é o Awakening (agitação) nem o Titan Bond.
-- Estágios: 0 CONTAINED (<25) / 1 SPREADING / 2 DANGEROUS / 3 CRITICAL (>=75).
-- Sobe: ninhos ativos, noite. Desce: ninhos destruídos, purificadores construídos, cristais purificados, Núcleos Vitais.
-- Só evolui com jogadores no servidor (nunca offline). Teto configurável (cai após o 1º Núcleo).
-- Visual: props com tag CorruptionProp (MinStage) aparecem/somem por estágio; HealedProp após purificação.
-- Também gerencia os CORRUPTION NESTS (vida, guardas, recompensa com cooldown, reaparecimento).
-- Diretriz 8.0: nível/teto persistidos pelo TeamWorldService (Serialize/Load). Ninhos purgados voltam via santuários.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Util = require(script.Parent.Parent.Util)
local Targets = require(script.Parent.Parent.TargetRegistry)
local Analytics = require(script.Parent.Analytics)

local Service = {}
Service.StageChanged = Util.Signal() -- (stage)
Service.NestDestroyed = Util.Signal() -- (player, nestId)

local C = Config.Corruption
local level = C.Start
local cap = C.Cap
local stage = -1
local Campaign, Enemy, Inventory, Data, World, Building

local STAGE_NAMES = { [0] = "CONTAINED", "SPREADING", "DANGEROUS", "CRITICAL" }

local function stageOf(v: number): number
	local s = 0
	for i, t in C.Stages do
		if v >= t then s = i end
	end
	return s
end

function Service.Get(): number return level end
function Service.Stage(): number return stageOf(level) end
function Service.StageName(s: number?): string return STAGE_NAMES[s or stageOf(level)] end

local function setVisible(inst: Instance, on: boolean)
	local list = inst:IsA("BasePart") and { inst } or {}
	for _, d in inst:GetDescendants() do table.insert(list, d) end
	for _, d in list do
		if d:IsA("BasePart") then
			if d:GetAttribute("BaseT") == nil then d:SetAttribute("BaseT", d.Transparency == 1 and 0 or d.Transparency) end
			d.Transparency = on and d:GetAttribute("BaseT") or 1
		elseif d:IsA("ParticleEmitter") or d:IsA("Light") then
			d.Enabled = on
		end
	end
end

-- aplica o visual do estágio atual + efeitos permanentes de campanha
function Service.Refresh()
	local s = stageOf(level)
	for _, p in CollectionService:GetTagged("CorruptionProp") do
		setVisible(p, s >= (p:GetAttribute("MinStage") or 1))
	end
	-- Diretriz 8.0: cada prop cura com o seu marco (HealFlag; padrão ForestCore). A Scar (última ilha) usa "ScarCore".
	local function healedBy(inst: Instance): boolean
		return Campaign ~= nil and Campaign.Has(inst:GetAttribute("HealFlag") or "ForestCore")
	end
	for _, p in CollectionService:GetTagged("HealedProp") do setVisible(p, healedBy(p)) end
	for _, g in workspace:GetDescendants() do
		if g:IsA("BasePart") and g:GetAttribute("RiftGlow") then
			local healed = healedBy(g)
			g.Transparency = healed and 0.75 or (0.6 - s * 0.12)
			local l = g:FindFirstChildOfClass("PointLight")
			if l then l.Brightness = healed and 0.6 or (1 + s * 0.6) end
		end
	end
end

local function publish()
	local gs = Util.State()
	gs:SetAttribute("Corruption", math.floor(level * 10 + 0.5) / 10)
	local s = stageOf(level)
	if s ~= stage then
		local old = stage
		stage = s
		gs:SetAttribute("CorruptionStage", s)
		Service.Refresh()
		if old >= 0 then
			if s > old then
				Util.Notify(nil, "THE CORRUPTION IS " .. STAGE_NAMES[s] .. "!", "danger", 4)
			else
				Util.Notify(nil, "Corruption pushed back: " .. STAGE_NAMES[s], "good", 4)
			end
		end
		Service.StageChanged:Fire(s)
	end
end

function Service.Add(delta: number, reason: string?): number
	if type(delta) ~= "number" or delta ~= delta then return 0 end
	local old = level
	level = math.clamp(level + delta, 0, cap)
	if level ~= old then publish() end
	return level - old
end

function Service.Serialize()
	return { level = math.floor(level * 10 + 0.5) / 10, cap = cap }
end

-- carga silenciosa (sem anúncio de estágio)
function Service.Load(t)
	if type(t) ~= "table" then return end
	if type(t.cap) == "number" and t.cap == t.cap then cap = math.clamp(t.cap, 0, 100) end
	if type(t.level) == "number" and t.level == t.level then level = math.clamp(t.level, 0, cap) end
	stage = -1
	publish()
	Service.Refresh()
end

function Service.SetCap(v: number)
	cap = math.clamp(v, 0, 100)
	if level > cap then level = cap end
	publish()
end

----------------------------------------------------------------------------- ninhos
type Nest = { id: string, model: Model, active: boolean, respawnAt: number, lastReward: { [number]: number }, lastGuard: number, guards: { Model } }
local nests: { [Model]: Nest } = {}

local function nestPos(n: Nest): Vector3
	return n.model.PrimaryPart and n.model.PrimaryPart.Position or n.model:GetPivot().Position
end

local function playersNear(pos: Vector3, r: number): { Player }
	local out = {}
	for _, p in Players:GetPlayers() do
		local root = Util.Root(p)
		if root and not p:GetAttribute("InDungeon") and (root.Position - pos).Magnitude <= r then table.insert(out, p) end
	end
	return out
end

local registerNest

local function destroyNest(n: Nest, killer: Player?, spec)
	n.active = false
	n.respawnAt = os.clock() + Config.Nest.Respawn * (Campaign.Has("ForestCore") and 1.5 or 1)
	local pos = nestPos(n)
	setVisible(n.model, false)
	for _, d in n.model:GetDescendants() do
		if d:IsA("BasePart") then d.CanCollide = false end
	end
	n.model:SetAttribute("Active", false)
	Util.FX("NestBurst", { Position = pos })
	Service.Add(C.NestDestroyed, "Nest")
	-- recompensa: quem ajudou nos últimos 30 s, com cooldown por jogador e por ninho (sem farm infinito)
	local now = os.clock()
	for _, p in Targets.Contributors(spec, 30) do
		if now - (n.lastReward[p.UserId] or -1e9) >= Config.Nest.RewardCooldown then
			n.lastReward[p.UserId] = now
			Inventory.Add(p, "Crystal", 6)
			Inventory.Add(p, "CorruptedCrystal", 3)
			Data.AddShards(p, 10, "nest")
			Util.Notify(p, "NEST DESTROYED!  +6 Crystal  +3 Corrupted Crystal", "good", 4)
			Analytics.Milestone(p, "FirstNestDestroyed")
		else
			Util.Notify(p, "Nest destroyed! (reward already claimed recently)", "info", 3)
		end
		p:SetAttribute("NestsDestroyed", (p:GetAttribute("NestsDestroyed") or 0) + 1)
		Service.NestDestroyed:Fire(p, n.id)
	end
	local _ = killer
end

local function restoreNest(n: Nest)
	n.active = true
	setVisible(n.model, true)
	for _, d in n.model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "Core" then d.CanCollide = true end
	end
	n.model:SetAttribute("Active", true)
	local near = math.clamp(#playersNear(nestPos(n), 120), 1, 8)
	local maxHp = math.floor(Config.Nest.HP * (1 + Config.Nest.ExtraPlayerHP * (near - 1)))
	Targets.Register(n.model, {
		maxHp = maxHp, kind = "Nest", radius = 4, context = nil,
		part = n.model:FindFirstChild("Core") or n.model.PrimaryPart, barWidth = 110, barHeight = 4, barColor = Color3.fromRGB(200, 80, 255),
		onDeath = function(player, spec) destroyNest(n, player, spec) end,
	})
end

registerNest = function(model: Instance)
	if not model:IsA("Model") or nests[model] or not model:IsDescendantOf(workspace) then return end -- ignora cópias de backup
	local n: Nest = { id = model:GetAttribute("NestId") or model.Name, model = model, active = false, respawnAt = 0, lastReward = {}, lastGuard = 0, guards = {} }
	nests[model] = n
	restoreNest(n)
end

-- Diretiva 7.0: ninho PURGADO por um Santuário de Purificação (permanente na campanha; nunca reaparece)
function Service.Purge(model: Instance): boolean
	local n = nests[model]
	if not n or n.purged then return false end
	n.purged = true
	n.active = false
	Targets.Unregister(n.model)
	setVisible(n.model, false)
	for _, d in n.model:GetDescendants() do
		if d:IsA("BasePart") then d.CanCollide = false end
	end
	n.model:SetAttribute("Active", false)
	n.model:SetAttribute("Purged", true)
	return true
end

-- ninho de uma ilha/setor (atributos Island/Sector postos pelo PurificationBuilder)
function Service.NestFor(island: string, sector: number)
	for m, n in nests do
		if m:GetAttribute("Island") == island and m:GetAttribute("Sector") == sector then return n end
	end
	return nil
end

function Service.ActiveNests(): number
	local k = 0
	for _, n in nests do
		if n.active then k += 1 end
	end
	return k
end

function Service.Nests()
	return nests
end

local function nestGuards()
	local now = os.clock()
	for _, n in nests do
		-- limpa guardas mortos
		for i = #n.guards, 1, -1 do
			if not n.guards[i].Parent then table.remove(n.guards, i) end
		end
		if n.active and not n.purged and #n.guards < Config.Nest.MaxGuards and now - n.lastGuard >= Config.Nest.GuardEvery then
			local pos = nestPos(n)
			if #playersNear(pos, Config.Nest.GuardRange) > 0 then
				n.lastGuard = now
				local kind = (stageOf(level) >= 2 and #n.guards == 1) and "SporeSpitter" or "Crawler"
				local a = math.random() * math.pi * 2
				local m = Enemy.Spawn(kind, pos + Vector3.new(math.cos(a) * 7, 0, math.sin(a) * 7), { home = pos })
				if m then table.insert(n.guards, m) end
			end
		elseif not n.active and not n.purged and now >= n.respawnAt then
			restoreNest(n)
		end
	end
end

function Service.Init(d)
	Campaign = d.CampaignService
	Enemy = d.EnemyService
	Inventory = d.InventoryService
	Data = d.PlayerDataService
	World = d.WorldService
	Building = d.BuildingService
end

function Service.Start()
	if Config.Mode ~= "Survival" then return end
	publish()
	Service.Refresh()
	for _, m in CollectionService:GetTagged("CorruptionNest") do registerNest(m) end
	CollectionService:GetInstanceAddedSignal("CorruptionNest"):Connect(registerNest)
	task.spawn(function()
		local acc = 0
		while true do
			task.wait(1)
			nestGuards()
			acc += 1
			if acc >= C.Tick then
				acc = 0
				-- nunca cresce sem jogadores (servidor vazio / equipe offline)
				if #Players:GetPlayers() > 0 then
					local perMin = Service.ActiveNests() * C.NestPerMin
					if World and World.IsNight() then perMin += C.NightPerMin end
					perMin -= Building.Count("Purifier") * C.PurifierPerMin
					perMin -= Building.Count("GreaterPurifier") * C.GreaterPurifierPerMin
					Service.Add(perMin * C.Tick / 60, "Tick")
				end
			end
		end
	end)
end

return Service
