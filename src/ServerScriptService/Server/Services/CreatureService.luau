--!strict
-- CreatureService: máquina de estados da criatura + reações (expressões temporárias).
-- O servidor só publica atributos em ReplicatedStorage.GameState; a animação é feita no cliente (CreatureAnimator).
-- Estados: SLEEPING, RESTLESS, WARNING, AWAKENING, ACTIVE, CALMING_DOWN, RESETTING
local Util = require(script.Parent.Parent.Util)

local Service = {}
Service.Reacted = Util.Signal() -- (expression, player?)

local VALID = {
	SLEEPING = true, RESTLESS = true, WARNING = true, AWAKENING = true, ACTIVE = true, CALMING_DOWN = true, RESETTING = true,
}

local state = "SLEEPING"
local token = 0
local overrideUntil = 0

local function gs()
	return Util.State()
end

function Service.GetState(): string
	return state
end

function Service.SetState(s: string)
	if not VALID[s] or s == state then return end
	state = s
	gs():SetAttribute("CreatureState", s)
end

function Service.HasOverride(): boolean
	return os.clock() < overrideUntil
end

function Service.IsSleepingPose(): boolean
	return (state == "SLEEPING" or state == "RESTLESS") and not Service.HasOverride()
end

-- Expressão temporária (opcionalmente olhando para um jogador)
function Service.React(expression: string, duration: number, lookAt: Player?)
	token += 1
	local my = token
	overrideUntil = os.clock() + duration
	local g = gs()
	g:SetAttribute("LookTarget", lookAt and lookAt.UserId or 0)
	g:SetAttribute("Expression", expression)
	g:SetAttribute("ExpressionSeq", my)
	Service.Reacted:Fire(expression, lookAt)
	task.delay(duration, function()
		if token == my then
			g:SetAttribute("Expression", "")
			g:SetAttribute("LookTarget", 0)
		end
	end)
end

function Service.ClearReaction()
	token += 1
	overrideUntil = 0
	gs():SetAttribute("Expression", "")
	gs():SetAttribute("LookTarget", 0)
end

function Service.Init()
	local g = gs()
	g:SetAttribute("CreatureState", state)
	g:SetAttribute("Expression", "")
	g:SetAttribute("ExpressionSeq", 0)
	g:SetAttribute("LookTarget", 0)
end

function Service.Start() end

return Service
