--!nonstrict
-- FXController: VFX/SFX locais, tremor de câmera (respeita Settings), onda do espirro, empurrão do espirro
-- no próprio personagem (decidido pelo servidor) e marcadores de abrigo.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Settings = require(script.Parent.ClientSettings)

local M = {}
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local fxFolder: Folder
local shake = 0

local TURQ = Color3.fromRGB(70, 228, 215)

local function myRoot(): BasePart?
	local ch = player.Character
	return ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
end

function M.Shake(amount: number)
	local k = Settings.Values.Shake and 1 or 0.15
	shake = math.max(shake, amount * k)
end

local function temp(size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Neon
	if shape then p.Shape = shape end
	p.Parent = fxFolder
	return p
end

-- Anel que se expande no chão
function M.Ring(pos: Vector3, color: Color3, maxD: number, time: number, startT: number?)
	local r = temp(Vector3.new(0.4, 2, 2), CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)), color, Enum.Material.Neon, Enum.PartType.Cylinder)
	r.Transparency = startT or 0.35
	local tw = TweenService:Create(r, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(0.4, maxD, maxD), Transparency = 1 })
	tw:Play()
	tw.Completed:Once(function() r:Destroy() end)
end

-- Estilhaços que voam
function M.Burst(pos: Vector3, color: Color3, n: number, power: number)
	if Settings.Values.ReduceFX then n = math.ceil(n / 3) end
	for _ = 1, n do
		local s = temp(Vector3.new(0.6, 0.6, 0.6), CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, 0), color, Enum.Material.Neon)
		local dir = Vector3.new(math.random() - 0.5, math.random() * 0.8 + 0.4, math.random() - 0.5).Unit
		local tw = TweenService:Create(s, TweenInfo.new(0.6 + math.random() * 0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = pos + dir * power * (0.6 + math.random() * 0.6),
			Size = Vector3.new(0.1, 0.1, 0.1),
			Transparency = 1,
		})
		tw:Play()
		tw.Completed:Once(function() s:Destroy() end)
	end
end

local function puff(pos: Vector3, size: number, time: number, color: Color3?)
	local p = temp(Vector3.new(1, 1, 1), CFrame.new(pos), Color3.new(1, 1, 1))
	p.Transparency = 1
	local s = Instance.new("Smoke")
	s.Color = color or Color3.fromRGB(245, 250, 255)
	s.Opacity = Settings.Values.ReduceFX and 0.15 or 0.35
	s.RiseVelocity = 2
	s.Size = size
	s.Parent = p
	task.delay(time, function() s.Enabled = false end)
	task.delay(time + 4, function() p:Destroy() end)
end

local function headPart(name: string): BasePart?
	local w = workspace:FindFirstChild("World")
	local h = w and w:FindFirstChild("Creature") and w.Creature:FindFirstChild("Head")
	if not h then return nil end
	return h:FindFirstChild(name, true) :: BasePart?
end

local function nostrils(): { BasePart }
	local out = {}
	local w = workspace:FindFirstChild("World")
	local h = w and w:FindFirstChild("Creature") and w.Creature:FindFirstChild("Head")
	if h then
		for _, p in h:GetChildren() do
			if p.Name == "Nostril" then table.insert(out, p) end
		end
	end
	return out
end

-- Olhar rápido para a criatura (revelação) - 2.4s, sem bloquear o movimento
local glancing = false
local function glance()
	if glancing or player:GetAttribute("InCutscene") == true then return end
	local eye = headPart("EyeWhite")
	if not eye then return end
	glancing = true
	local startCF = camera.CFrame
	camera.CameraType = Enum.CameraType.Scriptable
	local targetCF = CFrame.lookAt(startCF.Position + Vector3.new(0, 4, 0), eye.Position)
	local t1 = TweenService:Create(camera, TweenInfo.new(0.7, Enum.EasingStyle.Sine), { CFrame = targetCF })
	local fov0 = camera.FieldOfView
	t1:Play()
	TweenService:Create(camera, TweenInfo.new(0.9, Enum.EasingStyle.Sine), { FieldOfView = math.max(40, fov0 - 22) }):Play()
	task.wait(1.6)
	TweenService:Create(camera, TweenInfo.new(0.6, Enum.EasingStyle.Sine), { FieldOfView = fov0 }):Play()
	local t2 = TweenService:Create(camera, TweenInfo.new(0.6, Enum.EasingStyle.Sine), { CFrame = startCF })
	t2:Play()
	t2.Completed:Wait()
	camera.CameraType = Enum.CameraType.Custom
	glancing = false
