--!nonstrict
-- LivingWorldDirector: escolhe e executa eventos dinâmicos durante a fase AWAKENING.
-- Cada evento: Id, Name, Weight, Cooldown, Duration, CanStart(ctx), Run(ctx, deps), Cleanup().
-- Evita repetição (cooldown + peso reduzido para o último), nunca roda dois eventos ao mesmo tempo, sempre limpa.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Util = require(script.Parent.Parent.Util)

local Service = {}
local deps
local events = {}
local lastRun: { [string]: number } = {}
local lastId = ""
local running = nil

function Service.Register(ev)
	assert(ev.Id and ev.Run and ev.Cleanup, "evento inválido")
	table.insert(events, ev)
end

local function choose(ctx, timeLeft: number, forceId: string?)
	local pool, total = {}, 0
	local weights = deps.PersonalityService.Mod("Weights", {})
	for _, ev in events do
		local cdOk = os.clock() - (lastRun[ev.Id] or -1e9) >= (ev.Cooldown or 0)
		if (not forceId or ev.Id == forceId) and cdOk and ev.Duration <= timeLeft and ev.CanStart(ctx) then
			local w = (weights[ev.Id] or ev.Weight) * ((ev.Id == lastId and #events > 1) and 0.35 or 1)
			table.insert(pool, { ev = ev, w = w })
			total += w
		end
	end
	if total <= 0 then return nil end
	local r = math.random() * total
	for _, e in pool do
		r -= e.w
		if r <= 0 then return e.ev end
	end
	return pool[#pool].ev
end

local function countFor(level: number): number
	for _, row in Config.Sneeze.CountByLevel do
		if level < row.below then return row.count end
	end
	return 1
end

-- Executa a fase. ctx = { alive = () -> boolean, endsAt = os.clock() de término }
function Service.RunAwakening(ctx)
	local level = deps.AwakeningService.Get()
	-- humor pode somar eventos só em nível alto, sempre limitado por MaxEventsPerRound
	local target = math.min(Config.Balance.MaxEventsPerRound, countFor(level) + (level >= 50 and deps.PersonalityService.Mod("ExtraEvents", 0) or 0))
	-- Survival: a noite pode limitar a quantidade de eventos (ctx.maxEvents / ctx.minEvents)
	if ctx.maxEvents then target = math.min(target, ctx.maxEvents) end
	if ctx.minEvents then target = math.max(target, ctx.minEvents) end
	Util.State():SetAttribute("EventsPlanned", target)
	local ran = 0
	local t0 = os.clock()
	while os.clock() - t0 < 4 do
		if not ctx.alive() then return end
		task.wait(0.2)
	end
	while ctx.alive() and ran < target do
		local timeLeft = ctx.endsAt - os.clock()
		-- o primeiro evento da rodada é sempre o espirro (assinatura do jogo)
		local ev = choose(ctx, timeLeft, ran == 0 and "GiantSneeze" or nil) or choose(ctx, timeLeft)
		if not ev then break end
		running = ev
		Util.State():SetAttribute("ActiveEvent", ev.Id)
		local ok, err = pcall(ev.Run, ctx, deps)
		if not ok then warn("[Director] Evento " .. ev.Id .. " falhou: " .. tostring(err)) end
		pcall(ev.Cleanup)
		running = nil
		Util.State():SetAttribute("ActiveEvent", "")
		lastRun[ev.Id] = os.clock()
		lastId = ev.Id
		ran += 1
		local remaining = target - ran
		if remaining > 0 then
			local left = ctx.endsAt - os.clock()
			local gap = math.clamp((left - remaining * ev.Duration) / remaining, Config.Balance.MinGapBetweenEvents, 14)
			local g0 = os.clock()
			while os.clock() - g0 < gap do
				if not ctx.alive() then return end
				task.wait(0.2)
			end
		end
	end
end

-- Limpeza forçada (fim de rodada)
function Service.Abort()
	if running then
		pcall(running.Cleanup)
		running = nil
	end
	Util.State():SetAttribute("ActiveEvent", "")
	Util.State():SetAttribute("EventPhase", "")
end

function Service.Init(d)
	deps = d
	Util.State():SetAttribute("ActiveEvent", "")
	Util.State():SetAttribute("EventPhase", "")
	for _, m in script.Parent.Parent.Events:GetChildren() do
		if m:IsA("ModuleScript") then Service.Register(require(m)) end
	end
end

function Service.Start() end

return Service
