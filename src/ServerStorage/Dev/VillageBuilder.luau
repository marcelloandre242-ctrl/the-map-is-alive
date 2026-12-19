--!strict
-- VillageBuilder (EDIT-TIME): vila orgânica. Casas variadas (tamanho, andares, telhado, cores, rotação), fundação de
-- pedra até o chão (nada flutua), enxaimel, janelas com profundidade e venezianas, porta com batente e degrau,
-- chaminé com fumaça, varanda/floreiras, lanterna (NightLight) e interior simples (porta aberta, mesa, cama).
-- Áreas: mercado (barracas), ferraria (forja acesa, bigorna), armazém, horta, poço, varal, caixotes/barris.
-- As casas antigas (House1..6) vão para ServerStorage._Arquivado.Fase5_OldVillageHouses (não são apagadas).
-- Uso: require(ServerStorage.Dev.VillageBuilder:Clone()).Build()
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local M = {}
local V = Vector3.new
local CF = CFrame.new
local ANG = CFrame.Angles
local rad = math.rad
local rgb = Color3.fromRGB
local MAT = Enum.Material

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { workspace.Terrain }
local function gy(x: number, z: number): number
	local h = workspace:Raycast(V(x, 300, z), V(0, -600, 0), rp)
	return h and h.Position.Y or 12
end

-- encontra um ponto livre perto de (x,z): nada de recurso, árvore, HeadArea, cristal ou outra construção no raio
local placed: { BasePart } = {}
local function blocking(p: BasePart): boolean
	local w = workspace:FindFirstChild("World")
	if not w then return false end
	local surv, head, vil = w:FindFirstChild("Survival"), w:FindFirstChild("HeadArea"), w:FindFirstChild("Village")
	if surv and p:IsDescendantOf(surv) then return true end
	if head and p:IsDescendantOf(head) then return true end
	if vil and p:IsDescendantOf(vil) then
		local par = p.Parent
		return par ~= nil and (par.Name == "Tree" or par.Name == "DreamCrystal" or par:IsA("Model") and par.Parent ~= nil and par.Parent.Name == "VilaNova" or p.Name == "GuideNPC" or par.Name == "GuideNPC" or p.Name == "CalmBell" or p.Name == "ToolTable" or p.Name == "SurviveBoard" or p.Name == "VillageSpawn")
	end
	return false
end
local function freeSpot(x: number, z: number, r: number): (number, number)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = { workspace.Terrain }
	for ring = 0, 8 do
		local steps = ring == 0 and 1 or ring * 6
		for k = 0, steps - 1 do
			local a = k / steps * math.pi * 2
			local px, pz = x + math.cos(a) * ring * 4, z + math.sin(a) * ring * 4
			local y = gy(px, pz)
			local ok = true
			for _, p in workspace:GetPartBoundsInBox(CF(px, y + 8, pz), V(r * 2, 16, r * 2), op) do
				if blocking(p) then ok = false break end
			end
			if ok then return px, pz end
		end
	end
	warn("[VillageBuilder] sem espaço livre perto de", x, z)
	return x, z
end

local function P(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, opt: { [string]: any }?): BasePart
	local o = opt or {}
	local p: BasePart = o.wedge and Instance.new("WedgePart") or Instance.new("Part")
	if o.shape and p:IsA("Part") then p.Shape = o.shape end
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CanCollide = o.collide ~= false
	p.CanQuery = o.collide ~= false
	p.CanTouch = false
	p.CastShadow = o.shadow ~= false
	p.Transparency = o.t or 0
	p.Parent = parent
	return p
end

local function smoke(part: BasePart)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(rgb(220, 220, 220))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 4) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(3, 5)
	e.Speed = NumberRange.new(2, 4)
	e.Rate = 3
	e.SpreadAngle = Vector2.new(10, 10)
	e.Acceleration = V(0.6, 0.4, 0)
	e.Parent = part
end

