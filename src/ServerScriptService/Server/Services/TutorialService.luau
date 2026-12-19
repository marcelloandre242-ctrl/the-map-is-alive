--!nonstrict
-- TutorialService: os PRIMEIROS 120 SEGUNDOS, independentes da rodada e de outros jogadores.
-- Explore (0-7s) -> Coletar o cristal brilhante -> Reação -> REVELAÇÃO do olho (garantida até ~45s) -> Escolha -> Livre.
-- Jogadores que já concluíram recebem apenas "Welcome" (sem repetir a introdução).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Util = require(script.Parent.Parent.Util)
local Analytics = require(script.Parent.Analytics)

local Service = {}
local Data, Creature, Discovery, Interaction, Resource
local sessions: { [Player]: { step: string, crystal: boolean, chose: boolean, cancelled: boolean } } = {}

local function send(player: Player, step: string)
	local s = sessions[player]
	if s then s.step = step end
	Remotes.Get("Tutorial"):FireClient(player, step)
end

local function waitFor(player: Player, seconds: number, cond: (() -> boolean)?)
	local t0 = os.clock()
	while os.clock() - t0 < seconds do
		local s = sessions[player]
		if not s or s.cancelled or not player.Parent then return false end
		if cond and cond() then return true end
		task.wait(0.2)
	end
	return sessions[player] ~= nil and not sessions[player].cancelled
end

-- Revelação: o olho da montanha abre e encara ESTE jogador
function Service.Reveal(player: Player)
	if Util.State():GetAttribute("ActiveEvent") == "" then
		Creature.React("Peek", 6, player)
	end
	Util.FX("Reveal", { UserId = player.UserId })
	send(player, "Reveal")
	Discovery.Unlock(player, "SleepingEye")
	Analytics.Funnel(player, "FirstCreatureReaction")
	Analytics.Funnel(player, "FirstRevealSeen")
end

local function finish(player: Player)
	local s = sessions[player]
	if not s then return end
	s.cancelled = true
	Interaction.ClearChoice(player)
	Data.SetTutorialDone(player)
	send(player, "Free")
	Analytics.Funnel(player, "FirstObjectiveCompleted")
end

local function run(player: Player)
	local s = sessions[player]
	send(player, "Explore")
	task.delay(3.5, function()
		if player.Parent then Util.FX("Tremor", { Strength = 0.35 }, player) end
	end)
	if not waitFor(player, Config.Tutorial.ExploreTime) then return end
	send(player, "Crystal")
	local joined = os.clock()
	waitFor(player, Config.Tutorial.RevealFallback, function() return s.crystal end)
	if s.cancelled or not player.Parent then return end
	if s.crystal then
		send(player, "Reacted")
		Creature.React("Twitch", 2)
		if not waitFor(player, Config.Tutorial.RevealAfterCrystal) then return end
	end
	Service.Reveal(player)
	if not waitFor(player, Config.Tutorial.ChoiceAfterReveal) then return end
	Interaction.OfferChoice(player)
	send(player, "Choice")
	waitFor(player, 25, function() return s.chose end)
	if s.cancelled or not player.Parent then return end
	finish(player)
	local _ = joined
end

local function waitIntro(player: Player, timeout: number)
	if player:GetAttribute("IntroSeen") == true then return end
	local deadline = os.clock() + timeout
	while player.Parent and player:GetAttribute("IntroSeen") ~= true and os.clock() < deadline do
		task.wait(0.25)
	end
end

local function onLoaded(player: Player, profile)
	Analytics.Funnel(player, "SessionStarted")
	waitIntro(player, 70)
	if not player.Parent then return end
	if profile.Data.TutorialDone then
		send(player, "Welcome")
		return
	end
	sessions[player] = { step = "", crystal = false, chose = false, cancelled = false }
	-- espera o personagem existir
	local t0 = os.clock()
	while player.Parent and not player.Character and os.clock() - t0 < 15 do task.wait(0.2) end
	task.wait(0.5)
	if player.Parent and sessions[player] then run(player) end
end

function Service.Init(deps)
	Data = deps.PlayerDataService
	Creature = deps.CreatureService
	Discovery = deps.DiscoveryService
	Interaction = deps.InteractionService
	Resource = deps.ResourceService
end

function Service.Start()
	Data.Loaded:Connect(onLoaded)
	Resource.Mined:Connect(function(player, kind)
		local s = sessions[player]
		if s and kind == "Tutorial" then s.crystal = true end
	end)
	Interaction.Chose:Connect(function(player)
		local s = sessions[player]
		if s then s.chose = true end
	end)
	Remotes.Get("TutorialSkip").OnServerEvent:Connect(function(player)
		if not Util.RateLimit(player, "TutorialSkip", 0.5, 1) then return end
		local s = sessions[player]
		if s and not s.cancelled then
			-- pular ainda garante ver a criatura uma vez
			if s.step == "Explore" or s.step == "Crystal" or s.step == "Reacted" then Service.Reveal(player) end
			finish(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		local s = sessions[p]
		if s then s.cancelled = true end
		sessions[p] = nil
		Analytics.Forget(p)
	end)
end

return Service
