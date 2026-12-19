--!nonstrict
-- IslandPurificationService (Diretiva 7.0 — HEAL THE WORLD): progresso de purificação 0-100 por ilha (campanha da equipe).
-- Santuário de Purificação (tag PurifyShrine, 3 por ilha): exige o ninho do setor destruído + cristais (custo da ilha).
-- Ao ativar: +25%, ninho purgado para sempre, props corrompidos do setor somem, flores aparecem, onda azul (cliente),
-- -Corrupção global. Os últimos 25% exigem o objetivo final da ilha (flag de campanha, ex.: ForestCore) — nunca grind.
-- Derrotas/invasões NÃO desfazem santuários nem núcleos. Estado publicado em GameState (Purify_<Id>, PurifyShrines_<Id>).
-- Diretriz 8.0: ilhas liberadas na ordem da campanha (IslandDefinitions.Unlock). Persistência: TeamWorldService chama
-- Serialize/Load (dados simples, versionados).
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Islands = require(ReplicatedStorage.Shared.IslandDefinitions)
local Util = require(script.Parent.Parent.Util)
local Analytics = require(script.Parent.Analytics)

local Service = {}
Service.SectorPurified = Util.Signal() -- (islandId, sector, player)
Service.IslandPurified = Util.Signal() -- (islandId)
Service.ActCompleted = Util.Signal() -- (finaleRewards: { [Player]: number })

local Corruption, Inventory, Campaign, TeamWorld, DataSvc, ProgSvc
local shrines: { [string]: { [number]: boolean } } = {}
local announced: { [string]: boolean } = {}
local finaleAnnounced = false
local SCHEMA = 1

local ACTIVE_COLOR = Color3.fromRGB(110, 230, 255)

local function count(id: string): number
	local k = 0
	for _, on in shrines[id] or {} do
		if on then k += 1 end
	end
	return k
end

function Service.IsActComplete(): boolean
	if not (Campaign and Campaign.Has("ForestCore")) then return false end
	for _, isl in Islands.List do
		if count(isl.Id) < Islands.ShrinesPerIsland then return false end
	end
	return true
end

function Service.Progress(id: string): number
	local isl = Islands.Get(id)
	if not isl then return 0 end
	local pct = math.min(count(id), Islands.ShrinesPerIsland) * Islands.ShrineValue
	if isl.FinalFlag and Campaign and Campaign.Has(isl.FinalFlag) then pct += Islands.FinalValue end
	return math.clamp(pct, 0, 100)
end

function Service.ShrineCount(id: string): number return count(id) end

function Service.IsUnlocked(id: string): boolean
	return Islands.IsUnlocked(id, Service.Progress, count)
end

