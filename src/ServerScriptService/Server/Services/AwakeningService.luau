--!strict
-- AwakeningService: AWAKENING LEVEL (0-100), autoritativo no servidor.
-- Limite por jogador por rodada impede que um único jogador estrague a rodada de todos.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Util = require(script.Parent.Parent.Util)

local Service = {}
Service.Changed = Util.Signal() -- (level, delta, player?, source)

local level = Config.Awakening.Start
local peak = level
local locked = false
local contributions: { [number]: number } = {}

local function publish()
	Util.State():SetAttribute("Awakening", level)
end

local function crossed(old: number, new: number)
	for _, t in Config.Awakening.Thresholds do
		if old < t and new >= t then
			if t == 25 then
				Util.Notify(nil, "THE ISLAND IS BREATHING...", "warn", 3)
			elseif t == 50 then
				Util.Notify(nil, "THE GIANT IS STIRRING!", "warn", 3)
			else
				Util.Notify(nil, "IT'S ALMOST AWAKE!", "danger", 3)
			end
		end
	end
end

function Service.Get(): number
	return level
end

function Service.Peak(): number
	return peak
end

function Service.SetLocked(v: boolean)
	locked = v
end

-- Aplica uma variação. Retorna a variação efetivamente aplicada.
function Service.Add(amount: number, player: Player?, source: string): number
	if locked or type(amount) ~= "number" or amount ~= amount then return 0 end
	if amount > 0 and player then
		local used = contributions[player.UserId] or 0
		amount = math.min(amount, math.max(0, Config.Awakening.PerPlayerRoundCap - used))
		contributions[player.UserId] = used + amount
	end
	local old = level
	level = math.clamp(level + amount, 0, Config.Awakening.Max)
	local delta = level - old
	if delta ~= 0 then
		peak = math.max(peak, level)
		publish()
		if delta > 0 then crossed(old, level) end
		Service.Changed:Fire(level, delta, player, source)
	end
	return delta
end

function Service.ResetForRound()
	level = Config.Awakening.Start
	peak = level
	contributions = {}
	locked = false
	publish()
end

-- Survival: novo ciclo dia/noite. Mantém o nível atual (o gigante não "reinicia"), zera limites por jogador e o pico.
function Service.NewCycle()
	peak = level
	contributions = {}
	locked = false
	publish()
end

function Service.Init()
	publish()
end

function Service.Start() end

return Service
