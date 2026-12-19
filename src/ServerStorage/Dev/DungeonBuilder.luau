--!nonstrict
-- DungeonBuilder (só Edit): constrói a caverna INFECTED ROOTS no mesmo Place, isolada longe do mapa (X=3000, Y=200),
-- fechada por paredes/teto. Sequência linear clara com desvio opcional:
-- Entrada(segura) -> Combate 1 -> Recursos(esporos) -> Objetivo(3 válvulas; parede de raízes quebrável -> Tesouro)
-- -> Combate 2 (mini-ninho) -> Arena da Spore Matriarch -> Saída (portal após a vitória).
-- Uso: require(game.ServerStorage.Dev.DungeonBuilder:Clone()).Build()   (⚠ recria Workspace.Dungeons.InfectedRoots)
local CS = game:GetService("CollectionService")
local M = {}

M.Origin = Vector3.new(3000, 200, 0)
local O = M.Origin
local R, V, CF, A, C3 = math.rad, Vector3.new, CFrame.new, CFrame.Angles, Color3.fromRGB
local MAT = Enum.Material

local FLESH, FLESH_D, FLOOR, BONE, ROOT = C3(120, 66, 96), C3(86, 44, 70), C3(78, 52, 72), C3(222, 204, 180), C3(34, 22, 36)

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
	if shape == "Ball" then p.Shape = Enum.PartType.Ball elseif shape == "Cyl" then p.Shape = Enum.PartType.Cylinder end
	if shape == "Ellipsoid" then local m = Instance.new("SpecialMesh") m.MeshType = Enum.MeshType.Sphere m.Parent = p end
	if collide == false then p.CanCollide = false end
	p.Parent = parent
	return p
end
local function W(x, y, z) return O + V(x, y, z) end

local function marker(parent, name, pos: Vector3, tag: string, attrs)
	local p = P(parent, name, V(1, 1, 1), CF(pos), C3(255, 0, 0), MAT.SmoothPlastic, nil, false)
	p.Transparency = 1
	p.CanQuery = false
	p.CanTouch = false
	for k, v in attrs or {} do p:SetAttribute(k, v) end
	CS:AddTag(p, tag)
	return p
end

local function zoneBox(parent, name, center: Vector3, size: Vector3, tag: string, attrs)
	local p = P(parent, name, size, CF(center), C3(0, 255, 0), MAT.SmoothPlastic, nil, false)
	p.Transparency = 1
	p.CanQuery = false
	p.CanTouch = false
	for k, v in attrs or {} do p:SetAttribute(k, v) end
	CS:AddTag(p, tag)
	return p
end

-- segmentos: x0, x1, meia-largura, altura, nome
local SEG = {
	{ 0, 40, 18, 22, "Entrance" },
	{ 40, 60, 8, 16, "C1" },
	{ 60, 120, 30, 26, "Combat1" },
	{ 120, 140, 8, 16, "C2" },
	{ 140, 195, 26, 24, "Resource" },
	{ 195, 212, 8, 16, "C3" },
	{ 212, 282, 32, 26, "Objective" },
	{ 282, 300, 8, 16, "C4" },
	{ 300, 360, 30, 26, "Combat2" },
	{ 360, 380, 9, 18, "C5" },
	{ 380, 470, 45, 34, "Arena" },
	{ 470, 485, 8, 16, "C6" },
	{ 485, 515, 16, 20, "Exit" },
}
M.Segments = SEG

local function shell(parent, s)
	local x0, x1, hw, h = s[1], s[2], s[3], s[4]
	local len = x1 - x0
	local cx = (x0 + x1) / 2
	P(parent, "Floor", V(len, 2, hw * 2 + 4), CF(W(cx, -1, 0)), FLOOR, MAT.Slate)
	P(parent, "Ceiling", V(len, 2, hw * 2 + 4), CF(W(cx, h + 1, 0)), FLESH_D, MAT.Slate)
	for _, sz in { -1, 1 } do
		if not (s[5] == "Objective" and sz == 1) then
			P(parent, "Wall", V(len, h, 2), CF(W(cx, h / 2, sz * (hw + 1))), FLESH, MAT.Slate)
		end
	end
end

