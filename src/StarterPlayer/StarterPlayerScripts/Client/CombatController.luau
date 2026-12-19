--!nonstrict
-- CombatController (cliente): botão/tecla de HABILIDADE (Q) com recarga, barra do chefe, e todos os efeitos de
-- combate: avisos no chão (telegraph), projéteis, golpes, números de dano, anéis do chefe, nuvens de esporos.
-- Puramente visual: o servidor decide acertos e dano.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Weapons = require(ReplicatedStorage.Shared.WeaponDefinitions)
local Settings = require(script.Parent.ClientSettings)
local FX = require(script.Parent.FXController)
local IS_TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local M = {}
local player = Players.LocalPlayer
local gs
local fxFolder: Folder
local ui = {}
local FONT = Enum.Font.FredokaOne

local function part(size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, shape: string?, transp: number?): Part
	local p = Instance.new("Part")
	p.Size, p.CFrame, p.Color = size, cf, color
	p.Material = mat or Enum.Material.Neon
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = transp or 0
	if shape == "Cyl" then p.Shape = Enum.PartType.Cylinder elseif shape == "Ball" then p.Shape = Enum.PartType.Ball end
	p.Parent = fxFolder
	return p
end

local function disc(pos: Vector3, radius: number, color: Color3, transp: number): Part
	return part(Vector3.new(0.25, radius * 2, radius * 2), CFrame.new(pos + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90)), color, Enum.Material.Neon, "Cyl", transp)
end

local function floatText(pos: Vector3, text: string, color: Color3, size: number?)
	local holder = part(Vector3.one, CFrame.new(pos), Color3.new(), Enum.Material.SmoothPlastic, nil, 1)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(size or 120, 34)
	bb.AlwaysOnTop = true
	bb.Parent = holder
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.Font = FONT
	l.TextScaled = true
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.2
	l.Text = text
	l.Parent = bb
	TweenService:Create(holder, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = holder.CFrame + Vector3.new(0, 3.5, 0) }):Play()
	TweenService:Create(l, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(holder, 1)
end

local function segRing(center: Vector3, radius: number, color: Color3, skipA: number?, skipW: number?, n: number?): { Part }
	local segs = {}
	n = n or 40
	for i = 0, n - 1 do
		local a = (i + 0.5) / n * math.pi * 2
		local inSafe = skipA and math.abs((a - skipA + math.pi) % (2 * math.pi) - math.pi) <= (skipW or 0) / 2
		local len = 2 * math.pi * radius / n
		local p = part(Vector3.new(len, 0.8, 1.4), CFrame.new(center + Vector3.new(math.cos(a) * radius, 0.5, math.sin(a) * radius)) * CFrame.Angles(0, -a + math.pi / 2, 0), inSafe and Color3.fromRGB(110, 255, 150) or color, Enum.Material.Neon, nil, inSafe and 0.5 or 0.15)
		p:SetAttribute("A", a)
		p:SetAttribute("Safe", inSafe)
		table.insert(segs, p)
	end
	return segs
end

----------------------------------------------------------------------------- efeitos
local H = {}

H.Telegraph = function(d)
	local r, t = d.Radius or 4, math.max(0.2, d.Time or 1)
	local col = d.Color or Color3.fromRGB(255, 70, 70)
	local outer = disc(d.Position, r, col, 0.7)
	local inner = disc(d.Position + Vector3.new(0, 0.02, 0), 0.2, col, 0.35)
	TweenService:Create(inner, TweenInfo.new(t, Enum.EasingStyle.Linear), { Size = Vector3.new(0.25, r * 2, r * 2) }):Play()
	Debris:AddItem(outer, t + 0.1)
	Debris:AddItem(inner, t + 0.1)
end

H.Projectile = function(d)
	local t = math.max(0.1, d.Time or 1)
	local ball = part(Vector3.new(1.4, 1.4, 1.4), CFrame.new(d.From), d.Color or Color3.fromRGB(190, 255, 120), Enum.Material.Neon, "Ball")
	local from, to = d.From, d.To
	local apex = (from + to) / 2 + Vector3.new(0, math.min(18, (to - from).Magnitude * 0.3), 0)
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local k = math.clamp((os.clock() - t0) / t, 0, 1)
		local a = from:Lerp(apex, k)
		local b = apex:Lerp(to, k)
		ball.CFrame = CFrame.new(a:Lerp(b, k))
		if k >= 1 then
			conn:Disconnect()
			FX.Burst(to + Vector3.new(0, 1, 0), ball.Color, 8, 10)
			ball:Destroy()
		end
	end)