local function lantern(parent: Instance, cf: CFrame)
	P(parent, "LanternArm", V(0.2, 0.2, 1.2), cf * CF(0, 0.6, -0.6), rgb(40, 34, 30), MAT.Metal, { collide = false })
	local l = P(parent, "Lantern", V(0.7, 0.9, 0.7), cf * CF(0, 0.15, -1.1), rgb(255, 205, 120), MAT.Neon, { collide = false, shadow = false })
	local pl = Instance.new("PointLight")
	pl.Color, pl.Range, pl.Brightness, pl.Shadows = rgb(255, 200, 120), 18, 1.4, false
	pl.Parent = l
	CollectionService:AddTag(l, "NightLight")
end

----------------------------------------------------------------------------- casa
type HouseSpec = { name: string, x: number, z: number, yaw: number, w: number, d: number, floors: number, wall: Color3, roof: Color3, roofMat: Enum.Material, porch: boolean?, chimney: number? }

local STONE = rgb(146, 140, 132)
local TIMBER = rgb(92, 62, 42)
local GLASS = rgb(255, 228, 160)

local function window(m: Instance, base: CFrame, w: number, h: number)
	-- moldura saliente + vidro recuado + peitoril + venezianas
	P(m, "WinFrame", V(w + 0.5, h + 0.5, 0.3), base * CF(0, 0, -0.15), TIMBER, MAT.Wood)
	P(m, "WinGlass", V(w, h, 0.1), base * CF(0, 0, 0.15), GLASS, MAT.Glass, { t = 0.35, collide = false })
	P(m, "WinCross", V(0.18, h, 0.15), base * CF(0, 0, -0.1), TIMBER, MAT.Wood, { collide = false })
	P(m, "WinSill", V(w + 0.9, 0.25, 0.7), base * CF(0, -h / 2 - 0.15, -0.35), STONE, MAT.Slate)
	for _, s in { -1, 1 } do
		P(m, "Shutter", V(w * 0.5, h + 0.2, 0.15), base * CF(s * (w * 0.75 + 0.25), 0, -0.35), rgb(70, 110, 80), MAT.WoodPlanks, { collide = false })
	end
end

