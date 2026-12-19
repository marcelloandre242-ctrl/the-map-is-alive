--!nonstrict
-- WorldService (Survival): mundo contínuo com ciclo DIA -> CREPÚSCULO -> NOITE (12 min, Config.DayNight).
-- Reaproveita o gigante: de dia ele dorme e se acalma; ao anoitecer fica inquieto e o LivingWorldDirector
-- executa eventos (GIANT SNEEZE / ITCHY BACK) em quantidade limitada. Nada reinicia o servidor nem apaga construções.
-- Estado replicado: GameState.Phase ("Day"|"Dusk"|"Night"), PhaseEndsAt, PhaseDuration, Day (número do dia).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local WorldClock = require(ReplicatedStorage.Shared.WorldClock)
local Util = require(script.Parent.Parent.Util)
local Analytics = require(script.Parent.Analytics)

local Service = {}
Service.PhaseChanged = Util.Signal() -- (phase, day)

local Awakening, Creature, Director, Round, Personality, Data
local phase = "Starting"
local day = 0
local skip = false
local nightPresent: { [Player]: boolean } = {}

function Service.Phase(): string
	return phase
end

function Service.Day(): number
	return day
end

function Service.IsNight(): boolean
	return phase == "Night"
end

local function setPhase(name: string, duration: number)
	phase = name
	local gs = Util.State()
	gs:SetAttribute("Day", day)
	gs:SetAttribute("Phase", name)
	gs:SetAttribute("PhaseEndsAt", Util.Now() + duration)
	gs:SetAttribute("PhaseDuration", duration)
	Service.PhaseChanged:Fire(name, day)
end

-- Fase 3: as fases de gameplay são derivadas do RELÓGIO GLOBAL contínuo (Shared.WorldClock).
-- Duração até a próxima hora-alvo; DevCommands "skip" adianta o relógio (move o epoch) até a hora-alvo.
local H = Config.DayNight.Hours
local function untilHour(hour: number): number
	local s = WorldClock.SecondsUntil(Util.State(), hour)
	if s < 1 then s += WorldClock.Cycle(Util.State()) end
	return s
end

local function waitUntil(endsAt: number, every: ((number) -> ())?)
	skip = false
	local t0 = Util.Now()
	local lastTick = 0
	while Util.Now() < endsAt do
		task.wait(0.25)
		if skip then
			local gs = Util.State()
			local left = endsAt - Util.Now()
			if left > 0 then gs:SetAttribute("ClockEpoch", (gs:GetAttribute("ClockEpoch") or 0) - left) end
			return
		end
		local t = Util.Now() - t0
		if every and t - lastTick >= 1 then
			lastTick = t
			every(t)
		end
	end
end

local function dayPhase()
	day += 1
	Awakening.NewCycle()
	Creature.ClearReaction()
	Creature.SetState("SLEEPING")
	local dur = untilHour(H.Dusk)
	local endsAt = Util.Now() + dur
	setPhase("Day", dur)
	if day == 1 then
		Util.Notify(nil, "DAY 1  -  GATHER, CRAFT AND BUILD!", "big", 3)
	else
		Util.Notify(nil, "DAWN OF DAY " .. day, "big", 3)
	end
	local decay = Config.DayNight.AwakeningDecayPerMin / 60
	waitUntil(endsAt, function()
		Awakening.Add(-decay, nil, "DayCalm")
		Creature.SetState(Awakening.Get() >= 50 and "RESTLESS" or "SLEEPING")
	end)
end

local function duskPhase()
	local pers = Personality.ChooseForRound()
	Creature.SetState("WARNING")
	Creature.React("Surprised", 3)
	Awakening.Add(Config.DayNight.NightAwakeningBoost, nil, "Dusk")
	local dur = untilHour(H.NightGameplay)
	local duskEnds = Util.Now() + dur
	setPhase("Dusk", dur)
	Util.Notify(nil, "THE SUN IS SETTING...", "big", 3)
	Util.FX("Tremor", { Strength = 0.5 })
	task.delay(3.5, function()
		if phase == "Dusk" then
			Util.Notify(nil, "Tonight the giant feels " .. string.upper(pers.Title or pers.Id or "") .. ". Get back to your shelter!", "warn", 5)
		end
	end)
	waitUntil(duskEnds)
end

