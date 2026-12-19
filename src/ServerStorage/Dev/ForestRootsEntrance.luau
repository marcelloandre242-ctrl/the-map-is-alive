--!nonstrict
-- Dev.ForestRootsEntrance (Diretriz 8.0): MOVE a entrada existente da Infected Roots (mesmo modelo, mesmas tags/atributos)
-- da Fenda da Corrupted Scar para o coração da INFECTED FOREST e monta a "Hollow Root" (árvore oca infectada) em volta.
-- A masmorra (Workspace.Dungeons.InfectedRoots) NÃO é tocada. Idempotente. Uso: require(x:Clone()).Build()
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local M = {}

M.SPOT = Vector2.new(470, 20) -- XZ: livre, plano, centro da floresta (entre os 3 santuários)
M.FACE = Vector3.new(-1, 0, 0) -- frente do portal olha para oeste (trilha que vem da vila)

local PURPLE = Color3.fromRGB(150, 70, 220)
local BARK = Color3.fromRGB(70, 48, 62)

local function ground(x: number, z: number): number
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { workspace.Terrain }
	local r = workspace:Raycast(Vector3.new(x, 250, z), Vector3.new(0, -500, 0), rp)
	return r and r.Position.Y or 12
end

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		if k ~= "Parent" then p[k] = v end
	end
	p.Parent = props.Parent
	return p
end

local function mesh(name: string, cf: CFrame, height: number, parent: Instance)
	local src = ReplicatedStorage:FindFirstChild("Assets3D") and ReplicatedStorage.Assets3D:FindFirstChild(name)
	if not src then return nil end
	local m = src:Clone()
	local mp = m:IsA("MeshPart") and m or m:FindFirstChildWhichIsA("MeshPart", true)
	if mp then
		local k = height / math.max(mp.Size.Y, 0.1)
		mp.Size *= k
		mp.Anchored = true
		mp.CanCollide = false
		mp.CFrame = cf * CFrame.new(0, mp.Size.Y / 2, 0)
	end
	for _, t in CollectionService:GetTags(m) do CollectionService:RemoveTag(m, t) end
	m.Parent = parent
	return m
end

