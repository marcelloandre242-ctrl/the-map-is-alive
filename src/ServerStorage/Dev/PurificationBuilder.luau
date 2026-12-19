--!nonstrict
-- PurificationBuilder (DEV, modo Edit): monta os SETORES de purificação das 4 ilhas (Diretiva 7.0).
-- Por setor: 1 Santuário de Purificação (tag PurifyShrine), 1 ninho de Corrupção (tag CorruptionNest; na Scar
-- reaproveita os 3 ninhos existentes), props corrompidos 3D (tag IslandCorruptProp) e flores curadas escondidas
-- (tag IslandHealedProp). Ninhos ganham a malha 3D CorruptNest (corpo primitivo vira colisão invisível).
-- Idempotente: Clear() remove só o que este builder criou (pasta World.Purification + malhas NestMesh).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Islands = require(ReplicatedStorage.Shared.IslandDefinitions:Clone())

local M = {}
local rng = Random.new(77)

-- âncoras dos setores (XZ). Scar usa os ninhos existentes.
M.Anchors = {
	Forest = { Vector2.new(440, -60), Vector2.new(390, 40), Vector2.new(470, 120) },
	Highlands = { Vector2.new(175, 510), Vector2.new(230, 470), Vector2.new(220, 555) },
	Ruins = { Vector2.new(-380, 0), Vector2.new(-470, 30), Vector2.new(-400, 140) },
}

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include

local function groundAt(x: number, z: number): (Vector3?, Vector3?)
	params.FilterDescendantsInstances = { workspace.Terrain }
	local r = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -700, 0), params)
	if not r then return nil end
	return r.Position, r.Normal
end

local function part(parent, size, cf, color, mat, shape)
	local p = Instance.new("Part")
	p.Size, p.CFrame, p.Color, p.Material = size, cf, color, mat or Enum.Material.SmoothPlastic
	p.Anchored, p.CanQuery, p.CanTouch = true, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if shape then p.Shape = shape end
	p.Parent = parent
	return p
end

local function asset(name: string): MeshPart?
	return ReplicatedStorage.Assets3D:FindFirstChild(name)
end