local function house(parent: Instance, s: HouseSpec, rng: Random): Model
	local m = Instance.new("Model")
	m.Name = s.name
	local yaw = rad(s.yaw)
	s.x, s.z = freeSpot(s.x, s.z, math.max(s.w, s.d) / 2 + (s.porch and 3 or 1.5))
	-- chão: maior altura sob a planta (fundação desce até o ponto mais baixo => sem vãos)
	local hi, lo = -1e9, 1e9
	for dx = -1, 1 do for dz = -1, 1 do
		local p = CF(s.x, 0, s.z) * ANG(0, yaw, 0) * CF(dx * s.w / 2, 0, dz * s.d / 2)
		local h = gy(p.X, p.Z)
		hi, lo = math.max(hi, h), math.min(lo, h)
	end end
	local floorY = hi + 1.2
	local base = CF(s.x, floorY, s.z) * ANG(0, yaw, 0) -- frente = -Z (porta)
	local fh = floorY - lo + 2
	P(m, "Foundation", V(s.w + 1, fh, s.d + 1), base * CF(0, -fh / 2, 0), STONE, MAT.Cobblestone)
	P(m, "Floor", V(s.w, 0.4, s.d), base * CF(0, 0.2, 0), rgb(150, 110, 74), MAT.WoodPlanks)
	local H = 9 * s.floors
	local t = 0.8
	-- paredes (frente com vão de porta)
	local doorW, doorH = 3.6, 6.6
	local sideW = (s.w - doorW) / 2
	P(m, "WallFrontL", V(sideW, H, t), base * CF(-(doorW / 2 + sideW / 2), H / 2 + 0.4, -s.d / 2 + t / 2), s.wall, MAT.Plaster)
	P(m, "WallFrontR", V(sideW, H, t), base * CF(doorW / 2 + sideW / 2, H / 2 + 0.4, -s.d / 2 + t / 2), s.wall, MAT.Plaster)
	P(m, "WallFrontTop", V(doorW, H - doorH, t), base * CF(0, doorH + (H - doorH) / 2 + 0.4, -s.d / 2 + t / 2), s.wall, MAT.Plaster)
	P(m, "WallBack", V(s.w, H, t), base * CF(0, H / 2 + 0.4, s.d / 2 - t / 2), s.wall, MAT.Plaster)
	P(m, "WallL", V(t, H, s.d), base * CF(-s.w / 2 + t / 2, H / 2 + 0.4, 0), s.wall, MAT.Plaster)
	P(m, "WallR", V(t, H, s.d), base * CF(s.w / 2 - t / 2, H / 2 + 0.4, 0), s.wall, MAT.Plaster)
	-- enxaimel: cantos, cinta entre andares, diagonais
	for _, cx in { -1, 1 } do for _, cz in { -1, 1 } do
		P(m, "Post", V(0.9, H + 0.4, 0.9), base * CF(cx * (s.w / 2), H / 2 + 0.4, cz * (s.d / 2)), TIMBER, MAT.Wood)
	end end
	for f = 1, s.floors do
		local y = 9 * f + 0.4
		P(m, "BeltF", V(s.w + 0.3, 0.6, 0.3), base * CF(0, y, -s.d / 2 - 0.05), TIMBER, MAT.Wood)
		P(m, "BeltB", V(s.w + 0.3, 0.6, 0.3), base * CF(0, y, s.d / 2 + 0.05), TIMBER, MAT.Wood)
	end
	for _, side in { -1, 1 } do
		P(m, "Brace", V(0.4, math.sqrt(s.d ^ 2 + 64) * 0.5, 0.3), base * CF(side * (s.w / 2 + 0.05), 4.6, 0) * ANG(rad(side * 40), 0, 0) * ANG(0, rad(90), 0), TIMBER, MAT.Wood, { collide = false })
	end
	-- porta (entreaberta), batente, degrau, lanterna
	P(m, "DoorFrame", V(doorW + 0.8, 0.6, 0.6), base * CF(0, doorH + 0.7, -s.d / 2 - 0.1), TIMBER, MAT.Wood)
	P(m, "Door", V(doorW * 0.9, doorH - 0.2, 0.3), base * CF(-doorW / 2 + 0.2, doorH / 2 + 0.4, -s.d / 2 + 0.6) * ANG(0, rad(-70), 0) * CF(doorW * 0.45, 0, 0), rgb(120, 72, 44), MAT.WoodPlanks)
	P(m, "Step", V(doorW + 1.5, 0.9, 1.6), base * CF(0, -0.05, -s.d / 2 - 1.2), STONE, MAT.Slate)
	lantern(m, base * CF(doorW / 2 + 1.1, doorH - 0.6, -s.d / 2 - 0.05))
	-- janelas
	for f = 1, s.floors do
		local y = 9 * (f - 1) + 4.8
		if f > 1 or sideW > 4 then
			for _, sx in { -1, 1 } do
				if f > 1 or true then window(m, base * CF(sx * (doorW / 2 + sideW / 2), y, -s.d / 2 - 0.05), 2.2, 2.6) end
			end
		end
		window(m, base * CF(-s.w / 2 - 0.05, y, 0) * ANG(0, rad(90), 0), 2.2, 2.6)
		window(m, base * CF(s.w / 2 + 0.05, y, 0) * ANG(0, rad(-90), 0), 2.2, 2.6)
	end
	-- floreiras sob as janelas do térreo da frente
	for _, sx in { -1, 1 } do
		local fb = base * CF(sx * (doorW / 2 + sideW / 2), 2.9, -s.d / 2 - 0.55)
		P(m, "FlowerBox", V(2.6, 0.6, 0.7), fb, TIMBER, MAT.Wood, { collide = false })
		for k = -1, 1 do
			local col = ({ rgb(240, 90, 110), rgb(255, 210, 80), rgb(170, 110, 240) })[(k + 2 + (s.floors)) % 3 + 1]
			P(m, "Flower", V(0.55, 0.55, 0.55), fb * CF(k * 0.8, 0.5, 0), col, MAT.SmoothPlastic, { collide = false, shape = Enum.PartType.Ball, shadow = false })
		end
	end
	-- telhado de duas águas (beiral) + oitões
	local roofY = H + 0.4
	local pitch = rad(rng:NextNumber(32, 42))
	local half = (s.w / 2 + 1.2)
	local slope = half / math.cos(pitch)
	local rise = half * math.tan(pitch)
	for _, sx in { -1, 1 } do
		P(m, "Roof", V(slope + 0.4, 0.7, s.d + 2.4), base * CF(sx * half / 2, roofY + rise / 2 + 0.35, 0) * ANG(0, 0, sx * -pitch), s.roof, s.roofMat)
	end
	P(m, "Ridge", V(1, 0.9, s.d + 2.6), base * CF(0, roofY + rise + 0.5, 0), s.roof:Lerp(rgb(40, 30, 30), 0.3), s.roofMat)
	for _, sz in { -1, 1 } do
		for _, sx in { -1, 1 } do
			P(m, "Gable", V(t, rise, s.w / 2), base * CF(sx * s.w / 4, roofY + rise / 2, sz * (s.d / 2 - t / 2)) * ANG(0, rad(-sx * 90), 0), s.wall, MAT.Plaster, { wedge = true }) -- WedgePart: lado alto em +Z local
		end
	end
	-- chaminé de pedra com fumaça
	local cx = (s.chimney or 1) * (s.w / 2 - 2)
	local ch = P(m, "Chimney", V(2, rise + 4, 2), base * CF(cx, roofY + (rise + 4) / 2, s.d / 4), STONE, MAT.Brick)
	smoke(P(m, "ChimneyTop", V(2.4, 0.5, 2.4), ch.CFrame * CF(0, ch.Size.Y / 2 + 0.25, 0), rgb(110, 104, 98), MAT.Slate))
	-- varanda coberta (algumas casas)
	if s.porch then
		P(m, "PorchFloor", V(s.w * 0.7, 0.4, 3.6), base * CF(0, 0.2, -s.d / 2 - 1.8), rgb(150, 110, 74), MAT.WoodPlanks)
		for _, sx in { -1, 1 } do P(m, "PorchPost", V(0.6, 6.4, 0.6), base * CF(sx * s.w * 0.33, 3.4, -s.d / 2 - 3.3), TIMBER, MAT.Wood) end
		P(m, "PorchRoof", V(s.w * 0.78, 0.5, 4.4), base * CF(0, 7.0, -s.d / 2 - 1.9) * ANG(rad(-14), 0, 0), s.roof, s.roofMat)
		P(m, "Bench", V(3, 0.4, 1), base * CF(s.w * 0.22, 1.4, -s.d / 2 - 2.6), TIMBER, MAT.Wood)
	end
	-- interior simples (porta aberta)
	P(m, "Table", V(3, 0.3, 2), base * CF(-s.w / 4, 2.6, s.d / 6), rgb(140, 98, 60), MAT.Wood)
	P(m, "TableLeg", V(0.4, 2.2, 0.4), base * CF(-s.w / 4, 1.5, s.d / 6), TIMBER, MAT.Wood)
	P(m, "Bed", V(3, 1.2, 5.5), base * CF(s.w / 2 - 2.4, 1.0, s.d / 2 - 3.6), rgb(200, 80, 80), MAT.Fabric)
	local hearth = P(m, "Hearth", V(1.6, 0.5, 1.6), base * CF(cx, 0.65, s.d / 2 - 1.6), rgb(255, 140, 60), MAT.Neon, { collide = false, shadow = false })
	local hl = Instance.new("PointLight")
	hl.Color, hl.Range, hl.Brightness, hl.Shadows = rgb(255, 150, 70), 12, 1.2, false
	hl.Parent = hearth
	m.PrimaryPart = m:FindFirstChild("Foundation") :: BasePart
	m.Parent = parent
	return m
