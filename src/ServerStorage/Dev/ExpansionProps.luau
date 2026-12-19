--!nonstrict
-- ExpansionProps (Diretiva 6.0, só Edit): conteúdo das regiões novas — nós de recurso, cristais, ruínas, acampamentos,
-- pontes, placas, zonas de região, POIs, entradas de cavernas (abertas/seladas honestamente) e props da Corrupção.
-- Uso: require(game.ServerStorage.Dev.ExpansionProps:Clone()).Build("East"|"West"|"South"|"Scar"|"Haven")
-- ⚠ recria Workspace.World.Expansion.<Região>.
local CS = game:GetService("CollectionService")
local TerrainMod = require(game:GetService("ServerStorage").Dev.ExpansionTerrain:Clone())

local M = {}
local R, V, CF, A, C3 = math.rad, Vector3.new, CFrame.new, CFrame.Angles, Color3.fromRGB
local MAT = Enum.Material

local function P(parent, name, size, cf, color, mat, shape, collide)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or MAT.SmoothPlastic
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then p.Shape = shape end
	if collide == false then p.CanCollide = false end
	p.Parent = parent
	return p
end

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { workspace.Terrain }
local function ground(x: number, z: number): (Vector3?, Vector3?, Enum.Material?)
	local hit = workspace:Raycast(V(x, 300, z), V(0, -420, 0), rp)
	if not hit then return nil end
	return hit.Position, hit.Normal, hit.Material
end
M.ground = ground

local function free(pos: Vector3, r: number): boolean
	return #workspace:GetPartBoundsInRadius(pos + V(0, 3, 0), r) == 0
end

----------------------------------------------------------------------------- nós de recurso
local function node(parent, kind: string, pos: Vector3, rng: Random)
	local m = Instance.new("Model")
	if kind == "Tree" or kind == "DeadTree" then
		m.Name = "Tree"
		local h = rng:NextNumber(8, 12)
		local dead = kind == "DeadTree"
		local trunk = P(m, "Trunk", V(h, 1.8, 1.8), CF(pos + V(0, h / 2 - 0.5, 0)) * A(0, 0, R(90)), dead and C3(70, 56, 60) or C3(122, 84, 54), MAT.Wood, Enum.PartType.Cylinder)
		if dead then
			P(m, "Branch", V(0.6, 4, 0.6), CF(pos + V(0.9, h - 1, 0)) * A(0, 0, R(-40)), C3(70, 56, 60), MAT.Wood).CanCollide = false
			P(m, "Branch2", V(0.5, 3, 0.5), CF(pos + V(-0.8, h - 2.5, 0.3)) * A(R(20), 0, R(45)), C3(70, 56, 60), MAT.Wood).CanCollide = false
		else
			local g = C3(60 + rng:NextInteger(-10, 10), 140 + rng:NextInteger(-20, 15), 66)
			P(m, "Leaves", V(9, 7, 9) * rng:NextNumber(0.9, 1.2), CF(pos + V(0, h + 1.5, 0)), g, MAT.Grass, Enum.PartType.Ball, false)
			P(m, "Leaves2", V(6, 5, 6), CF(pos + V(1.5, h + 4, -1)), g:Lerp(C3(255, 255, 160), 0.12), MAT.Grass, Enum.PartType.Ball, false)
		end
		m.PrimaryPart = trunk
		m:SetAttribute("NodeType", "Tree")
	elseif kind == "Rock" or kind == "Iron" then
		m.Name = kind == "Iron" and "IronOre" or "Rock"
		local s = rng:NextNumber(0.9, 1.25)
		local c = kind == "Iron" and C3(96, 90, 92) or C3(128, 128, 138)
		local main = P(m, "Main", V(5, 3.6, 4.2) * s, CF(pos + V(0, 1.4 * s, 0)) * A(R(rng:NextNumber(-12, 12)), rng:NextNumber(0, 6.28), 0), c, MAT.Slate)
		if kind == "Iron" then
			for i = 1, 3 do
				P(m, "Vein", V(1.1, 0.5, 0.9), main.CFrame * CF(rng:NextNumber(-1.5, 1.5), 1.6 * s, rng:NextNumber(-1, 1)) * A(0, rng:NextNumber(0, 3), 0.3), C3(196, 110, 60), MAT.Metal).CanCollide = false
			end
		else
			P(m, "Chunk", V(2.6, 2.2, 2.4) * s, main.CFrame * CF(2.2 * s, -0.4, 1.2 * s) * A(0.4, 0.7, 0.2), c, MAT.Slate)
		end
		m.PrimaryPart = main
		m:SetAttribute("NodeType", kind)
	elseif kind == "Fiber" then
		m.Name = "FiberBush"
		local main = P(m, "Main", V(3.6, 2.6, 3.6), CF(pos + V(0, 1.1, 0)), C3(120, 190, 80), MAT.Grass, Enum.PartType.Ball, false)
		P(m, "Tuft", V(0.6, 3.4, 0.6), CF(pos + V(0.6, 2.4, 0.3)) * A(0.2, 0, 0.15), C3(200, 220, 120), MAT.Grass, nil, false)
		m.PrimaryPart = main
		m:SetAttribute("NodeType", "Fiber")
	elseif kind == "CorruptedCrystal" then
		m.Name = "CorruptedCrystalNode"
		local main = P(m, "Main", V(1.6, 4.5, 1.6), CF(pos + V(0, 1.8, 0)) * A(R(10), rng:NextNumber(0, 6), R(-8)), C3(150, 60, 220), MAT.Neon)
		P(m, "Shard", V(1, 2.6, 1), main.CFrame * CF(1.1, -1, 0.4) * A(0, 0, R(-35)), C3(110, 40, 170), MAT.Glass)
		P(m, "Shard", V(0.8, 2, 0.8), main.CFrame * CF(-1, -1.3, -0.3) * A(R(20), 0, R(30)), C3(110, 40, 170), MAT.Glass)
		m.PrimaryPart = main
		m:SetAttribute("NodeType", "CorruptedCrystal")
	end
	CS:AddTag(m, "ResourceNode")
	m.Parent = parent
	return m
