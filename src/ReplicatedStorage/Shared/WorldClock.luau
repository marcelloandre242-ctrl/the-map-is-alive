--!strict
-- WorldClock (compartilhado): relógio global contínuo. O SERVIDOR publica em GameState:
--   ClockEpoch (server time em que foi 00:00 do dia 1) e ClockCycle (s por 24 h).
-- Todos os clientes calculam a mesma hora a partir de workspace:GetServerTimeNow() — nenhum relógio independente.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)

local M = {}

export type Period = "Morning" | "Afternoon" | "Night"

local H = Config.DayNight.Hours

function M.Cycle(gs: Instance?): number
	local c = gs and gs:GetAttribute("ClockCycle")
	return (type(c) == "number" and c > 0) and c or Config.DayNight.CycleSeconds
end

-- horas totais desde o epoch (contínuo, cresce sempre)
function M.TotalHours(gs: Instance?, now: number?): number
	local epoch = gs and gs:GetAttribute("ClockEpoch")
	if type(epoch) ~= "number" then return Config.DayNight.StartHour end
	local t = (now or workspace:GetServerTimeNow()) - epoch
	return t / M.Cycle(gs) * 24
end

-- hora do dia 0..24
function M.Hour(gs: Instance?, now: number?): number
	return M.TotalHours(gs, now) % 24
end

function M.DayNumber(gs: Instance?, now: number?): number
	return math.floor(M.TotalHours(gs, now) / 24) + 1
end

function M.Period(hour: number): Period
	if hour >= H.Morning and hour < H.Afternoon then return "Morning" end
	if hour >= H.Afternoon and hour < H.Night then return "Afternoon" end
	return "Night"
end

function M.Format(hour: number): string
	local m = math.floor(hour * 60) % 1440
	return string.format("%02d:%02d", m // 60, m % 60)
end

-- segundos reais até a próxima ocorrência de `targetHour`
function M.SecondsUntil(gs: Instance?, targetHour: number, now: number?): number
	local h = M.Hour(gs, now)
	local dh = (targetHour - h) % 24
	return dh / 24 * M.Cycle(gs)
end

-- 0 = dia pleno, 1 = noite plena (transições suaves no nascer e no pôr do sol)
function M.Nightness(hour: number): number
	if hour >= 7 and hour <= 17 then return 0 end
	if hour > 17 and hour < 19.5 then return (hour - 17) / 2.5 end
	if hour >= 4.5 and hour < 7 then return 1 - (hour - 4.5) / 2.5 end
	return 1
end

return M
