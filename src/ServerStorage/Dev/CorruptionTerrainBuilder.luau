--!strict
-- CorruptionTerrainBuilder (EDIT-TIME, ServerStorage.Dev): transforma o SOLO das regiões corrompidas.
-- Para cada setor (ninho/santuário) e coração de ilha:
--   • pinta manchas irregulares no Terrain por nível (Sand=contaminação, Salt=solo corrompido, Pavement=dominado,
--     CrackedLava=coração) — os materiais têm MaterialVariants próprios (MaterialService overrides);
--   • cria geometria orgânica leve: veios luminosos, raízes vivas, fendas com energia, casulos pulsantes, galhos mortos;
--   • cria zonas CorruptionZone (atmosfera/fauna locais) e infecta as árvores próximas (cores originais guardadas).
-- Dados p/ purificação em runtime ficam no Folder do setor (atributo Blobs). Clear() desfaz tudo (terreno incluído).
-- Uso: require(ServerStorage.Dev.CorruptionTerrainBuilder:Clone()).Build()  |  .Build("Forest", 2)  |  .Clear()
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MaterialService = game:GetService("MaterialService")

local M = {}
local T = workspace.Terrain

M.LevelMaterial = { [1] = Enum.Material.Sand, [2] = Enum.Material.Salt, [3] = Enum.Material.Pavement, [4] = Enum.Material.CrackedLava }
local SOURCES = { Enum.Material.Grass, Enum.Material.LeafyGrass, Enum.Material.Ground }
local VARIANTS = { Sand = "TMIA_TaintedGrass", Salt = "TMIA_RotSoil1", Pavement = "TMIA_DominatedGround1" }
local MAT_COLOR = { Sand = Color3.fromRGB(226, 218, 222), Salt = Color3.fromRGB(196, 178, 196), Pavement = Color3.fromRGB(150, 122, 160) }

-- anéis por ilha: { nível, raio, quantidade de manchas, tamanho min, max }
local SECTOR_RINGS = {
	Forest = { { 1, 50, 26, 10, 22 }, { 2, 32, 18, 8, 18 }, { 3, 15, 10, 6, 12 } },
	Highlands = { { 1, 44, 22, 10, 20 }, { 2, 24, 12, 8, 14 } },
	Ruins = { { 1, 48, 24, 10, 22 }, { 2, 30, 16, 8, 16 }, { 3, 14, 8, 6, 12 } },
	Scar = { { 1, 58, 26, 12, 24 }, { 2, 42, 20, 10, 20 }, { 3, 26, 14, 8, 16 }, { 4, 9, 5, 6, 10 } },
}
local HEART_RINGS = {
	Forest = { { 2, 30, 14, 8, 16 }, { 3, 20, 10, 6, 14 }, { 4, 8, 5, 5, 9 } },
	Highlands = { { 2, 26, 12, 8, 16 }, { 3, 12, 6, 6, 10 } },
	Ruins = { { 2, 28, 14, 8, 16 }, { 3, 18, 8, 6, 12 }, { 4, 7, 4, 5, 8 } },
	Scar = { { 3, 40, 18, 10, 18 }, { 4, 16, 9, 6, 12 } },
}

local VEIN = Color3.fromRGB(168, 46, 214)
local VEIN_LIFT = 0.18 -- colisão do Terrain = superfície real (capturas logo após mover a câmera mostram LOD grosso)
local ROOT = Color3.fromRGB(58, 24, 70)
local DARK = Color3.fromRGB(16, 6, 22)
local INFECT_LEAF = { Color3.fromRGB(88, 44, 108), Color3.fromRGB(70, 52, 84), Color3.fromRGB(104, 70, 112) }
local INFECT_TRUNK = Color3.fromRGB(52, 34, 46)

local tparams = RaycastParams.new()
tparams.FilterType = Enum.RaycastFilterType.Include
tparams.FilterDescendantsInstances = { T }

local function groundAt(x: number, z: number, fromY: number?): (number?, Vector3?)
	local hit = workspace:Raycast(Vector3.new(x, (fromY or 300), z), Vector3.new(0, -600, 0), tparams)
	if not hit or hit.Material == Enum.Material.Water then return nil, nil end
	return hit.Position.Y, hit.Normal
end

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CastShadow = false
	for k, v in props do (p :: any)[k] = v end
	p.Parent = parent
	return p
