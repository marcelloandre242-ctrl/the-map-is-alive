--!strict
-- PersonalityService (CreaturePersonalityDirector) v2: a MESMA criatura com humores diferentes por rodada.
-- Cada personalidade altera regras reais (tempo de aviso, força, quantidade de eventos, efeito do sino/tambor,
-- deriva do Awakening, pesos de eventos) além das reações ambientes.
local Players = game:GetService("Players")
local Util = require(script.Parent.Parent.Util)

local Service = {}
local Creature, Awakening

type Behavior = { expr: string, dur: number, w: number, look: boolean?, minLevel: number?, fx: string? }
type Personality = {
	Name: string, Title: string, Interval: { number }, Ambient: { [string]: { Behavior } }, SneezeRecover: string,
	Mods: { [string]: any },
}

local SLEEP_AMBIENT = {
	{ expr = "Snore", dur = 3.5, w = 4, fx = "Snore" },
	{ expr = "Twitch", dur = 1.6, w = 3 },
	{ expr = "Peek", dur = 3.5, w = 2, look = true, minLevel = 25 },
}

local PERSONALITIES: { [string]: Personality } = {
	PLAYFUL = {
		Name = "PLAYFUL", Title = "The giant feels PLAYFUL!", Interval = { 9, 16 }, SneezeRecover = "Giggle",
		Mods = { InhaleTime = 5, Strength = 1, ExtraEvents = 0, BellMult = 1, DrumMult = 1, Drift = 0, Weights = { GiantSneeze = 10, ItchyBack = 6 } },
		Ambient = {
			SLEEPING = SLEEP_AMBIENT,
			RESTLESS = { { expr = "Peek", dur = 3.5, w = 4, look = true }, { expr = "Twitch", dur = 1.6, w = 2 }, { expr = "Giggle", dur = 2.5, w = 2, look = true } },
			WARNING = { { expr = "Curious", dur = 3, w = 3, look = true }, { expr = "Giggle", dur = 2.5, w = 3, look = true }, { expr = "Grumpy", dur = 2.5, w = 1, look = true } },
			ACTIVE = { { expr = "Curious", dur = 3, w = 3, look = true }, { expr = "Giggle", dur = 2.5, w = 2, look = true } },
		},
	},
	GRUMPY = {
		Name = "GRUMPY", Title = "Uh oh... the giant woke up GRUMPY!", Interval = { 8, 14 }, SneezeRecover = "Grumpy",
		-- avisos mais curtos, golpes mais fortes, sino ajuda menos, tambor irrita mais
		Mods = { InhaleTime = 4.2, Strength = 1.2, ExtraEvents = 1, BellMult = 0.6, DrumMult = 1.4, Drift = 0.02, Weights = { GiantSneeze = 8, ItchyBack = 9 } },
		Ambient = {
			SLEEPING = { { expr = "Snore", dur = 3, w = 3, fx = "Snore" }, { expr = "Grumpy", dur = 2.5, w = 2, look = true, minLevel = 20 }, { expr = "Twitch", dur = 1.6, w = 2 } },
			RESTLESS = { { expr = "Grumpy", dur = 3, w = 4, look = true }, { expr = "Peek", dur = 3, w = 2, look = true } },
			WARNING = { { expr = "Grumpy", dur = 3, w = 4, look = true }, { expr = "Roar", dur = 2.5, w = 1, look = true } },
			ACTIVE = { { expr = "Grumpy", dur = 3, w = 3, look = true }, { expr = "Curious", dur = 2.5, w = 1, look = true } },
		},
	},
	SLEEPY = {
		Name = "SLEEPY", Title = "The giant is extra SLEEPY today...", Interval = { 11, 18 }, SneezeRecover = "Yawn",
		-- volta a dormir sozinho (deriva negativa), avisos longos, golpes fracos; ótimo para quem quer calma
		Mods = { InhaleTime = 6.5, Strength = 0.85, ExtraEvents = 0, BellMult = 1.3, DrumMult = 0.8, Drift = -0.06, Weights = { GiantSneeze = 10, ItchyBack = 3 } },
		Ambient = {
			SLEEPING = { { expr = "Snore", dur = 4, w = 5, fx = "Snore" }, { expr = "Yawn", dur = 3, w = 2 } },
			RESTLESS = { { expr = "Yawn", dur = 3, w = 3 }, { expr = "Peek", dur = 3, w = 2, look = true } },
			WARNING = { { expr = "Yawn", dur = 3, w = 3 }, { expr = "Drowsy", dur = 3, w = 3 }, { expr = "Curious", dur = 2.5, w = 1, look = true } },
			ACTIVE = { { expr = "Drowsy", dur = 3, w = 3 }, { expr = "Yawn", dur = 3, w = 2 } },
		},
	},
}

local current: Personality = PERSONALITIES.PLAYFUL
local roundsChosen = 0

function Service.Current(): Personality
	return current
end

function Service.Mod(key: string, default: any): any
	local v = current.Mods[key]
	if v == nil then return default end
	return v
end

function Service.Set(name: string)
	local p = PERSONALITIES[name]
	if p then
		current = p
		Util.State():SetAttribute("Personality", p.Name)
	end
end

-- Chamado no início de cada rodada: 1ª rodada sempre PLAYFUL (onboarding), depois varia sem repetir 3x.
function Service.ChooseForRound(): Personality
	roundsChosen += 1
	if roundsChosen == 1 then
		Service.Set("PLAYFUL")
		return current
	end
	local pool = { { "PLAYFUL", 4 }, { "GRUMPY", 3 }, { "SLEEPY", 3 } }
	local total = 0
	for _, e in pool do
		if e[1] == current.Name then e[2] *= 0.5 end
		total += e[2]
	end
	local r = math.random() * total
	for _, e in pool do
		r -= e[2]
		if r <= 0 then
			Service.Set(e[1])
			return current
		end
	end
	return current
end

local function pick(list: { Behavior }, level: number): Behavior?
	local total = 0
	local ok = {}
	for _, b in list do
		if level >= (b.minLevel or 0) then
			table.insert(ok, b)
			total += b.w
		end
	end
	if total <= 0 then return nil end
	local r = math.random() * total
	for _, b in ok do
		r -= b.w
		if r <= 0 then return b end
	end
	return ok[#ok]
end

local function randomTarget(): Player?
	local list = {}
	for _, p in Players:GetPlayers() do
		if Util.Root(p) then table.insert(list, p) end
	end
	if #list == 0 then return nil end
	return list[math.random(1, #list)]
end

function Service.Init(deps)
	Creature = deps.CreatureService
	Awakening = deps.AwakeningService
	Util.State():SetAttribute("Personality", current.Name)
end

function Service.Start()
	task.spawn(function()
		while true do
			task.wait(math.random(current.Interval[1] * 10, current.Interval[2] * 10) / 10)
			local st = Creature.GetState()
			local list = current.Ambient[st]
			if list and not Creature.HasOverride() and Util.State():GetAttribute("ActiveEvent") == "" then
				local b = pick(list, Awakening.Get())
				if b then
					Creature.React(b.expr, b.dur, if b.look then randomTarget() else nil)
					if b.fx then Util.FX(b.fx, {}) end
				end
			end
		end
	end)
end

return Service