local function nightPhase()
	Creature.SetState("AWAKENING")
	local dur = untilHour(H.Morning)
	local nightEnds = Util.Now() + dur
	setPhase("Night", dur)
	Util.Notify(nil, "NIGHT FALLS  -  THE GIANT IS RESTLESS!", "big", 3)
	Util.FX("Awaken", {})
	nightPresent = {}
	for _, p in Players:GetPlayers() do
		if Util.Root(p) then nightPresent[p] = true end
	end
	local endsAt = os.clock() + dur
	local ctx = {
		endsAt = endsAt,
		maxEvents = Config.DayNight.NightEvents.Max,
		minEvents = Config.DayNight.NightEvents.Min,
		alive = function()
			return phase == "Night" and os.clock() < endsAt
		end,
	}
	task.delay(2.5, function()
		if ctx.alive() then Creature.SetState("ACTIVE") end
	end)
	task.spawn(Director.RunAwakening, ctx)
	waitUntil(nightEnds)
	phase = "EndingNight"
	Director.Abort()
	-- amanhecer: quem estava presente e manteve a coragem ganha um bônus pequeno; coragem de todos volta ao máximo
	Creature.SetState("CALMING_DOWN")
	Creature.React("Yawn", 4)
	for _, p in Players:GetPlayers() do
		local survived = nightPresent[p] and (p:GetAttribute("Courage") or 0) > 0
		if survived then
			Data.AddShards(p, Config.Rewards.Survive, "night")
			Data.Increment(p, "RoundsSurvived", 1)
			Util.Notify(p, "You survived the night! +" .. Config.Rewards.Survive .. " Dream Shards", "good", 4)
			Analytics.Milestone(p, "FirstNightSurvived")
		end
		Round.ResetPlayer(p)
	end
	nightPresent = {}
end

-- fogueiras construídas: +1 coragem a cada CampfireTick s para quem está perto (inclusive quem ficou sem coragem)
local CAMPFIRE_RANGE, CAMPFIRE_TICK = 14, 10
local campfireLast: { [Player]: number } = {}
local function campfireLoop()
	while true do
		task.wait(1)
		local surv = workspace:FindFirstChild("World") and workspace.World:FindFirstChild("Survival")
		local fort = surv and surv:FindFirstChild("Fortress")
		if fort then
			local fires = {}
			for _, m in fort:GetChildren() do
				if m:GetAttribute("TypeId") == "Campfire" and m.PrimaryPart then table.insert(fires, m.PrimaryPart.Position) end
			end
			if #fires > 0 then
				for _, p in Players:GetPlayers() do
					local r = Util.Root(p)
					local c = (p:GetAttribute("Courage") or 0) :: number
					if r and c < Config.Balance.MaxCourage and os.clock() - (campfireLast[p] or 0) >= CAMPFIRE_TICK then
						for _, fp in fires do
							if (fp - r.Position).Magnitude <= CAMPFIRE_RANGE then
								campfireLast[p] = os.clock()
								if c <= 0 then
									p:SetAttribute("Courage", 1)
									p:SetAttribute("BlownAway", false)
									Util.Notify(p, "The campfire warms you. Courage restored (1)", "good", 2.5)
									Util.FX("CourageUp", {}, p)
								else
									Round.Heal(p, 1, "The campfire warms you")
								end
								break
							end
						end
					end
				end
			end
		end
	end
end

local function devHook()
	if not RunService:IsStudio() then return end
	task.spawn(function()
		local be = ServerStorage:WaitForChild("DevCommands", 10)
		if not be then return end
		be.Event:Connect(function(cmd)
			if cmd == "skip" then skip = true end
		end)
	end)
end

function Service.Init(d)
	Awakening = d.AwakeningService
	Creature = d.CreatureService
	Director = d.LivingWorldDirector
	Round = d.RoundService
	Personality = d.PersonalityService
	Data = d.PlayerDataService
end

local started = false
function Service.Start()
	if started or Config.Mode ~= "Survival" then return end
	started = true
	devHook()
	Players.PlayerRemoving:Connect(function(p)
		nightPresent[p] = nil
		campfireLast[p] = nil
	end)
	task.spawn(campfireLoop)
	-- relógio global: publicado uma vez; clientes calculam a hora com GetServerTimeNow()
	local gs = Util.State()
	local cycle = Config.DayNight.CycleSeconds
	gs:SetAttribute("ClockCycle", cycle)
	gs:SetAttribute("ClockEpoch", Util.Now() - Config.DayNight.StartHour / 24 * cycle)
	task.spawn(function()
		while true do
			local ok, err = pcall(function()
				dayPhase()
				duskPhase()
				nightPhase()
			end)
			if not ok then
				warn("[World] erro no ciclo, continuando: " .. tostring(err))
				Director.Abort()
				task.wait(2)
			end
		end
	end)
end

return Service