end

----------------------------------------------------------------------------- áreas da vila
local function stall(parent: Instance, x: number, z: number, yaw: number, cloth: Color3, goods: Color3)
	local m = Instance.new("Model")
	m.Name = "MarketStall"
	x, z = freeSpot(x, z, 4.5)
	local b = CF(x, gy(x, z), z) * ANG(0, rad(yaw), 0)
	P(m, "Counter", V(7, 3, 2.4), b * CF(0, 1.5, 0), rgb(130, 90, 58), MAT.WoodPlanks)
	for _, sx in { -1, 1 } do for _, sz in { -1, 1 } do P(m, "Pole", V(0.4, 7.5, 0.4), b * CF(sx * 3.4, 3.75, sz * 1.6 + 0.6), rgb(100, 70, 46), MAT.Wood) end end
	P(m, "Awning", V(8, 0.3, 5), b * CF(0, 7.4, 0.6) * ANG(rad(-12), 0, 0), cloth, MAT.Fabric)
	for k = -2, 2 do
		P(m, "Goods", V(0.9, 0.9, 0.9), b * CF(k * 1.3, 3.45, 0), k % 2 == 0 and goods or rgb(240, 200, 90), MAT.SmoothPlastic, { shape = Enum.PartType.Ball, collide = false })
	end
	m.Parent = parent
