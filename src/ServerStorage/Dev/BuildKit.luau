--!nonstrict
-- BuildKit: helpers usados pelos construtores do mapa (somente em modo Edit / desenvolvimento).
-- O mundo gerado fica salvo no place; nada disso roda em runtime.
local Kit = {}

Kit.C = {
	grass = Color3.fromRGB(120, 205, 95), mint = Color3.fromRGB(150, 230, 180),
	leaf1 = Color3.fromRGB(95, 185, 85), leaf2 = Color3.fromRGB(135, 215, 115), leaf3 = Color3.fromRGB(80, 170, 120), leaf4 = Color3.fromRGB(110, 210, 170),
	rock = Color3.fromRGB(178, 163, 202), rockDark = Color3.fromRGB(132, 118, 165), rockLight = Color3.fromRGB(205, 192, 222),
	beige = Color3.fromRGB(226, 206, 172), sand = Color3.fromRGB(240, 226, 178),
	wood = Color3.fromRGB(156, 108, 76), woodDark = Color3.fromRGB(112, 76, 56),
	turq = Color3.fromRGB(70, 228, 215), petrol = Color3.fromRGB(38, 112, 132), purple = Color3.fromRGB(145, 92, 210),
	orange = Color3.fromRGB(255, 160, 60), softRed = Color3.fromRGB(235, 92, 104), white = Color3.fromRGB(250, 248, 240),
	dark = Color3.fromRGB(40, 28, 58), cream = Color3.fromRGB(250, 240, 220), pink = Color3.fromRGB(246, 206, 200), paleBlue = Color3.fromRGB(205, 226, 246),
	roofTeal = Color3.fromRGB(62, 162, 160), roofCoral = Color3.fromRGB(235, 122, 100), roofLav = Color3.fromRGB(150, 120, 205), roofMustard = Color3.fromRGB(232, 182, 82),
	gold = Color3.fromRGB(255, 205, 90), lamp = Color3.fromRGB(255, 222, 150),
}

local SMOOTH = Enum.SurfaceType.Smooth

function Kit.folder(parent: Instance, name: string): Folder
	local f = parent:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
	end
	return f
end

function Kit.model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- Cria uma Part ancorada com padrões estilizados.
function Kit.part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	if shape then p.Shape = shape end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = SMOOTH
	p.BottomSurface = SMOOTH
	p.CanTouch = false
	if size.Magnitude < 6 then p.CastShadow = false end
	p.Parent = parent
	return p
end

function Kit.block(parent, name, size, cf, color, material)
	return Kit.part(parent, name, size, cf, color, material)
end

-- Esfera real (colisão esférica)
function Kit.ball(parent, name, diameter: number, pos: Vector3, color, material)
	return Kit.part(parent, name, Vector3.new(diameter, diameter, diameter), CFrame.new(pos), color, material, Enum.PartType.Ball)
end

-- Elipsoide visual (SpecialMesh Sphere). Colisão de caixa -> por padrão sem colisão.
function Kit.ellipsoid(parent, name, size: Vector3, cf: CFrame, color, material, collide: boolean?)
	local p = Kit.part(parent, name, size, cf, color, material)
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = p
	p.CanCollide = collide == true
	if not collide then p.CanQuery = false end
	return p
end

-- Cilindro vertical (eixo Y)
function Kit.cylUp(parent, name, height: number, diameter: number, pos: Vector3, color, material)
	return Kit.part(parent, name, Vector3.new(height, diameter, diameter), CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)), color, material, Enum.PartType.Cylinder)
end

function Kit.cyl(parent, name, length: number, diameter: number, cf: CFrame, color, material)
	return Kit.part(parent, name, Vector3.new(length, diameter, diameter), cf, color, material, Enum.PartType.Cylinder)
end

function Kit.wedge(parent, name, size: Vector3, cf: CFrame, color, material)
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = SMOOTH
	p.BottomSurface = SMOOTH
	p.CanTouch = false
	p.Parent = parent
	return p
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { workspace.Terrain }
rayParams.IgnoreWater = true

-- Altura do terreno em (x, z)
function Kit.ground(x: number, z: number): number
	local r = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -800, 0), rayParams)
	if r then return r.Position.Y end
	return 0
end

function Kit.groundPos(x: number, z: number, yOffset: number?): Vector3
	return Vector3.new(x, Kit.ground(x, z) + (yOffset or 0), z)
end

-- Zona invisível (shelters, regiões, gatilhos)
function Kit.zone(parent, name, size: Vector3, cf: CFrame)
	local p = Kit.part(parent, name, size, cf, Color3.new(1, 1, 1))
	p.Transparency = 1
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = false
	return p
end

function Kit.light(parent: Instance, range: number, brightness: number, color: Color3)
	local l = Instance.new("PointLight")
	l.Range = range
	l.Brightness = brightness
	l.Color = color
	l.Shadows = false
	l.Parent = parent
	return l
end

-- Placa com texto (SurfaceGui, sem imagens externas)
function Kit.sign(parent, name, text: string, pos: Vector3, yaw: number, color: Color3?)
	local m = Kit.model(parent, name)
	Kit.cylUp(m, "Post", 7, 0.8, pos + Vector3.new(0, 3.5, 0), Kit.C.woodDark, Enum.Material.Wood)
	local board = Kit.block(m, "Board", Vector3.new(9, 3, 0.6), CFrame.new(pos + Vector3.new(0, 6.2, 0)) * CFrame.Angles(0, yaw, 0), color or Kit.C.wood, Enum.Material.Wood)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local g = Instance.new("SurfaceGui")
		g.Face = face
		g.PixelsPerStud = 40
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.LightInfluence = 0.6
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(1, 1)
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.Text = text
		t.TextColor3 = Kit.C.cream
		local s = Instance.new("UIStroke")
		s.Thickness = 3
		s.Color = Kit.C.woodDark
		s.Parent = t
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0.05, 0)
		pad.PaddingRight = UDim.new(0.05, 0)
		pad.Parent = t
		t.Parent = g
		g.Parent = board
	end
	return m
end

function Kit.clear(parent: Instance, name: string)
	local old = parent:FindFirstChild(name)
	if old then old:Destroy() end
end

return Kit