end

-- depósito de cristal compatível com o ResourceService existente (tag CrystalDeposit, atributo Kind)
local function crystal(parent, pos: Vector3, kind: string, rng: Random)
	local m = Instance.new("Model")
	m.Name = kind .. "Crystal"
	local col = kind == "Glowing" and C3(90, 170, 255) or C3(70, 228, 215)
	local core = P(m, "Core", V(1.8, 4.2, 1.8), CF(pos + V(0, 2, 0)) * A(0, rng:NextNumber(0, 6), R(6)), col, MAT.Neon)
	P(m, "Side", V(1.1, 2.8, 1.1), core.CFrame * CF(1.2, -0.8, 0.2) * A(0, 0, R(-28)), col:Lerp(C3(255, 255, 255), 0.2), MAT.Glass)
	P(m, "Side2", V(0.9, 2.2, 0.9), core.CFrame * CF(-1.1, -1, -0.3) * A(R(15), 0, R(32)), col:Lerp(C3(255, 255, 255), 0.2), MAT.Glass)
	m.PrimaryPart = core
	m:SetAttribute("Kind", kind)
	CS:AddTag(m, "CrystalDeposit")
	m.Parent = parent
	return m
end

-- espalha N objetos num círculo (centro, raio) usando chão válido
local function scatter(parent, rng, center: Vector2, radius: number, n: number, fn, okMat)
	local placed, tries = 0, 0
	while placed < n and tries < n * 40 do
		tries += 1
		local a, d = rng:NextNumber(0, 6.283), math.sqrt(rng:NextNumber()) * radius
		local x, z = center.X + math.cos(a) * d, center.Y + math.sin(a) * d
		local pos, nrm, mat = ground(x, z)
		if pos and nrm.Y > 0.8 and pos.Y > 2 and TerrainMod.pathD(x, z) > 7 and (not okMat or okMat[mat]) and free(pos, 5) then
			fn(parent, pos, rng)
			placed += 1
		end
	end
	return placed
end

----------------------------------------------------------------------------- utilitários de cenário
local function zone(parent, name: string, center: Vector3, size: Vector3)
	local z = P(parent, "Region_" .. name:gsub("%W", ""), size, CF(center), C3(255, 255, 255), MAT.SmoothPlastic, nil, false)
	z.Transparency = 1
	z.CanQuery = false
	z.CanTouch = false
	z:SetAttribute("Region", name)
	CS:AddTag(z, "Region")
	return z
end

local function surfaceText(part: BasePart, face: Enum.NormalId, text: string, color: Color3?, size: number?)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.LightInfluence = 0.2
	sg.Parent = part
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.TextWrapped = true
	l.TextColor3 = color or C3(255, 245, 225)
	l.TextStrokeTransparency = 0.4
	l.Text = text
	l.Parent = sg
	if size then
		local c = Instance.new("UITextSizeConstraint")
		c.MaxTextSize = size
		c.Parent = l
	end
end

-- placa de direção: poste + tábuas apontando para cada destino
local function signpost(parent, at: Vector2, targets)
	local pos = ground(at.X, at.Y)
	if not pos then return end
	local m = Instance.new("Model")
	m.Name = "Signpost"
	P(m, "Post", V(0.6, 7, 0.6), CF(pos + V(0, 3.5, 0)), C3(110, 74, 44), MAT.Wood)
	for i, t in targets do
		local dir = (Vector3.new(t.to.X, 0, t.to.Y) - V(pos.X, 0, pos.Z)).Unit
		local yaw = math.atan2(-dir.X, -dir.Z)
		local board = P(m, "Board", V(5.4, 1.1, 0.25), CF(pos + V(0, 6.6 - i * 1.35, 0)) * A(0, yaw + math.pi / 2, 0) * CF(2.6, 0, 0), t.color or C3(170, 120, 70), MAT.Wood)
		surfaceText(board, Enum.NormalId.Front, t.text, nil, 40)
		surfaceText(board, Enum.NormalId.Back, t.text, nil, 40)
	end
	m.Parent = parent
