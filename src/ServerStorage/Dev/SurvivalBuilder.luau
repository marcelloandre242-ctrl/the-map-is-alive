--!nonstrict
-- SurvivalBuilder (só Edit/Studio): cria Workspace.World.Survival = FortressPlate (placa do casco onde a equipe
-- constrói), Vital Beacon (adormecido, Fase C ativa), nós de recurso (árvores, rochas, fibras) e a pasta Fortress.
-- Uso: require(game.ServerStorage.Dev.SurvivalBuilder:Clone()).Build()   (⚠ recria a pasta Survival)
local CollectionService = game:GetService("CollectionService")

local M = {}

-- posição escolhida por amostragem: campo ao sul da vila, entre a cerca (z 172), a borda do casco (RimSeams, z>222)
-- e a cauda (Tail.Seg1). Expandir exige revisar essas interseções.
M.PlateCenter = Vector3.new(52, 0, 198)
M.PlateSize = Vector3.new(56, 14, 44)
M.PlateTop = 12.5

local function part(parent, name, size, cf, color, mat, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then p.Shape = shape end
	p.Parent = parent
	return p
end

local function tree(parent, pos: Vector3, rng: Random)
	local m = Instance.new("Model")
	m.Name = "Tree"
	local h = rng:NextNumber(8, 11)
	local trunk = part(m, "Trunk", Vector3.new(h, 1.8, 1.8), CFrame.new(pos + Vector3.new(0, h / 2 - 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(122, 84, 54), Enum.Material.Wood, Enum.PartType.Cylinder)
	local g = Color3.fromRGB(70 + rng:NextInteger(-10, 10), 150 + rng:NextInteger(-15, 15), 70)
	part(m, "Leaves", Vector3.new(9, 7, 9) * rng:NextNumber(0.9, 1.15), CFrame.new(pos + Vector3.new(0, h + 1.5, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), g, Enum.Material.Grass, Enum.PartType.Ball).CanCollide = false
	part(m, "Leaves2", Vector3.new(6, 5, 6), CFrame.new(pos + Vector3.new(1.5, h + 4, -1)), g:Lerp(Color3.new(1, 1, 0.6), 0.12), Enum.Material.Grass, Enum.PartType.Ball).CanCollide = false
	m.PrimaryPart = trunk
	m:SetAttribute("NodeType", "Tree")
	CollectionService:AddTag(m, "ResourceNode")
	m.Parent = parent
end

local function rock(parent, pos: Vector3, rng: Random)
	local m = Instance.new("Model")
	m.Name = "Rock"
	local s = rng:NextNumber(0.9, 1.25)
	local c = Color3.fromRGB(128, 128, 138)
	local main = part(m, "Main", Vector3.new(5, 3.6, 4.2) * s, CFrame.new(pos + Vector3.new(0, 1.4 * s, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-12, 12)), rng:NextNumber(0, 6.28), math.rad(rng:NextNumber(-10, 10))), c, Enum.Material.Slate)
	part(m, "Chunk", Vector3.new(2.6, 2.2, 2.4) * s, main.CFrame * CFrame.new(2.2 * s, -0.4, 1.2 * s) * CFrame.Angles(0.4, 0.7, 0.2), c:Lerp(Color3.new(0, 0, 0), 0.12), Enum.Material.Slate)
	m.PrimaryPart = main
	m:SetAttribute("NodeType", "Rock")
	CollectionService:AddTag(m, "ResourceNode")
	m.Parent = parent
end

local function bush(parent, pos: Vector3, rng: Random)
	local m = Instance.new("Model")
	m.Name = "FiberBush"
	local main = part(m, "Main", Vector3.new(3.6, 2.6, 3.6), CFrame.new(pos + Vector3.new(0, 1.1, 0)), Color3.fromRGB(120, 190, 80), Enum.Material.Grass, Enum.PartType.Ball)
	main.CanCollide = false
	local tuft = part(m, "Tuft", Vector3.new(0.6, 3.4, 0.6), CFrame.new(pos + Vector3.new(0.6, 2.4, 0.3)) * CFrame.Angles(0.2, 0, 0.15), Color3.fromRGB(200, 220, 120), Enum.Material.Grass)
	tuft.CanCollide = false
	m.PrimaryPart = main
	m:SetAttribute("NodeType", "Fiber")
	CollectionService:AddTag(m, "ResourceNode")
	m.Parent = parent
end

local function beacon(parent, top: number)
	local m = Instance.new("Model")
	m.Name = "VitalBeacon"
	local c = M.PlateCenter
	local base = part(m, "Base", Vector3.new(7, 2, 7), CFrame.new(c.X, top + 1, c.Z), Color3.fromRGB(96, 100, 92), Enum.Material.Slate)
	part(m, "Ring", Vector3.new(1, 9, 9), CFrame.new(c.X, top + 2.3, c.Z) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(70, 200, 190), Enum.Material.Neon, Enum.PartType.Cylinder).CanCollide = false
	part(m, "Pillar", Vector3.new(2, 12, 2), CFrame.new(c.X, top + 8, c.Z), Color3.fromRGB(110, 114, 104), Enum.Material.Slate)
	local core = part(m, "Core", Vector3.new(3, 4.5, 3), CFrame.new(c.X, top + 16.5, c.Z) * CFrame.Angles(0, math.rad(45), 0), Color3.fromRGB(80, 235, 220), Enum.Material.Neon)
	core.CanCollide = false
	local light = Instance.new("PointLight")
	light.Range = 40
	light.Brightness = 1.6
	light.Color = Color3.fromRGB(110, 240, 225)
	light.Parent = core
	m.PrimaryPart = base
	m:SetAttribute("Level", 1)
	m:SetAttribute("State", "Dormant") -- Fase C: integridade/escudo/melhorias
	CollectionService:AddTag(m, "VitalBeacon")
	m.Parent = parent
end

function M.Build()
	local world = workspace:WaitForChild("World")
	local old = world:FindFirstChild("Survival")
	if old then old:Destroy() end
	local surv = Instance.new("Folder")
	surv.Name = "Survival"

	-- placa do casco (área de construção): topo em PlateTop
	local c, s, top = M.PlateCenter, M.PlateSize, M.PlateTop
	local plate = part(surv, "FortressPlate", s, CFrame.new(c.X, top - s.Y / 2, c.Z), Color3.fromRGB(116, 122, 104), Enum.Material.Slate)
	plate:SetAttribute("BuildArea", true)
	local rimC = Color3.fromRGB(86, 92, 78)
	part(surv, "Rim", Vector3.new(s.X + 4, s.Y + 0.8, 2), CFrame.new(c.X, top - s.Y / 2 + 0.4, c.Z + s.Z / 2 + 1), rimC, Enum.Material.Slate)
	part(surv, "Rim", Vector3.new(s.X + 4, s.Y + 0.8, 2), CFrame.new(c.X, top - s.Y / 2 + 0.4, c.Z - s.Z / 2 - 1), rimC, Enum.Material.Slate)
	part(surv, "Rim", Vector3.new(2, s.Y + 0.8, s.Z), CFrame.new(c.X + s.X / 2 + 1, top - s.Y / 2 + 0.4, c.Z), rimC, Enum.Material.Slate)
	part(surv, "Rim", Vector3.new(2, s.Y + 0.8, s.Z), CFrame.new(c.X - s.X / 2 - 1, top - s.Y / 2 + 0.4, c.Z), rimC, Enum.Material.Slate)
	-- remove terreno acima da placa (morrinhos de grama atravessando o piso)
	workspace.Terrain:FillBlock(CFrame.new(c.X, top + 20, c.Z), Vector3.new(s.X + 2, 40, s.Z + 2), Enum.Material.Air)

	beacon(surv, top)
	local fort = Instance.new("Folder")
	fort.Name = "Fortress"
	fort.Parent = surv
	surv.Parent = world

	-- nós de recurso em anel ao redor da placa (perto o bastante para o 1º abrigo em poucos minutos)
	local nodes = Instance.new("Folder")
	nodes.Name = "ResourceNodes"
	nodes.Parent = surv
	local rng = Random.new(5051)
	local rp = RaycastParams.new()
	local placed = {}
	local function okSpot(pos: Vector3): boolean
		if math.abs(pos.X - c.X) < s.X / 2 + 8 and math.abs(pos.Z - c.Z) < s.Z / 2 + 8 then return false end
		if (Vector2.new(pos.X, pos.Z) - Vector2.new(0, 90)).Magnitude < 48 then return false end -- praça da vila
		if (Vector2.new(pos.X, pos.Z) - Vector2.new(0, 122)).Magnitude < 16 then return false end -- spawn
		for _, q in placed do
			if (q - pos).Magnitude < 9 then return false end
		end
		local near = workspace:GetPartBoundsInRadius(pos + Vector3.new(0, 3, 0), 6)
		return #near == 0
	end
	local QUOTA = { { tree, 26 }, { rock, 18 }, { bush, 22 } }
	local report = {}
	for _, q in QUOTA do
		local fn, want = q[1], q[2]
		local n, tries = 0, 0
		while n < want and tries < 1500 do
			tries += 1
			local a = rng:NextNumber(0, math.pi * 2)
			local d = rng:NextNumber(52, 165)
			local x, z = c.X + math.cos(a) * d, c.Z + math.sin(a) * d * 0.8 - 30
			local hit = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -300, 0), rp)
			if hit and hit.Instance == workspace.Terrain and hit.Normal.Y > 0.85
				and (hit.Material == Enum.Material.Grass or hit.Material == Enum.Material.LeafyGrass or hit.Material == Enum.Material.Ground)
				and okSpot(hit.Position) then
				fn(nodes, hit.Position, rng)
				table.insert(placed, hit.Position)
				n += 1
			end
		end
		table.insert(report, n .. "/" .. want)
	end
	return "Survival built: nodes " .. table.concat(report, ", ")
end

return M
