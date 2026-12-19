--!strict
-- DefenseService (servidor, autoritativo): esquiva e bloqueio.
-- • Esquiva (não-Guardião): ForceField INVISÍVEL por DodgeIFrames s — Humanoid:TakeDamage respeita ForceField, então
--   todo dano de inimigos/fauna/chefe é anulado sem tocar em cada serviço. O deslocamento é do cliente (dono do corpo).
-- • Bloqueio (Guardião): segura até BlockMax s com ForceField invisível + velocidade reduzida; recarga ao soltar.
-- Remote "Defend" validado: tipo da ação, classe, recarga, rate limit, personagem vivo. Animações via FX ClassAnim.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Util = require(script.Parent.Parent.Util)

local Service = {}
local D = Config.Defense

type St = { blockEnd: number?, blockCdUntil: number, gen: number }
local st: { [Player]: St } = {}

local function state(p: Player): St
	local s = st[p]
	if not s then
		s = { blockEnd = nil, blockCdUntil = 0, gen = 0 }
		st[p] = s
	end
	return s
end

-- RPG (2026-11-09): talentos (recarga/invulnerabilidade da esquiva, duração do bloqueio) via ProgressionService
local Prog: any = nil
local function stat(p: Player, key: string): number
	return Prog and Prog.Stat(p, key) or 0
end

local function classOf(p: Player): string
	local c = p:GetAttribute("Class")
	return (type(c) == "string" and c ~= "") and c or "Bacon"
end

local function humanoid(p: Player): Humanoid?
	local h = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
	return (h and h.Health > 0) and h or nil
end

local function shield(p: Player, name: string, on: boolean)
	local ch = p.Character
	if not ch then return end
	local ff = ch:FindFirstChild(name)
	if on and not ff then
		local f = Instance.new("ForceField")
		f.Name = name
		f.Visible = false
		f.Parent = ch
	elseif not on and ff then
		ff:Destroy()
	end
end

local function endBlock(p: Player, s: St)
	if not s.blockEnd then return end
	s.blockEnd = nil
	s.blockCdUntil = os.clock() + D.BlockCooldown
	shield(p, "BlockShield", false)
	local h = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
	if h then
		local base = h:GetAttribute("WalkSpeedBeforeBlock")
		if type(base) == "number" then h.WalkSpeed = base end
		h:SetAttribute("WalkSpeedBeforeBlock", nil)
	end
	p:SetAttribute("Blocking", false)
	Util.FX("ClassAnim", { UserId = p.UserId, Kind = "BlockEnd", Class = classOf(p) })
end

function Service.Dodge(p: Player): boolean
	if classOf(p) == "Guardian" then return false end
	local h = humanoid(p)
	if not h then return false end
	local cd = D.DodgeCooldown * (1 - stat(p, "DodgeCooldown"))
	if not Util.Cooldown(p.UserId .. ":dodge", cd) then return false end
	local s = state(p)
	s.gen += 1
	local g = s.gen
	shield(p, "DodgeShield", true)
	p:SetAttribute("DodgeReadyAt", workspace:GetServerTimeNow() + cd)
	Util.FX("ClassAnim", { UserId = p.UserId, Kind = "Dodge", Class = classOf(p) })
	task.delay(D.DodgeIFrames + stat(p, "DodgeIFrames"), function()
		if state(p).gen == g then shield(p, "DodgeShield", false) end
	end)
	return true
end

function Service.BlockStart(p: Player): boolean
	if classOf(p) ~= "Guardian" then return false end
	local h = humanoid(p)
	local s = state(p)
	if not h or s.blockEnd or os.clock() < s.blockCdUntil then return false end
	local maxT = D.BlockMax + stat(p, "BlockDuration")
	s.blockEnd = os.clock() + maxT
	s.gen += 1
	local g = s.gen
	if h:GetAttribute("WalkSpeedBeforeBlock") == nil then h:SetAttribute("WalkSpeedBeforeBlock", h.WalkSpeed) end
	h.WalkSpeed = D.BlockWalkSpeed
	shield(p, "BlockShield", true)
	p:SetAttribute("Blocking", true)
	Util.FX("ClassAnim", { UserId = p.UserId, Kind = "BlockStart", Class = "Guardian" })
	task.delay(maxT, function()
		local s2 = state(p)
		if s2.gen == g then endBlock(p, s2) end
	end)
	return true
end

function Service.BlockEnd(p: Player)
	endBlock(p, state(p))
end

function Service.Init(d)
	Prog = d.ProgressionService
end

local started = false
function Service.Start()
	if started then return end
	started = true
	Remotes.Get("Defend").OnServerEvent:Connect(function(p: Player, action: any)
		if type(action) ~= "string" then return end
		if not Util.RateLimit(p, "Defend", 6, 4) then return end
		if action == "Dodge" then Service.Dodge(p)
		elseif action == "BlockStart" then Service.BlockStart(p)
		elseif action == "BlockEnd" then Service.BlockEnd(p) end
	end)
	local function hook(p: Player)
		p.CharacterRemoving:Connect(function()
			local s = state(p)
			s.gen += 1
			s.blockEnd = nil
			p:SetAttribute("Blocking", false)
		end)
	end
	for _, p in Players:GetPlayers() do hook(p) end
	Players.PlayerAdded:Connect(hook)
	Players.PlayerRemoving:Connect(function(p) st[p] = nil end)
end

return Service