end

local function poi(part: BasePart, label: string, color: Color3?)
	part:SetAttribute("POILabel", label)
	if color then part:SetAttribute("POIColor", color) end
	CS:AddTag(part, "POI")
end

-- entrada de caverna (Open = jogável; Sealed = conteúdo futuro, anunciado honestamente)
local function caveEntrance(parent, name: string, id: string, pos: Vector3, yaw: number, status: string, theme: Color3, text: string)
	local m = Instance.new("Model")
	m.Name = "Entrance_" .. id
	local base = CF(pos) * A(0, yaw, 0)
	local dark = P(m, "Portal", V(9, 10, 1.2), base * CF(0, 5, 0), C3(10, 6, 16), MAT.SmoothPlastic, nil, false)
	for _, sx in { -1, 1 } do
		P(m, "Pillar", V(2.2, 12, 2.2), base * CF(sx * 5.4, 6, 0), C3(90, 84, 96), MAT.Slate)
	end
	P(m, "Lintel", V(13, 2.4, 2.6), base * CF(0, 12.6, 0), C3(90, 84, 96), MAT.Slate)
	local glow = P(m, "Glow", V(8.4, 0.4, 0.4), base * CF(0, 11.2, -1), theme, MAT.Neon, nil, false)
	local _ = glow
	local sign = P(m, "Sign", V(7, 2.4, 0.3), base * CF(0, 2.4, -2.6) * A(R(-12), 0, 0), C3(60, 44, 34), MAT.Wood)
	surfaceText(sign, Enum.NormalId.Front, text, status == "Open" and C3(255, 230, 140) or C3(220, 210, 230), 60)
	if status == "Sealed" then
		-- selo: barreira visível (não há porta prometendo conteúdo inexistente)
		local seal = P(m, "Seal", V(9, 10, 0.6), base * CF(0, 5, -0.8), theme, MAT.ForceField)
		seal.Transparency = 0.2
	end
	m.PrimaryPart = dark
	m:SetAttribute("DungeonId", id)
	m:SetAttribute("DungeonName", name)
	m:SetAttribute("Status", status)
	CS:AddTag(m, "DungeonEntrance")
	poi(dark, name .. (status == "Sealed" and " (sealed)" or ""), theme)
	m.Parent = parent
	return m
end

local function chest(parent, pos: Vector3, yaw: number, rewardId: string)
	local m = Instance.new("Model")
	m.Name = "TreasureChest"
	local base = CF(pos + V(0, 1, 0)) * A(0, yaw, 0)
	local box = P(m, "Box", V(3, 2, 2), base, C3(130, 84, 44), MAT.Wood)
	P(m, "Lid", V(3.1, 0.7, 2.1), base * CF(0, 1.3, 0), C3(110, 70, 36), MAT.Wood)
	P(m, "Band", V(3.15, 0.25, 2.15), base * CF(0, 0.6, 0), C3(210, 170, 70), MAT.Metal, nil, false)
	P(m, "Lock", V(0.5, 0.6, 0.2), base * CF(0, 0.9, -1.1), C3(210, 170, 70), MAT.Metal, nil, false)
	m.PrimaryPart = box
	m:SetAttribute("RewardId", rewardId)
	CS:AddTag(m, "TreasureChest")
	m.Parent = parent
	return m
end

local function loreTablet(parent, pos: Vector3, yaw: number, loreId: string)
	local m = Instance.new("Model")
	m.Name = "LoreTablet"
	local base = CF(pos) * A(0, yaw, 0)
	local slab = P(m, "Slab", V(3.4, 5, 0.9), base * CF(0, 2.5, 0) * A(R(-6), 0, 0), C3(170, 160, 140), MAT.Sandstone)
	P(m, "Rune", V(1.8, 1.8, 0.1), base * CF(0, 3, -0.5) * A(R(-6), 0, 0), C3(110, 230, 210), MAT.Neon, nil, false)
	m.PrimaryPart = slab
	m:SetAttribute("LoreId", loreId)
	CS:AddTag(m, "LoreTablet")
	m.Parent = parent
	return m
end

local function stage(inst: Instance, minStage: number)
	-- props da Corrupção: visíveis a partir de um estágio (1 SPREADING, 2 DANGEROUS, 3 CRITICAL)
	inst:SetAttribute("MinStage", minStage)
	CS:AddTag(inst, "CorruptionProp")
end

----------------------------------------------------------------------------- regiões
local BUILD = {}