local function transverse(parent, x, a, b)
	-- parede entre segmentos a (antes) e b (depois): cobre a diferença de largura e altura
	local hwBig, hwSmall = math.max(a[3], b[3]), math.min(a[3], b[3])
	local hBig, hSmall = math.max(a[4], b[4]), math.min(a[4], b[4])
	for _, sz in { -1, 1 } do
		local w = hwBig - hwSmall + 2
		P(parent, "Wall", V(2, hBig, w), CF(W(x, hBig / 2, sz * (hwSmall + w / 2))), FLESH, MAT.Slate)
	end
	if hBig > hSmall then
		P(parent, "Lintel", V(2, hBig - hSmall, hwSmall * 2), CF(W(x, hSmall + (hBig - hSmall) / 2, 0)), FLESH, MAT.Slate)
	end
end

local function rib(parent, x, hw, h)
	for _, sz in { -1, 1 } do
		P(parent, "Rib", V(1.4, h, 1.4), CF(W(x, h / 2, sz * (hw - 0.5))) * A(R(sz * 6), 0, 0), BONE, MAT.Slate, nil, false)
	end
	P(parent, "Rib", V(1.4, 1.4, hw * 2), CF(W(x, h - 0.7, 0)), BONE, MAT.Slate, nil, false)
end

local lights = 0
local function fungus(parent, pos: Vector3, color: Color3, scale: number, light: boolean)
	P(parent, "Stem", V(0.8, 2.4, 0.8) * scale, CF(pos + V(0, 1.2 * scale, 0)), C3(200, 190, 180), MAT.SmoothPlastic, nil, false)
	local cap = P(parent, "Cap", V(3, 1.3, 3) * scale, CF(pos + V(0, 2.6 * scale, 0)), color, MAT.Neon, "Ellipsoid", false)
	if light and lights < 18 then
		lights += 1
		local l = Instance.new("PointLight") l.Color = color l.Range = 22 l.Brightness = 1.4 l.Shadows = false l.Parent = cap
	end
end

local function root(parent, a: Vector3, b: Vector3, thick: number)
	local mid = (a + b) / 2
	local len = (b - a).Magnitude
	P(parent, "Root", V(len, thick, thick), CFrame.lookAt(mid, b) * A(0, R(90), 0), ROOT, MAT.Wood, "Cyl", false)
end

local function gate(parent, id: string, x: number, hw: number, h: number)
	local g = P(parent, "Gate_" .. id, V(2, h, hw * 2), CF(W(x, h / 2, 0)), C3(60, 20, 70), MAT.SmoothPlastic)
	g:SetAttribute("GateId", id)
	CS:AddTag(g, "DungeonGate")
	local glow = P(parent, "GateGlow", V(2.2, 1, hw * 2), CF(W(x, h - 1, 0)), C3(255, 60, 90), MAT.Neon, nil, false)
	glow.Parent = g
	for k = -2, 2 do
		root(g, W(x, 0.5, k * hw * 0.38), W(x, h - 0.5, -k * hw * 0.3), 1.2)
	end
	return g
end

local function crystalDeposit(parent, pos: Vector3)
	local m = Instance.new("Model") m.Name = "DreamCrystal"
	local core = P(m, "Core", V(1.8, 4.2, 1.8), CF(pos + V(0, 2, 0)) * A(0, 0.4, R(6)), C3(70, 228, 215), MAT.Neon)
	P(m, "Side", V(1.1, 2.8, 1.1), core.CFrame * CF(1.2, -0.8, 0.2) * A(0, 0, R(-28)), C3(140, 240, 235), MAT.Glass)
	m.PrimaryPart = core
	m:SetAttribute("Kind", "Dream")
	CS:AddTag(m, "CrystalDeposit")
	m.Parent = parent
end

local function corruptedNode(parent, pos: Vector3)
	local m = Instance.new("Model") m.Name = "CorruptedCrystalNode"
	local main = P(m, "Main", V(1.6, 4.5, 1.6), CF(pos + V(0, 1.8, 0)) * A(R(10), 0.7, R(-8)), C3(150, 60, 220), MAT.Neon)
	P(m, "Shard", V(1, 2.6, 1), main.CFrame * CF(1.1, -1, 0.4) * A(0, 0, R(-35)), C3(110, 40, 170), MAT.Glass)
	m.PrimaryPart = main
	m:SetAttribute("NodeType", "CorruptedCrystal")
	CS:AddTag(m, "ResourceNode")
	m.Parent = parent