end

local function setupMaterials()
	for base, variant in VARIANTS do
		pcall(function() MaterialService:SetBaseMaterialOverride(Enum.Material[base], variant) end)
		T:SetMaterialColor(Enum.Material[base], MAT_COLOR[base])
	end
	T.Decoration = true -- grama animada SÓ no material Grass saudável (some no solo corrompido e volta na purificação)
end

----------------------------------------------------------------------------- terreno
local function paintRings(rng: Random, center: Vector3, rings, store: { string })
	for _, ring in rings do
		local lvl, r, n, smin, smax = ring[1], ring[2], ring[3], ring[4], ring[5]
		local target = M.LevelMaterial[lvl]
		for _ = 1, n do
			local ang = rng:NextNumber() * math.pi * 2
			local d = math.sqrt(rng:NextNumber()) * r
			local x, z = center.X + math.cos(ang) * d, center.Z + math.sin(ang) * d
			local gy = groundAt(x, z)
			if gy then
				-- manchas menores na borda do anel (contorno irregular)
				local edge = d / r
				local sx = rng:NextNumber(smin, smax) * (1.15 - edge * 0.5)
				local sz = rng:NextNumber(smin, smax) * (1.15 - edge * 0.5)
				local reg = Region3.new(Vector3.new(x - sx / 2, gy - 14, z - sz / 2), Vector3.new(x + sx / 2, gy + 10, z + sz / 2)):ExpandToGrid(4)
				local src = lvl == 1 and SOURCES or { SOURCES[1], SOURCES[2], SOURCES[3], M.LevelMaterial[1], M.LevelMaterial[2], M.LevelMaterial[3] }
				for _, s in src do
					if s ~= target then T:ReplaceMaterial(reg, 4, s, target) end
				end
				table.insert(store, string.format("%d,%d,%d,%d,%d,%d,%d", lvl, math.floor(reg.CFrame.Position.X), math.floor(gy - 14), math.floor(reg.CFrame.Position.Z), math.floor(reg.Size.X), math.floor(reg.Size.Z), 24))
			end
		end
	end
end

----------------------------------------------------------------------------- geometria orgânica
local function vein(rng: Random, folder: Instance, origin: Vector3, ang: number, segs: number, thick: number)
	local pos = origin
	for i = 1, segs do
		ang += rng:NextNumber(-0.6, 0.6)
		local len = rng:NextNumber(2.5, 4.5)
		local nx, nz = pos.X + math.cos(ang) * len, pos.Z + math.sin(ang) * len
		local gy = groundAt(nx, nz, pos.Y + 20)
		if not gy then return end
		local np = Vector3.new(nx, gy + VEIN_LIFT, nz)
		local mid = (pos + np) / 2
		local w = thick * (1 - i / (segs + 2))
		local p = part({ Name = "Vein", Size = Vector3.new(w, 0.2, (np - pos).Magnitude + 0.3), CFrame = CFrame.lookAt(mid, np), Material = Enum.Material.Neon, Color = VEIN, Transparency = 0.3 }, folder)
		CollectionService:AddTag(p, "CorruptVein")
		if i == math.floor(segs / 2) and rng:NextNumber() < 0.7 then
			vein(rng, folder, np, ang + (rng:NextNumber() < 0.5 and -1 or 1) * rng:NextNumber(0.7, 1.2), math.max(2, segs - i - 1), w * 0.8)
		end
		pos = np
	end
end

