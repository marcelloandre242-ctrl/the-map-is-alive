--!strict
-- AtmosphereController (cliente): DONO ÚNICO do Lighting local.
-- • Sol/lua contínuos a partir do relógio GLOBAL (Shared.WorldClock, servidor = fonte da verdade).
-- • Graduação por hora (keyframes interpolados: madrugada, nascer dourado, manhã, tarde vibrante, pôr do sol, noite azulada).
-- • Sobreposição de corrupção 0..1 (Shared.CorruptionLevels) com transição gradual — só neste cliente,
--   nunca altera a iluminação dos outros jogadores (Lighting escrito por LocalScript não replica).
-- • Partículas locais que seguem o jogador: esporos/névoa rasteira (corrupção), vagalumes (noite), névoa matinal.
-- • Luzes com tag NightLight acendem ao anoitecer.
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local WorldClock = require(ReplicatedStorage.Shared.WorldClock)
local CorruptionLevels = require(ReplicatedStorage.Shared.CorruptionLevels)
local Settings = require(script.Parent.ClientSettings)

local M = {}
local player = Players.LocalPlayer
local A = Config.Ambience

type Key = {
	h: number, amb: Color3, out: Color3, bright: number, exp: number,
	atm: Color3, decay: Color3, dens: number, haze: number, glare: number,
	tint: Color3, sat: number, con: number,
}
local function rgb(r: number, g: number, b: number): Color3 return Color3.fromRGB(r, g, b) end
local function K(h, amb, out, bright, exp, atm, decay, dens, haze, glare, tint, sat, con): Key
	return { h = h, amb = amb, out = out, bright = bright, exp = exp, atm = atm, decay = decay, dens = dens, haze = haze, glare = glare, tint = tint, sat = sat, con = con }
end
-- keyframes do dia (hora crescente; 24 repete 0)
local KEYS: { Key } = {
	K(0, rgb(58, 62, 100), rgb(72, 80, 128), 1.0, 0.05, rgb(110, 125, 178), rgb(40, 50, 96), 0.38, 1.2, 0, rgb(205, 215, 255), -0.05, 0.12),
	K(4.8, rgb(66, 66, 104), rgb(86, 88, 134), 1.05, 0.05, rgb(140, 136, 182), rgb(80, 74, 126), 0.40, 2.0, 0, rgb(222, 218, 255), 0, 0.1),
	K(6.4, rgb(140, 116, 112), rgb(178, 142, 122), 1.8, 0, rgb(255, 206, 160), rgb(212, 142, 120), 0.40, 2.4, 0.4, rgb(255, 238, 214), 0.1, 0.08),
	K(9, rgb(124, 120, 136), rgb(160, 160, 166), 2.2, -0.03, rgb(214, 228, 245), rgb(150, 166, 210), 0.34, 1.8, 0.3, rgb(255, 250, 240), 0.1, 0.1),
	K(13, rgb(120, 118, 136), rgb(155, 156, 168), 2.6, -0.06, rgb(196, 222, 250), rgb(110, 140, 210), 0.30, 1.3, 0.35, rgb(255, 255, 255), 0.16, 0.12),
	K(16.8, rgb(136, 116, 110), rgb(172, 146, 126), 2.25, -0.03, rgb(250, 210, 170), rgb(200, 140, 120), 0.33, 1.6, 0.45, rgb(255, 240, 220), 0.14, 0.1),
	K(18.4, rgb(122, 90, 112), rgb(150, 104, 122), 1.6, 0, rgb(240, 150, 140), rgb(160, 90, 132), 0.36, 2.0, 0.5, rgb(255, 224, 226), 0.08, 0.1),
	K(20, rgb(60, 62, 102), rgb(74, 80, 130), 1.0, 0.05, rgb(112, 124, 180), rgb(42, 50, 98), 0.38, 1.3, 0, rgb(206, 214, 255), -0.04, 0.12),
}
-- alvo da corrupção (violeta profundo, magenta contaminado, preto orgânico, azul sombrio)
local CORR = {
	amb = rgb(92, 56, 122), out = rgb(108, 60, 140), atm = rgb(140, 66, 182), decay = rgb(46, 18, 78),
	tint = rgb(226, 190, 255), dens = 0.2, haze = 1.6, sat = -0.32, con = 0.14, exp = -0.08, brightMul = 0.62,
}

local function lerpKey(a: Key, b: Key, t: number): Key
	return {
		h = 0, amb = a.amb:Lerp(b.amb, t), out = a.out:Lerp(b.out, t), bright = a.bright + (b.bright - a.bright) * t,
		exp = a.exp + (b.exp - a.exp) * t, atm = a.atm:Lerp(b.atm, t), decay = a.decay:Lerp(b.decay, t),
		dens = a.dens + (b.dens - a.dens) * t, haze = a.haze + (b.haze - a.haze) * t, glare = a.glare + (b.glare - a.glare) * t,
		tint = a.tint:Lerp(b.tint, t), sat = a.sat + (b.sat - a.sat) * t, con = a.con + (b.con - a.con) * t,
	}