end

local function crates(parent: Instance, x: number, z: number, rng: Random)
	local y = gy(x, z)
	for k = 1, 3 do
		local s = rng:NextNumber(1.6, 2.4)
		if k % 2 == 1 then
			P(parent, "Crate", V(s, s, s), CF(x + rng:NextNumber(-1.5, 1.5), y + s / 2 + (k == 3 and 2 or 0), z + rng:NextNumber(-1.5, 1.5)) * ANG(0, rng:NextNumber() * 3, 0), rgb(150, 108, 66), MAT.WoodPlanks)
		else
			P(parent, "Barrel", V(s * 1.2, s, s), CF(x + rng:NextNumber(-2, 2), y + s * 0.6, z + rng:NextNumber(-2, 2)) * ANG(0, 0, rad(90)), rgb(120, 80, 50), MAT.Wood, { shape = Enum.PartType.Cylinder })
		end
	end
end

local function forge(parent: Instance, x: number, z: number, yaw: number)
	local m = Instance.new("Model")
	m.Name = "Ferraria"
	x, z = freeSpot(x, z, 8)
	local b = CF(x, gy(x, z), z) * ANG(0, rad(yaw), 0)
	P(m, "Floor", V(14, 1, 10), b * CF(0, 0.3, 0), STONE, MAT.Slate)
	for _, sx in { -1, 1 } do for _, sz in { -1, 1 } do P(m, "Post", V(0.8, 8, 0.8), b * CF(sx * 6.4, 4.5, sz * 4.4), TIMBER, MAT.Wood) end end
	P(m, "Roof", V(15.5, 0.6, 11.5), b * CF(0, 8.8, 0) * ANG(rad(-8), 0, 0), rgb(120, 70, 50), MAT.ClayRoofTiles)
	local f = P(m, "Forge", V(4, 3, 3), b * CF(-3.5, 2.3, 2.5), rgb(90, 84, 80), MAT.Brick)
	local coals = P(m, "Coals", V(3, 0.4, 2), f.CFrame * CF(0, 1.6, 0), rgb(255, 110, 40), MAT.Neon, { collide = false, shadow = false })
	local pl = Instance.new("PointLight")
	pl.Color, pl.Range, pl.Brightness, pl.Shadows = rgb(255, 120, 50), 16, 2, false
	pl.Parent = coals
	smoke(P(m, "ForgeChimney", V(1.6, 7, 1.6), f.CFrame * CF(0, 5, 0.6), rgb(80, 76, 72), MAT.Brick))
	P(m, "AnvilBase", V(1.2, 1.6, 1.2), b * CF(2, 1.6, 0), rgb(110, 80, 52), MAT.Wood)
	P(m, "Anvil", V(2.4, 0.8, 1), b * CF(2, 2.8, 0), rgb(60, 60, 66), MAT.Metal)
	P(m, "Sign", V(5, 1.4, 0.3), b * CF(0, 7.2, -5.2), rgb(150, 110, 70), MAT.WoodPlanks)
	m.Parent = parent
	return m
