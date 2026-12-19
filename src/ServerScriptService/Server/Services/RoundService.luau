--!nonstrict
-- RoundService: ciclo EXPLORATION -> WARNING -> AWAKENING -> RESULTS (loop único, sem rodadas duplicadas).
-- Estado em ReplicatedStorage.GameState (Phase, PhaseEndsAt, RoundId) => quem entra no meio recebe o estado atual.
-- Também: estatísticas por rodada, Courage (sobrevivência), recompensas idempotentes e recuperação de quedas.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Util = require(script.Parent.Parent.Util)
local Analytics = require(script.Parent.Analytics)

local Service = {}
local deps
local Data, Awakening, Creature, Director, Resource, Discovery, Personality

local roundId = 0
local phase = "Starting"
local stats: { [Player]: { [string]: any } } = {}
local rewarded: { [number]: number } = {}
local roundsThisSession: { [Player]: number } = {}
local skipRequested = false

local function newStats()
	return { Crystals = 0, Actions = 0, Calms = 0, Provokes = 0, Discoveries = 0, Hits = 0, SneezesSurvived = 0, InAwakening = false }
end

local lastHit: { [Player]: number } = {}
local lastRegen: { [Player]: number } = {}

local function resetPlayer(player: Player)
	stats[player] = newStats()
	lastHit[player] = os.clock()
	lastRegen[player] = os.clock()
	player:SetAttribute("Courage", Config.Survival.Courage)
	player:SetAttribute("BlownAway", false)
end

Service.ResetPlayer = resetPlayer -- usado pelo WorldService (Survival) ao amanhecer

function Service.Track(player: Player, field: string, n: number)
	local s = stats[player]
	if s and type(s[field]) == "number" then s[field] += n end
end

function Service.RoundId(): number
	return roundId
end

function Service.Phase(): string
	return phase
end

-- Multiplicador de força do empurrão conforme o tamanho do grupo
function Service.StrengthScale(): number
	local n = #Players:GetPlayers()
	if n <= 1 then return Config.Balance.Players.SoloStrength end
	if n <= 3 then return Config.Balance.Players.SmallGroupStrength end
	return 1
end

-- Recupera coragem (não revive quem já zerou)
function Service.Heal(player: Player, amount: number, reason: string?): boolean
	local c = (player:GetAttribute("Courage") or 0) :: number
	if c <= 0 or c >= Config.Balance.MaxCourage then return false end
	c = math.min(Config.Balance.MaxCourage, c + amount)
	player:SetAttribute("Courage", c)
	Util.Notify(player, (reason or "Courage restored!") .. " (" .. c .. ")", "good", 2.5)
	Util.FX("CourageUp", {}, player)
	return true
end

-- Dano recuperável dos eventos
function Service.Damage(player: Player, amount: number?)
	local c = (player:GetAttribute("Courage") or 0) :: number
	if c <= 0 then return end
	c = math.max(0, c - math.clamp(amount or 1, 0, Config.Balance.MaxDamagePerEvent))
	lastHit[player] = os.clock()
	player:SetAttribute("Courage", c)
	Service.Track(player, "Hits", 1)
	if c <= 0 then
		player:SetAttribute("BlownAway", true)
		if Config.Mode == "Survival" then
			Util.Notify(player, "SHAKEN! Your courage is gone. Rest by a campfire or wait for dawn.", "danger", 4)
		else
			Util.Notify(player, "BLOWN AWAY! Keep exploring - you'll get it next round!", "danger", 4)
		end
	else
		Util.Notify(player, "ACHOO! You got sneezed on! (" .. c .. " courage left)", "warn", 3)
	end
end

local function setPhase(name: string, duration: number)
	phase = name
	local gs = Util.State()
	gs:SetAttribute("RoundId", roundId)
	gs:SetAttribute("Phase", name)
	gs:SetAttribute("PhaseEndsAt", Util.Now() + duration)
	gs:SetAttribute("PhaseDuration", duration)
end

local function waitPhase(duration: number, every: ((number) -> boolean?)?)
	local t0 = os.clock()
	skipRequested = false
	while os.clock() - t0 < duration do
		task.wait(0.25)
		if skipRequested then return end
		if every and every(os.clock() - t0) then return end
	end
end

