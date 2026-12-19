--!nonstrict
-- InteractionService: Sino Calmante, Tambor do Trovão, NPC guia, segredos com prompt e a ESCOLHA (Calm / Wake).
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Util = require(script.Parent.Parent.Util)
local Analytics = require(script.Parent.Analytics)

local Service = {}
Service.Chose = Util.Signal() -- (player, choice)
Service.Talked = Util.Signal() -- (player, npcId) — 2026-11-09: usado pelo QuestService
Service.TalkHandledByQuests = false -- o QuestService liga ao iniciar

local Awakening, Creature, Discovery, Round, Personality
local pendingChoice: { [Player]: boolean } = {}

local GUIDE_LINES = {
	"Old Moss: Shh! Mine quietly... the mountain is a light sleeper.",
	"Old Moss: Ring the CALMING BELL if the giant gets grumpy.",
	"Old Moss: When it inhales... run under a roof, a giant mushroom or into the cave!",
	"Old Moss: Brave explorers bang the Thunder Drum. More risk, more shards!",
	"Old Moss: They say a rock in the forest can blink. Silly, right?",
}

local function prompt(parent: BasePart, action: string, object: string, hold: number)
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = hold
	p.MaxActivationDistance = Config.Interact.Range - 2
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

local function phaseAllows(): boolean
	return Util.State():GetAttribute("Phase") ~= "Results"
end

local function ringBell(player: Player, model: Model)
	if not phaseAllows() then return end
	if not Util.WithinRange(player, model.PrimaryPart.Position, Config.Interact.Range + 2) then return end
	if not Util.Cooldown("bell:global", Config.Interact.GlobalCooldown) then
		Util.Notify(player, "Someone just rang it - the giant is listening!", "info", 2)
		return
	end
	if not Util.Cooldown(player.UserId .. ":bell", Config.Interact.BellCooldown) then
		Util.Notify(player, "The bell is still humming...", "info", 2)
		return
	end
	local d = Awakening.Add(Config.Awakening.Sources.Bell * Personality.Mod("BellMult", 1), player, "Bell")
	Round.Track(player, "Actions", 1)
	Round.Track(player, "Calms", 1)
	Util.FX("BellRing", { Position = model.PrimaryPart.Position })
	Creature.React("Yawn", 3, player)
	Util.Notify(player, string.format("The giant relaxes (%d%%)", math.floor(d)), "good", 2.5)
	Analytics.Funnel(player, "FirstInteraction")
end

local function bangDrum(player: Player, model: Model)
	if not phaseAllows() then return end
	if not Util.WithinRange(player, model.PrimaryPart.Position, Config.Interact.Range + 2) then return end
	if not Util.Cooldown("drum:global", Config.Interact.GlobalCooldown) then
		Util.Notify(player, "The drum is still booming!", "info", 2)
		return
	end
	if not Util.Cooldown(player.UserId .. ":drum", Config.Interact.DrumCooldown) then
		Util.Notify(player, "Your arms are tired. Try again soon!", "info", 2)
		return
	end
	local d = Awakening.Add(Config.Awakening.Sources.Drum * Personality.Mod("DrumMult", 1), player, "Drum")
	Round.Track(player, "Actions", 1)
	Round.Track(player, "Provokes", 1)
	Util.FX("DrumBoom", { Position = model.PrimaryPart.Position })
	Creature.React("Grumpy", 3, player)
	if d > 0 then
		Util.Notify(nil, player.DisplayName .. " banged the THUNDER DRUM!", "warn", 3)
	else
		Util.Notify(player, "The giant ignores you... (you've provoked enough this round)", "info", 3)
	end
	Analytics.Funnel(player, "FirstInteraction")
end

-- Oferece a escolha (chamado pelo TutorialService após a revelação)
function Service.ClearChoice(player: Player)
	pendingChoice[player] = nil
end

-- Coração da caverna: acalmar tocando o coração (risco: fica longe dos abrigos do sul)
local function sootheHeart(player: Player, model: Model)
	if not phaseAllows() then return end
	if not Util.WithinRange(player, model.PrimaryPart.Position, Config.Interact.Range + 8) then return end
	if not Util.Cooldown(player.UserId .. ":heart", 18) then
		Util.Notify(player, "The heart is still glowing softly...", "info", 2)
		return
	end
	local d = Awakening.Add(-6 * Personality.Mod("BellMult", 1), player, "Heart")
	Round.Track(player, "Actions", 1)
	Round.Track(player, "Calms", 1)
	Util.FX("HeartSoothe", { Position = model.PrimaryPart.Position })
	Creature.React("Happy", 3, player)
	Util.Notify(player, string.format("You soothed the giant's heart (%d%%)", math.floor(d)), "good", 2.5)
	-- recompensa por ir até a caverna (longe dos abrigos do sul): recupera coragem
	Round.Heal(player, Config.Balance.HeartHeal, "The heart's warmth gives you courage!")