local function root(rng: Random, folder: Instance, center: Vector3, radius: number)
	-- raiz viva: sai do chão, arqueia e volta (3 segmentos cilíndricos)
	local ang = rng:NextNumber() * math.pi * 2
	local d = rng:NextNumber(3, radius)
	local a = Vector3.new(center.X + math.cos(ang) * d, 0, center.Z + math.sin(ang) * d)
	local dir = Vector3.new(math.cos(ang + rng:NextNumber(-1, 1)), 0, math.sin(ang + rng:NextNumber(-1, 1)))
	local len = rng:NextNumber(5, 10)
	local b = a + dir * len
	local ya, yb = groundAt(a.X, a.Z), groundAt(b.X, b.Z)
	if not ya or not yb then return end
	local h = rng:NextNumber(1.2, 2.6)
	local thick = rng:NextNumber(0.7, 1.3)
	local pts = { Vector3.new(a.X, ya - 0.8, a.Z), (Vector3.new(a.X, ya, a.Z) * 0.62 + Vector3.new(b.X, yb, b.Z) * 0.38) + Vector3.new(0, h, 0), (Vector3.new(a.X, ya, a.Z) * 0.3 + Vector3.new(b.X, yb, b.Z) * 0.7) + Vector3.new(0, h * 0.8, 0), Vector3.new(b.X, yb - 0.8, b.Z) }
	local model = Instance.new("Model")
	model.Name = "LivingRoot"
	for i = 1, 3 do
		local p0, p1 = pts[i], pts[i + 1]
		local t = thick * (i == 2 and 0.85 or 1)
		local seg = part({ Name = "Root", Shape = Enum.PartType.Cylinder, Size = Vector3.new((p1 - p0).Magnitude + t * 0.6, t, t), CFrame = CFrame.lookAt((p0 + p1) / 2, p1) * CFrame.Angles(0, math.rad(90), 0), Material = Enum.Material.Wood, Color = ROOT }, model)
		seg.CastShadow = true
	end
	-- veio luminoso sobre a raiz
	local top = (pts[2] + pts[3]) / 2 + Vector3.new(0, thick * 0.45, 0)
	part({ Name = "RootVein", Size = Vector3.new(0.18, 0.12, (pts[3] - pts[2]).Magnitude), CFrame = CFrame.lookAt(top, pts[3] + Vector3.new(0, thick * 0.45, 0)), Material = Enum.Material.Neon, Color = VEIN }, model)
	CollectionService:AddTag(model, "CorruptRoot")
	model.Parent = folder
end

local function fissure(rng: Random, folder: Instance, center: Vector3, radius: number)
	local ang = rng:NextNumber() * math.pi * 2
	local d = rng:NextNumber(2, radius)
	local x, z = center.X + math.cos(ang) * d, center.Z + math.sin(ang) * d
	local gy, n = groundAt(x, z)
	if not gy then return end
	local len = rng:NextNumber(5, 9)
	local yaw = rng:NextNumber() * math.pi
	local cf = CFrame.new(x, gy, z) * CFrame.Angles(0, yaw, 0)
	local m = Instance.new("Model")
	m.Name = "Fissure"
	part({ Name = "LipL", Size = Vector3.new(0.9, 0.5, len), CFrame = cf * CFrame.new(-0.7, 0.15, 0) * CFrame.Angles(0, 0, math.rad(-18)), Material = Enum.Material.Slate, Color = DARK }, m)
	part({ Name = "LipR", Size = Vector3.new(0.9, 0.5, len * 0.9), CFrame = cf * CFrame.new(0.7, 0.15, 0.3) * CFrame.Angles(0, 0, math.rad(18)), Material = Enum.Material.Slate, Color = DARK }, m)
	local glow = part({ Name = "Energy", Size = Vector3.new(0.45, 0.1, len * 0.85), CFrame = cf * CFrame.new(0, 0.12, 0.1), Material = Enum.Material.Neon, Color = Color3.fromRGB(240, 90, 255) }, m)
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness, l.Shadows = Color3.fromRGB(220, 80, 255), 10, 1.2, false
	l.Parent = glow
	CollectionService:AddTag(m, "CorruptFissure")
	m.Parent = folder
end

local function pod(rng: Random, folder: Instance, center: Vector3, radius: number)
	local ang = rng:NextNumber() * math.pi * 2
	local d = rng:NextNumber(1, radius)
	local x, z = center.X + math.cos(ang) * d, center.Z + math.sin(ang) * d
	local gy = groundAt(x, z)
	if not gy then return end
	local s = rng:NextNumber(1.2, 2.4)
	local m = Instance.new("Model")
	m.Name = "SporePod"
	part({ Name = "Stalk", Size = Vector3.new(s * 0.35, s * 0.9, s * 0.35), CFrame = CFrame.new(x, gy + s * 0.4, z), Material = Enum.Material.Wood, Color = ROOT }, m)
	local bulb = part({ Name = "Bulb", Shape = Enum.PartType.Ball, Size = Vector3.one * s, CFrame = CFrame.new(x, gy + s * 1.05, z), Material = Enum.Material.Neon, Color = Color3.fromRGB(176, 60, 230), Transparency = 0.25 }, m)
	bulb:SetAttribute("BaseSize", s)
	CollectionService:AddTag(m, "CorruptPod")
	m.Parent = folder