end

local function well(parent: Instance, x: number, z: number)
	local m = Instance.new("Model")
	m.Name = "Poco"
	x, z = freeSpot(x, z, 4)
	local y = gy(x, z)
	P(m, "Ring", V(3, 6, 6), CF(x, y + 1.5, z) * ANG(0, 0, rad(90)), STONE, MAT.Cobblestone, { shape = Enum.PartType.Cylinder })
	P(m, "Water", V(0.2, 4.6, 4.6), CF(x, y + 2.8, z) * ANG(0, 0, rad(90)), rgb(60, 120, 170), MAT.Glass, { shape = Enum.PartType.Cylinder, collide = false, t = 0.2 })
	for _, s in { -1, 1 } do P(m, "Post", V(0.5, 5, 0.5), CF(x + s * 2.6, y + 4.5, z), TIMBER, MAT.Wood) end
	P(m, "Roof", V(7, 0.4, 3.5), CF(x, y + 7.2, z) * ANG(rad(20), 0, 0), rgb(150, 70, 50), MAT.ClayRoofTiles)
	P(m, "Crank", V(5.6, 0.4, 0.4), CF(x, y + 5.2, z), TIMBER, MAT.Wood)
	m.Parent = parent
end

local function garden(parent: Instance, x: number, z: number, rng: Random)
	local m = Instance.new("Model")
	m.Name = "Horta"
	x, z = freeSpot(x, z + 4.5, 6.5)
	z -= 4.5
	for row = 0, 3 do
		local rz = z + row * 3
		local y = gy(x, rz)
		P(m, "Bed", V(10, 0.6, 2), CF(x, y + 0.2, rz), rgb(96, 66, 44), MAT.Ground)
		for k = -2, 2 do
			local col = ({ rgb(90, 170, 70), rgb(120, 190, 80), rgb(230, 120, 60) })[(row + k + 3) % 3 + 1]
			P(m, "Crop", V(0.9, rng:NextNumber(0.8, 1.4), 0.9), CF(x + k * 2, y + 1.1, rz), col, MAT.Grass, { collide = false, shape = Enum.PartType.Ball })
		end
	end
	m.Parent = parent
end

local function laundry(parent: Instance, a: Vector3, b: Vector3)
	local m = Instance.new("Model")
	m.Name = "Varal"
	local ya, yb = gy(a.X, a.Z), gy(b.X, b.Z)
	local pa, pb = V(a.X, ya + 5.5, a.Z), V(b.X, yb + 5.5, b.Z)
	P(m, "PostA", V(0.4, 6, 0.4), CF(a.X, ya + 3, a.Z), TIMBER, MAT.Wood)
	P(m, "PostB", V(0.4, 6, 0.4), CF(b.X, yb + 3, b.Z), TIMBER, MAT.Wood)
	P(m, "Line", V(0.08, 0.08, (pb - pa).Magnitude), CFrame.lookAt((pa + pb) / 2, pb), rgb(220, 220, 210), MAT.Fabric, { collide = false })
	local cols = { rgb(220, 90, 90), rgb(90, 150, 220), rgb(240, 220, 120), rgb(240, 240, 240) }
	for k = 1, 4 do
		local p = pa:Lerp(pb, k / 5)
		local cloth = P(m, "Cloth", V(1.6, 2, 0.08), CFrame.lookAt(p - V(0, 1, 0), p - V(0, 1, 0) + (pb - pa).Unit:Cross(V(0, 1, 0))), cols[k], MAT.Fabric, { collide = false })
		CollectionService:AddTag(cloth, "WindBanner")
	end
	m.Parent = parent
end

