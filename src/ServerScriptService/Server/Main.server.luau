--!strict
-- Public lobby skips all gameplay services; reserved servers authorize before startup.
local MatchConfig = require(game.ReplicatedStorage.Shared.MatchConfig)
if MatchConfig.Enabled and require(script.Parent.Services.LobbyService).Bootstrap() then return end
-- THE MAP IS ALIVE! — bootstrap do servidor (único Script de servidor). Ordem: Init de todos -> Start de todos.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
Remotes.Init()

local Services = script.Parent.Services
local ORDER = {
	"PlayerDataService",
	"AwakeningService",
	"CreatureService",
	"PersonalityService",
	"RoundService",
	"DiscoveryService",
	"ResourceService",
	"InteractionService",
	"TutorialService",
	"LivingWorldDirector",
	-- Survival (Diretiva 5.0). Cada um se desliga sozinho se Config.Mode ~= "Survival".
	"InventoryService",
	"HarvestService",
	"BuildingService",
	"CraftingService",
	"WorldService",
	"ClassAppearanceService",
	"ClassService",
	-- Diretiva 6.0
	"PremiumService",
	"CampaignService",
	"EnemyService",
	"CorruptionService",
	"CombatService",
	"CrystalEconomyService",
	"ExplorationService",
	"BossService",
	"DungeonService",
	-- Diretiva 7.0
	"IslandPurificationService",
	-- Fase 3 (finalização): fauna viva + corrupção de animais
	"FaunaService",
	-- Fase 2: solo corrompido + purificação progressiva (Sequencer do IslandPurificationService)
	"CorruptionTerrainService",
	-- Fase 4: esquiva/bloqueio validados
	"DefenseService",
	-- Fase 5: missões (eventos reais do mundo, progresso no perfil)
	"QuestService",
	"VillagerService", -- moradores com rotina (relógio global)
	-- Fase 6: tabela de localização (8 idiomas)
	"LocaleService",
	-- Fase 7: água, oxigênio e correnteza da borda
	"WaterService",
	-- RPG (2026-11-09): níveis/XP por classe, talentos, atributos centrais; estado emocional do gigante
	"ProgressionService",
	"GiantStateService",
	-- Diretriz 8.0: equipe permanente + mundo persistente (restaura o mundo quando o 1º jogador entra)
	"TeamWorldService",
	-- Lobby 2026-11-09: grupos fechados -> servidor reservado (MemoryStore); TeamWorldService consulta HostGate/LockRetry
	"PartyService",
	"MatchEndService",
}

local deps: { [string]: any } = {}
for _, name in ORDER do
	deps[name] = require(Services:WaitForChild(name)) :: any
end
for _, name in ORDER do
	local ok, err = pcall(deps[name].Init, deps)
	if not ok then warn("[Main] Init falhou em " .. name .. ": " .. tostring(err)) end
end
-- PlayerDataService inicia por último: assim todos os ouvintes de Loaded já estão conectados
local START_ORDER = table.clone(ORDER)
table.remove(START_ORDER, 1)
table.insert(START_ORDER, "PlayerDataService")
for _, name in START_ORDER do
	local ok, err = pcall(deps[name].Start)
	if not ok then warn("[Main] Start falhou em " .. name .. ": " .. tostring(err)) end
end
-- QA (somente Studio): ServerStorage.DevQA (BindableFunction, inacessível ao cliente) chama funções dos serviços
-- REAIS em execução: DevQA:Invoke("BuildingService", "Place", player, "WoodFloor", pos, 0)
if game:GetService("RunService"):IsStudio() then
	local qa = Instance.new("BindableFunction")
	qa.Name = "DevQA"
	qa.OnInvoke = function(service: string, fn: string, ...)
		local s = deps[service]
		assert(s and type(s[fn]) == "function", "DevQA: função inexistente")
		return s[fn](...)
	end
	qa.Parent = game:GetService("ServerStorage")
end
print("[THE MAP IS ALIVE] servidor pronto")