local function publish()
	local gs = Util.State()
	local total = 0
	for _, isl in Islands.List do
		local pct = Service.Progress(isl.Id)
		total += pct
		gs:SetAttribute("Purify_" .. isl.Id, pct)
		gs:SetAttribute("PurifyShrines_" .. isl.Id, count(isl.Id))
		gs:SetAttribute("Unlocked_" .. isl.Id, Service.IsUnlocked(isl.Id))
		if pct >= 100 and not announced[isl.Id] then
			announced[isl.Id] = true
			Util.Notify(nil, isl.Name .. " IS PURIFIED!", "big", 5)
			Service.IslandPurified:Fire(isl.Id)
		end
	end
	gs:SetAttribute("WorldPurification", math.floor(total / #Islands.List))
	local actComplete = Service.IsActComplete()
	gs:SetAttribute("Act1Completed", actComplete)
	if actComplete and not finaleAnnounced then
		finaleAnnounced = true
		local finaleRewards: { [Player]: number } = {}
		Util.Notify(nil, "✨ ATO I CONCLUÍDO! O GIGANTE DESPERTA EM PAZ!", "big", 6)
		for _, p in Players:GetPlayers() do
			local rewardShards = 0
			if not p:GetAttribute("Act1Rewarded") then
				p:SetAttribute("Act1Rewarded", true)
				if DataSvc and DataSvc.AddShards then
					local before = (DataSvc.Get(p) and DataSvc.Get(p).Shards) or 0
					DataSvc.AddShards(p, 150, "Act1Victory")
					local after = (DataSvc.Get(p) and DataSvc.Get(p).Shards) or before
					rewardShards = math.max(150, after - before)
				else
					rewardShards = 150
				end
				if ProgSvc and ProgSvc.Award then
					pcall(ProgSvc.Award, p, 350, "Act1Victory")
				end
			end
			finaleRewards[p] = rewardShards
			Util.FX("Act1Victory", { Shards = rewardShards, XP = 350 })
		end
		Service.ActCompleted:Fire(finaleRewards)
	end
end

local function setVisible(inst: Instance, on: boolean)
	local list = inst:IsA("BasePart") and { inst } or {}
	for _, d in inst:GetDescendants() do table.insert(list, d) end
	for _, d in list do
		if d:IsA("BasePart") then
			if d:GetAttribute("BaseT") == nil then d:SetAttribute("BaseT", d.Transparency) end
			d.Transparency = on and d:GetAttribute("BaseT") or 1
		elseif d:IsA("ParticleEmitter") or d:IsA("Light") then
			d.Enabled = on
		end
	end
end

-- visual do setor (servidor => replica e vale para quem entrar depois)
-- Fase 2: com purified=true, o CorruptionTerrainService (Service.Sequencer) conduz a transformação progressiva do solo
-- e chama hide/show dos props no momento certo; animated=false (carregamento) aplica o estado final direto.
local function applySector(id: string, sector: number, purified: boolean, animated: boolean?)
	local function hideCorrupt()
		for _, p in CollectionService:GetTagged("IslandCorruptProp") do
			if p:GetAttribute("Island") == id and p:GetAttribute("Sector") == sector then setVisible(p, not purified) end
		end
	end
	local function showHealed()
		for _, p in CollectionService:GetTagged("IslandHealedProp") do
			if p:GetAttribute("Island") == id and p:GetAttribute("Sector") == sector then setVisible(p, purified) end
		end
	end
	if purified and Service.Sequencer then
		Service.Sequencer(id, sector, animated == true, hideCorrupt, showHealed)
	else
		hideCorrupt()
		showHealed()
	end
	for _, s in CollectionService:GetTagged("PurifyShrine") do
		if s:GetAttribute("Island") == id and s:GetAttribute("Sector") == sector then
			s:SetAttribute("Active", purified)
			for _, d in s:GetDescendants() do
				if d:IsA("BasePart") and (d.Name == "Ring" or d.Name == "Rune") then
					d.Color = purified and ACTIVE_COLOR or Color3.fromRGB(170, 70, 240)
				elseif d:IsA("BasePart") and d.Name == "Crystal" then
					d.Material = purified and Enum.Material.Neon or Enum.Material.Glass
					d.Color = purified and ACTIVE_COLOR or Color3.fromRGB(120, 50, 170)
					local l = d:FindFirstChildOfClass("PointLight")
					if l then
						l.Color = purified and ACTIVE_COLOR or Color3.fromRGB(170, 70, 240)
						l.Brightness = purified and 2 or 0.6
						l.Range = purified and 20 or 12
					end
				end
			end
			local pp = s.PrimaryPart and s.PrimaryPart:FindFirstChildOfClass("ProximityPrompt")
			if pp then pp.Enabled = not purified end
		end
	end
	if purified and Corruption then
		local n = Corruption.NestFor(id, sector)
		if n then Corruption.Purge(n.model) end
	end
end

local function costText(cost): string
	local parts = {}
	for item, n in cost do table.insert(parts, n .. " " .. item) end
	return table.concat(parts, ", ")
end

-- ativação pelo jogador (ProximityPrompt no servidor; validações todas aqui)
function Service.Activate(player: Player, shrine: Model): (boolean, string?)
	if Util.State():GetAttribute("MatchEnded") == true then return false, "The match has already ended" end
	if not (shrine and shrine.Parent and CollectionService:HasTag(shrine, "PurifyShrine")) then return false, "invalid" end
	local id, sector = shrine:GetAttribute("Island"), shrine:GetAttribute("Sector")
	local isl = Islands.Get(id)
	if not isl or type(sector) ~= "number" then return false, "invalid" end
	if (player:GetAttribute("InDungeon") or "") ~= "" then return false, "invalid" end
	if TeamWorld and not TeamWorld.IsReady() then return false, "The team world is still loading..." end
	if TeamWorld and not TeamWorld.CanAct(player, "Shrine") then return false, "Only members of this fortress's team can purify here" end
	if not Service.IsUnlocked(id) then return false, "SEALED: " .. (isl.LockedText or "finish the previous island first") end
	local root = Util.Root(player)
	if not root or not shrine.PrimaryPart or (root.Position - shrine.PrimaryPart.Position).Magnitude > 16 then return false, "Too far" end
	shrines[id] = shrines[id] or {}
	if shrines[id][sector] then return false, "This shrine is already purified" end
	if not Util.Cooldown(player.UserId .. ":shrine", 1.5) then return false, "Too fast" end
	local n = Corruption and Corruption.NestFor(id, sector)
	if n and n.active and not n.purged then
		return false, "The CORRUPTION NEST nearby is still alive - destroy it first!"
	end
	if not Inventory.Spend(player, isl.ShrineCost) then
		return false, "The shrine needs " .. costText(isl.ShrineCost) .. " to purify this sector"
	end
	local before = Service.Progress(id)
	shrines[id][sector] = true
	applySector(id, sector, true, true)
	-- RPG: poder de purificação do ativador (talentos do Druida) aumenta a queda da corrupção global
	local pp = 1
	local okP, Prog = pcall(require, script.Parent.ProgressionService)
	if okP and Prog and Prog.Stat then pp = Prog.Stat(player, "PurifyPower") end
	if Corruption then Corruption.Add(-4 * pp, "Shrine") end
	Util.FX("SectorPurified", { Island = id, Sector = sector, Position = shrine.PrimaryPart.Position, Color = isl.Color })
	player:SetAttribute("ShrinesActivated", (player:GetAttribute("ShrinesActivated") or 0) + 1)
	Analytics.Milestone(player, "FirstShrine")
	Service.SectorPurified:Fire(id, sector, player)
	publish()
	local after = Service.Progress(id)
	Util.Notify(nil, string.format("SECTOR PURIFIED!  %s  %d%% -> %d%%", isl.Name, before, after), "good", 5)
	if count(id) >= Islands.ShrinesPerIsland and after < 100 then
		Util.Notify(nil, isl.Name .. ": " .. isl.FinalText, "info", 6)
	end
	return true
end

-- persistência de equipe (Fase C): só dados simples, versionados
function Service.Serialize()
	local out = { v = SCHEMA, s = {} }
	for id, list in shrines do
		local arr = {}
		for sec, on in list do
			if on then table.insert(arr, sec) end
		end
		out.s[id] = arr
	end
	return out
end

function Service.Load(data)
	if type(data) ~= "table" or data.v ~= SCHEMA or type(data.s) ~= "table" then return end
	for id, arr in data.s do
		if Islands.Get(id) and type(arr) == "table" then
			shrines[id] = shrines[id] or {}
			for _, sec in arr do
				if type(sec) == "number" and sec >= 1 and sec <= Islands.ShrinesPerIsland then
					shrines[id][sec] = true
					applySector(id, sec, true)
				end
			end
		end
	end
	-- estado carregado: não repetir o anúncio "IS PURIFIED!" de ilhas que já estavam completas
	for _, isl in Islands.List do
		if Service.Progress(isl.Id) >= 100 then announced[isl.Id] = true end
	end
	if Service.IsActComplete() then finaleAnnounced = true end
	publish()
end

function Service.Init(d)
	Corruption = d.CorruptionService
	Inventory = d.InventoryService
	Campaign = d.CampaignService
	TeamWorld = d.TeamWorldService
	DataSvc = d.PlayerDataService
	ProgSvc = d.ProgressionService
end

function Service.Start()
	if Config.Mode ~= "Survival" then return end
	for _, isl in Islands.List do shrines[isl.Id] = shrines[isl.Id] or {} end
	local function hook(s: Instance)
		if not s:IsA("Model") or not s:IsDescendantOf(workspace) or not s.PrimaryPart or s.PrimaryPart:FindFirstChildOfClass("ProximityPrompt") then return end
		local isl = Islands.Get(s:GetAttribute("Island"))
		local pp = Instance.new("ProximityPrompt")
		pp.ActionText = "Purify Sector"
		pp.ObjectText = "Purification Shrine" .. (isl and (" (" .. costText(isl.ShrineCost) .. ")") or "")
		pp.HoldDuration = 2
		pp.MaxActivationDistance = 12
		pp.RequiresLineOfSight = false
		pp.Parent = s.PrimaryPart
		pp.Triggered:Connect(function(p)
			local ok, msg = Service.Activate(p, s)
			if not ok and msg and msg ~= "invalid" then Util.Notify(p, msg, "danger", 3.5) end
		end)
	end
	for _, s in CollectionService:GetTagged("PurifyShrine") do
		if s:IsDescendantOf(workspace) then
			hook(s)
			applySector(s:GetAttribute("Island"), s:GetAttribute("Sector"), false)
		end
	end
	CollectionService:GetInstanceAddedSignal("PurifyShrine"):Connect(hook)
	if Campaign and Campaign.Completed then
		Campaign.Completed:Connect(function() publish() end)
	end
	publish()
	-- visitas às ilhas (para o diário e as sugestões)
	task.spawn(function()
		while true do
			task.wait(2)
			for _, p in Players:GetPlayers() do
				local r = Util.Root(p)
				if r and (p:GetAttribute("InDungeon") or "") == "" then
					local isl = Islands.At(r.Position)
					p:SetAttribute("CurrentIsland", isl and isl.Id or "")
					if isl and not p:GetAttribute("Visited_" .. isl.Id) then p:SetAttribute("Visited_" .. isl.Id, true) end
				end
			end
		end
	end)
end

return Service