local function exploration()
	roundId += 1
	for _, p in Players:GetPlayers() do
		resetPlayer(p)
		roundsThisSession[p] = (roundsThisSession[p] or 0) + 1
		Analytics.Event(p, "RoundStarted")
		if roundsThisSession[p] == 2 then Analytics.Funnel(p, "SecondRoundStarted") end
	end
	Awakening.ResetForRound()
	Resource.ResetAll()
	Creature.ClearReaction()
	Creature.SetState("SLEEPING")
	local pers = Personality.ChooseForRound()
	setPhase("Exploration", Config.Round.Exploration)
	if roundId > 1 then
		Util.Notify(nil, "NEW ROUND!  EXPLORE THE ISLAND!", "big", 3)
		task.delay(3.5, function()
			Util.Notify(nil, string.upper(pers.Title), "warn", 5)
		end)
	end
	local drift = Personality.Mod("Drift", 0)
	waitPhase(Config.Round.Exploration, function()
		if drift ~= 0 then Awakening.Add(drift * 0.25, nil, "Drift") end
		local lvl = Awakening.Get()
		Creature.SetState(lvl >= 50 and "RESTLESS" or "SLEEPING")
		if lvl >= Config.Awakening.Max then
			Util.Notify(nil, "YOU WOKE IT UP EARLY!", "danger", 3)
			return true
		end
		return false
	end)
end

local function warning()
	Creature.SetState("WARNING")
	Creature.React("Surprised", 3)
	setPhase("Warning", Config.Round.Warning)
	Util.Notify(nil, "THE GIANT IS WAKING UP!", "big", 3.5)
	Util.FX("Tremor", { Strength = 0.8 })
	local nextTremor = 9
	local hinted = false
	waitPhase(Config.Round.Warning, function(t)
		if t >= nextTremor then
			nextTremor += 9
			Util.FX("Tremor", { Strength = 0.5 + t / Config.Round.Warning })
		end
		if not hinted and t > 6 then
			hinted = true
			Util.Notify(nil, "Find a SHELTER: porches, giant mushrooms, rock arches or the cave!", "info", 5)
		end
		return false
	end)
end

local function awakening()
	Creature.SetState("AWAKENING")
	setPhase("Awakening", Config.Round.Awakening)
	Util.Notify(nil, "IT'S AWAKE!  SURVIVE!", "big", 3)
	Util.FX("Awaken", {})
	for _, p in Players:GetPlayers() do
		local s = stats[p]
		if s and Util.Root(p) then s.InAwakening = true end
	end
	local myRound = roundId
	local endsAt = os.clock() + Config.Round.Awakening
	local ctx = {
		endsAt = endsAt,
		alive = function()
			return roundId == myRound and phase == "Awakening" and os.clock() < endsAt
		end,
	}
	task.delay(2.5, function()
		if ctx.alive() then Creature.SetState("ACTIVE") end
	end)
	task.spawn(Director.RunAwakening, ctx)
	waitPhase(Config.Round.Awakening)
	phase = "EndingAwakening"
	Director.Abort()
end

local function results(levelAtEndOfExploration: number)
	Awakening.SetLocked(true)
	Creature.SetState("CALMING_DOWN")
	Creature.React("Yawn", 4)
	setPhase("Results", Config.Round.Results)
	local peak = Awakening.Peak()
	local mult = 1 + peak / 100
	local calmTeam = levelAtEndOfExploration < Config.Rewards.CalmBonusBelow
	local survivors, total = 0, 0
	for p, s in stats do
		if p.Parent and s.InAwakening then
			total += 1
			if (p:GetAttribute("Courage") or 0) > 0 then survivors += 1 end
		end
	end
	for p, s in stats do
		if p.Parent and rewarded[p.UserId] ~= roundId then
			rewarded[p.UserId] = roundId
			local active = s.Actions > 0 or s.Crystals > 0
			local survived = s.InAwakening and (p:GetAttribute("Courage") or 0) > 0
			local reward = 0
			if survived then reward += math.floor(Config.Rewards.Survive * mult) end
			if active then reward += Config.Rewards.Participation end
			if calmTeam and active then reward += Config.Rewards.CalmBonus end
			if reward > 0 then Data.AddShards(p, reward, "round") end
			local score = s.Crystals * Config.Score.Crystal + (survived and Config.Score.Survive or 0)
				+ s.Discoveries * Config.Score.Discovery + s.Actions * Config.Score.Action
			if active or s.InAwakening then Data.Increment(p, "RoundsPlayed", 1) end
			if survived then
				Data.Increment(p, "RoundsSurvived", 1)
				Discovery.Unlock(p, "FirstAwakening")
			end
			Data.SetBest(p, score)
			Remotes.Get("Results"):FireClient(p, {
				RoundId = roundId,
				Survived = survived,
				Participated = s.InAwakening,
				Score = score,
				Reward = reward,
				Crystals = s.Crystals,
				Hits = s.Hits,
				SneezesSurvived = s.SneezesSurvived,
				Discoveries = s.Discoveries,
				Multiplier = mult,
				Peak = math.floor(peak),
				CalmBonus = calmTeam and active,
				Survivors = survivors,
				Total = total,
				Best = (Data.Get(p) and Data.Get(p).BestScore) or score,
			})
			Analytics.Event(p, "RoundCompleted", score)
			Analytics.Funnel(p, "RoundCompleted")
		end
	end
	waitPhase(Config.Round.Results - 3)
	Creature.SetState("RESETTING")
	waitPhase(3)