function M.Build()
	local east = workspace.World.Expansion:FindFirstChild("East")
	assert(east, "Expansion.East não existe")
	local entrance
	for _, e in CollectionService:GetTagged("DungeonEntrance") do
		if e:GetAttribute("DungeonId") == "InfectedRoots" and e:IsDescendantOf(workspace) then entrance = e end
	end
	assert(entrance and entrance.PrimaryPart, "Entrance_InfectedRoots não encontrada")
	local gy = ground(M.SPOT.X, M.SPOT.Y)
	local base = CFrame.lookAt(Vector3.new(M.SPOT.X, gy, M.SPOT.Y), Vector3.new(M.SPOT.X, gy, M.SPOT.Y) + M.FACE)
	-- portal (PrimaryPart, 10 de altura) com a base no chão; a frente do portal = -Z local (riftPos usa CFrame*(0,0,-7))
	local portalH = entrance.PrimaryPart.Size.Y
	entrance:PivotTo(base * CFrame.new(0, portalH / 2 + 0.3, 0))
	entrance.Parent = east
	entrance:SetAttribute("MovedFrom", "Scar (Diretriz 8.0)")
	entrance:SetAttribute("Island", "Forest")
	local sign = entrance:FindFirstChild("Sign")
	if sign then
		for _, d in sign:GetDescendants() do
			if d:IsA("TextLabel") then d.Text = "INFECTED ROOTS" end
		end
	end

	-- decoração: árvore oca infectada
	local old = east:FindFirstChild("HollowRoot")
	if old then old:Destroy() end
	local f = Instance.new("Model")
	f.Name = "HollowRoot"
	f:SetAttribute("Island", "Forest")
	-- tronco gigante oco atrás/ao redor do portal (meia-casca de 5 placas inclinadas)
	for i = -2, 2 do
		local a = math.rad(i * 34)
		local off = CFrame.Angles(0, a, 0) * CFrame.new(0, 0, 7.5)
		part({ Name = "Trunk", Size = Vector3.new(7.5, 26, 3), Color = BARK, Material = Enum.Material.Wood,
			CFrame = base * off * CFrame.new(0, 12, 0) * CFrame.Angles(math.rad(-6), 0, 0), Parent = f })
	end
	-- arco de raiz sobre o portal
	part({ Name = "RootArch", Shape = Enum.PartType.Cylinder, Size = Vector3.new(17, 3.2, 3.2), Color = BARK, Material = Enum.Material.Wood,
		CFrame = base * CFrame.new(0, 13.2, 0.6), Parent = f })
	-- copa morta/roxa
	part({ Name = "Canopy", Shape = Enum.PartType.Ball, Size = Vector3.new(30, 30, 30), Color = Color3.fromRGB(88, 52, 120), Material = Enum.Material.Grass,
		CFrame = base * CFrame.new(0, 31, 6), CastShadow = true, Parent = f })
	part({ Name = "Canopy", Shape = Enum.PartType.Ball, Size = Vector3.new(20, 20, 20), Color = Color3.fromRGB(110, 60, 150), Material = Enum.Material.Grass,
		CFrame = base * CFrame.new(9, 26, 2), Parent = f })
	part({ Name = "Canopy", Shape = Enum.PartType.Ball, Size = Vector3.new(18, 18, 18), Color = Color3.fromRGB(100, 55, 140), Material = Enum.Material.Grass,
		CFrame = base * CFrame.new(-10, 25, 3), Parent = f })
	-- chão escuro (bolsa de esporos) na frente da entrada
	part({ Name = "SporeGround", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 20, 20), Color = Color3.fromRGB(60, 35, 75), Material = Enum.Material.Mud,
		CFrame = base * CFrame.new(0, 0.1, -6) * CFrame.Angles(0, 0, math.rad(90)), CanCollide = false, Parent = f })
	-- brilho interno (RiftGlow: a CorruptionService acalma após o ForestCore)
	local glow = part({ Name = "RootGlow", Size = Vector3.new(9, 11, 0.4), Color = PURPLE, Material = Enum.Material.Neon, Transparency = 0.45,
		CFrame = base * CFrame.new(0, 5.8, 1.2), CanCollide = false, CastShadow = false, Parent = f })
	glow:SetAttribute("RiftGlow", true)
	glow:SetAttribute("HealFlag", "ForestCore")
	local l = Instance.new("PointLight")
	l.Color = PURPLE
	l.Range = 22
	l.Brightness = 1.6
	l.Parent = glow
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(190, 120, 255))
	pe.LightEmission = 0.8
	pe.Size = NumberSequence.new(0.6, 0)
	pe.Lifetime = NumberRange.new(2, 3.5)
	pe.Rate = 6
	pe.Speed = NumberRange.new(1.5, 3)
	pe.SpreadAngle = Vector2.new(60, 60)
	pe.Parent = glow
	-- raízes e cristais 3D já existentes (Assets3D, mesmos assets do projeto)
	local roots = {
		{ CFrame.new(-8, 0, -1) * CFrame.Angles(0, math.rad(40), 0), 10 },
		{ CFrame.new(8, 0, -1) * CFrame.Angles(0, math.rad(-130), 0), 10 },
		{ CFrame.new(-12, 0, -8) * CFrame.Angles(0, math.rad(80), 0), 7 },
		{ CFrame.new(12, 0, -8) * CFrame.Angles(0, math.rad(-60), 0), 7 },
		{ CFrame.new(0, 0, 9) * CFrame.Angles(0, math.rad(10), 0), 12 },
	}
	for _, r in roots do mesh("CorruptRoots", base * r[1], r[2], f) end
	mesh("CorruptCrystal", base * CFrame.new(-6, 0, -12) * CFrame.Angles(0, 0.7, 0), 4, f)
	mesh("CorruptCrystal", base * CFrame.new(6.5, 0, -13) * CFrame.Angles(0, -0.4, 0), 3.2, f)
	-- placa de direção
	local post = part({ Name = "WarnPost", Size = Vector3.new(0.6, 6, 0.6), Color = BARK, Material = Enum.Material.Wood, CFrame = base * CFrame.new(-8, 3, -16), Parent = f })
	local board = part({ Name = "WarnBoard", Size = Vector3.new(6, 2.2, 0.3), Color = Color3.fromRGB(120, 90, 60), Material = Enum.Material.Wood,
		CFrame = base * CFrame.new(-8, 5.4, -16), Parent = f })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.PixelsPerStud = 40
	sg.Parent = board
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(230, 200, 255)
	t.Text = "INFECTED ROOTS\nDANGER - SPORE MATRIARCH"
	t.Parent = sg
	local _ = post
	f.Parent = east
	return string.format("entrada movida para (%.0f, %.1f, %.0f); HollowRoot %d peças", M.SPOT.X, gy, M.SPOT.Y, #f:GetDescendants())
end

return M