function BUILD.East(folder, rng)
	local c = TerrainMod.Lobes.East.c
	zone(folder, "Explorer's Forest", V(c.X, 40, c.Y), V(380, 160, 400))
	local grassy = { [MAT.Grass] = true, [MAT.LeafyGrass] = true }
	local nodes = Instance.new("Folder") nodes.Name = "Nodes" nodes.Parent = folder
	local out = {}
	out.trees = scatter(nodes, rng, c, 150, 44, function(p, pos, r) node(p, "Tree", pos, r) end, grassy)
	out.bush = scatter(nodes, rng, c, 150, 18, function(p, pos, r) node(p, "Fiber", pos, r) end, grassy)
	out.rock = scatter(nodes, rng, c, 150, 10, function(p, pos, r) node(p, "Rock", pos, r) end)
	out.crystal = scatter(nodes, rng, c, 140, 5, function(p, pos, r) crystal(p, pos, "Dream", r) end)
	-- pontes sobre o riacho
	for _, q in { TerrainMod.Creek[2]:Lerp(TerrainMod.Creek[3], 0.5), TerrainMod.Creek[3]:Lerp(TerrainMod.Creek[4], 0.4) } do
		local pos = ground(q.X, q.Y)
		if pos then
			local b = Instance.new("Model") b.Name = "CreekBridge"
			local deck = P(b, "Deck", V(7, 0.6, 20), CF(q.X, 7.2, q.Y) * A(0, R(-40), 0), C3(150, 104, 62), MAT.WoodPlanks)
			for _, sx in { -1, 1 } do P(b, "Rail", V(0.4, 1.4, 20), deck.CFrame * CF(sx * 3.3, 1, 0), C3(110, 74, 44), MAT.Wood) end
			b.Parent = folder
		end
	end
	-- acampamentos abandonados (baú de tesouro) e ruínas pequenas
	for i, spot in { Vector2.new(470, -110), Vector2.new(500, 110) } do
		local pos = ground(spot.X, spot.Y)
		if pos then
			local camp = Instance.new("Model") camp.Name = "AbandonedCamp"
			local base = CF(pos) * A(0, R(i * 70), 0)
			P(camp, "TentL", V(0.3, 5, 7), base * CF(-1.6, 2.2, 0) * A(0, 0, R(-35)), C3(150, 130, 100), MAT.Fabric)
			P(camp, "TentR", V(0.3, 5, 7), base * CF(1.6, 2.2, 0) * A(0, 0, R(35)), C3(140, 120, 92), MAT.Fabric)
			P(camp, "Crate", V(2.4, 2.4, 2.4), base * CF(5, 1.2, 2), C3(130, 90, 50), MAT.WoodPlanks)
			P(camp, "FireRing", V(0.5, 3, 3), base * CF(4, 0.25, -4) * A(0, 0, R(90)), C3(110, 110, 115), MAT.Slate, Enum.PartType.Cylinder)
			camp.Parent = folder
			local ch = chest(folder, (base * CF(-4, 0, 3)).Position, R(i * 70), "ForestCamp" .. i)
			poi(ch.PrimaryPart, "Abandoned Camp", C3(255, 210, 120))
		end
	end
	for _, spot in { Vector2.new(380, 120), Vector2.new(540, -20) } do
		local pos = ground(spot.X, spot.Y)
		if pos then
			local ru = Instance.new("Model") ru.Name = "ForestRuin"
			for k = 1, 4 do
				local a = k * 1.57
				P(ru, "Pillar", V(2, rng:NextNumber(4, 9), 2), CF(pos + V(math.cos(a) * 7, 2, math.sin(a) * 7)) * A(0, a, R(rng:NextNumber(-8, 8))), C3(160, 156, 140), MAT.Cobblestone)
			end
			ru.Parent = folder
		end
	end
	return out
end

function BUILD.South(folder, rng)
	local c = TerrainMod.Lobes.South.c
	zone(folder, "Crystal Highlands", V(c.X, 60, c.Y), V(390, 200, 400))
	local nodes = Instance.new("Folder") nodes.Name = "Nodes" nodes.Parent = folder
	local out = {}
	out.rock = scatter(nodes, rng, c, 160, 16, function(p, pos, r) node(p, "Rock", pos, r) end)
	out.iron = scatter(nodes, rng, c, 160, 14, function(p, pos, r) node(p, "Iron", pos, r) end)
	out.crystal = scatter(nodes, rng, c, 160, 10, function(p, pos, r) crystal(p, pos, "Glowing", r) end)
	out.trees = scatter(nodes, rng, c, 160, 6, function(p, pos, r) node(p, "Tree", pos, r) end, { [MAT.Grass] = true })
	-- entrada das Minas Cristalinas no platô (selada: caverna 2 ainda não existe)
	local mp = TerrainMod.MinePlateau
	local pos = ground(mp.X, mp.Y + 18)
	if pos then
		caveEntrance(folder, "Crystal Mines", "CrystalMines", pos, R(180), "Sealed", C3(90, 170, 255), "CRYSTAL MINES\nSealed - coming in a future update")
	end
	-- cristais decorativos grandes no platô
	for k = 1, 5 do
		local a = k * 1.25
		local p2 = ground(mp.X + math.cos(a) * 20, mp.Y + math.sin(a) * 20)
		if p2 and pos and (p2 - pos).Magnitude > 12 then P(folder, "BigCrystal", V(2.4, rng:NextNumber(6, 11), 2.4), CF(p2 + V(0, 3, 0)) * A(R(rng:NextNumber(-15, 15)), a, R(rng:NextNumber(-15, 15))), C3(110, 180, 255), MAT.Glass) end
	end
	return out