end

H.Swing = function(d)
	local p = part(Vector3.new(4, 0.2, 2.2), CFrame.new(d.Position + Vector3.new(0, 2.5, 0)), d.Color or Color3.new(1, 1, 1), Enum.Material.Neon, nil, 0.4)
	TweenService:Create(p, TweenInfo.new(0.18), { Transparency = 1, Size = Vector3.new(6, 0.1, 3) }):Play()
	Debris:AddItem(p, 0.2)
	Settings.Play("whoosh", 1.6, 0.3)
end

local function beam(from: Vector3, to: Vector3, color: Color3, width: number, life: number)
	local len = (to - from).Magnitude
	local p = part(Vector3.new(width, width, len), CFrame.lookAt((from + to) / 2, to), color, Enum.Material.Neon, nil, 0.2)
	TweenService:Create(p, TweenInfo.new(life), { Transparency = 1 }):Play()
	Debris:AddItem(p, life + 0.05)
end
H.Shot = function(d) beam(d.From, d.To, d.Color or Color3.new(1, 1, 1), 0.25, 0.15) end
H.Pierce = function(d)
	beam(d.From, d.To, Color3.fromRGB(150, 255, 120), 0.9, 0.35)
	Settings.Play("whoosh", 0.9, 0.5)
end

H.DamageNumber = function(d)
	floatText(d.Position, (d.Crit and "★" or "") .. tostring(d.Amount), d.Crit and Color3.fromRGB(255, 220, 90) or Color3.fromRGB(255, 255, 255), d.Crit and 150 or 110)
end
H.LootText = function(d) floatText(d.Position + Vector3.new(0, 4, 0), d.Text, Color3.fromRGB(140, 235, 255), 200) end

H.EnemyHit = function(d)
	local m = d.Model
	if not m or not m.Parent then return end
	local h = Instance.new("Highlight")
	h.FillColor = Color3.new(1, 1, 1)
	h.FillTransparency = 0.3
	h.OutlineTransparency = 1
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Adornee = m
	h.Parent = fxFolder
	Debris:AddItem(h, 0.09)
	Settings.Play("thud", 2.2, 0.25)
end
H.EnemyDie = function(d)
	FX.Burst(d.Position + Vector3.new(0, 1.5, 0), Color3.fromRGB(180, 90, 230), 12, 14)
	FX.Ring(d.Position, Color3.fromRGB(200, 120, 255), 10, 0.4, 0.3)
end
H.PlayerHit = function(d)
	FX.Shake(0.35)
	Settings.Play("thud", 0.8, 0.4)
	if ui.vignette then
		ui.vignette.BackgroundTransparency = 0.55
		TweenService:Create(ui.vignette, TweenInfo.new(0.45), { BackgroundTransparency = 1 }):Play()
	end
end
H.Stun = function(d)
	local m = d.Model
	if m and m.PrimaryPart then floatText(m.PrimaryPart.Position + Vector3.new(0, 3, 0), "STUNNED", Color3.fromRGB(255, 230, 120), 120) end
end
H.Bash = function(d)
	FX.Ring(d.Position, Color3.fromRGB(150, 200, 255), 14, 0.35, 0.2)
	FX.Shake(0.25)
	Settings.Play("thud", 1.2, 0.6)
