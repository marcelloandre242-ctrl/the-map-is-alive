--!strict
-- MatchEndService: encerramento oficial da partida (Vitória do Ato I, Colapso por Corrupção Crítica e Queda do Grupo).
-- Publica estado autoritativo em GameState, salva perfis/equipe antes de teleportar e dispara ServerStorage.MatchFinished.
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Util = require(script.Parent.Parent.Util)
local Targets = require(script.Parent.Parent.TargetRegistry) :: any

local Service = {}
Service.Ended = Util.Signal() -- (outcome, reason, summary)

local Data: any, Purify: any, Corruption: any, Progression: any, TeamWorld: any, Director: any, Campaign: any

local matchStart = Util.Now()
local ended = false
local collapseDeadline: number? = nil
local lastWipeNoticeAt = 0

local totalKills = 0
local killsByPlayer: { [Player]: number } = {}
local nestsDestroyed = 0
local shrinesPurified = 0
local maxCorruption = 0

local function publishCollapse(atTime: number?)
	Util.State():SetAttribute("CorruptionCollapseAt", atTime or 0)
end

local function publishWipe(atTime: number?)
	Util.State():SetAttribute("TeamWipeUntil", atTime or 0)
end

local function findActiveReviveDeadline(exceptPlayer: Player?): number?
	local best: number? = nil
	for _, p in Players:GetPlayers() do
		if p ~= exceptPlayer and p:GetAttribute("Downed") == true and p:GetAttribute("HeldDown") ~= true then
			local untilT = tonumber(p:GetAttribute("DownedUntil")) or 0
			if untilT > 0 and (not best or untilT > best) then
				best = untilT
			end
		end
	end
	return best
end

local function countDownedOrHeld(exceptPlayer: Player?): number
	local n = 0
	for _, p in Players:GetPlayers() do
		if p ~= exceptPlayer and (p:GetAttribute("Downed") == true or p:GetAttribute("HeldDown") == true) then
			n += 1
		end
	end
	return n
end

local function releaseAllHeld()
	if not (Progression and Progression.ReleaseHeldDown) then return end
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("HeldDown") == true then
			task.spawn(Progression.ReleaseHeldDown, p)
		end
	end
end

local function evaluateWipeState()
	if ended then
		publishWipe(0)
		return
	end
	if Progression and Progression.IsAnyStanding and Progression.IsAnyStanding(nil) then
		publishWipe(0)
		releaseAllHeld()
		return
	end
	local deadline = findActiveReviveDeadline(nil)
	if deadline then
		publishWipe(deadline)
		if os.clock() - lastWipeNoticeAt > 5 then
			lastWipeNoticeAt = os.clock()
			Util.Notify(nil, "💀 QUEDA TOTAL! Alguém precisa reviver antes que o tempo acabe!", "danger", 4)
		end
	elseif countDownedOrHeld(nil) > 0 then
		publishWipe(0)
		Service.EndMatch("Defeat", "TeamWipe")
	else
		publishWipe(0)
	end
end

function Service.OnPlayerDownedChanged(_player: Player)
	evaluateWipeState()
end

function Service.OnPlayerDownedExpired(player: Player): string
	if ended then return "wipe" end
	if Progression and Progression.IsAnyStanding and Progression.IsAnyStanding(player) then
		publishWipe(0)
		return "rescue"
	end
	local otherRevive = findActiveReviveDeadline(player)
	if otherRevive then
		publishWipe(otherRevive)
		return "hold"
	end
	task.spawn(function()
		Service.EndMatch("Defeat", "TeamWipe")
	end)
	return "wipe"
end

function Service.HasEnded(): boolean
	return ended
end

