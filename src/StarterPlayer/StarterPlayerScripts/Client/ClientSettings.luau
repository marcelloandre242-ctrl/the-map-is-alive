--!strict
-- ClientSettings: preferências de acessibilidade + áudio (sons nativos do cliente Roblox, sem IDs inventados).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local Settings = {
	Shake = true,
	ReduceFX = false,
	Sfx = 0.8,
	Music = 0.7, -- Fase 3: volume da música (SoundGroup Music)
	Ambience = 0.8, -- volume da ambiência (SoundGroup Ambience)
	Graphics = "Auto", -- "Auto" | "Low" | "Medium" | "High" (só visual)
	Language = "Auto", -- Fase 6: "Auto" (idioma da conta Roblox) ou código de Shared.Localization.Languages
}
local listeners: { () -> () } = {}

local M = {}
M.Values = Settings

function M.OnChanged(fn: () -> ())
	table.insert(listeners, fn)
end

function M.Set(key: string, value: any)
	(Settings :: any)[key] = value
	for _, f in listeners do task.spawn(f) end
	Remotes.Get("Settings"):FireServer(Settings)
end

function M.Apply(s: { [string]: any })
	if type(s.Shake) == "boolean" then Settings.Shake = s.Shake end
	if type(s.ReduceFX) == "boolean" then Settings.ReduceFX = s.ReduceFX end
	if type(s.Sfx) == "number" then Settings.Sfx = math.clamp(s.Sfx, 0, 1) end
	if type(s.Music) == "number" then Settings.Music = math.clamp(s.Music, 0, 1) end
	if type(s.Ambience) == "number" then Settings.Ambience = math.clamp(s.Ambience, 0, 1) end
	if s.Graphics == "Auto" or s.Graphics == "Low" or s.Graphics == "Medium" or s.Graphics == "High" then Settings.Graphics = s.Graphics end
	if type(s.Language) == "string" and #s.Language <= 8 then Settings.Language = s.Language end
	for _, f in listeners do task.spawn(f) end
end

-- Sons embutidos no cliente Roblox (rbxasset://). Se algum faltar, apenas não toca.
local SOUNDS = {
	mine = "rbxasset://sounds/swordslash.wav",
	ping = "rbxasset://sounds/electronicpingshort.wav",
	click = "rbxasset://sounds/button.wav",
	splash = "rbxasset://sounds/impact_water.mp3",
	whoosh = "rbxasset://sounds/action_falling.mp3",
	thud = "rbxasset://sounds/action_jump_land.mp3",
}

function M.Play(name: string, pitch: number?, volume: number?, at: Vector3?)
	local id = SOUNDS[name]
	if not id or Settings.Sfx <= 0 then return end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = (volume or 0.6) * Settings.Sfx
	s.PlaybackSpeed = pitch or 1
	local sfx = SoundService:FindFirstChild("SFX")
	if sfx and sfx:IsA("SoundGroup") then s.SoundGroup = sfx end
	local holder: Instance = SoundService
	if at then
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Transparency = 1
		p.Size = Vector3.one
		p.Position = at
		p.Parent = workspace
		s.RollOffMaxDistance = 300
		holder = p
		task.delay(4, function() p:Destroy() end)
	end
	s.Parent = holder
	s:Play()
	s.Ended:Once(function() s:Destroy() end)
	task.delay(5, function() if s.Parent then s:Destroy() end end)
end

return M