end

function BUILD.West(folder, rng)
	local c = TerrainMod.Lobes.West.c
	zone(folder, "Ancient Ruins", V(c.X, 40, c.Y), V(380, 160, 400))
	local nodes = Instance.new("Folder") nodes.Name = "Nodes" nodes.Parent = folder
	local out = {}
	out.trees = scatter(nodes, rng, c, 150, 12, function(p, pos, r) node(p, "Tree", pos, r) end, { [MAT.Grass] = true })
	out.rock = scatter(nodes, rng, c, 150, 8, function(p, pos, r) node(p, "Rock", pos, r) end)
	out.bush = scatter(nodes, rng, c, 150, 8, function(p, pos, r) node(p, "Fiber", pos, r) end, { [MAT.Grass] = true })
	out.crystal = scatter(nodes, rng, c, 140, 3, function(p, pos, r) crystal(p, pos, "Dream", r) end)
	-- praça das ruínas: monólitos, estátuas, tábuas de lore, enigma das runas e cofre
	local plaza = Vector2.new(-400, 40)
	local ru = Instance.new("Model") ru.Name = "RuinsPlaza" ru.Parent = folder
	for k = 1, 6 do
		local a = k * (math.pi / 3) + 0.3
		local p2 = ground(plaza.X + math.cos(a) * 30, plaza.Y + math.sin(a) * 30)
		if p2 then P(ru, "Monolith", V(4, rng:NextNumber(12, 18), 2), CF(p2 + V(0, 6, 0)) * A(0, -a, R(rng:NextNumber(-6, 6))), C3(150, 142, 128), MAT.Slate) end
	end
	for k, off in { Vector2.new(-14, -10), Vector2.new(14, -10) } do
		local p2 = ground(plaza.X + off.X, plaza.Y + off.Y)
		if p2 then
			local st = Instance.new("Model") st.Name = "ExplorerStatue"
			local stone = C3(176, 168, 150)
			P(st, "Pedestal", V(5, 2, 5), CF(p2 + V(0, 1, 0)), C3(130, 124, 112), MAT.Slate)
			P(st, "Legs", V(2, 3, 1), CF(p2 + V(0, 3.5, 0)), stone, MAT.Sandstone)
			P(st, "Torso", V(2.4, 2.6, 1.2), CF(p2 + V(0, 6.3, 0)), stone, MAT.Sandstone)
			P(st, "Head", V(1.4, 1.4, 1.4), CF(p2 + V(0, 8.3, 0)), stone, MAT.Sandstone)
			P(st, "Arm", V(0.8, 3, 0.8), CF(p2 + V(k == 1 and -1.7 or 1.7, 7.2, -0.6)) * A(R(-70), 0, 0), stone, MAT.Sandstone)
			st.Parent = ru
		end
	end
	for i, off in { Vector2.new(-22, 18), Vector2.new(0, 26), Vector2.new(22, 18), Vector2.new(30, -18) } do
		local p2 = ground(plaza.X + off.X, plaza.Y + off.Y)
		if p2 then loreTablet(ru, p2, math.atan2(off.X, off.Y), "Ruins" .. i) end
	end
	-- enigma: mural mostra a ordem dos símbolos; 3 pedras rúnicas; cofre abre ao acertar
	local SYMBOLS = { "SUN", "WAVE", "EYE" }
	local ORDER = { 2, 3, 1 } -- WAVE, EYE, SUN
	local mpos = ground(plaza.X, plaza.Y - 24)
	if mpos then
		local mural = P(ru, "Mural", V(12, 6, 1), CF(mpos + V(0, 3.4, 0)), C3(140, 128, 110), MAT.Sandstone)
		surfaceText(mural, Enum.NormalId.Back, "THE GIANT WOKE TO\n" .. SYMBOLS[ORDER[1]] .. "  >  " .. SYMBOLS[ORDER[2]] .. "  >  " .. SYMBOLS[ORDER[3]], C3(120, 240, 220), 60)
		surfaceText(mural, Enum.NormalId.Front, "THE GIANT WOKE TO\n" .. SYMBOLS[ORDER[1]] .. "  >  " .. SYMBOLS[ORDER[2]] .. "  >  " .. SYMBOLS[ORDER[3]], C3(120, 240, 220), 60)
	end
	for i, sym in SYMBOLS do
		local a = i * 2.1 + 0.5
		local p2 = ground(plaza.X + math.cos(a) * 16, plaza.Y + math.sin(a) * 16)
		if p2 then
			local stone = P(ru, "RuneStone_" .. sym, V(2.6, 4, 2.6), CF(p2 + V(0, 2, 0)), C3(120, 116, 110), MAT.Slate)
			local glyph = P(ru, "Glyph", V(2.7, 1.2, 2.7), stone.CFrame * CF(0, 1.2, 0), C3(60, 60, 70), MAT.Neon, nil, false)
			glyph.Name = "Glyph"
			glyph.Parent = stone
			surfaceText(stone, Enum.NormalId.Front, sym, C3(255, 235, 170), 50)
			stone:SetAttribute("Symbol", i)
			CS:AddTag(stone, "RuneStone")
		end
	end
	local vpos = ground(plaza.X - 18, plaza.Y + 52) -- longe da ravina (x≈-445 em z 90)
	if vpos then
		local vault = Instance.new("Model") vault.Name = "RuneVault"
		for _, sx in { -1, 1 } do P(vault, "Wall", V(1.5, 8, 8), CF(vpos + V(sx * 4, 4, 0)), C3(130, 122, 108), MAT.Slate) end
		P(vault, "Roof", V(9.5, 1.5, 8), CF(vpos + V(0, 8.7, 0)), C3(130, 122, 108), MAT.Slate)
		P(vault, "Back", V(9.5, 8, 1.5), CF(vpos + V(0, 4, 4)), C3(130, 122, 108), MAT.Slate)
		local door = P(vault, "Door", V(6.5, 8, 1), CF(vpos + V(0, 4, -4)), C3(100, 200, 190), MAT.ForceField)
		door.Name = "VaultDoor"
		vault:SetAttribute("Order", table.concat(ORDER, ","))
		CS:AddTag(vault, "RuneVault")
		vault.Parent = ru
		chest(ru, vpos, 0, "RuneVault")
		poi(door, "Rune Vault", C3(120, 240, 220))
	end
	-- ponte quebrada sobre a ravina + alavanca do outro lado (atalho desbloqueável)
	local cross = Vector2.new(-440, 66)
	local bx = Instance.new("Model") bx.Name = "BrokenBridge"
	local ey = 14
	local ge = ground(cross.X + 16, cross.Y)
	local gw = ground(cross.X - 16, cross.Y)
	if ge and gw then ey = math.max(ge.Y, gw.Y) + 0.3 end
	P(bx, "HalfEast", V(9, 0.8, 7), CF(cross.X + 13, ey, cross.Y), C3(150, 140, 120), MAT.Cobblestone)
	P(bx, "HalfWest", V(9, 0.8, 7), CF(cross.X - 13, ey, cross.Y), C3(150, 140, 120), MAT.Cobblestone)
	local plank = P(bx, "ShortcutPlank", V(18, 0.8, 6), CF(cross.X, ey, cross.Y), C3(150, 104, 62), MAT.WoodPlanks)
	plank.Transparency = 1
	plank.CanCollide = false
	local lever = P(bx, "Lever", V(1, 3, 1), CF(cross.X - 20, ey + 1.5, cross.Y + 5), C3(200, 170, 70), MAT.Metal)
	lever:SetAttribute("Shortcut", "RuinsBridge")
	CS:AddTag(lever, "ShortcutLever")
	bx.Parent = folder
	poi(plank, "Broken Bridge", C3(220, 200, 150))
	-- entrada das Veias do Titã (caverna 3, selada) no flanco sul
	local tv = ground(-450, 185)
	if tv then caveEntrance(folder, "Titan Veins", "TitanVeins", tv, R(0), "Sealed", C3(230, 80, 90), "TITAN VEINS\nSealed - coming in a future update") end
	return out