end

local function deadTwigs(rng: Random, folder: Instance, center: Vector3, radius: number)
	local ang = rng:NextNumber() * math.pi * 2
	local d = rng:NextNumber(4, radius)
	local x, z = center.X + math.cos(ang) * d, center.Z + math.sin(ang) * d
	local gy = groundAt(x, z)
	if not gy then return end
	local m = Instance.new("Model")
	m.Name = "DeadBrush"
	for i = 1, 3 do
		local h = rng:NextNumber(1, 2.2)
		part({ Name = "Twig", Size = Vector3.new(0.18, h, 0.18), CFrame = CFrame.new(x, gy + h * 0.4, z) * CFrame.Angles(rng:NextNumber(-0.6, 0.6), i * 2.1, rng:NextNumber(-0.6, 0.6)), Material = Enum.Material.Wood, Color = Color3.fromRGB(70, 56, 62) }, m)
	end
	m.Parent = folder
end

local function spores(folder: Instance, center: Vector3, radius: number, lvl: number)
	local gy = groundAt(center.X, center.Z) or center.Y
	local p = part({ Name = "SporeField", Size = Vector3.new(radius * 1.6, 2, radius * 1.6), CFrame = CFrame.new(center.X, gy + 1.5, center.Z), Transparency = 1 }, folder)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Spores"
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(230, 120, 255), Color3.fromRGB(140, 50, 210))
	e.LightEmission, e.LightInfluence = 0.8, 0.2
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.35), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(5, 8)
	e.Speed = NumberRange.new(0.5, 1.5)
	e.Acceleration = Vector3.new(0, 0.6, 0)
	e.SpreadAngle = Vector2.new(25, 25)
	e.Rate = 3 + lvl * 2
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Parent = p
	local mist = Instance.new("ParticleEmitter")
	mist.Name = "GroundMist"
	mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
	mist.Color = ColorSequence.new(Color3.fromRGB(80, 34, 104))
	mist.LightEmission, mist.LightInfluence = 0.1, 0.7
	mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 8), NumberSequenceKeypoint.new(1, 16) })
	mist.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 0.8), NumberSequenceKeypoint.new(1, 1) })
	mist.Lifetime = NumberRange.new(8, 11)
	mist.Speed = NumberRange.new(0.2, 0.6)
	mist.Rate = lvl >= 3 and 2.5 or 1.2
	mist.Shape = Enum.ParticleEmitterShape.Box
	mist.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	mist.Parent = p
end

local function zones(folder: Instance, island: string, sector: number, center: Vector3, rings)
	for _, ring in rings do
		local lvl, r = ring[1], ring[2]
		local z = part({ Name = "Zone_L" .. lvl, Size = Vector3.new(r * 2, 70, r * 2), CFrame = CFrame.new(center), Transparency = 1 }, folder)
		z:SetAttribute("Level", lvl)
		z:SetAttribute("Radius", r * 0.95)
		z:SetAttribute("Island", island)
		z:SetAttribute("Sector", sector)
		CollectionService:AddTag(z, "CorruptionZone")
	end
end