end

local function fallRecovery()
	while true do
		task.wait(0.5)
		-- regeneração de coragem: recompensa quem se mantém atento (sem dano por Regen.Delay s)
		local R = Config.Balance.Regen
		if R.Enabled and (phase == "Warning" or phase == "Awakening" or Config.Mode == "Survival") then
			for _, p in Players:GetPlayers() do
				local now = os.clock()
				if Util.Root(p) and now - (lastHit[p] or now) >= R.Delay and now - (lastRegen[p] or now) >= R.Delay then
					if Service.Heal(p, R.Amount, "You caught your breath - courage restored!") then
						lastRegen[p] = now
					end
				end
			end
		end
		for _, p in Players:GetPlayers() do
			local r = Util.Root(p)
			-- quem está numa caverna (área isolada longe do mapa) é tratado pelo DungeonService
			local inDungeon = (p:GetAttribute("InDungeon") or "") ~= ""
			local limit = Config.WorldBounds and Config.WorldBounds.Radius or 430
			local far = r and Vector2.new(r.Position.X, r.Position.Z).Magnitude > limit
			if r and not inDungeon and (r.Position.Y < Config.World.FallY or far) then
				local spawn = workspace:FindFirstChild("World") and workspace.World:FindFirstChild("Village") and workspace.World.Village:FindFirstChild("VillageSpawn")
				local cf = spawn and spawn.CFrame or CFrame.new(0, 20, 120)
				Util.Teleport(p, cf + Vector3.new(math.random(-3, 3), 5, math.random(-3, 3)))
				r.AssemblyLinearVelocity = Vector3.zero
				Util.Notify(p, "Whoa! The giant scooped you back to the village.", "info", 3)
			end
		end
	end
end

-- Apenas Studio: comandos de QA via ServerStorage.DevCommands (BindableEvent, inacessível ao cliente)
local function devCommands()
	if not game:GetService("RunService"):IsStudio() then return end
	local be = Instance.new("BindableEvent")
	be.Name = "DevCommands"
	be.Parent = game:GetService("ServerStorage")
	be.Event:Connect(function(cmd, arg)
		if cmd == "skip" then
			skipRequested = true
		elseif cmd == "awakening" and type(arg) == "number" then
			Awakening.Add(arg - Awakening.Get(), nil, "Dev")
		elseif cmd == "personality" and type(arg) == "string" then
			Personality.Set(arg)
		elseif cmd == "shards" and type(arg) == "number" then
			for _, p in Players:GetPlayers() do Data.AddShards(p, arg, "dev") end
		end
	end)
end

function Service.Init(d)
	deps = d
	Data = d.PlayerDataService
	Awakening = d.AwakeningService
	Creature = d.CreatureService
	Director = d.LivingWorldDirector
	Resource = d.ResourceService
	Discovery = d.DiscoveryService
	Personality = d.PersonalityService
end

local started = false
function Service.Start()
	if started then return end -- impede loops duplicados
	started = true
	Players.PlayerAdded:Connect(function(p)
		resetPlayer(p)
		roundsThisSession[p] = 1
	end)
	Players.PlayerRemoving:Connect(function(p)
		stats[p] = nil
		roundsThisSession[p] = nil
		lastHit[p] = nil
		lastRegen[p] = nil
	end)
	for _, p in Players:GetPlayers() do resetPlayer(p) end
	devCommands()
	task.spawn(fallRecovery)
	if Config.Mode == "Survival" then
		-- Survival: o ciclo de mundo contínuo é do WorldService. Rodadas ficam desligadas (rollback = Config.Mode "Rounds").
		return
	end
	task.spawn(function()
		while true do
			local ok, err = pcall(function()
				exploration()
				local lvl = Awakening.Get()
				warning()
				awakening()
				results(lvl)
			end)
			if not ok then
				warn("[Round] erro na rodada, reiniciando: " .. tostring(err))
				Director.Abort()
				task.wait(2)
			end
		end
	end)
end

return Service