end

local function lore(parent, pos: Vector3, yaw: number, id: string)
	local m = Instance.new("Model") m.Name = "LoreTablet"
	local slab = P(m, "Slab", V(3.4, 5, 0.9), CF(pos + V(0, 2.5, 0)) * A(0, yaw, 0), C3(200, 186, 170), MAT.Slate)
	P(m, "Rune", V(1.8, 1.8, 0.1), slab.CFrame * CF(0, 0.5, -0.5), C3(110, 230, 210), MAT.Neon, nil, false)
	m.PrimaryPart = slab
	m:SetAttribute("LoreId", id)
	CS:AddTag(m, "LoreTablet")
	m.Parent = parent
end

local function portal(parent, name: string, pos: Vector3, color: Color3, tagAttrs)
	local ring = P(parent, name, V(1, 10, 10), CF(pos + V(0, 5.5, 0)), color, MAT.Neon, "Cyl", false)
	ring.Transparency = 0.25
	local l = Instance.new("PointLight") l.Color = color l.Range = 18 l.Brightness = 1.5 l.Parent = ring
	for k, v in tagAttrs do ring:SetAttribute(k, v) end
	CS:AddTag(ring, "DungeonExit")
	return ring
end

function M.Build()
	lights = 0
	local root0 = workspace:FindFirstChild("Dungeons") or Instance.new("Folder")
	root0.Name = "Dungeons"
	root0.Parent = workspace
	local old = root0:FindFirstChild("InfectedRoots")
	if old then old:Destroy() end
	local d = Instance.new("Folder")
	d.Name = "InfectedRoots"
	local shellF = Instance.new("Folder") shellF.Name = "Shell" shellF.Parent = d
	local deco = Instance.new("Folder") deco.Name = "Decor" deco.Parent = d
	local logic = Instance.new("Folder") logic.Name = "Logic" logic.Parent = d
	local rng = Random.new(42)

	for i, s in SEG do
		shell(shellF, s)
		if i > 1 then transverse(shellF, s[1], SEG[i - 1], s) end
	end
	-- paredes das pontas
	P(shellF, "EndWall", V(2, 22, 40), CF(W(-1, 11, 0)), FLESH, MAT.Slate)
	P(shellF, "EndWall", V(2, 20, 36), CF(W(516, 10, 0)), FLESH, MAT.Slate)
	-- parede do lado +Z da sala de objetivo com abertura (x 238-250) para o tesouro
	P(shellF, "Wall", V(26, 26, 2), CF(W(225, 13, 33)), FLESH, MAT.Slate)
	P(shellF, "Wall", V(32, 26, 2), CF(W(266, 13, 33)), FLESH, MAT.Slate)
	P(shellF, "Lintel", V(12, 12, 2), CF(W(244, 20, 33)), FLESH, MAT.Slate)
	-- sala do tesouro (x 230-258, z 34-60)
	P(shellF, "Floor", V(30, 2, 28), CF(W(244, -1, 47)), FLOOR, MAT.Slate)
	P(shellF, "Ceiling", V(30, 2, 28), CF(W(244, 15, 47)), FLESH_D, MAT.Slate)
	P(shellF, "Wall", V(2, 14, 28), CF(W(229, 7, 47)), FLESH, MAT.Slate)
	P(shellF, "Wall", V(2, 14, 28), CF(W(259, 7, 47)), FLESH, MAT.Slate)
	P(shellF, "Wall", V(30, 14, 2), CF(W(244, 7, 61)), FLESH, MAT.Slate)

	-- costelas nos corredores e raízes nas paredes
	for _, s in SEG do
		if s[3] <= 9 then
			rib(deco, (s[1] + s[2]) / 2, s[3], s[4])
		else
			for k = 1, 3 do
				local x = s[1] + (s[2] - s[1]) * (k / 4)
				local sz = (k % 2 == 0) and 1 or -1
				root(deco, W(x - 6, 0.6, sz * (s[3] - 1)), W(x + 4, s[4] - 2, sz * (s[3] - 3)), 1.6)
			end
			-- fungos luminosos nos cantos (orientação e luz)
			for _, sz in { -1, 1 } do
				fungus(deco, W(s[1] + 6, 0, sz * (s[3] - 4)), sz > 0 and C3(170, 90, 255) or C3(120, 255, 170), 1.2, true)
			end
		end
	end
	-- poças contaminadas (cenário)
	for _, pz in { { 90, 14 }, { 170, -12 }, { 330, 16 }, { 425, -28 }, { 440, 26 } } do
		local pool = P(deco, "Pool", V(0.2, 10, 10), CF(W(pz[1], 0.1, pz[2])) * A(0, 0, R(90)), C3(150, 60, 220), MAT.Neon, "Cyl", false)
		pool.Transparency = 0.45
	end

	-- ENTRADA (segura): ponto de chegada, portal de volta, tábua de lore
	marker(logic, "DungeonStart", W(14, 3, 0), "DungeonStart", { Dungeon = "InfectedRoots" })
	portal(logic, "ExitToRift", W(4, 0, 0), C3(140, 230, 255), { Dungeon = "InfectedRoots", Victory = false })
	lore(deco, W(24, 0, -14), R(-30), "Roots1")

	-- portões de raízes (abrem ao limpar a sala anterior / ativar as válvulas)
	gate(logic, "G1", 121, 8, 16)
	gate(logic, "G2", 283, 8, 16)
	gate(logic, "G3", 361, 9, 18)
	gate(logic, "ArenaDoor", 379, 9, 18)
	gate(logic, "G5", 471, 8, 16)

	-- gatilhos e pontos de surgimento por sala
	zoneBox(logic, "Trigger_Combat1", W(95, 8, 0), V(46, 16, 56), "DungeonTrigger", { Room = "Combat1" })
	for _, sp in { { 100, -18, "Crawler" }, { 108, 0, "Crawler" }, { 100, 18, "Crawler" }, { 114, -8, "SporeSpitter" }, { 114, 10, "Crawler" } } do
		marker(logic, "Spawn", W(sp[1], 2, sp[2]), "DungeonSpawn", { Room = "Combat1", Kind = sp[3] })
	end
	zoneBox(logic, "Trigger_Combat2", W(328, 8, 0), V(50, 16, 56), "DungeonTrigger", { Room = "Combat2" })
	for _, sp in { { 335, -20, "RootParasite" }, { 345, 0, "SporeSpitter" }, { 335, 20, "RootParasite" }, { 352, -12, "Crawler" }, { 352, 12, "SporeSpitter" }, { 320, 0, "Crawler" } } do
		marker(logic, "Spawn", W(sp[1], 2, sp[2]), "DungeonSpawn", { Room = "Combat2", Kind = sp[3] })
	end
	-- mini-ninho na sala de combate 2 (precisa ser destruído para abrir G3)
	local nest = Instance.new("Model") nest.Name = "RootNest"
	local nb = P(nest, "Body", V(7, 5, 7), CF(W(350, 2.4, 0)), C3(80, 26, 90), MAT.SmoothPlastic, "Ellipsoid")
	local ncore = P(nest, "Core", V(2.6, 2.6, 2.6), CF(W(350, 4.2, 0)), C3(200, 80, 255), MAT.Neon, "Ball", false)
	CS:AddTag(ncore, "Pulse")
	nest.PrimaryPart = nb
	nest:SetAttribute("Room", "Combat2")
	CS:AddTag(nest, "DungeonNest")
	nest.Parent = logic

	-- RECURSOS: cristais + ventosas de esporos (perigo ambiental com aviso)
	for _, c in { { 155, -18 }, { 170, 20 }, { 186, -16 } } do corruptedNode(deco, W(c[1], 0, c[2])) end
	for _, c in { { 160, 14 }, { 182, 18 }, { 176, -20 } } do crystalDeposit(deco, W(c[1], 0, c[2])) end
	for _, v in { { 158, 0 }, { 172, -6 }, { 186, 4 } } do
		local vent = P(logic, "SporeVent", V(0.6, 5, 5), CF(W(v[1], 0.3, v[2])) * A(0, 0, R(90)), C3(120, 200, 90), MAT.Neon, "Cyl", false)
		vent:SetAttribute("Radius", 6)
		CS:AddTag(vent, "SporeVent")
	end

	-- OBJETIVO: 3 válvulas de purificação
	for i, v in { { 228, -22 }, { 248, 0 }, { 268, 22 } } do
		local base = P(logic, "Valve_" .. i, V(3, 4, 3), CF(W(v[1], 2, v[2])), C3(90, 90, 100), MAT.Metal)
		P(base, "Wheel", V(0.5, 3, 3), CF(W(v[1], 4.4, v[2])) * A(0, 0, R(90)), C3(200, 170, 70), MAT.Metal, "Cyl", false).Parent = base
		local orb = P(base, "Orb", V(1.4, 1.4, 1.4), CF(W(v[1], 6, v[2])), C3(255, 70, 90), MAT.Neon, "Ball", false)
		orb.Name = "Orb"
		orb.Parent = base
		base:SetAttribute("Index", i)
		CS:AddTag(base, "PurifyValve")
	end
	for _, sp in { { 236, -10, "Crawler" }, { 260, 10, "Crawler" }, { 248, -24, "SporeSpitter" } } do
		marker(logic, "Spawn", W(sp[1], 2, sp[2]), "DungeonSpawn", { Room = "Objective", Kind = sp[3] })
	end
	-- parede de raízes quebrável (passagem secreta para o tesouro)
	local bw = P(logic, "BreakableRoots", V(12, 12, 1.6), CF(W(244, 6, 33)), C3(46, 30, 50), MAT.Wood)
	bw:SetAttribute("HP", 150)
	CS:AddTag(bw, "BreakableWall")
	for k = -2, 2 do root(bw, W(244 + k * 2.4, 0.5, 33.6), W(244 - k * 1.6, 11.5, 33.6), 0.9) end
	-- TESOURO
	local ch = Instance.new("Model") ch.Name = "TreasureChest"
	local box = P(ch, "Box", V(3, 2, 2), CF(W(244, 1, 56)), C3(130, 84, 44), MAT.Wood)
	P(ch, "Lid", V(3.1, 0.7, 2.1), CF(W(244, 2.3, 56)), C3(110, 70, 36), MAT.Wood)
	P(ch, "Band", V(3.15, 0.25, 2.15), CF(W(244, 1.6, 56)), C3(210, 170, 70), MAT.Metal, nil, false)
	ch.PrimaryPart = box
	ch:SetAttribute("RewardId", "RootsTreasure")
	CS:AddTag(ch, "TreasureChest")
	ch.Parent = deco
	lore(deco, W(236, 0, 52), R(60), "Roots2")
	fungus(deco, W(252, 0, 54), C3(255, 210, 120), 1, true)

	-- ARENA da Spore Matriarch: colunas de fungo (cobertura), gatilho e ponto do chefe
	for _, c in { { 405, -24 }, { 405, 24 }, { 448, -24 }, { 448, 24 } } do
		P(deco, "FungusPillar", V(5, 30, 5), CF(W(c[1], 15, c[2])), C3(200, 180, 200), MAT.Slate, "Cyl").CFrame = CF(W(c[1], 15, c[2])) * A(0, 0, R(90))
		fungus(deco, W(c[1], 28, c[2]), C3(190, 110, 255), 2, true)
	end
	zoneBox(logic, "Trigger_Arena", W(425, 10, 0), V(84, 20, 84), "DungeonTrigger", { Room = "Arena" })
	marker(logic, "BossSpawn", W(430, 0, 0), "BossSpawn", { Boss = "SporeMatriarch" })
	zoneBox(logic, "ArenaBounds", W(425, 17, 0), V(90, 34, 90), "ArenaBounds", { Dungeon = "InfectedRoots" })

	-- SAÍDA: portal de vitória (aparece ao derrotar o chefe) -> fortaleza
	portal(logic, "ExitToFortress", W(505, 0, 0), C3(150, 255, 200), { Dungeon = "InfectedRoots", Victory = true })
	marker(logic, "ExitRoomStart", W(492, 3, 0), "DungeonExitRoom", { Dungeon = "InfectedRoots" })

	local dz = zoneBox(logic, "DungeonBounds", W(258, 10, 10), V(540, 60, 140), "DungeonBounds", { Dungeon = "InfectedRoots" })
	local _ = dz
	d.Parent = root0
	local n = 0
	for _, x in d:GetDescendants() do if x:IsA("BasePart") then n += 1 end end
	return "InfectedRoots parts=" .. n .. " lights=" .. lights
end

return M