end
local function sample(hour: number): Key
	local n = #KEYS
	for i = 1, n do
		local a = KEYS[i]
		local b = KEYS[i + 1]
		local bh = b and b.h or 24
		b = b or KEYS[1]
		if hour >= a.h and hour < bh then
			local t = (hour - a.h) / (bh - a.h)
			t = t * t * (3 - 2 * t) -- suaviza
			return lerpKey(a, b, t)
		end
	end
	return KEYS[1]
end

-- qualidade gráfica (só visual; gameplay não depende disso)
function M.Quality(): number
	local q = (Settings.Values :: any).Graphics or "Auto"
	if q == "Low" or q == "Medium" or q == "High" then return A.Quality[q] end
	local ok, lvl = pcall(function() return (UserSettings():GetService("UserGameSettings") :: any).SavedQualityLevel.Value end)
	local v = ok and lvl or 0
	if v == 0 then
		local touch = game:GetService("UserInputService").TouchEnabled
		return touch and A.Quality.Low or A.Quality.Medium
	end
	return v <= 3 and A.Quality.Low or (v <= 7 and A.Quality.Medium or A.Quality.High)
end

----------------------------------------------------------------------------- efeitos
local fx: { atm: Atmosphere, cc: ColorCorrectionEffect, bloom: BloomEffect? }
local function ensure<T>(class: string, name: string): any
	local e = Lighting:FindFirstChildOfClass(class :: any)
	if not e then
		e = Instance.new(class :: any)
		e.Name = name
		e.Parent = Lighting
	end
	return e
end

local emitPart: Part
local emit: { [string]: ParticleEmitter } = {}
local BASE_RATE = { Spores = 26, Mist = 3, Fireflies = 9, MorningMist = 2.5 }
local function newEmitter(name: string, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Rate = 0
	for k, v in props do (e :: any)[k] = v end
	e.Parent = emitPart
	emit[name] = e
	return e
end
local function buildEmitters()
	local r = A.ParticleRadius
	emitPart = Instance.new("Part")
	emitPart.Name = "TMIA_AmbientFX"
	emitPart.Anchored, emitPart.CanCollide, emitPart.CanQuery, emitPart.CanTouch = true, false, false, false
	emitPart.Transparency = 1
	emitPart.Size = Vector3.new(r * 2, 10, r * 2)
	emitPart.Parent = workspace.CurrentCamera
	local NS = NumberSequence.new
	local NK = NumberSequenceKeypoint.new
	newEmitter("Spores", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds", LightEmission = 0.8, LightInfluence = 0.2,
		Color = ColorSequence.new(rgb(230, 120, 255), rgb(150, 60, 220)), Size = NS({ NK(0, 0), NK(0.2, 0.32), NK(1, 0) }),
		Transparency = NS({ NK(0, 1), NK(0.25, 0.25), NK(1, 1) }), Lifetime = NumberRange.new(5, 9), Speed = NumberRange.new(0.4, 1.4),
		Acceleration = Vector3.new(0, 0.35, 0), SpreadAngle = Vector2.new(180, 180), RotSpeed = NumberRange.new(-40, 40),
	})
	newEmitter("Mist", {
		Texture = "rbxasset://textures/particles/smoke_main.dds", LightEmission = 0.15, LightInfluence = 0.6,
		Color = ColorSequence.new(rgb(70, 30, 95)), Size = NS({ NK(0, 10), NK(1, 22) }),
		Transparency = NS({ NK(0, 1), NK(0.4, 0.82), NK(1, 1) }), Lifetime = NumberRange.new(8, 12), Speed = NumberRange.new(0.3, 0.8),
		SpreadAngle = Vector2.new(180, 0), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-6, 6),
	})
	newEmitter("Fireflies", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds", LightEmission = 1, LightInfluence = 0,
		Color = ColorSequence.new(rgb(220, 255, 140)), Size = NS({ NK(0, 0), NK(0.3, 0.22), NK(0.7, 0.18), NK(1, 0) }),
		Transparency = NS({ NK(0, 1), NK(0.3, 0), NK(0.6, 0.6), NK(0.8, 0), NK(1, 1) }), Lifetime = NumberRange.new(4, 7),
		Speed = NumberRange.new(0.5, 1.6), SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, 0.1, 0),
	})
	newEmitter("MorningMist", {
		Texture = "rbxasset://textures/particles/smoke_main.dds", LightEmission = 0.3, LightInfluence = 0.8,
		Color = ColorSequence.new(rgb(255, 245, 235)), Size = NS({ NK(0, 12), NK(1, 24) }),
		Transparency = NS({ NK(0, 1), NK(0.5, 0.9), NK(1, 1) }), Lifetime = NumberRange.new(9, 13), Speed = NumberRange.new(0.2, 0.6),
		SpreadAngle = Vector2.new(180, 0), Rotation = NumberRange.new(0, 360),
	})
end