local function buildSummary(outcome: string, reason: string, bonusShards: number, bonusXP: number, finaleRewards: { [Player]: number }?)
	local gs = Util.State()
	local mvpName = "-"
	local mvpScore = -1
	local playersList = {}
	for _, p in Players:GetPlayers() do
		local k = killsByPlayer[p] or 0
		local n = tonumber(p:GetAttribute("NestsDestroyed")) or 0
		local s = tonumber(p:GetAttribute("ShrinesActivated")) or 0
		local contrib = k + n * 5 + s * 8
		if contrib > mvpScore then
			mvpScore = contrib
			mvpName = p.DisplayName or p.Name
		end
		table.insert(playersList, {
			Name = p.DisplayName or p.Name,
			Class = tostring(p:GetAttribute("Class") or ""),
			Kills = k,
			Nests = n,
			Shrines = s,
			Shards = finaleRewards and finaleRewards[p] or bonusShards,
		})
	end
	return {
		Outcome = outcome,
		Reason = reason,
		DurationSec = math.max(0, math.floor(Util.Now() - matchStart)),
		WorldPurification = tonumber(gs:GetAttribute("WorldPurification")) or 0,
		VitalCores = tonumber(gs:GetAttribute("VitalCores")) or 0,
		Corruption = math.floor((Corruption and Corruption.Get and Corruption.Get() or 0) + 0.5),
		MaxCorruption = math.max(maxCorruption, math.floor((Corruption and Corruption.Get and Corruption.Get() or 0) + 0.5)),
		Kills = totalKills,
		NestsDestroyed = nestsDestroyed,
		ShrinesPurified = shrinesPurified,
		MvpName = mvpName,
		MvpKills = 0,
		RewardShards = outcome == "Victory" and 150 or bonusShards,
		RewardXP = outcome == "Victory" and 350 or bonusXP,
		IsStudio = RunService:IsStudio(),
		Players = playersList,
	}
end

function Service.EndMatch(outcome: string, reason: string, finaleRewards: { [Player]: number }?): boolean
	if ended then return false end
	if outcome ~= "Victory" and outcome ~= "Defeat" then return false end
	ended = true
	collapseDeadline = nil
	publishCollapse(0)
	publishWipe(0)

	if Director and Director.Abort then
		pcall(Director.Abort)
	end
	if Progression and Progression.ClearDownedAll then
		pcall(Progression.ClearDownedAll)
	end

	local ME = (Config :: any).MatchEnd or {}
	local bonusShards = 0
	local bonusXP = 0
	if outcome == "Defeat" and (totalKills > 0 or nestsDestroyed > 0 or shrinesPurified > 0) then
		bonusShards = tonumber(ME.DefeatConsolationShards) or 15
		bonusXP = tonumber(ME.DefeatConsolationXP) or 60
		for _, p in Players:GetPlayers() do
			if Data and Data.AddShards and bonusShards > 0 then
				Data.AddShards(p, bonusShards, "MatchDefeat")
			end
			if Progression and Progression.Award and bonusXP > 0 then
				pcall(Progression.Award, p, bonusXP, "MatchDefeat")
			end
		end
	end

	local summary = buildSummary(outcome, reason, bonusShards, bonusXP, finaleRewards)
	if summary.MvpName ~= "-" then
		for _, pl in summary.Players do
			if pl.Name == summary.MvpName then
				summary.MvpKills = pl.Kills
				break
			end
		end
	end

	local returnDelay = outcome == "Victory" and (tonumber(ME.VictoryReturnDelay) or 35) or (tonumber(ME.DefeatReturnDelay) or 22)
	local endsAt = Util.Now() + returnDelay

	local gs = Util.State()
	gs:SetAttribute("MatchEnded", true)
	gs:SetAttribute("MatchOutcome", outcome)
	gs:SetAttribute("MatchEndReason", reason)
	gs:SetAttribute("MatchEndsAt", endsAt)
	gs:SetAttribute("MatchReturnDelay", returnDelay)
	gs:SetAttribute("MatchReturning", false)
	gs:SetAttribute("MatchSummary", HttpService:JSONEncode(summary))

	if outcome == "Defeat" then
		local msg = reason == "CorruptionCollapse"
			and "☣ DERROTA! A Corrupção atingiu 100% e consumiu o mundo!"
			or "💀 DERROTA! Todo o grupo caiu em combate!"
		Util.Notify(nil, msg, "danger", 6)
	end

	Util.FX("MatchEnded", summary)
	Service.Ended:Fire(outcome, reason, summary)

	-- Salva em segundo plano imediatamente e garante conclusão antes de disparar o retorno automático
	local flushDone = false
	task.spawn(function()
		if Data and Data.FlushAll then
			pcall(Data.FlushAll)
		end
		if TeamWorld and TeamWorld.Save then
			pcall(TeamWorld.Save, true)
		end
		flushDone = true
	end)

	task.spawn(function()
		while (Util.Now() < endsAt or not flushDone) and #Players:GetPlayers() > 0 do
			task.wait(0.5)
		end
		if #Players:GetPlayers() > 0 then
			gs:SetAttribute("MatchReturning", true)
			if Data and Data.FlushAll then
				pcall(Data.FlushAll, true)
			end
			local be = ServerStorage:FindFirstChild("MatchFinished")
			if be and be:IsA("BindableEvent") then
				be:Fire()
			end
		end
	end)
	return true
