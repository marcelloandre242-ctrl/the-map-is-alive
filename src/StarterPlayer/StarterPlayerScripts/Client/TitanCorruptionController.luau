--!nonstrict
-- TitanCorruptionController (Diretiva 7.0): mostra a infecção do gigante conforme os Núcleos Vitais recuperados.
-- Peças com tag "TitanCorruption" e atributo CureAt somem (fade + partículas) quando VitalCores >= CureAt.
-- 0 núcleos = muitas fissuras; 4 = corpo purificado. Rachaduras pulsam devagar (mais forte com Corrupção alta).
-- Ao ganhar um núcleo: onda de cura azul no gigante. Só visual (cliente); o estado vem de GameState.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local M = {}
local TAG = "TitanCorruption"

local entries = {} -- part -> { base = transparency, cure = n, crack = bool, cured = bool }
local cores = -1

local function register(p: Instance)
	if not p:IsA("BasePart") or entries[p] then return end
	entries[p] = { base = p.Transparency, cure = p:GetAttribute("CureAt") or 1, crack = p:GetAttribute("CorruptKind") == "Crack", cured = false }
end

local function setCured(p: BasePart, e, cured: boolean, animate: boolean)
	if e.cured == cured then return end
	e.cured = cured
	local goal = cured and 1 or e.base
	if animate then
		TweenService:Create(p, TweenInfo.new(2.5, Enum.EasingStyle.Sine), { Transparency = goal }):Play()
	else
		p.Transparency = goal
	end
	for _, d in p:GetDescendants() do
		if d:IsA("ParticleEmitter") then d.Enabled = not cured
		elseif d:IsA("PointLight") then d.Enabled = not cured end
	end
end

local function healWave()
	local head = workspace:FindFirstChild("World") and workspace.World:FindFirstChild("Creature")
	if not head then return end
	local center = head:GetPivot().Position
	local ring = Instance.new("Part")
	ring.Name = "TitanHealWave"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch, ring.CastShadow = true, false, false, false, false
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(110, 220, 255)
	ring.Transparency = 0.35
	ring.Size = Vector3.new(2, 20, 20)
	ring.CFrame = CFrame.new(center + Vector3.new(0, 10, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace
	TweenService:Create(ring, TweenInfo.new(3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(2, 900, 900), Transparency = 1 }):Play()
	task.delay(3.1, function() ring:Destroy() end)
end

local function apply(animate: boolean)
	for p, e in entries do
		if p.Parent then setCured(p, e, cores >= e.cure, animate) else entries[p] = nil end
	end
end

function M.Start()
	local gs = Remotes.State()
	for _, p in CollectionService:GetTagged(TAG) do register(p) end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(p)
		register(p)
		local e = entries[p]
		if e then setCured(p, e, cores >= e.cure, false) end
	end)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(p) entries[p] = nil end)
	local function refresh(first: boolean)
		local n = gs:GetAttribute("VitalCores") or 0
		if n == cores then return end
		local gained = (not first) and n > cores
		cores = n
		apply(gained)
		if gained then healWave() end
	end
	refresh(true)
	gs:GetAttributeChangedSignal("VitalCores"):Connect(function() refresh(false) end)
	-- pulsação lenta das rachaduras (10 Hz, só as visíveis)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.1 then return end
		acc = 0
		local corr = (gs:GetAttribute("Corruption") or 50) / 100
		local t = os.clock()
		local amp = 0.15 + corr * 0.3
		for p, e in entries do
			if e.crack and not e.cured then
				local ph = math.sin(t * 1.8 + p.Position.X * 0.03 + p.Position.Z * 0.02)
				p.Transparency = math.clamp(e.base + 0.1 + amp * (ph * 0.5 + 0.5), 0, 0.9)
			end
		end
	end)
end

function M.Cores(): number return cores end

return M