end
H.HealRing = function(d)
	FX.Ring(d.Position - Vector3.new(0, 2.5, 0), Color3.fromRGB(120, 255, 170), d.Radius * 2, 0.8, 0.3)
	FX.Burst(d.Position, Color3.fromRGB(150, 255, 190), 14, 8)
	Settings.Play("ping", 1.4, 0.6)
end
H.NestBurst = function(d)
	FX.Burst(d.Position + Vector3.new(0, 3, 0), Color3.fromRGB(210, 90, 255), 24, 22)
	FX.Ring(d.Position, Color3.fromRGB(220, 120, 255), 40, 0.8, 0.2)
	FX.Shake(0.5)
	Settings.Play("thud", 0.6, 0.8)
end
H.RootBurst = function(d)
	FX.Burst(d.Position + Vector3.new(0, 1, 0), Color3.fromRGB(60, 30, 70), 10, 14)
	FX.Ring(d.Position, Color3.fromRGB(170, 70, 255), d.Radius * 2.2, 0.35, 0.2)
end
H.Slam = function(d)
	FX.Ring(d.Position, Color3.fromRGB(255, 120, 90), d.Radius * 2.4, 0.4, 0.2)
	FX.Burst(d.Position + Vector3.new(0, 1, 0), Color3.fromRGB(150, 110, 120), 14, 16)
	FX.Shake(0.6)
	Settings.Play("thud", 0.5, 0.9)
end
H.SporeCloud = function(d)
	local dur = d.Duration or 3
	local c = part(Vector3.new(5, d.Radius * 2, d.Radius * 2), CFrame.new(d.Position + Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(150, 220, 90), Enum.Material.ForceField, "Cyl", 0.2)
	Debris:AddItem(c, dur)
	local pe = Instance.new("ParticleEmitter")
	pe.Rate = Settings.Values.ReduceFX and 6 or 18
	pe.Lifetime = NumberRange.new(1.2, 2)
	pe.Speed = NumberRange.new(1, 3)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Size = NumberSequence.new(1.2, 0)
	pe.Color = ColorSequence.new(Color3.fromRGB(180, 240, 110))
	pe.Parent = c
end
H.RingWarn = function(d)
	local segs = segRing(d.Position, d.MaxRadius or 45, Color3.fromRGB(255, 80, 80), d.SafeAngle, d.SafeWidth, 48)
	for _, s in segs do
		TweenService:Create(s, TweenInfo.new(0.3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = s:GetAttribute("Safe") and 0.2 or 0.6 }):Play()
		Debris:AddItem(s, d.Time or 1.5)
	end
	Settings.Play("ping", 0.5, 0.6)
end
H.RingWave = function(d)
	local center, maxR, t = d.Position, d.MaxRadius or 45, d.Time or 2
	local segs = segRing(center, 1, Color3.fromRGB(190, 255, 110), d.SafeAngle, d.SafeWidth, 48)
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local k = math.clamp((os.clock() - t0) / t, 0, 1)
		local r = math.max(1, maxR * k)
		local len = 2 * math.pi * r / 48
		for _, s in segs do
			local a = s:GetAttribute("A")
			if s:GetAttribute("Safe") then s.Transparency = 1 end
			s.Size = Vector3.new(len, 2.5, 1.4)
			s.CFrame = CFrame.new(center + Vector3.new(math.cos(a) * r, 1.2, math.sin(a) * r)) * CFrame.Angles(0, -a + math.pi / 2, 0)
		end
		if k >= 1 then
			conn:Disconnect()
			for _, s in segs do s:Destroy() end
		end
	end)
	FX.Shake(0.4)
end
H.BossVulnerable = function(d)
	FX.Ring(d.Position - Vector3.new(0, 5, 0), Color3.fromRGB(255, 220, 90), 30, 0.6, 0.2)
	floatText(d.Position + Vector3.new(0, 10, 0), "WEAK POINT EXPOSED!", Color3.fromRGB(255, 220, 90), 260)
end
H.Roar = function()
	FX.Shake(0.7)
	Settings.Play("thud", 0.3, 1)
