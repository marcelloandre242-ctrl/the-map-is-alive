--!nonstrict
-- CampaignService: progresso da CAMPANHA (pertence ao mundo da equipe, não ao inventário de ninguém).
-- Marcos: ForestCore (1º Núcleo Vital, Spore Matriarch). Efeitos permanentes no mundo são aplicados aqui.
-- Diretriz 8.0: persistido pelo TeamWorldService (Serialize/Load = lista de flags). Load reaplica os efeitos
-- permanentes SEM anúncios, sem recompensas e sem disparar Completed (nada duplica ao recarregar).
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Util = require(script.Parent.Parent.Util)
local Analytics = require(script.Parent.Analytics)

local Service = {}
Service.Completed = Util.Signal() -- (flag)

local flags: { [string]: boolean } = {}
local Creature, Corruption

local CORES = { ForestCore = "Forest Vital Core" }

local function publish()
	local gs = Util.State()
	local n = 0
	for f in CORES do
		if flags[f] then n += 1 end
		gs:SetAttribute("Campaign_" .. f, flags[f] == true)
	end
	gs:SetAttribute("VitalCores", n)
	gs:SetAttribute("TitanHealth", 40 + n * 15) -- saúde do gigante melhora a cada núcleo
end

function Service.Has(flag: string): boolean
	return flags[flag] == true
end

-- efeitos visuais permanentes de um marco
local function applyWorld(flag: string)
	if flag == "ForestCore" then
		-- Vital Beacon desperta (de "Dormant" para "Awakened")
		for _, b in CollectionService:GetTagged("VitalBeacon") do
			b:SetAttribute("State", "Awakened")
			b:SetAttribute("Level", 2)
			local core = b:FindFirstChild("Core")
			if core then
				core.Color = Color3.fromRGB(150, 255, 200)
				local l = core:FindFirstChildOfClass("PointLight")
				if l then l.Range = 60 l.Brightness = 2.4 l.Color = core.Color end
			end
			local ring = b:FindFirstChild("Ring")
			if ring then ring.Color = Color3.fromRGB(150, 255, 200) end
		end
	end
end

function Service.Complete(flag: string): boolean
	if flags[flag] or not CORES[flag] then return false end
	flags[flag] = true
	publish()
	applyWorld(flag)
	if flag == "ForestCore" then
		Corruption.SetCap(Config.Corruption.CapAfterForestCore)
		Corruption.Add(Config.Corruption.ForestCore, "ForestCore")
		Corruption.Refresh()
		pcall(function() Creature.React("Peek", 5) end)
		Util.FX("CalmWave", {})
		Util.Notify(nil, "FOREST VITAL CORE RECOVERED!  THE GIANT'S HEART BEATS STRONGER", "big", 5)
		for _, p in Players:GetPlayers() do Analytics.Event(p, "CoreRecovered", 1) end
	end
	Service.Completed:Fire(flag)
	return true
end

function Service.Serialize(): { string }
	local l = {}
	for f, on in flags do
		if on then table.insert(l, f) end
	end
	table.sort(l)
	return l
end

function Service.Load(list)
	if type(list) ~= "table" then return end
	for _, f in list do
		if type(f) == "string" and CORES[f] and not flags[f] then
			flags[f] = true
			applyWorld(f)
			if f == "ForestCore" then Corruption.SetCap(Config.Corruption.CapAfterForestCore) end
		end
	end
	publish()
	Corruption.Refresh()
end

function Service.Init(d)
	Creature = d.CreatureService
	Corruption = d.CorruptionService
end

function Service.Start()
	publish()
end

return Service