local function infectTrees(island: string, sector: number, center: Vector3, radius: number): number
	local n = 0
	for _, t in CollectionService:GetTagged("InfectedTree") do
		if t:GetAttribute("Island") == island and t:GetAttribute("Sector") == sector then return 0 end
	end
	for _, m in workspace.World:GetDescendants() do
		if m:IsA("Model") and m:GetAttribute("NodeType") == "Tree" and not CollectionService:HasTag(m, "InfectedTree") then
			local p = m:GetPivot().Position
			if Vector3.new(p.X - center.X, 0, p.Z - center.Z).Magnitude <= radius then
				n += 1
				for _, bp in m:GetDescendants() do
					if bp:IsA("BasePart") then
						bp:SetAttribute("HealthyColor", bp.Color)
						if bp.Name:find("Leaves") then
							bp.Color = INFECT_LEAF[(n % #INFECT_LEAF) + 1]
						elseif bp.Name == "Trunk" then
							bp.Color = INFECT_TRUNK
						end
					end
				end
				-- veio no tronco + gavinhas pendentes (somem na purificação)
				local trunk = m:FindFirstChild("Trunk")
				if trunk and trunk:IsA("BasePart") then
					local g = Instance.new("Folder")
					g.Name = "Infection"
					local tcf = trunk.CFrame
					local h = trunk.Size.Y
					part({ Name = "TrunkVein", Size = Vector3.new(0.22, h * 0.8, 0.12), CFrame = tcf * CFrame.new(0, -h * 0.05, -trunk.Size.Z / 2 - 0.02) * CFrame.Angles(0, 0, math.rad(8)), Material = Enum.Material.Neon, Color = VEIN }, g)
					part({ Name = "TrunkVein", Size = Vector3.new(0.18, h * 0.6, 0.12), CFrame = tcf * CFrame.new(trunk.Size.X / 2 + 0.02, -h * 0.15, 0) * CFrame.Angles(0, math.rad(90), math.rad(-10)), Material = Enum.Material.Neon, Color = VEIN }, g)
					local leaves = m:FindFirstChild("Leaves")
					if leaves and leaves:IsA("BasePart") then
						for k = 1, 4 do
							local a = k * math.pi / 2 + 0.4
							local r = leaves.Size.X * 0.42
							local len = 1.5 + (k % 2) * 1.2
							part({ Name = "Tendril", Size = Vector3.new(0.2, len, 0.2), CFrame = leaves.CFrame * CFrame.new(math.cos(a) * r, -leaves.Size.Y * 0.35 - len / 2, math.sin(a) * r), Material = Enum.Material.SmoothPlastic, Color = ROOT }, g)
						end
					end
					g.Parent = m
				end
				m:SetAttribute("Island", island)
				m:SetAttribute("Sector", sector)
				CollectionService:AddTag(m, "InfectedTree")
			end
		end
	end
	return n
end

----------------------------------------------------------------------------- montagem
local function layer(): Folder
	local w = workspace.World
	local f = w:FindFirstChild("CorruptionLayer")
	if not f then
		f = Instance.new("Folder")
		f.Name = "CorruptionLayer"
		f.Parent = w
	end
	return f :: Folder
end

local function buildPatch(island: string, sector: number, center: Vector3, rings): string
	local L = layer()
	local islFolder = L:FindFirstChild(island) or Instance.new("Folder")
	islFolder.Name = island
	islFolder.Parent = L
	local name = sector == 4 and "Heart" or ("S" .. sector)
	if islFolder:FindFirstChild(name) then return island .. "." .. name .. " já existe (Clear antes)" end
	local f = Instance.new("Folder")
	f.Name = name
	f:SetAttribute("Island", island)
	f:SetAttribute("Sector", sector)
	f:SetAttribute("Center", center)
	f:SetAttribute("Stage", "Corrupted")
	local seed = 0
	for i = 1, #island do seed += string.byte(island, i) * i end
	local rng = Random.new(seed * 10 + sector)
	local blobs = {}
	paintRings(rng, center, rings, blobs)
	f:SetAttribute("Blobs", table.concat(blobs, ";"))
	local maxLvl, maxR, lvl2R = 0, 0, 0
	for _, r in rings do
		maxLvl = math.max(maxLvl, r[1])
		maxR = math.max(maxR, r[2])
		if r[1] >= 2 then lvl2R = math.max(lvl2R, r[2]) end
	end
	local geo = Instance.new("Folder")
	geo.Name = "Geometry"
	local nVeins = maxLvl >= 3 and 7 or 5
	for i = 1, nVeins do
		local a = (i / nVeins) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
		local gy = groundAt(center.X, center.Z) or center.Y
		vein(rng, geo, Vector3.new(center.X + math.cos(a) * 2, gy + VEIN_LIFT, center.Z + math.sin(a) * 2), a, maxLvl >= 3 and 8 or 6, 0.6)
	end
	for _ = 1, (maxLvl >= 3 and 6 or 4) do root(rng, geo, center, math.max(10, lvl2R)) end
	if maxLvl >= 3 then for _ = 1, 3 do fissure(rng, geo, center, 14) end end
	if maxLvl >= 3 then for _ = 1, 4 do pod(rng, geo, center, 10) end end
	for _ = 1, 10 do deadTwigs(rng, geo, center, maxR) end
	spores(geo, center, math.max(14, lvl2R), maxLvl)
	geo.Parent = f
	local z = Instance.new("Folder")
	z.Name = "Zones"
	zones(z, island, sector, center, rings)
	z.Parent = f
	f.Parent = islFolder
	local trees = infectTrees(island, sector, center, lvl2R + 10)
	return string.format("%s.%s blobs=%d parts=%d trees=%d", island, name, #blobs, #geo:GetDescendants(), trees)
end

local function sectorCenters(): { { island: string, sector: number, center: Vector3 } }
	local out = {}
	for _, n in CollectionService:GetTagged("CorruptionNest") do
		if n:IsDescendantOf(workspace) then
			local id, sec = n:GetAttribute("Island"), n:GetAttribute("Sector")
			if type(id) == "string" and type(sec) == "number" then
				table.insert(out, { island = id, sector = sec, center = (n :: any):GetPivot().Position })
			end
		end
	end
	return out
end

local HEART_ANCHOR = {
	Forest = { "Expansion", "East", "HollowRoot" },
	Highlands = { "Expansion", "South", "Entrance_CrystalMines" },
	Ruins = { "Expansion", "West", "Entrance_TitanVeins" },
	Scar = { "Expansion", "Scar", "CorruptionRift" },
}
local function heartCenter(island: string): Vector3?
	local path = HEART_ANCHOR[island]
	local cur: Instance? = workspace.World
	for _, n in path do cur = cur and cur:FindFirstChild(n) end
	if not cur then return nil end
	if cur:IsA("Model") then return cur:GetPivot().Position end
	if cur:IsA("BasePart") then return cur.Position end
	return nil
end

-- island/sector opcionais (nil = tudo). sector 4 = coração da ilha.
function M.Build(island: string?, sector: number?): string
	setupMaterials()
	local out = {}
	for _, s in sectorCenters() do
		if (not island or s.island == island) and (not sector or s.sector == sector) and SECTOR_RINGS[s.island] then
			table.insert(out, buildPatch(s.island, s.sector, s.center, SECTOR_RINGS[s.island]))
			task.wait()
		end
	end
	if not sector or sector == 4 then
		for id, rings in HEART_RINGS do
			if not island or island == id then
				local c = heartCenter(id)
				if c then table.insert(out, buildPatch(id, 4, c, rings)) task.wait() end
			end
		end
	end
	return table.concat(out, "\n")
end

-- desfaz: terreno volta a Grass, geometria some, árvores voltam às cores originais
function M.Clear(island: string?, sector: number?): string
	local L = workspace.World:FindFirstChild("CorruptionLayer")
	if not L then return "nada" end
	local n = 0
	for _, isl in L:GetChildren() do
		for _, f in isl:GetChildren() do
			local sec = f:GetAttribute("Sector")
			if (not island or isl.Name == island) and (not sector or sec == sector) then
				for _, b in string.split(f:GetAttribute("Blobs") or "", ";") do
					local v = string.split(b, ",")
					if #v == 7 then
						local x, y, z, sx, sz, h = tonumber(v[2]) :: number, tonumber(v[3]) :: number, tonumber(v[4]) :: number, tonumber(v[5]) :: number, tonumber(v[6]) :: number, tonumber(v[7]) :: number
						local reg = Region3.new(Vector3.new(x - sx / 2, y, z - sz / 2), Vector3.new(x + sx / 2, y + h, z + sz / 2)):ExpandToGrid(4)
						for _, m in M.LevelMaterial do T:ReplaceMaterial(reg, 4, m, Enum.Material.Grass) end
					end
				end
				for _, t in CollectionService:GetTagged("InfectedTree") do
					if t:GetAttribute("Island") == isl.Name and t:GetAttribute("Sector") == sec then
						for _, bp in t:GetDescendants() do
							if bp:IsA("BasePart") and bp:GetAttribute("HealthyColor") then bp.Color = bp:GetAttribute("HealthyColor") bp:SetAttribute("HealthyColor", nil) end
						end
						local inf = t:FindFirstChild("Infection")
						if inf then inf:Destroy() end
						CollectionService:RemoveTag(t, "InfectedTree")
					end
				end
				f:Destroy()
				n += 1
			end
		end
	end
	return "removidos " .. n
end

return M