end

-- Onda do espirro: parede de vento viajando de norte a sul
local function sneezeWave(d)
	local origin, dir, speed, length = d.Origin, d.Direction, d.Speed, d.Length
	for _, n in nostrils() do
		puff(n.Position + dir * 4, 8, 1.2)
	end
	M.Burst(origin, Color3.fromRGB(230, 250, 255), 18, 30)
	Settings.Play("whoosh", 0.55, 1)
	Settings.Play("splash", 0.4, 1, origin)
	M.Shake(0.9)
	local right = dir:Cross(Vector3.yAxis).Unit
	local wave = temp(Vector3.new(560, 26, 3), CFrame.fromMatrix(origin + Vector3.new(0, -14, 0), right, Vector3.yAxis), Color3.fromRGB(225, 248, 255), Enum.Material.ForceField)
	wave.Transparency = Settings.Values.ReduceFX and 0.7 or 0.25
	local wave2 = temp(Vector3.new(560, 12, 8), wave.CFrame * CFrame.new(0, -6, 0), Color3.fromRGB(255, 255, 255), Enum.Material.Neon)
	wave2.Transparency = 0.85
	-- ponte balança quando a onda chega
	for _, br in CollectionService:GetTagged("SwayBridge") do
		local bp = br:GetPivot().Position
		task.delay(math.max(0, (bp - origin):Dot(dir)) / speed, function()
			for _, pl in br:GetChildren() do
				if pl:IsA("BasePart") and pl:GetAttribute("Plank") then
					local base = pl.CFrame
					local tw = TweenService:Create(pl, TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 3, true), { CFrame = base * CFrame.Angles(math.rad(14), 0, 0) + Vector3.new(0, 0.6, 0) })
					tw:Play()
					tw.Completed:Once(function() pl.CFrame = base end)
				end
			end
		end)
	end
	local t0 = os.clock()
	local shook = false
	local nextDust = 0
	local conn
	conn = RunService.Heartbeat:Connect(function()
		local dist = (os.clock() - t0) * speed
		local base = origin + dir * dist
		local ground = Vector3.new(base.X, 10, base.Z)
		wave.CFrame = CFrame.fromMatrix(ground + Vector3.new(0, 4, 0), right, Vector3.yAxis)
		wave2.CFrame = wave.CFrame * CFrame.new(0, -7, 0)
		-- poeira levantada pela onda
		if dist > nextDust and not Settings.Values.ReduceFX then
			nextDust = dist + 60
			for k = -2, 2 do
				puff(base + right * (k * 70 + math.random(-15, 15)) + Vector3.new(0, -base.Y + 12, 0), 6, 0.4, Color3.fromRGB(230, 215, 190))
			end
		end
		local r = myRoot()
		if r and not shook and (r.Position - origin):Dot(dir) <= dist then
			shook = true
			M.Shake(0.6)
			Settings.Play("whoosh", 0.8, 0.8)
		end
		if dist > length then
			conn:Disconnect()
			wave:Destroy()
			wave2:Destroy()
		end
	end)
end