end

function BUILD.Scar(folder, rng)
	local c = TerrainMod.Lobes.Scar.c
	zone(folder, "The Corrupted Scar", V(c.X, 30, c.Y), V(380, 160, 380))
	local nodes = Instance.new("Folder") nodes.Name = "Nodes" nodes.Parent = folder
	local out = {}
	local corruptMats = { [MAT.Mud] = true, [MAT.Asphalt] = true, [MAT.CrackedLava] = true }
	out.corrupted = scatter(nodes, rng, c, 150, 10, function(p, pos, r) node(p, "CorruptedCrystal", pos, r) end, corruptMats)
	out.dead = scatter(nodes, rng, c, 165, 9, function(p, pos, r) node(p, "DeadTree", pos, r) end, { [MAT.Mud] = true, [MAT.Grass] = true })
	-- props por estágio de Corrupção
	local props = Instance.new("Folder") props.Name = "CorruptionProps" props.Parent = folder
	local function corruptSpot(minR, maxR)
		for _ = 1, 30 do
			local a, d = rng:NextNumber(0, 6.283), rng:NextNumber(minR, maxR)
			local x, z = TerrainMod.RiftCenter.X + math.cos(a) * d, TerrainMod.RiftCenter.Y + math.sin(a) * d
			local pos, nrm = ground(x, z)
			if pos and nrm.Y > 0.6 and free(pos, 3) then return pos end
		end
		return nil
	end
	local counts = { 0, 0, 0 }
	for i = 1, 42 do
		local st = (i <= 14) and 1 or ((i <= 28) and 2 or 3)
		local maxR = st == 1 and 70 or (st == 2 and 115 or 150)
		local pos = corruptSpot(36, maxR)
		if pos then
			local m = Instance.new("Model")
			local kind = i % 3
			if kind == 0 then
				m.Name = "PurpleCrystals"
				for k = 1, 3 do
					P(m, "Crystal", V(1, rng:NextNumber(3, 6), 1), CF(pos + V(rng:NextNumber(-1.5, 1.5), 1.5, rng:NextNumber(-1.5, 1.5))) * A(R(rng:NextNumber(-25, 25)), 0, R(rng:NextNumber(-25, 25))), C3(160, 70, 230), MAT.Neon, nil, false)
				end
			elseif kind == 1 then
				m.Name = "BlackRoot"
				local yaw = rng:NextNumber(0, 6.28)
				for k = 0, 3 do
					P(m, "Root", V(4, 0.9, 0.9), CF(pos) * A(0, yaw, 0) * CF(k * 3.2 - 5, 0.3 + math.sin(k) * 0.8, 0) * A(0, 0, R(math.cos(k) * 25)), C3(30, 22, 34), MAT.Wood, Enum.PartType.Cylinder, false)
				end
			else
				m.Name = "PulsePod"
				local pod = P(m, "Pod", V(3, 3.6, 3), CF(pos + V(0, 1.4, 0)), C3(120, 40, 120), MAT.SmoothPlastic, nil, false)
				local sm = Instance.new("SpecialMesh") sm.MeshType = Enum.MeshType.Sphere sm.Parent = pod
				CS:AddTag(pod, "Pulse")
				if st >= 2 then
					local pe = Instance.new("ParticleEmitter")
					pe.Rate = 2 pe.Lifetime = NumberRange.new(2, 3) pe.Speed = NumberRange.new(1, 2)
					pe.Size = NumberSequence.new(0.6, 0) pe.Color = ColorSequence.new(C3(190, 120, 255)) pe.LightEmission = 0.6
					pe.Parent = pod
				end
			end
			stage(m, st)
			m.Parent = props
			counts[st] += 1
		end
	end
	out.stageProps = table.concat(counts, "/")
	-- flores "recuperadas": aparecem quando a região é purificada (Vital Core)
	local healed = Instance.new("Folder") healed.Name = "HealedProps" healed.Parent = folder
	for _ = 1, 16 do
		local pos = corruptSpot(40, 140)
		if pos then
			local f = P(healed, "Flower", V(1.2, 1.2, 1.2), CF(pos + V(0, 0.7, 0)), C3(255, 170, 210), MAT.SmoothPlastic, Enum.PartType.Ball, false)
			f.Transparency = 1
			CS:AddTag(f, "HealedProp")
		end
	end
	-- a Fenda: anéis de cristal, brilho e a entrada da caverna 1 (aberta)
	local rc = TerrainMod.RiftCenter
	local rift = Instance.new("Model") rift.Name = "CorruptionRift" rift.Parent = folder
	for k = 1, 12 do
		local a = k * (math.pi / 6)
		local pos = ground(rc.X + math.cos(a) * 38, rc.Y + math.sin(a) * 38)
		if pos then P(rift, "RiftSpike", V(2.2, rng:NextNumber(8, 15), 2.2), CF(pos + V(0, 4, 0)) * A(R(math.sin(a) * 18), a, R(math.cos(a) * 18)), C3(140, 50, 210), MAT.Neon) end
	end
	local bottom = ground(rc.X, rc.Y)
	if bottom then
		local glow = P(rift, "RiftGlow", V(30, 0.4, 30), CF(bottom + V(0, 0.3, 0)), C3(170, 70, 255), MAT.Neon, Enum.PartType.Cylinder, false)
		glow.CFrame = CF(bottom + V(0, 0.25, 8)) * A(0, 0, R(90))
		glow.Size = V(0.4, 22, 22)
		glow.Transparency = 0.35
		glow:SetAttribute("RiftGlow", true)
		local light = Instance.new("PointLight") light.Color = C3(180, 90, 255) light.Range = 40 light.Brightness = 2 light.Parent = glow
		caveEntrance(folder, "Infected Roots", "InfectedRoots", bottom + V(0, 0, -6), R(180), "Open", C3(170, 70, 255), "INFECTED ROOTS\nEnter if you dare")
	end
	poi(rift:FindFirstChild("RiftSpike") or rift.PrimaryPart or Instance.new("Part"), "The Corruption Rift", C3(190, 100, 255))
	-- 3 ninhos posicionados de propósito: entrada da região, borda da cicatriz e perto da fenda
	local nests = Instance.new("Folder") nests.Name = "Nests" nests.Parent = folder
	for i, spot in { Vector2.new(-330, -330), Vector2.new(-520, -380), Vector2.new(-400, -520) } do
		local pos = ground(spot.X, spot.Y)
		if pos then
			local m = Instance.new("Model") m.Name = "CorruptionNest_" .. i
			local body = P(m, "Body", V(8, 6, 8), CF(pos + V(0, 2.6, 0)), C3(80, 26, 90), MAT.SmoothPlastic)
			local sm = Instance.new("SpecialMesh") sm.MeshType = Enum.MeshType.Sphere sm.Parent = body
			local core = P(m, "Core", V(3, 3, 3), CF(pos + V(0, 4.4, 0)), C3(200, 80, 255), MAT.Neon, Enum.PartType.Ball, false)
			CS:AddTag(core, "Pulse")
			for k = 1, 5 do
				local a = k * 1.256
				P(m, "Tendril", V(1, 6, 1), CF(pos + V(math.cos(a) * 4, 2, math.sin(a) * 4)) * A(math.sin(a) * 0.6, 0, -math.cos(a) * 0.6), C3(50, 18, 60), MAT.SmoothPlastic)
			end
			m.PrimaryPart = body
			m:SetAttribute("NestId", "Scar" .. i)
			CS:AddTag(m, "CorruptionNest")
			poi(core, "Corruption Nest", C3(220, 90, 255))
			m.Parent = nests
		end
	end
	-- pontos de spawn de inimigos (o EnemyService decide quando usar)
	for i, spot in { Vector2.new(-340, -360), Vector2.new(-500, -400), Vector2.new(-420, -500), Vector2.new(-460, -330) } do
		local pos = ground(spot.X, spot.Y)
		if pos then
			local sp = P(folder, "EnemySpawn", V(1, 1, 1), CF(pos + V(0, 1, 0)), C3(0, 0, 0), MAT.SmoothPlastic, nil, false)
			sp.Transparency = 1 sp.CanQuery = false
			sp:SetAttribute("Region", "Scar")
			CS:AddTag(sp, "EnemySpawn")
		end
	end
	return out