----------------------------------------------------------------------------- montagem
local HOUSES: { HouseSpec } = {
	{ name = "Casa_Musgo", x = -50, z = 60, yaw = 35, w = 16, d = 12, floors = 2, wall = rgb(238, 226, 196), roof = rgb(150, 66, 50), roofMat = MAT.ClayRoofTiles, porch = true, chimney = -1 },
	{ name = "Casa_Pedreira", x = -62, z = 106, yaw = 88, w = 13, d = 11, floors = 1, wall = rgb(224, 210, 180), roof = rgb(84, 98, 124), roofMat = MAT.Slate, chimney = 1 },
	{ name = "Casa_Lago", x = -50, z = 162, yaw = 150, w = 11, d = 10, floors = 1, wall = rgb(230, 214, 172), roof = rgb(96, 120, 70), roofMat = MAT.RoofShingles, porch = true, chimney = 1 },
	{ name = "Casa_Colina", x = 42, z = 50, yaw = -30, w = 13, d = 11, floors = 1, wall = rgb(214, 196, 166), roof = rgb(150, 66, 50), roofMat = MAT.ClayRoofTiles, chimney = -1 },
	{ name = "Casa_Mercador", x = 71, z = 99, yaw = -95, w = 17, d = 13, floors = 2, wall = rgb(244, 232, 206), roof = rgb(120, 60, 70), roofMat = MAT.RoofShingles, porch = true, chimney = 1 },
	{ name = "Casa_Pequena", x = 34, z = 156, yaw = -160, w = 10, d = 9, floors = 1, wall = rgb(236, 220, 188), roof = rgb(84, 98, 124), roofMat = MAT.Slate, chimney = -1 },
}

function M.Build(): string
	local village = workspace.World:FindFirstChild("Village")
	if not village then return "sem Village" end
	if village:FindFirstChild("VilaNova") then return "já construída" end
	-- arquiva as casas antigas
	local arch = ServerStorage:FindFirstChild("_Arquivado") or Instance.new("Folder")
	arch.Name = "_Arquivado"
	arch.Parent = ServerStorage
	local old = arch:FindFirstChild("Fase5_OldVillageHouses") or Instance.new("Folder")
	old.Name = "Fase5_OldVillageHouses"
	old.Parent = arch
	local moved = 0
	for i = 1, 6 do
		local h = village:FindFirstChild("House" .. i)
		if h then
			for _, d in h:GetDescendants() do
				for _, tg in CollectionService:GetTags(d) do CollectionService:RemoveTag(d, tg) end
			end
			h.Parent = old
			moved += 1
		end
	end
	local root = Instance.new("Folder")
	root.Name = "VilaNova"
	root.Parent = village
	local rng = Random.new(1955)
	for _, s in HOUSES do house(root, s, rng) task.wait() end
	stall(root, 39, 80, -70, rgb(200, 70, 70), rgb(120, 200, 90))
	stall(root, 43, 96, -100, rgb(70, 120, 200), rgb(240, 150, 60))
	stall(root, 33, 66, -40, rgb(230, 190, 70), rgb(200, 90, 200))
	forge(root, -42, 38, 20)
	well(root, -34, 124)
	garden(root, -80, 130, rng)
	laundry(root, V(-52, 0, 124), V(-46, 0, 136))
	crates(root, 22, 64, rng)
	crates(root, -20, 50, rng)
	crates(root, 48, 94, rng)
	crates(root, -48, 82, rng)
	-- armazém: casa grande sem andar, porta larga
	house(root, { name = "Armazem", x = 80, z = 156, yaw = -120, w = 15, d = 12, floors = 1, wall = rgb(150, 112, 76), roof = rgb(110, 84, 60), roofMat = MAT.WoodPlanks, chimney = 1 }, rng)
	local parts = 0
	for _, d in root:GetDescendants() do if d:IsA("BasePart") then parts += 1 end end
	return string.format("vila nova: 7 construções + mercado, ferraria, poço, horta, varal, caixotes | %d peças | casas antigas arquivadas=%d", parts, moved)
end

return M