end
H.BossDeath = function(d)
	for i = 0, 4 do
		task.delay(i * 0.25, function()
			FX.Burst(d.Position + Vector3.new(math.random(-5, 5), math.random(-2, 4), math.random(-5, 5)), Color3.fromRGB(200, 120, 255), 20, 24)
		end)
	end
	FX.Ring(d.Position - Vector3.new(0, 7, 0), Color3.fromRGB(150, 255, 200), 120, 1.6, 0.2)
	FX.Shake(1)
end
H.GateOpen = function(d)
	FX.Burst(d.Position, Color3.fromRGB(80, 40, 90), 16, 12)
	Settings.Play("whoosh", 0.6, 0.7)
end
H.ChestOpen = function(d)
	FX.Burst(d.Position + Vector3.new(0, 2, 0), Color3.fromRGB(255, 220, 120), 16, 12)
	Settings.Play("ping", 1.2, 0.7)
end
H.RuneOk = function(d) FX.Ring(d.Position - Vector3.new(0, 1.8, 0), Color3.fromRGB(110, 240, 220), 10, 0.4, 0.2) Settings.Play("ping", 1.5, 0.5) end
H.RuneFail = function(d) FX.Ring(d.Position - Vector3.new(0, 1.8, 0), Color3.fromRGB(255, 80, 80), 10, 0.4, 0.2) Settings.Play("thud", 0.7, 0.5) end
H.Purify = function()
	local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if r then FX.Ring(r.Position - Vector3.new(0, 2.5, 0), Color3.fromRGB(150, 255, 230), 20, 0.6, 0.3) end
	Settings.Play("ping", 1.7, 0.5)
end
H.BeaconCharge = function(d)
	FX.Ring(d.Position, Color3.fromRGB(110, 240, 225), 40, 0.8, 0.2)
	Settings.Play("ping", 1.1, 0.6)
end

----------------------------------------------------------------------------- UI: habilidade + barra do chefe
local function classAbility()
	local c = player:GetAttribute("Class")
	return Weapons.Abilities[(type(c) == "string" and c ~= "") and c or ""]
end