end

function Service.Init(d: any)
	Data = d.PlayerDataService
	Purify = d.IslandPurificationService
	Corruption = d.CorruptionService
	Progression = d.ProgressionService
	TeamWorld = d.TeamWorldService
	Director = d.LivingWorldDirector
	Campaign = d.CampaignService
end

local started = false
function Service.Start()
	if started or Config.Mode ~= "Survival" then return end
	started = true
	matchStart = Util.Now()
	maxCorruption = math.floor((Corruption and Corruption.Get and Corruption.Get() or 0) + 0.5)

	local gs = Util.State()
	gs:SetAttribute("MatchEnded", false)
	gs:SetAttribute("MatchOutcome", "")
	gs:SetAttribute("MatchEndReason", "")
	gs:SetAttribute("MatchEndsAt", 0)
	gs:SetAttribute("MatchReturning", false)
	gs:SetAttribute("CorruptionCollapseAt", 0)
	gs:SetAttribute("TeamWipeUntil", 0)

	Targets.OnKilled(function(_model: Instance, spec: any, killer: Player?)
		if ended or not spec or spec.kind == "Wall" or spec.kind == "Nest" then return end
		totalKills += 1
		if killer and killer.Parent then
			killsByPlayer[killer] = (killsByPlayer[killer] or 0) + 1
		end
	end)

	if Corruption and Corruption.NestDestroyed then
		Corruption.NestDestroyed:Connect(function(_p: Player?, _nestId: string)
			if not ended then nestsDestroyed += 1 end
		end)
	end
	if Purify and Purify.SectorPurified then
		Purify.SectorPurified:Connect(function()
			if not ended then shrinesPurified += 1 end
		end)
	end
	if Purify and Purify.ActCompleted then
		Purify.ActCompleted:Connect(function(finaleRewards)
			Service.EndMatch("Victory", "Act1Complete", finaleRewards)
		end)
	end

	Players.PlayerRemoving:Connect(function(p: Player)
		killsByPlayer[p] = nil
		task.defer(evaluateWipeState)
	end)

	if RunService:IsStudio() then
		function Service.QAEndMatch(outcome: string, reason: string?): boolean
			return Service.EndMatch(outcome, reason or (outcome == "Victory" and "Act1Complete" or "TeamWipe"))
		end
		task.spawn(function()
			local be = ServerStorage:WaitForChild("DevCommands", 10)
			if not be or not be:IsA("BindableEvent") then return end
			be.Event:Connect(function(cmd, arg)
				if cmd == "victory" then
					Service.EndMatch("Victory", "Act1Complete")
				elseif cmd == "defeat" then
					Service.EndMatch("Defeat", type(arg) == "string" and arg or "CorruptionCollapse")
				elseif cmd == "corruption" and type(arg) == "number" and Corruption then
					Corruption.Add(arg - Corruption.Get(), "Dev")
				end
			end)
		end)
	end

	-- Monitor contínuo de Corrupção crítica (>= CriticalCorruptionThreshold)
	task.spawn(function()
		while not ended do
			task.wait(1)
			local ME = (Config :: any).MatchEnd
			if not (ME and ME.Enabled) or #Players:GetPlayers() == 0 then
				continue
			end
			local cur = Corruption and Corruption.Get and Corruption.Get() or 0
			local rounded = math.floor(cur + 0.5)
			if rounded > maxCorruption then maxCorruption = rounded end

			local thresh = tonumber(ME.CriticalCorruptionThreshold) or 100
			local hold = tonumber(ME.CriticalCorruptionHold) or 25
			if cur >= thresh then
				if not collapseDeadline then
					collapseDeadline = Util.Now() + hold
					publishCollapse(collapseDeadline)
					Util.Notify(nil, string.format("☣ CORRUPÇÃO EM %d%%! Purifique cristais ou destrua ninhos em %ds!", rounded, hold), "danger", 5)
				elseif Util.Now() >= collapseDeadline then
					Service.EndMatch("Defeat", "CorruptionCollapse")
				end
			elseif collapseDeadline then
				collapseDeadline = nil
				publishCollapse(0)
				Util.Notify(nil, "✦ Colapso da Corrupção contido! Continue purificando o mundo.", "good", 4)
			end
		end
	end)
end

return Service
