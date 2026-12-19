--!strict
local MatchConfig = require(game.ReplicatedStorage.Shared.MatchConfig)
if MatchConfig.Enabled then
	local role = require(script.Parent.Client.LobbyUIController).Start()
	if role ~= "Gameplay" then return end
end
-- THE MAP IS ALIVE! — bootstrap do cliente (único LocalScript).
local Client = script.Parent:WaitForChild("Client")
local UI = require(Client:WaitForChild("UIController")) :: any
local FX = require(Client:WaitForChild("FXController")) :: any
local Tutorial = require(Client:WaitForChild("TutorialController")) :: any
local Animator = require(Client:WaitForChild("CreatureAnimator")) :: any
local Survival = require(Client:WaitForChild("SurvivalController")) :: any
local Class = require(Client:WaitForChild("ClassController")) :: any
local Combat = require(Client:WaitForChild("CombatController")) :: any
local World = require(Client:WaitForChild("WorldController")) :: any
local TitanCorruption = require(Client:WaitForChild("TitanCorruptionController")) :: any
local Purification = require(Client:WaitForChild("PurificationController")) :: any
local Team = require(Client:WaitForChild("TeamController")) :: any
local Atmosphere = require(Client:WaitForChild("AtmosphereController")) :: any
local Music = require(Client:WaitForChild("MusicController")) :: any
local Fauna = require(Client:WaitForChild("FaunaController")) :: any
local CorruptionFX = require(Client:WaitForChild("CorruptionFXController")) :: any
local ClassAnim = require(Client:WaitForChild("ClassAnimController")) :: any
local QuestUI = require(Client:WaitForChild("QuestController")) :: any
local Cutscene = require(Client:WaitForChild("CutsceneController")) :: any
local WorldDetail = require(Client:WaitForChild("WorldDetailController")) :: any
local Localize = require(Client:WaitForChild("LocalizeController")) :: any
local Oxygen = require(Client:WaitForChild("OxygenController")) :: any
local MonsterSound = require(Client:WaitForChild("MonsterSoundController")) :: any
local Progression = require(Client:WaitForChild("ProgressionController")) :: any -- RPG 2026-11-09
local GiantState = require(Client:WaitForChild("GiantStateController")) :: any -- RPG 2026-11-09
local Party = require(Client:WaitForChild("PartyController")) :: any -- Lobby 2026-11-09

local function safe(name: string, f: () -> ())
	local ok, err = pcall(f)
	if not ok then warn("[Client] " .. name .. " falhou: " .. tostring(err)) end
end

safe("UI", function() UI.Start() end)
safe("Localize", function() Localize.Start() end)
safe("FX", function() FX.Start() end)
safe("Cutscene", function() Cutscene.Start(UI) end)
safe("Tutorial", function() Tutorial.Start(UI) end)
safe("Survival", function() Survival.Start(UI) end)
safe("Class", function() Class.Start(UI) end)
safe("Combat", function() Combat.Start() end)
safe("World", function() World.Start(UI, Survival) end)
safe("TitanCorruption", function() TitanCorruption.Start() end)
safe("Purification", function() Purification.Start(UI) end)
safe("Team", function() Team.Start() end)
safe("Atmosphere", function() Atmosphere.Start() end)
safe("Music", function() Music.Start(Atmosphere) end)
safe("CorruptionFX", function() CorruptionFX.Start() end)
safe("ClassAnim", function() ClassAnim.Start() end)
safe("Quests", function() QuestUI.Start(UI) end)
safe("WorldDetail", function() WorldDetail.Start() end)
safe("Oxygen", function() Oxygen.Start() end)
safe("MonsterSound", function() MonsterSound.Start() end)
safe("Progression", function() Progression.Start() end)
safe("Party", function() Party.Start() end)
task.spawn(function()
	safe("GiantState", function() GiantState.Start() end) -- espera o corpo do gigante sem travar o bootstrap
end)
task.spawn(function()
	safe("Fauna", function() Fauna.Start() end) -- espera workspace.Fauna sem travar o bootstrap
end)
task.spawn(function()
	safe("CreatureAnimator", function() Animator.Start() end)
end)