local function buildUI()
	local pg = player:WaitForChild("PlayerGui")
	local sg = Instance.new("ScreenGui")
	sg.Name = "TMIA_Combat"
	sg.ResetOnSpawn = false
	sg.DisplayOrder = 3
	sg.IgnoreGuiInset = true
	sg.Parent = pg
	local vig = Instance.new("Frame")
	vig.BackgroundColor3 = Color3.fromRGB(200, 20, 40)
	vig.BackgroundTransparency = 1
	vig.Size = UDim2.fromScale(1, 1)
	vig.BorderSizePixel = 0
	vig.Parent = sg
	ui.vignette = vig
	-- botão de habilidade: acima do botão de pulo no celular; canto inferior direito no PC
	local btn = Instance.new("TextButton")
	btn.AnchorPoint = Vector2.new(1, 1)
	btn.Position = IS_TOUCH and UDim2.new(1, -24, 1, -190) or UDim2.new(1, -20, 1, -90)
	btn.Size = UDim2.fromOffset(IS_TOUCH and 86 or 120, IS_TOUCH and 86 or 52)
	btn.BackgroundColor3 = Color3.fromRGB(70, 60, 140)
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Font = FONT
	btn.TextScaled = true
	btn.Text = ""
	btn.Visible = false
	btn.Parent = sg
	local cr = Instance.new("UICorner") cr.CornerRadius = UDim.new(0, IS_TOUCH and 43 or 12) cr.Parent = btn
	local st = Instance.new("UIStroke") st.Thickness = 3 st.Color = Color3.fromRGB(25, 15, 45) st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border st.Parent = btn
	local pad = Instance.new("UIPadding") pad.PaddingLeft = UDim.new(0.1, 0) pad.PaddingRight = UDim.new(0.1, 0) pad.PaddingTop = UDim.new(0.18, 0) pad.PaddingBottom = UDim.new(0.18, 0) pad.Parent = btn
	btn.Activated:Connect(function()
		if ui.fireAbility then
			ui.fireAbility()
		else
			Remotes.Get("Ability"):FireServer()
		end
	end)
	ui.ability = btn
	-- mira dedicada para classes à distância (Patrulheiro e Druida: cursor / retícula + trava visual + zoom)
	local crosshair = Instance.new("Frame")
	crosshair.Name = "RangedCrosshair"
	crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
	crosshair.Size = UDim2.fromOffset(32, 32)
	crosshair.BackgroundTransparency = 1
	crosshair.Visible = false
	crosshair.ZIndex = 8
	crosshair.Parent = sg
	local chDot = Instance.new("Frame")
	chDot.AnchorPoint = Vector2.new(0.5, 0.5)
	chDot.Position = UDim2.fromScale(0.5, 0.5)
	chDot.Size = UDim2.fromOffset(5, 5)
	chDot.BackgroundColor3 = Color3.new(1, 1, 1)
	chDot.BorderSizePixel = 0
	chDot.ZIndex = 9
	chDot.Parent = crosshair
	Instance.new("UICorner", chDot).CornerRadius = UDim.new(1, 0)
	local chTicks = {}
	for _, spec in {
		{ x = 0.5, y = 0.08, w = 2, h = 8 },
		{ x = 0.5, y = 0.92, w = 2, h = 8 },
		{ x = 0.08, y = 0.5, w = 8, h = 2 },
		{ x = 0.92, y = 0.5, w = 8, h = 2 },
	} do
		local t = Instance.new("Frame")
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Position = UDim2.fromScale(spec.x, spec.y)
		t.Size = UDim2.fromOffset(spec.w, spec.h)
		t.BackgroundColor3 = Color3.new(1, 1, 1)
		t.BorderSizePixel = 0
		t.ZIndex = 9
		t.Parent = crosshair
		table.insert(chTicks, t)
	end
	local aimHint = Instance.new("TextLabel")
	aimHint.AnchorPoint = Vector2.new(1, 1)
	aimHint.Position = IS_TOUCH and UDim2.new(1, -24, 1, -284) or UDim2.new(1, -20, 1, -148)
	aimHint.Size = UDim2.fromOffset(220, 22)
	aimHint.BackgroundColor3 = Color3.fromRGB(22, 18, 42)
	aimHint.BackgroundTransparency = 0.25
	aimHint.Font = Enum.Font.GothamBold
	aimHint.TextScaled = true
	aimHint.TextColor3 = Color3.fromRGB(165, 240, 255)
	aimHint.Text = IS_TOUCH and "🎯 Mira pelo centro da câmera" or "🎯 Clique mira • Dir.: Zoom"
	aimHint.Visible = false
	aimHint.Parent = sg
	Instance.new("UICorner", aimHint).CornerRadius = UDim.new(0, 6)
	ui.crosshair, ui.chDot, ui.chTicks, ui.aimHint = crosshair, chDot, chTicks, aimHint

	local hl = Instance.new("Highlight")
	hl.Name = "RangedTargetLock"
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.FillColor = Color3.fromRGB(255, 215, 85)
	hl.FillTransparency = 0.72
	hl.OutlineColor = Color3.fromRGB(255, 230, 115)
	hl.OutlineTransparency = 0.1
	hl.Enabled = false
	hl.Parent = fxFolder
	ui.aimHighlight = hl
	-- barra do chefe
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0, IS_TOUCH and 118 or 110)
	bar.Size = UDim2.fromOffset(460, 40)
	bar.BackgroundColor3 = Color3.fromRGB(25, 12, 35)
	bar.BackgroundTransparency = 0.15
	bar.Visible = false
	bar.Parent = sg
	local c2 = Instance.new("UICorner") c2.CornerRadius = UDim.new(0, 10) c2.Parent = bar
	local fill = Instance.new("Frame")
	fill.Position = UDim2.fromOffset(4, 22)
	fill.Size = UDim2.new(1, -8, 0, 14)
	fill.BackgroundColor3 = Color3.fromRGB(200, 70, 255)
	fill.BorderSizePixel = 0
	fill.Parent = bar
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Position = UDim2.fromOffset(8, 2)
	name.Size = UDim2.new(1, -16, 0, 20)
	name.Font = FONT
	name.TextScaled = true
	name.TextColor3 = Color3.fromRGB(255, 230, 255)
	name.Parent = bar
	ui.boss, ui.bossFill, ui.bossName = bar, fill, name