-- Marcadores de abrigo: destacados durante perigo + rótulos nos 3 mais próximos
local shelterLabels = {}
local function setShelterAlert(on: boolean)
	for _, l in shelterLabels do l:Destroy() end
	shelterLabels = {}
	local world = workspace:FindFirstChild("World")
	local shelters = world and world:FindFirstChild("Shelters")
	if not shelters then return end
	local markers = {}
	for _, d in shelters:GetChildren() do
		if d:GetAttribute("ShelterMarker") then
			d.Transparency = on and 0.35 or 0.72
			table.insert(markers, d)
		end
	end
	if not on then return end
	local r = myRoot()
	if not r then return end
	table.sort(markers, function(a, b)
		return (a.Position - r.Position).Magnitude < (b.Position - r.Position).Magnitude
	end)
	for i = 1, math.min(3, #markers) do
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromOffset(120, 44)
		bb.StudsOffset = Vector3.new(0, 8, 0)
		bb.AlwaysOnTop = true
		bb.MaxDistance = 400
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundColor3 = Color3.fromRGB(30, 150, 145)
		t.BackgroundTransparency = 0.15
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.TextColor3 = Color3.new(1, 1, 1)
		t.Text = "SHELTER"
		Instance.new("UICorner", t).CornerRadius = UDim.new(0.4, 0)
		t.Parent = bb
		bb.Adornee = markers[i]
		bb.Parent = fxFolder
		table.insert(shelterLabels, bb)
	end
end

local HANDLERS = {}
HANDLERS.CrystalHit = function(d)
	M.Burst(d.Position, TURQ, 6, 6)
	Settings.Play("mine", 1.1 + math.random() * 0.2, 0.5, d.Position)
end
HANDLERS.CrystalBreak = function(d)
	local c = d.Kind == "Dream" and TURQ or Color3.fromRGB(215, 140, 255)
	M.Burst(d.Position, c, 14, 12)
	M.Ring(d.Position - Vector3.new(0, 2.5, 0), c, 16, 0.6)
	Settings.Play("ping", d.Kind == "Dream" and 1.3 or 0.9, 0.6, d.Position)
end
HANDLERS.CrystalRespawn = function(d)
	M.Burst(d.Position, TURQ, 4, 4)
end
HANDLERS.GroundPulse = function(d)
	M.Ring(d.Position - Vector3.new(0, 3, 0), Color3.fromRGB(150, 110, 230), d.Big and 90 or 40, d.Big and 1.6 or 1, 0.5)
	local r = myRoot()
	if r and (r.Position - d.Position).Magnitude < 60 then
		M.Shake(d.Big and 0.35 or 0.12)
		Settings.Play("thud", 0.35, 0.8)
	end
end
HANDLERS.Tremor = function(d)
	M.Shake(d.Strength or 0.5)
	Settings.Play("thud", 0.25, 1)
	local r = myRoot()
	if r then M.Ring(r.Position - Vector3.new(0, 3, 0), Color3.fromRGB(180, 140, 240), 60, 1.4, 0.6) end
end
HANDLERS.Snore = function()
	for _, n in nostrils() do puff(n.Position + Vector3.new(0, 0, 4), 5, 2) end
end
HANDLERS.Reveal = function(d)
	Settings.Play("thud", 0.2, 1)
	M.Shake(0.4)
	if d.UserId == player.UserId then
		-- o chão pulsa sob o jogador antes do olho abrir
		local r = myRoot()
		if r then
			for i = 0, 2 do
				task.delay(i * 0.35, function() M.Ring(r.Position - Vector3.new(0, 3, 0), Color3.fromRGB(170, 130, 240), 50 + i * 25, 1.2, 0.4) end)
			end
		end
		task.delay(0.6, glance)
	end
end
HANDLERS.SneezeWarn = function(d)
	setShelterAlert(true)
	for _, n in nostrils() do
		local a0 = Instance.new("Attachment")
		local holder = temp(Vector3.one, CFrame.new(n.Position + Vector3.new(0, 0, 30)), Color3.new(1, 1, 1))
		holder.Transparency = 1
		a0.Parent = holder
		local pe = Instance.new("ParticleEmitter")
		pe.Rate = Settings.Values.ReduceFX and 8 or 25
		pe.Lifetime = NumberRange.new(0.8)
		pe.Speed = NumberRange.new(35)
		pe.SpreadAngle = Vector2.new(40, 40)
		pe.EmissionDirection = Enum.NormalId.Back
		pe.Color = ColorSequence.new(Color3.fromRGB(220, 250, 255))
		pe.Size = NumberSequence.new(1.2, 0.2)
		pe.Parent = a0
		task.delay(d.Duration or 5, function() holder:Destroy() end)
	end
	Settings.Play("whoosh", 0.35, 0.7)
end
HANDLERS.SneezeWave = function(d)
	sneezeWave(d)
	task.delay(6, function()
		local ph = Remotes.State():GetAttribute("Phase")
		setShelterAlert(ph == "Warning" or ph == "Dusk")
	end)
end
HANDLERS.SneezeItch = function()
	for _, n in nostrils() do puff(n.Position, 2.5, 0.8) end
	Settings.Play("whoosh", 1.4, 0.4)
end
HANDLERS.Awaken = function()
	-- despertar: pulsos saindo da cabeça e das patas, tremor moderado
	local so = headPart("SneezeOrigin")
	if so then
		for i = 0, 2 do
			task.delay(i * 0.45, function() M.Ring(Vector3.new(so.Position.X, 8, so.Position.Z), Color3.fromRGB(170, 130, 240), 420, 2.2, 0.45) end)
		end
	end
	local world = workspace:FindFirstChild("World")
	local creature = world and world:FindFirstChild("Creature")
	local body = creature and creature:FindFirstChild("Body")
	if body then
		for _, leg in body:GetChildren() do
			local pw = leg:FindFirstChild("Paw")
			if pw then M.Ring(pw.Position, Color3.fromRGB(230, 245, 255), 90, 1.5, 0.3) end
		end
	end
	M.Shake(0.7)
	Settings.Play("thud", 0.22, 1)
	task.delay(0.5, function() Settings.Play("thud", 0.18, 1) end)
end
local itchMarks = {}
-- zona de perigo atual (lida pela UI para avisar "VOCÊ ESTÁ NO CÍRCULO")
M.Itch = nil :: { spots: { Vector3 }, radius: number, untilT: number }?
HANDLERS.ItchWarn = function(d)
	for _, m in itchMarks do m:Destroy() end
	itchMarks = {}
	M.Itch = { spots = d.Spots or {}, radius = d.Radius, untilT = os.clock() + (d.Duration or 3.5) + 0.5 }
	for _, s in d.Spots or {} do
		-- disco no chão + coluna translúcida: visível mesmo com relevo irregular ou câmera baixa
		local ring = temp(Vector3.new(0.3, d.Radius * 2, d.Radius * 2), CFrame.new(s + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 80, 80), Enum.Material.Neon, Enum.PartType.Cylinder)
		ring.Transparency = 0.55
		local tw = TweenService:Create(ring, TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.2 })
		tw:Play()
		table.insert(itchMarks, ring)
		local col = temp(Vector3.new(14, d.Radius * 2, d.Radius * 2), CFrame.new(s + Vector3.new(0, 6, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 70, 70), Enum.Material.ForceField, Enum.PartType.Cylinder)
		col.Transparency = 0.15
		table.insert(itchMarks, col)
	end
	Settings.Play("ping", 0.5, 0.5)
end
HANDLERS.ItchShake = function(d)
	for _, m in itchMarks do m:Destroy() end
	itchMarks = {}
	M.Itch = nil
	local r = myRoot()
	for _, s in d.Spots or {} do
		M.Ring(s, Color3.fromRGB(255, 140, 110), d.Radius * 2.6, 0.6, 0.3)
		M.Burst(s + Vector3.new(0, 1, 0), Color3.fromRGB(150, 230, 120), 8, 10)
		puff(s, 5, 0.5, Color3.fromRGB(230, 215, 190))
		if r and (r.Position - s).Magnitude < 40 then M.Shake(0.5) end
	end
	Settings.Play("thud", 0.4, 0.9)
end
HANDLERS.HeartSoothe = function(d)
	M.Ring(d.Position - Vector3.new(0, 9, 0), Color3.fromRGB(255, 130, 180), 60, 1.6)
	M.Burst(d.Position, Color3.fromRGB(255, 160, 200), 10, 10)
	Settings.Play("ping", 0.8, 0.6, d.Position)
end
HANDLERS.CourageUp = function()
	local r = myRoot()
	if r then
		M.Ring(r.Position - Vector3.new(0, 3, 0), Color3.fromRGB(255, 120, 140), 18, 0.8, 0.3)
		M.Burst(r.Position, Color3.fromRGB(255, 140, 160), 8, 6)
	end
	Settings.Play("ping", 1.6, 0.5)
end
HANDLERS.BellRing = function(d)
	M.Ring(d.Position - Vector3.new(0, 7, 0), TURQ, 70, 1.4)
	M.Burst(d.Position, Color3.fromRGB(255, 220, 120), 8, 8)
	Settings.Play("ping", 0.6, 0.8, d.Position)
	task.delay(0.25, function() Settings.Play("ping", 0.75, 0.6, d.Position) end)
end
HANDLERS.DrumBoom = function(d)
	M.Ring(d.Position - Vector3.new(0, 2, 0), Color3.fromRGB(255, 140, 60), 90, 1.2)
	Settings.Play("thud", 0.3, 1, d.Position)
	local r = myRoot()
	if r and (r.Position - d.Position).Magnitude < 120 then M.Shake(0.45) end
end
HANDLERS.CalmWave = function()
	local so = headPart("SneezeOrigin")
	if so then M.Ring(so.Position - Vector3.new(0, 30, 0), TURQ, 200, 2.5, 0.5) end
end
HANDLERS.Roar = function()
	M.Shake(0.8)
	Settings.Play("thud", 0.2, 1)
	local so = headPart("SneezeOrigin")
	if so then M.Ring(so.Position - Vector3.new(0, 30, 0), Color3.fromRGB(255, 110, 90), 220, 1.8, 0.4) end
end
HANDLERS.RockBlink = function(d)
	local m = d.Model
	if not m then return end
	for _, e in m:GetChildren() do
		if e:IsA("BasePart") and e:GetAttribute("RockEye") then
			local s = e.Size
			local tw = TweenService:Create(e, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, true), { Size = Vector3.new(s.X, 1.2, s.Z) })
			tw:Play()
		end
	end