local function shrine(parent: Instance, pos: Vector3, island: string, sector: number, color: Color3): Model
	local m = Instance.new("Model")
	m.Name = "PurificationShrine_" .. island .. sector
	local base = part(m, Vector3.new(1.4, 8, 8), CFrame.new(pos + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(120, 118, 130), Enum.Material.Slate, Enum.PartType.Cylinder)
	base.Name = "Base"
	base.CanCollide = true
	m.PrimaryPart = base
	local ring = part(m, Vector3.new(0.35, 8.5, 8.5), CFrame.new(pos + Vector3.new(0, 0.55, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(170, 70, 240), Enum.Material.Neon, Enum.PartType.Cylinder)
	ring.Name = "Ring"
	ring.CanCollide = false
	for k = 1, 4 do
		local a = k * math.pi / 2 + math.pi / 4
		local pil = part(m, Vector3.new(1.1, 3.2 + (k % 2) * 0.8, 1.1), CFrame.new(pos + Vector3.new(math.cos(a) * 3.1, 2.6, math.sin(a) * 3.1)) * CFrame.Angles(0, a, math.rad(4)), Color3.fromRGB(100, 98, 112), Enum.Material.Slate)
		pil.Name = "Pillar"
		pil.CanCollide = true
		local cap = part(m, Vector3.new(0.6, 0.6, 0.6), pil.CFrame * CFrame.new(0, pil.Size.Y / 2 + 0.2, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)), Color3.fromRGB(170, 70, 240), Enum.Material.Neon)
		cap.Name = "Rune"
		cap.CanCollide = false
	end
	local crystal = part(m, Vector3.new(1.5, 3.4, 1.5), CFrame.new(pos + Vector3.new(0, 3.4, 0)) * CFrame.Angles(0, math.rad(45), 0), Color3.fromRGB(120, 50, 170), Enum.Material.Glass)
	crystal.Name = "Crystal"
	crystal.CanCollide = false
	crystal.Transparency = 0.15
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(170, 70, 240)
	light.Range = 12
	light.Brightness = 0.6
	light.Parent = crystal
	local tag = part(m, Vector3.new(1, 1, 1), CFrame.new(pos + Vector3.new(0, 7, 0)), Color3.new(1, 1, 1))
	tag.Name = "LabelAnchor"
	tag.Transparency = 1
	tag.CanCollide = false
	m:SetAttribute("Island", island)
	m:SetAttribute("Sector", sector)
	m:SetAttribute("Active", false)
	m:SetAttribute("IslandColor", color)
	CollectionService:AddTag(m, "PurifyShrine")
	m.Parent = parent
	return m
end

local function nestMesh(nest: Model)
	local old = nest:FindFirstChild("NestMesh")
	if old then old:Destroy() end
	local src = asset("CorruptNest")
	local body = nest:FindFirstChild("Body")
	if not (src and body) then return end
	local ground = body.Position - Vector3.new(0, body.Size.Y / 2, 0)
	local mesh = src:Clone()
	mesh.Name = "NestMesh"
	mesh.Size = Vector3.new(6.2, 11, 6.2)
	mesh.CFrame = CFrame.new(ground + Vector3.new(0, 5.2, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
	mesh.Anchored, mesh.CanCollide, mesh.CanQuery, mesh.CanTouch = true, false, false, false
	mesh:SetAttribute("BaseT", 0)
	mesh.Parent = nest
	-- o corpo/tentáculos primitivos ficam como colisão invisível (BaseT=1 => setVisible nunca os mostra)
	for _, d in nest:GetChildren() do
		if d:IsA("BasePart") and (d.Name == "Body" or d.Name == "Tendril") then
			d.Transparency = 1
			d:SetAttribute("BaseT", 1)
		end
	end
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(200, 80, 255)
	light.Range = 16
	light.Brightness = 1.2
	light.Parent = mesh
end

local function corruptProps(parent: Instance, center: Vector3, island: string, sector: number)
	local made = 0
	for k = 1, 4 do
		local a = rng:NextNumber(0, 6.28)
		local d = rng:NextNumber(10, 26)
		local pos, normal = groundAt(center.X + math.cos(a) * d, center.Z + math.sin(a) * d)
		if pos then
			local name = (k == 4) and "CorruptRoots" or "CorruptCrystal"
			local src = asset(name)
			if src then
				local c = src:Clone()
				local s = (k == 4) and rng:NextNumber(2.6, 3.4) or rng:NextNumber(1.3, 2.2)
				c.Size = src.Size * s
				c.CFrame = CFrame.new(pos + Vector3.new(0, c.Size.Y * 0.42, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
				c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch = true, false, false, false
				c:SetAttribute("Island", island)
				c:SetAttribute("Sector", sector)
				c:SetAttribute("BaseT", 0)
				CollectionService:AddTag(c, "IslandCorruptProp")
				c.Parent = parent
				made += 1
			end
		end
	end
	-- pântano roxo no chão (some ao purificar)
	local pos = groundAt(center.X, center.Z)
	if pos then
		local pool = part(parent, Vector3.new(0.3, 22, 22), CFrame.new(pos + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(80, 30, 110), Enum.Material.Neon, Enum.PartType.Cylinder)
		pool.Name = "CorruptGround"
		pool.Transparency = 0.55
		pool.CanCollide = false
		pool.CastShadow = false
		pool:SetAttribute("Island", island)
		pool:SetAttribute("Sector", sector)
		pool:SetAttribute("BaseT", 0.55)
		CollectionService:AddTag(pool, "IslandCorruptProp")
	end
	return made
end

local FLOWER_COLORS = { Color3.fromRGB(255, 120, 180), Color3.fromRGB(255, 220, 90), Color3.fromRGB(140, 200, 255), Color3.fromRGB(255, 255, 255) }
local function healedProps(parent: Instance, center: Vector3, island: string, sector: number)
	for k = 1, 8 do
		local a = rng:NextNumber(0, 6.28)
		local d = rng:NextNumber(5, 22)
		local pos = groundAt(center.X + math.cos(a) * d, center.Z + math.sin(a) * d)
		if pos then
			local stem = part(parent, Vector3.new(0.25, 1.4, 0.25), CFrame.new(pos + Vector3.new(0, 0.7, 0)), Color3.fromRGB(70, 160, 70), Enum.Material.Grass)
			stem.Name = "HealedStem"
			stem.CanCollide = false
			local bloom = part(parent, Vector3.new(0.9, 0.5, 0.9), CFrame.new(pos + Vector3.new(0, 1.5, 0)), FLOWER_COLORS[(k % #FLOWER_COLORS) + 1], Enum.Material.SmoothPlastic, Enum.PartType.Ball)
			bloom.Name = "HealedBloom"
			bloom.CanCollide = false
			for _, p in { stem, bloom } do
				p:SetAttribute("Island", island)
				p:SetAttribute("Sector", sector)
				p:SetAttribute("BaseT", 0)
				p.Transparency = 1
				p.CastShadow = false
				CollectionService:AddTag(p, "IslandHealedProp")
			end
		end
	end
end

function M.Clear()
	local f = workspace.World:FindFirstChild("Purification")
	if f then f:Destroy() end
	for _, n in CollectionService:GetTagged("CorruptionNest") do
		local mesh = n:FindFirstChild("NestMesh")
		if mesh then mesh:Destroy() end
	end
end

function M.Build(): string
	M.Clear()
	local root = Instance.new("Folder")
	root.Name = "Purification"
	root.Parent = workspace.World
	local template = workspace.World.Expansion.Scar.Nests:FindFirstChild("CorruptionNest_1")
	local spawnTemplate = workspace.World.Expansion.Scar:FindFirstChild("EnemySpawn")
	local stats = { shrines = 0, nests = 0, props = 0 }
	for _, isl in Islands.List do
		local f = Instance.new("Folder")
		f.Name = isl.Id
		f.Parent = root
		local anchors = {}
		if isl.Id == "Scar" then
			for i, n in { "CorruptionNest_1", "CorruptionNest_2", "CorruptionNest_3" } do
				local nest = workspace.World.Expansion.Scar.Nests:FindFirstChild(n)
				if nest then
					nest:SetAttribute("Island", "Scar")
					nest:SetAttribute("Sector", i)
					local p = nest:GetPivot().Position
					anchors[i] = Vector2.new(p.X, p.Z)
				end
			end
		else
			anchors = M.Anchors[isl.Id]
		end
		for i, a in anchors do
			local npos = groundAt(a.X, a.Y)
			if npos then
				-- santuário a 18 studs do ninho, na direção do centro da ilha
				local toC = Vector3.new(isl.Center.X - a.X, 0, isl.Center.Z - a.Y)
				toC = toC.Magnitude > 1 and toC.Unit or Vector3.new(1, 0, 0)
				local sp = groundAt(a.X + toC.X * 18, a.Y + toC.Z * 18) or npos
				shrine(f, sp, isl.Id, i, isl.Color)
				stats.shrines += 1
				if isl.Id ~= "Scar" and template then
					local nest = template:Clone()
					nest.Name = "CorruptionNest_" .. isl.Id .. i
					nest:SetAttribute("NestId", isl.Id .. i)
					nest:SetAttribute("Island", isl.Id)
					nest:SetAttribute("Sector", i)
					local body = nest:FindFirstChild("Body")
					local off = body and (nest:GetPivot().Position.Y - (body.Position.Y - body.Size.Y / 2)) or 0
					nest:PivotTo(CFrame.new(npos + Vector3.new(0, off, 0)))
					nest.Parent = f
					stats.nests += 1
					if spawnTemplate then
						local s = spawnTemplate:Clone()
						local spPos = groundAt(a.X - toC.X * 14, a.Y - toC.Z * 14) or npos
						s.CFrame = CFrame.new(spPos + Vector3.new(0, 1, 0))
						s:SetAttribute("Region", isl.Name)
						s.Parent = f
					end
				end
				stats.props += corruptProps(f, npos, isl.Id, i)
				healedProps(f, sp, isl.Id, i)
			end
		end
	end
	-- infecção espalhada pela ilha: cada prop pertence ao setor mais próximo (some quando ele é purificado)
	for _, isl in Islands.List do
		local f = root:FindFirstChild(isl.Id)
		local shrines = {}
		for _, s in f:GetChildren() do
			if CollectionService:HasTag(s, "PurifyShrine") then table.insert(shrines, s) end
		end
		for _ = 1, 12 do
			local a = rng:NextNumber(0, 6.28)
			local d = rng:NextNumber(20, isl.Radius * 0.75)
			local x, z = isl.Center.X + math.cos(a) * d, isl.Center.Z + math.sin(a) * d
			local pos = groundAt(x, z)
			if pos and pos.Y > 2 then
				local best, bd = 1, math.huge
				for _, s in shrines do
					local dd = (s:GetPivot().Position - pos).Magnitude
					if dd < bd then best, bd = s:GetAttribute("Sector"), dd end
				end
				local name = rng:NextNumber() < 0.35 and "CorruptRoots" or "CorruptCrystal"
				local src = asset(name)
				if src then
					local c = src:Clone()
					c.Size = src.Size * (name == "CorruptRoots" and rng:NextNumber(2.4, 3.6) or rng:NextNumber(1.2, 2.4))
					c.CFrame = CFrame.new(pos + Vector3.new(0, c.Size.Y * 0.42, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
					c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch = true, false, false, false
					c:SetAttribute("Island", isl.Id)
					c:SetAttribute("Sector", best)
					c:SetAttribute("BaseT", 0)
					CollectionService:AddTag(c, "IslandCorruptProp")
					c.Parent = f
					stats.props += 1
				end
			end
		end
	end
	for _, n in CollectionService:GetTagged("CorruptionNest") do nestMesh(n) end
	return string.format("shrines=%d newNests=%d props=%d nests(total)=%d", stats.shrines, stats.nests, stats.props, #CollectionService:GetTagged("CorruptionNest"))
end

return M