-- luzes noturnas (tag NightLight em BaseParts com Light dentro)
local nightLights: { [BasePart]: { mat: Enum.Material, lights: { [Light]: number } } } = {}
local lightsOn: boolean? = nil
local function addNightLight(p: Instance)
	if not p:IsA("BasePart") or nightLights[p] then return end
	local lights = {}
	for _, l in p:GetDescendants() do
		if l:IsA("Light") then lights[l] = l.Brightness end
	end
	nightLights[p] = { mat = p.Material, lights = lights }
	lightsOn = nil -- força reaplicar
end
local function applyNightLights(on: boolean)
	if lightsOn == on then return end
	lightsOn = on
	for p, info in nightLights do
		if p.Parent then
			p.Material = on and Enum.Material.Neon or Enum.Material.SmoothPlastic
			for l, b in info.lights do
				l.Enabled = on
				l.Brightness = b
			end
		else
			nightLights[p] = nil
		end
	end
end

----------------------------------------------------------------------------- estado público (música/HUD consultam)
local state = { hour = 7, period = "Morning", night = 0, corruption = 0, level = 0 }
function M.State() return state end

local gs: Instance
local corrNow = 0
local function rootPos(): Vector3?
	local c = player.Character
	local r = c and c:FindFirstChild("HumanoidRootPart")
	return r and (r :: BasePart).Position or nil
end

local function update(dt: number)
	local inDungeon = (player:GetAttribute("InDungeon") or "") ~= ""
	local hour = WorldClock.Hour(gs)
	local night = WorldClock.Nightness(hour)
	state.hour, state.night, state.period = hour, night, WorldClock.Period(hour)
	-- corrupção local (transição gradual exponencial)
	local pos = rootPos()
	local goal = pos and CorruptionLevels.Intensity(gs, pos, inDungeon) or 0
	local k = 1 - math.exp(-dt * 3 / A.BlendSeconds)
	corrNow += (goal - corrNow) * k
	if math.abs(goal - corrNow) < 0.002 then corrNow = goal end
	state.corruption, state.level = corrNow, CorruptionLevels.Level(goal)
	local w = math.clamp(corrNow * (1 + A.NightCorruptionBoost * night), 0, 1)
	if (Settings.Values :: any).ReduceFX then w *= 0.6 end

	local key: Key
	if inDungeon then
		Lighting.ClockTime = 0
		key = sample(0)
		key.amb = rgb(105, 70, 120) -- caverna: escura mas navegável
		key.out = rgb(80, 50, 100)
	else
		Lighting.ClockTime = hour
		key = sample(hour)
	end
	Lighting.Ambient = key.amb:Lerp(CORR.amb, w * 0.7)
	Lighting.OutdoorAmbient = key.out:Lerp(CORR.out, w * 0.75)
	Lighting.Brightness = math.max(A.MinBrightness, key.bright * (1 - (1 - CORR.brightMul) * w))
	Lighting.ExposureCompensation = key.exp + CORR.exp * w
	fx.atm.Color = key.atm:Lerp(CORR.atm, w)
	fx.atm.Decay = key.decay:Lerp(CORR.decay, w)
	fx.atm.Density = key.dens + CORR.dens * w
	fx.atm.Haze = key.haze + CORR.haze * w
	fx.atm.Glare = key.glare * (1 - w)
	fx.cc.TintColor = key.tint:Lerp(CORR.tint, w)
	fx.cc.Saturation = key.sat + CORR.sat * w
	fx.cc.Contrast = key.con + CORR.con * w

	-- partículas locais
	local q = M.Quality() * (((Settings.Values :: any).ReduceFX) and 0.5 or 1)
	if pos then emitPart.CFrame = CFrame.new(pos + Vector3.new(0, 2, 0)) end
	local lvl = state.level
	emit.Spores.Rate = lvl >= 1 and BASE_RATE.Spores * corrNow * q or 0
	emit.Mist.Rate = lvl >= 2 and BASE_RATE.Mist * corrNow * q or 0
	local healthy = corrNow < 0.25 and not inDungeon
	emit.Fireflies.Rate = (healthy and night > 0.6) and BASE_RATE.Fireflies * q * (1 - corrNow * 4) or 0
	local morning = (hour >= 5 and hour < 8.5) and (1 - math.abs(hour - 6.5) / 2) or 0
	emit.MorningMist.Rate = (healthy and morning > 0) and BASE_RATE.MorningMist * morning * q or 0

	applyNightLights(night > 0.45 or inDungeon)
end

local started = false
function M.Start()
	if started then return end
	started = true
	gs = Remotes.State()
	fx = {
		atm = ensure("Atmosphere", "Atmosphere"),
		cc = ensure("ColorCorrectionEffect", "ColorCorrection"),
		bloom = Lighting:FindFirstChildOfClass("BloomEffect"),
	}
	buildEmitters()
	for _, p in CollectionService:GetTagged("NightLight") do addNightLight(p) end
	CollectionService:GetInstanceAddedSignal("NightLight"):Connect(addNightLight)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.1 then return end -- 10 Hz: sol se move devagar; mistura exponencial suave
		local step = acc
		acc = 0
		local ok, err = pcall(update, step)
		if not ok then warn("[Atmosphere] " .. tostring(err)) end
	end)
end

return M