end
HANDLERS.Whisper = function(d)
	M.Burst(d.Position + Vector3.new(0, 20, 0), Color3.fromRGB(200, 150, 255), 12, 14)
end

function M.Start()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "ClientFX"
	fxFolder.Parent = workspace
	Remotes.Get("FX").OnClientEvent:Connect(function(kind, data)
		local h = HANDLERS[kind]
		if h then
			local ok, err = pcall(h, data or {})
			if not ok then warn("[FX] " .. tostring(kind) .. ": " .. tostring(err)) end
		end
	end)
	-- empurrão do espirro (o servidor decidiu que acertou ESTE jogador)
	Remotes.Get("SneezeHit").OnClientEvent:Connect(function(dir: Vector3, strength: number)
		if typeof(dir) ~= "Vector3" or type(strength) ~= "number" then return end
		local ch = player.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		local r = myRoot()
		if not hum or not r then return end
		strength = math.clamp(strength, 0, 2)
		hum.PlatformStand = true
		r.AssemblyLinearVelocity = dir.Unit * 65 * strength + Vector3.new(0, 40 * strength, 0)
		r.AssemblyAngularVelocity = Vector3.new(math.random(-6, 6), math.random(-6, 6), math.random(-6, 6))
		M.Shake(1)
		puff(r.Position, 4, 0.6)
		task.delay(1.3, function()
			if hum.Parent then
				hum.PlatformStand = false
				hum:ChangeState(Enum.HumanoidStateType.GettingUp)
			end
		end)
	end)
	Remotes.State():GetAttributeChangedSignal("Phase"):Connect(function()
		local ph = Remotes.State():GetAttribute("Phase")
		setShelterAlert(ph == "Warning" or ph == "Dusk")
	end)
	-- tremor de câmera aplicado depois do módulo de câmera
	RunService:BindToRenderStep("TMIA_Shake", Enum.RenderPriority.Camera.Value + 1, function(dt)
		if shake > 0.001 and not glancing then
			local t = os.clock() * 30
			local a = shake * 0.035
			camera.CFrame = camera.CFrame * CFrame.Angles(math.noise(t, 1) * a, math.noise(t, 2) * a, math.noise(t, 3) * a * 0.5)
			shake = math.max(0, shake - dt * 1.2)
		else
			shake = 0
		end
	end)
end

return M
