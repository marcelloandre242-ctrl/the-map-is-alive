--!strict
-- Analytics: camada fina sobre o AnalyticsService oficial (eventos customizados + funil de onboarding).
-- Eventos só aparecem no Creator Dashboard depois de publicado. Em Studio, apenas imprime (debug).
local AnalyticsService = game:GetService("AnalyticsService")
local RunService = game:GetService("RunService")

local Analytics = {}
local DEBUG = RunService:IsStudio()
local once: { [Player]: { [string]: boolean } } = {}

local FUNNEL = {
	SessionStarted = 1,
	FirstInteraction = 2,
	FirstCreatureReaction = 3,
	FirstRevealSeen = 4,
	FirstObjectiveCompleted = 5,
	RoundCompleted = 6,
	SecondRoundStarted = 7,
}

function Analytics.Event(player: Player, name: string, value: number?)
	if DEBUG then print("[Analytics]", player.Name, name, value or 1) end
	pcall(function()
		AnalyticsService:LogCustomEvent(player, name, value or 1)
	end)
end

-- Etapas do funil são registradas no máximo uma vez por sessão do jogador
function Analytics.Funnel(player: Player, step: string)
	local set = once[player]
	if not set then
		set = {}
		once[player] = set
	end
	if set[step] then return end
	set[step] = true
	local n = FUNNEL[step]
	if DEBUG then print("[Funnel]", player.Name, n, step) end
	if n then
		pcall(function()
			AnalyticsService:LogOnboardingFunnelStepEvent(player, n, step)
		end)
	end
end

-- Marco único por sessão (Survival): FirstResourceCollected, FirstItemCrafted, FirstStructureBuilt...
function Analytics.Milestone(player: Player, name: string)
	local set = once[player]
	if not set then
		set = {}
		once[player] = set
	end
	if set[name] then return end
	set[name] = true
	Analytics.Event(player, name, 1)
end

function Analytics.Forget(player: Player)
	once[player] = nil
end

return Analytics
