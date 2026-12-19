--!strict
-- MonsterSoundController (cliente): voz dos monstros, só áudio licenciado (Shared.AudioDefinitions.Monsters).
--  * Rosnado de aviso no telegraph do ataque (o jogador ouve antes do golpe: ajuda a reagir).
--  * Grito de morte (tom mais grave) no EnemyDie; gemido curto ao levar dano (no máx. 1 a cada 0,6 s por monstro).
--  * Rosnados ocasionais de monstros próximos (<70 studs), no máximo 1 a cada 2,5 s no total.
-- Volume segue Settings.Sfx (SoundGroup SFX). Tudo local: não replica.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Audio = require(ReplicatedStorage.Shared.AudioDefinitions)
local Settings = require(script.Parent.ClientSettings)

local M = {}
local LARGE = { RootGuardian = true, Colossus = true, Sentinel = true, Boss = true, SporeMatriarch = true, Aberration = true }
local lastHurt: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any
local lastIdle = 0

local function play(kind: string?, pos: Vector3, vol: number, pitch: number)
	local sfxVol = (Settings.Values :: any).Sfx or 0.8
	if sfxVol <= 0 then return end
	local set = (Audio :: any).Monsters[(kind and LARGE[kind]) and "Large" or "Small"]
	if not set or #set == 0 then return end
	local tr = set[math.random(1, #set)]
	local holder = Instance.new("Attachment")
	holder.WorldPosition = pos
	holder.Parent = workspace.Terrain
	local s = Instance.new("Sound")
	s.SoundId = tr.Id
	s.Volume = vol * sfxVol
	s.PlaybackSpeed = pitch * (0.92 + math.random() * 0.16)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = (kind and LARGE[kind]) and 25 or 10
	s.RollOffMaxDistance = (kind and LARGE[kind]) and 260 or 120
	local g = SoundService:FindFirstChild("SFX")
	if g and g:IsA("SoundGroup") then s.SoundGroup = g end
	s.Parent = holder
	s:Play()
	task.delay(6, function() holder:Destroy() end)
end

local function kindOf(m: Instance?): string?
	local k = m and m:GetAttribute("EnemyKind")
	return type(k) == "string" and k or nil
end

local function nearestEnemy(pos: Vector3): Model?
	local f = workspace:FindFirstChild("Enemies")
	if not f then return nil end
	local best, bd = nil, 14
	for _, m in f:GetChildren() do
		if m:IsA("Model") then
			local d = (m:GetPivot().Position - pos).Magnitude
			if d < bd then best, bd = m, d end
		end
	end
	return best
end

function M.Start()
	Remotes.Get("FX").OnClientEvent:Connect(function(kind, d)
		if type(d) ~= "table" then return end
		if kind == "EnemyDie" and typeof(d.Position) == "Vector3" then
			play(type(d.Kind) == "string" and d.Kind or nil, d.Position, 0.9, 0.7)
		elseif kind == "Telegraph" and typeof(d.Position) == "Vector3" then
			local m = nearestEnemy(d.Position)
			play(kindOf(m), m and m:GetPivot().Position or d.Position, 0.8, 1.05)
		elseif kind == "EnemyHit" and typeof(d.Model) == "Instance" and (d.Model :: Instance):IsA("Model") then
			local m = d.Model :: Model
			local now = os.clock()
			if now - (lastHurt[m] or 0) >= 0.6 then
				lastHurt[m] = now
				play(kindOf(m), m:GetPivot().Position, 0.55, 1.25)
			end
		end
	end)
	-- rosnados ocasionais
	task.spawn(function()
		while true do
			task.wait(1.5 + math.random() * 2)
			local f = workspace:FindFirstChild("Enemies")
			local cam = workspace.CurrentCamera
			if f and cam and os.clock() - lastIdle > 2.5 then
				local list = {}
				for _, m in f:GetChildren() do
					if m:IsA("Model") and (m:GetPivot().Position - cam.CFrame.Position).Magnitude < 70 then table.insert(list, m) end
				end
				if #list > 0 and math.random() < 0.35 then
					local m = list[math.random(1, #list)]
					lastIdle = os.clock()
					play(kindOf(m), m:GetPivot().Position, 0.45, 0.95)
				end
			end
		end
	end)
end

return M