end

function BUILD.Forest(folder, rng) end

function BUILD.Haven(folder, rng)
	-- zona segura (sem spawn/perseguição) + placas nas saídas + selo da Câmara do Coração
	local safe = P(folder, "SafeHaven", V(300, 140, 260), CF(20, 30, 130), C3(0, 255, 0), MAT.SmoothPlastic, nil, false)
	safe.Transparency = 1 safe.CanQuery = false safe.CanTouch = false
	CS:AddTag(safe, "SafeZone")
	local L = TerrainMod.Lobes
	local GREEN, BLUE, PURPLE, SAND = C3(90, 150, 70), C3(80, 120, 190), C3(130, 70, 170), C3(170, 140, 90)
	signpost(folder, Vector2.new(8, 60), {
		{ text = "EXPLORER'S FOREST", to = L.East.c, color = GREEN },
		{ text = "ANCIENT RUINS", to = L.West.c, color = SAND },
		{ text = "CORRUPTED SCAR", to = L.Scar.c, color = PURPLE },
		{ text = "HIGHLANDS / FORTRESS", to = Vector2.new(52, 198), color = BLUE },
	})
	signpost(folder, Vector2.new(175, 52), { { text = "EXPLORER'S FOREST", to = L.East.c, color = GREEN }, { text = "VILLAGE", to = Vector2.new(0, 90) } })
	signpost(folder, Vector2.new(-175, 58), { { text = "ANCIENT RUINS", to = L.West.c, color = SAND }, { text = "VILLAGE", to = Vector2.new(0, 90) } })
	signpost(folder, Vector2.new(98, 236), { { text = "CRYSTAL HIGHLANDS", to = L.South.c, color = BLUE }, { text = "FORTRESS", to = Vector2.new(52, 198) } })
	signpost(folder, Vector2.new(-128, -160), { { text = "DANGER: CORRUPTED SCAR", to = L.Scar.c, color = PURPLE }, { text = "VILLAGE", to = Vector2.new(0, 90) } })
	-- Câmara do Coração: selo honesto perto da caverna existente
	-- (-96,-8): primeiro ponto livre fora das paredes da HeartCave (busca em anel feita no Edit)
	local hp = ground(-96, -8)
	if hp then
		local yaw = math.atan2(-(-148 - hp.X), -(-17 - hp.Z)) + math.pi
		caveEntrance(folder, "Heart Chamber", "HeartChamber", hp, yaw, "Sealed", C3(255, 120, 160), "HEART CHAMBER\nSealed - needs all 4 Vital Cores")
	end
	return {}
end

function M.Build(which: string)
	local world = workspace:WaitForChild("World")
	local exp = world:FindFirstChild("Expansion")
	if not exp then
		exp = Instance.new("Folder") exp.Name = "Expansion" exp.Parent = world
	end
	local old = exp:FindFirstChild(which)
	if old then old:Destroy() end
	local f = Instance.new("Folder")
	f.Name = which
	f.Parent = exp
	local out = BUILD[which](f, Random.new(#which * 7919))
	local s = {}
	for k, v in out or {} do table.insert(s, k .. "=" .. tostring(v)) end
	local parts = 0
	for _, d in f:GetDescendants() do if d:IsA("BasePart") then parts += 1 end end
	return which .. " parts=" .. parts .. " " .. table.concat(s, " ")
end

return M