end

function M.Start()
	if Config.Mode ~= "Survival" then return end
	gs = Remotes.State()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "CombatFX"
	fxFolder.Parent = workspace.CurrentCamera
	buildUI()
	Remotes.Get("FX").OnClientEvent:Connect(function(kind, data)
		local h = H[kind]
		if h and type(data) == "table" then
			local ok, err = pcall(h, data)
			if not ok then warn("[CombatFX] " .. tostring(kind) .. ": " .. tostring(err)) end
		end
	end)
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local isZooming = false
	local baseFov: number? = nil
	local faceUntil = 0
	local lastFaceAim: Vector3? = nil

	local AIM_CLASSES = {
		Ranger = {
			idleColor = Color3.fromRGB(165, 245, 255),
			lockColor = Color3.fromRGB(255, 220, 85),
			lockFill = Color3.fromRGB(255, 215, 85),
			zoomFov = 50,
			snapNormal = 5.2,
			snapZoom = 4.2,
			rangePad = 18,
			hintTouch = "🎯 Mira pelo centro da câmera",
			hintDesktop = "🎯 Clique mira • Dir.: Zoom",
		},
		Druid = {
			idleColor = Color3.fromRGB(95, 245, 210),
			lockColor = Color3.fromRGB(165, 255, 115),
			lockFill = Color3.fromRGB(95, 245, 185),
			zoomFov = 56,
			snapNormal = 5.6,
			snapZoom = 4.5,
			rangePad = 4,
			hintTouch = "🌿 Mira pelo centro da câmera",
			hintDesktop = "🌿 Clique mira • Dir.: Focar",
		},
	}

	local function aimSpecOf(classId: any): any?
		return type(classId) == "string" and AIM_CLASSES[classId] or nil
	end

	local function equippedAimWeapon(): (Tool?, any?, string?)
		if player:GetAttribute("Downed") == true or player:GetAttribute("InCutscene") == true then return nil, nil, nil end
		local cId = player:GetAttribute("Class")
		local spec = aimSpecOf(cId)
		if not spec then return nil, nil, nil end
		local ch = player.Character
		local w = ch and ch:FindFirstChild("Weapon")
		if w and w:IsA("Tool") and w:GetAttribute("WeaponClass") == cId then
			return w, spec, cId :: string
		end
		return nil, nil, nil
	end

	local function screenAimXY(): (number, number)
		local cam = workspace.CurrentCamera
		local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
		if IS_TOUCH or UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default then
			return vp.X * 0.5, vp.Y * 0.5
		end
		local loc = UserInputService:GetMouseLocation()
		return loc.X, loc.Y
	end

	local function computeAimPoint(classId: string?, spec: any?): (Vector3, Model?, number, number)
		local cam = workspace.CurrentCamera
		local sx, sy = screenAimXY()
		local ch = player.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not cam or not root then
			return Vector3.new(), nil, sx, sy
		end
		local activeSpec = spec or AIM_CLASSES.Ranger
		local ray = cam:ViewportPointToRay(sx, sy)
		local weaponRange = (Weapons.For(classId or "Ranger").Range or 75) + (activeSpec.rangePad or 8)

		-- Detecta o inimigo ou ninho mais alinhado ao raio do cursor/retícula (partes de inimigos usam CanQuery=false)
		local bestModel: Model? = nil
		local bestPos: Vector3? = nil
		local bestScore = math.huge
		local function scanContainer(list: { Instance }, isNest: boolean)
			for _, m in list do
				if m:IsA("Model") and m.Parent then
					local pp = m.PrimaryPart
					if pp then
						if isNest and m:GetAttribute("Active") == false then continue end
						if not isNest and not pp:FindFirstChild("HPBar") then continue end
						local center = pp.Position + Vector3.new(0, 1.2, 0)
						local playerDist = (center - root.Position).Magnitude
						if playerDist <= weaponRange then
							local toCenter = center - ray.Origin
							local along = toCenter:Dot(ray.Direction)
							if along > 0 then
								local rayPerp = (toCenter - ray.Direction * along).Magnitude
								local maxSnap = isZooming and (activeSpec.snapZoom or 4.2) or (activeSpec.snapNormal or 5.2)
								if rayPerp <= maxSnap then
									local sc = rayPerp * 10 + playerDist * 0.05
									if sc < bestScore then
										bestScore = sc
										bestModel = m
										bestPos = center
									end
								end
							end
						end
					end
				end
			end
		end
		local enemiesFolder = workspace:FindFirstChild("Enemies")
		if enemiesFolder then
			scanContainer(enemiesFolder:GetChildren(), false)
		end
		scanContainer(CollectionService:GetTagged("CorruptionNest"), true)

		if bestModel and bestPos then
			return bestPos, bestModel, sx, sy
		end

		rayParams.FilterDescendantsInstances = ch and { ch, fxFolder } or { fxFolder }
		local res = workspace:Raycast(ray.Origin, ray.Direction * 240, rayParams)
		local hitPos = res and res.Position or (ray.Origin + ray.Direction * 120)
		return hitPos, nil, sx, sy
	end

	local function faceHorizontal(root: BasePart, targetPos: Vector3)
		local flat = Vector3.new(targetPos.X - root.Position.X, 0, targetPos.Z - root.Position.Z)
		if flat.Magnitude > 0.2 then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit)
		end
	end

	local function triggerAbility()
		if player:GetAttribute("Class") == "Ranger" then
			local aimPos = computeAimPoint("Ranger", AIM_CLASSES.Ranger)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				lastFaceAim = aimPos
				faceUntil = os.clock() + 0.25
				faceHorizontal(root, aimPos)
			end
			Remotes.Get("Ability"):FireServer(aimPos)
		else
			Remotes.Get("Ability"):FireServer()
		end
	end
	ui.fireAbility = triggerAbility

	local function hookWeapon(tool: Instance)
		if not (tool:IsA("Tool") and tool.Name == "Weapon") then return end
		if tool:GetAttribute("CombatAimHooked") then return end
		tool:SetAttribute("CombatAimHooked", true)
		tool.Activated:Connect(function()
			local wc = tool:GetAttribute("WeaponClass")
			local spec = aimSpecOf(wc)
			if spec then
				local aimPos = computeAimPoint(wc :: string, spec)
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root then
					lastFaceAim = aimPos
					faceUntil = os.clock() + 0.22
					faceHorizontal(root, aimPos)
				end
				Remotes.Get("CombatAim"):FireServer("Fire", aimPos)
			end
		end)
	end

	local function watchCharacter(char: Model)
		for _, c in char:GetChildren() do hookWeapon(c) end
		char.ChildAdded:Connect(hookWeapon)
	end
	if player.Character then watchCharacter(player.Character) end
	player.CharacterAdded:Connect(watchCharacter)

	UserInputService.InputBegan:Connect(function(input, gp)
		if gp then return end
		if input.KeyCode == Enum.KeyCode.Q then
			triggerAbility()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 and equippedAimWeapon() then
			isZooming = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			isZooming = false
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		local cam = workspace.CurrentCamera
		local aimWeapon, aimSpec, aimClass = equippedAimWeapon()
		local ch = player.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if aimWeapon and aimSpec and aimClass and root and hum and hum.Health > 0 then
			local aimPos, lockedModel, sx, sy = computeAimPoint(aimClass, aimSpec)
			ui.crosshair.Visible = true
			ui.aimHint.Visible = true
			ui.aimHint.Text = IS_TOUCH and aimSpec.hintTouch or aimSpec.hintDesktop
			ui.aimHint.TextColor3 = aimSpec.idleColor
			ui.crosshair.Position = UDim2.fromOffset(sx, sy)
			local locked = lockedModel ~= nil
			local col = locked and aimSpec.lockColor or aimSpec.idleColor
			local sz = locked and (isZooming and 22 or 26) or (isZooming and 26 or 32)
			ui.crosshair.Size = UDim2.fromOffset(sz, sz)
			ui.chDot.BackgroundColor3 = col
			for _, t in ui.chTicks do t.BackgroundColor3 = col end
			ui.aimHighlight.FillColor = aimSpec.lockFill
			ui.aimHighlight.OutlineColor = aimSpec.lockColor
			ui.aimHighlight.Adornee = lockedModel
			ui.aimHighlight.Enabled = locked
			if isZooming then
				if baseFov == nil and cam then baseFov = cam.FieldOfView end
				hum.AutoRotate = false
				faceHorizontal(root, aimPos)
			else
				if not hum.AutoRotate then hum.AutoRotate = true end
				if os.clock() < faceUntil and lastFaceAim then
					faceHorizontal(root, lastFaceAim)
				end
			end
			if cam then
				local targetFov = isZooming and (aimSpec.zoomFov or 50) or (baseFov or 70)
				if math.abs(cam.FieldOfView - targetFov) > 0.1 then
					cam.FieldOfView += (targetFov - cam.FieldOfView) * math.min(1, dt * 12)
				elseif not isZooming then
					baseFov = nil
				end
			end
		else
			isZooming = false
			if ui.crosshair.Visible then ui.crosshair.Visible = false end
			if ui.aimHint.Visible then ui.aimHint.Visible = false end
			if ui.aimHighlight.Enabled then
				ui.aimHighlight.Enabled = false
				ui.aimHighlight.Adornee = nil
			end
			if hum and not hum.AutoRotate then hum.AutoRotate = true end
			if cam and baseFov and math.abs(cam.FieldOfView - baseFov) > 0.1 then
				cam.FieldOfView += (baseFov - cam.FieldOfView) * math.min(1, dt * 12)
				if math.abs(cam.FieldOfView - baseFov) <= 0.15 then
					cam.FieldOfView = baseFov
					baseFov = nil
				end
			end
		end
	end)
	RunService.Heartbeat:Connect(function()
		local ab = classAbility()
		ui.ability.Visible = ab ~= nil
		if ab then
			local left = (player:GetAttribute("AbilityReadyAt") or 0) - workspace:GetServerTimeNow()
			if left > 0 then
				ui.ability.Text = string.format("%.0f", math.ceil(left))
				ui.ability.BackgroundColor3 = Color3.fromRGB(60, 55, 80)
			else
				ui.ability.Text = IS_TOUCH and ab.Name or (ab.Name .. " [Q]")
				ui.ability.BackgroundColor3 = Color3.fromRGB(90, 70, 190)
			end
		end
		local bname = gs:GetAttribute("BossName") or ""
		local show = bname ~= "" and (player:GetAttribute("InDungeon") or "") ~= ""
		ui.boss.Visible = show
		if show then
			local hp, mx = gs:GetAttribute("BossHP") or 0, math.max(1, gs:GetAttribute("BossMaxHP") or 1)
			ui.bossFill.Size = UDim2.new(math.clamp(hp / mx, 0, 1), -8, 0, 14)
			local vul = gs:GetAttribute("BossVulnerable")
			ui.bossFill.BackgroundColor3 = vul and Color3.fromRGB(255, 220, 90) or Color3.fromRGB(200, 70, 255)
			ui.bossName.Text = string.format("%s  -  PHASE %d%s", bname, gs:GetAttribute("BossPhase") or 1, vul and "  -  WEAK POINT!" or "")
		end
	end)
end

return M