end

function Service.OfferChoice(player: Player)
	pendingChoice[player] = true
	Remotes.Get("ChoiceOffer"):FireClient(player)
end

local function onChoice(player: Player, choice)
	if not Util.RateLimit(player, "Choice", 1, 2) then return end
	if not pendingChoice[player] or (choice ~= "Calm" and choice ~= "Wake") then return end
	if not phaseAllows() then return end
	pendingChoice[player] = nil
	Round.Track(player, "Actions", 1)
	if choice == "Calm" then
		Awakening.Add(Config.Awakening.Sources.ChoiceCalm, player, "ChoiceCalm")
		Creature.React("Happy", 4, player)
		Util.FX("CalmWave", {})
		Util.Notify(player, "IT LIKES YOU! The giant drifts back to sleep...", "good", 3.5)
	else
		Awakening.Add(Config.Awakening.Sources.ChoiceWake, player, "ChoiceWake")
		Creature.React("Roar", 3.5, player)
		Util.FX("Roar", {})
		Util.Notify(player, "UH OH... YOU WOKE IT UP MORE!", "danger", 3.5)
	end
	Analytics.Event(player, "Choice_" .. choice)
	Service.Chose:Fire(player, choice)
end

local function setupSecretProp(model: Model)
	local id = model:GetAttribute("SecretId")
	if not model.PrimaryPart or type(id) ~= "string" then return end
	local action = id == "LivingRock" and "Poke" or "Listen"
	local p = prompt(model.PrimaryPart, action, id == "LivingRock" and "Strange Rock" or "Purple Tree", 0.6)
	p.Triggered:Connect(function(player)
		if not Util.WithinRange(player, model.PrimaryPart.Position, Config.Interact.Range + 6) then return end
		if not Util.Cooldown(player.UserId .. ":secret:" .. id, 3) then return end
		if id == "LivingRock" then
			Util.FX("RockBlink", { Model = model })
			Util.Notify(player, "The rock... blinked at you?!", "info", 3)
		else
			Util.Notify(player, "The leaves whisper: 'the heart beats faster when it's angry...'", "info", 4)
			Util.FX("Whisper", { Position = model.PrimaryPart.Position }, player)
		end
		Discovery.Unlock(player, id)
	end)
end

function Service.Init(deps)
	Awakening = deps.AwakeningService
	Creature = deps.CreatureService
	Discovery = deps.DiscoveryService
	Round = deps.RoundService
	Personality = deps.PersonalityService
end

function Service.Start()
	for _, m in CollectionService:GetTagged("CalmBell") do
		if m.PrimaryPart then
			prompt(m.PrimaryPart, "Ring", "Calming Bell", 0.4).Triggered:Connect(function(p) ringBell(p, m) end)
		end
	end
	for _, m in CollectionService:GetTagged("WakeDrum") do
		if m.PrimaryPart then
			prompt(m.PrimaryPart, "Bang!", "Thunder Drum", 0.4).Triggered:Connect(function(p) bangDrum(p, m) end)
		end
	end
	for _, m in CollectionService:GetTagged("GuideNPC") do
		if m.PrimaryPart then
			local idx: { [Player]: number } = {}
			prompt(m.PrimaryPart, "Conversar", "Velho Musgo, chefe da vila", 0).Triggered:Connect(function(p)
				if not Util.Cooldown(p.UserId .. ":npc", 1.5) then return end
				if Service.TalkHandledByQuests then
					Service.Talked:Fire(p, m:GetAttribute("NpcId") or "Chief")
					return
				end
				idx[p] = ((idx[p] or 0) % #GUIDE_LINES) + 1
				Util.Notify(p, GUIDE_LINES[idx[p]], "info", 5)
			end)
		end
	end
	for _, m in CollectionService:GetTagged("SecretProp") do setupSecretProp(m) end
	for _, m in CollectionService:GetTagged("Heart") do
		if m.PrimaryPart then
			local pr = prompt(m.PrimaryPart, "Soothe", "Giant's Heart", 0.8)
			pr.MaxActivationDistance = Config.Interact.Range + 4
			pr.Triggered:Connect(function(p) sootheHeart(p, m) end)
		end
	end
	Remotes.Get("Choice").OnServerEvent:Connect(onChoice)
	Players.PlayerRemoving:Connect(function(p) pendingChoice[p] = nil end)
end

return Service
