--!strict
-- Utilitários do servidor: Signal simples, rate limit, cooldowns, notificações, checagem de abrigo e personagem.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local Util = {}

-- Signal ------------------------------------------------------------------
export type Signal = { Connect: (self: Signal, fn: (...any) -> ()) -> (), Fire: (self: Signal, ...any) -> () }
function Util.Signal(): Signal
	local handlers: { (...any) -> () } = {}
	local s = {}
	function s.Connect(_, fn)
		table.insert(handlers, fn)
	end
	function s.Fire(_, ...)
		for _, h in handlers do
			task.spawn(h, ...)
		end
	end
	return (s :: any) :: Signal
end

-- Cooldowns por chave -----------------------------------------------------
local cooldowns: { [string]: number } = {}
function Util.Cooldown(key: string, seconds: number): boolean
	local now = os.clock()
	local t = cooldowns[key]
	if t and now < t then return false end
	cooldowns[key] = now + seconds
	return true
end
function Util.ClearCooldownsFor(userId: number)
	local prefix = tostring(userId) .. ":"
	for k in cooldowns do
		if string.sub(k, 1, #prefix) == prefix then cooldowns[k] = nil end
	end
end

-- Rate limit simples (token bucket) por jogador e remote -------------------
local buckets: { [Player]: { [string]: { tokens: number, last: number } } } = {}
function Util.RateLimit(player: Player, name: string, perSecond: number, burst: number): boolean
	local pb = buckets[player]
	if not pb then
		pb = {}
		buckets[player] = pb
	end
	local b = pb[name]
	local now = os.clock()
	if not b then
		b = { tokens = burst, last = now }
		pb[name] = b
	end
	b.tokens = math.min(burst, b.tokens + (now - b.last) * perSecond)
	b.last = now
	if b.tokens < 1 then return false end
	b.tokens -= 1
	return true
end
Players.PlayerRemoving:Connect(function(p)
	buckets[p] = nil
	Util.ClearCooldownsFor(p.UserId)
end)

-- Personagem ---------------------------------------------------------------
function Util.Root(player: Player): BasePart?
	local ch = player.Character
	if not ch then return nil end
	local hum = ch:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return nil end
	return ch:FindFirstChild("HumanoidRootPart") :: BasePart?
end

function Util.WithinRange(player: Player, pos: Vector3, range: number): boolean
	local r = Util.Root(player)
	return r ~= nil and (r.Position - pos).Magnitude <= range
end

-- Notificações -------------------------------------------------------------
-- style: "info" | "good" | "warn" | "danger" | "big"
function Util.Notify(player: Player?, text: string, style: string?, duration: number?)
	local r = Remotes.Get("Notify")
	if player then
		r:FireClient(player, text, style or "info", duration or 3)
	else
		r:FireAllClients(text, style or "info", duration or 3)
	end
end

function Util.FX(kind: string, data: { [string]: any }?, player: Player?)
	local r = Remotes.Get("FX")
	if player then
		r:FireClient(player, kind, data or {})
	else
		r:FireAllClients(kind, data or {})
	end
end

-- Tempo de spawn (proteção: quem acabou de nascer/entrar não é atingido sem ter visto o aviso)
local spawnAt: { [Player]: number } = {}
local function trackSpawn(p: Player)
	p.CharacterAdded:Connect(function() spawnAt[p] = os.clock() end)
	if p.Character then spawnAt[p] = os.clock() end
end
Players.PlayerAdded:Connect(trackSpawn)
for _, p in Players:GetPlayers() do trackSpawn(p) end
Players.PlayerRemoving:Connect(function(p) spawnAt[p] = nil end)

function Util.SpawnedWithin(player: Player, seconds: number): boolean
	local t = spawnAt[player]
	return t ~= nil and os.clock() - t < seconds
end

-- Abrigos ----------------------------------------------------------------
-- pad = folga extra (compensa latência: o servidor vê o jogador ~0,1-0,3s atrasado)
function Util.IsSheltered(pos: Vector3, pad: number?): boolean
	local e = pad or 1
	for _, z in CollectionService:GetTagged("Shelter") do
		if z:IsA("BasePart") then
			local p = z.CFrame:PointToObjectSpace(pos)
			local h = z.Size / 2
			if math.abs(p.X) <= h.X + e and math.abs(p.Y) <= h.Y + 2 and math.abs(p.Z) <= h.Z + e then
				return true
			end
		end
	end
	return false
end

function Util.InZone(zone: BasePart, pos: Vector3, pad: number?): boolean
	local p = zone.CFrame:PointToObjectSpace(pos)
	local h = zone.Size / 2
	local e = pad or 0
	return math.abs(p.X) <= h.X + e and math.abs(p.Y) <= h.Y + e and math.abs(p.Z) <= h.Z + e
end

function Util.State(): Folder
	return Remotes.State()
end

function Util.Now(): number
	return workspace:GetServerTimeNow()
end

-- StreamingEnabled: teleporta o personagem depois de pedir o streaming da área de destino
-- (senão o jogador chega antes do chão e cai). Rende (yield) até ~3 s no pior caso.
function Util.Teleport(player: Player, cf: CFrame)
	local ch = player.Character
	if not ch then return end
	if workspace.StreamingEnabled then
		pcall(function() player:RequestStreamAroundAsync(cf.Position, 3) end)
	end
	if ch.Parent then ch:PivotTo(cf) end
end

return Util
