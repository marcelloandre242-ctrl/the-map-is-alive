--!nonstrict
-- RegionsBuilder: Sleeping Village, Whispering Forest, Heart Cave, arredores da Giant's Head,
-- abrigos (Shelter), zonas (Region / SecretZone) e objetos interativos (tags do CollectionService).
local CS = game:GetService("CollectionService")
local M = {}
local Kit, C

local crystalCount = 0
local function crystal(parent, kind: string, x: number, z: number, yOff: number?)
	crystalCount += 1
	local g = (yOff and yOff) or Kit.ground(x, z)
	local m = Kit.model(parent, kind .. "Crystal")
	local color = kind == "Dream" and C.turq or (kind == "Glowing" and Color3.fromRGB(205, 125, 255) or Color3.fromRGB(255, 215, 120))
	local base = Kit.ellipsoid(m, "Base", Vector3.new(7, 3, 7), CFrame.new(x, g + 0.6, z), C.rockDark)
	base.CanCollide = false
	local core = Kit.block(m, "Core", Vector3.new(2.6, 6.5, 2.6), CFrame.new(x, g + 3.4, z) * CFrame.Angles(0, crystalCount, math.rad(6)), color, Enum.Material.Glass)
	core.Transparency = 0.08
	core.CanCollide = false
	for i = 1, 3 do
		local a = i * 2.1 + crystalCount
		local s = Kit.block(m, "Shard", Vector3.new(1.5, 3.5 + (i % 2) * 1.5, 1.5), CFrame.new(x + math.cos(a) * 1.9, g + 2, z + math.sin(a) * 1.9) * CFrame.Angles(math.sin(a) * 0.5, a, math.cos(a) * 0.5), color, Enum.Material.Glass)
		s.Transparency = 0.1
		s.CanCollide = false
	end
	local glow = Kit.block(m, "Glow", Vector3.new(0.8, 3, 0.8), core.CFrame, color, Enum.Material.Neon)
	glow.CanCollide = false
	if kind ~= "Dream" then
		Kit.light(core, kind == "Tutorial" and 20 or 14, 1.6, color)
	end
	m.PrimaryPart = core
	m:SetAttribute("Kind", kind)
	m:SetAttribute("Id", kind .. "_" .. crystalCount)
	CS:AddTag(m, "CrystalDeposit")
	return m
end

local function shelter(parent, name: string, size: Vector3, cf: CFrame, ringD: number?)
	Kit.clear(parent, name)
	Kit.clear(parent, name .. "_Marker")
	local z = Kit.zone(parent, name, size, cf)
	z:SetAttribute("ShelterName", name)
	CS:AddTag(z, "Shelter")
	if ringD then
		local gy = cf.Position.Y - size.Y / 2
		local ring = Kit.cylUp(parent, name .. "_Marker", 0.3, ringD, Vector3.new(cf.Position.X, gy + 0.25, cf.Position.Z), C.turq, Enum.Material.Neon)
		ring.Transparency = 0.72
		ring.CanCollide = false
		ring.CanQuery = false
		ring:SetAttribute("ShelterMarker", true)
	end
	return z
end

local function region(parent, name: string, size: Vector3, pos: Vector3)
	local z = Kit.zone(parent, "Region_" .. name, size, CFrame.new(pos))
	z:SetAttribute("Region", name)
	CS:AddTag(z, "Region")
end

local function secretZone(parent, id: string, size: Vector3, pos: Vector3)
	local z = Kit.zone(parent, "Secret_" .. id, size, CFrame.new(pos))
	z:SetAttribute("SecretId", id)
	CS:AddTag(z, "SecretZone")
end

-- Árvores v2: 5 estilos (redonda, cônica, guarda-sol, gigante antiga, muda), inclinação e escala variáveis.
local function tree(parent, x: number, z: number, rng: Random, style: number?)
	local g = Kit.ground(x, z)
	local m = Kit.model(parent, "Tree")
	local st = style or rng:NextInteger(1, 5)
	local sc = (st == 4 and rng:NextNumber(1.5, 1.9)) or (st == 5 and rng:NextNumber(0.45, 0.6)) or rng:NextNumber(0.8, 1.2)
	local lean = rng:NextNumber() < 0.3 and rng:NextNumber(0.12, 0.28) or rng:NextNumber(0, 0.07)
	local base = CFrame.new(x, g - 0.6, z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0) * CFrame.Angles(lean, 0, 0)
	local h = rng:NextNumber(9, 14) * sc
	local trunkD = (st == 4 and 4.5 or rng:NextNumber(2, 3)) * math.max(sc, 0.7)
	Kit.part(m, "Trunk", Vector3.new(h, trunkD, trunkD), base * CFrame.new(0, h / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), C.wood, Enum.Material.Wood, Enum.PartType.Cylinder)
	local leaves = { C.leaf1, C.leaf2, C.leaf3, C.leaf4, C.mint }
	local col = leaves[rng:NextInteger(1, #leaves)]
	local top = base * CFrame.new(0, h, 0)
	local function leaf(d, off, c)
		Kit.ball(m, "Leaves", d * sc, (top * CFrame.new(off * sc)).Position, c or col)
	end
	if st == 1 then
		leaf(rng:NextNumber(11, 14), Vector3.new(0, 3, 0))
		leaf(rng:NextNumber(7, 9), Vector3.new(4, 1, 2), col:Lerp(C.mint, 0.25))
	elseif st == 2 then
		for i = 0, 2 do leaf(12 - i * 3.2, Vector3.new(0, i * 4.2, 0), col:Lerp(C.leaf3, i * 0.15)) end
	elseif st == 3 then
		Kit.ellipsoid(m, "Leaves", Vector3.new(16, 7, 16) * sc, top * CFrame.new(0, 2 * sc, 0), col, nil, true)
		Kit.ellipsoid(m, "Leaves", Vector3.new(10, 6, 10) * sc, top * CFrame.new(-2 * sc, 5 * sc, 1 * sc), col:Lerp(C.mint, 0.3), nil, false)
	elseif st == 4 then
		leaf(14, Vector3.new(0, 3, 0))
		leaf(10, Vector3.new(6, 0, 3), col:Lerp(C.leaf3, 0.3))
		leaf(10, Vector3.new(-5, 1, -4), col:Lerp(C.mint, 0.2))
		leaf(8, Vector3.new(1, 7, -1), col:Lerp(C.mint, 0.35))
		-- raízes
		for r = 0, 2 do
			local a = r * 2.1
			Kit.part(m, "Root", Vector3.new(7, 1.6, 1.6), base * CFrame.new(math.cos(a) * 3, 0.6, math.sin(a) * 3) * CFrame.Angles(0, -a, math.rad(-20)), C.woodDark, Enum.Material.Wood, Enum.PartType.Cylinder)
		end
	else
		leaf(9, Vector3.new(0, 2, 0))
	end
	for _, p in m:GetChildren() do
		if p:IsA("BasePart") and p.Name == "Leaves" and p.Size.X < 8 then p.CanCollide = false end
	end
	return m
end

local function rock(parent, x, z, size, rng)
	local g = Kit.ground(x, z)
	local p = Kit.block(parent, "Rock", Vector3.new(size, size * 0.7, size * 0.9), CFrame.new(x, g + size * 0.2, z) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6.28), rng:NextNumber(-0.3, 0.3)), rng:NextNumber() < 0.5 and C.rock or C.rockLight, Enum.Material.Slate)
	return p
end

local function flowers(parent, cx, cz, radius, n, rng)
	local cols = { Color3.fromRGB(255, 150, 190), Color3.fromRGB(255, 225, 110), C.white, Color3.fromRGB(190, 160, 255) }
	for _ = 1, n do
		local a, r = rng:NextNumber(0, 6.28), rng:NextNumber(0, radius)
		local x, z = cx + math.cos(a) * r, cz + math.sin(a) * r
		local f = Kit.ball(parent, "Flower", rng:NextNumber(1, 1.6), Kit.groundPos(x, z, 0.4), cols[rng:NextInteger(1, #cols)])
		f.CanCollide = false
		f.CanQuery = false
	end
end

local function mushroom(parent, x, z, scale, color)
	local g = Kit.ground(x, z)
	local m = Kit.model(parent, "Mushroom")
	Kit.cylUp(m, "Stem", 2.2 * scale, 0.9 * scale, Vector3.new(x, g + scale, z), C.cream)
	local cap = Kit.ellipsoid(m, "Cap", Vector3.new(3 * scale, 1.4 * scale, 3 * scale), CFrame.new(x, g + 2.2 * scale, z), color)
	return m, cap
end

----------------------------------------------------------------------------- VILLAGE
function M.BuildVillage(world)
	Kit.clear(world, "Village")
	local v = Kit.model(world, "Village")
	local shel = Kit.folder(world, "Shelters")
	local rng = Random.new(7)
	local cx, cz = 0, 90
	local g = Kit.ground(cx, cz)
	-- aplaina a praça: remove saliências acima do piso
	workspace.Terrain:FillCylinder(CFrame.new(cx, g + 5, cz), 9, 33, Enum.Material.Air)
	g = Kit.ground(cx, cz)

	-- praça: mosaico circular com "placas" como as da criatura
	Kit.cylUp(v, "Plaza", 1, 62, Vector3.new(cx, g + 0.1, cz), C.beige, Enum.Material.Slate)
	Kit.cylUp(v, "PlazaRing", 1.1, 44, Vector3.new(cx, g + 0.15, cz), C.rockLight, Enum.Material.Slate)
	Kit.cylUp(v, "PlazaInner", 1.2, 20, Vector3.new(cx, g + 0.2, cz), Color3.fromRGB(150, 134, 182), Enum.Material.Slate)
	for i = 0, 11 do
		local a = math.rad(i * 30)
		local s = Kit.block(v, "PlazaSeam", Vector3.new(0.5, 0.2, 11), CFrame.new(cx + math.cos(a) * 16, g + 0.72, cz + math.sin(a) * 16) * CFrame.Angles(0, -a + math.pi / 2, 0), C.turq, Enum.Material.Neon)
		s.Transparency = 0.45
		s.CanCollide = false
		s:SetAttribute("PulseFX", true)
	end

	-- spawn (de frente para a montanha)
	local sp = Instance.new("SpawnLocation")
	sp.Name = "VillageSpawn"
	sp.Anchored = true
	sp.Size = Vector3.new(12, 1, 12)
	sp.CFrame = CFrame.new(0, g + 0.4, 122)
	sp.Transparency = 1
	sp.CanCollide = false
	sp.Duration = 0
	sp.Neutral = true
	sp.Parent = v
	Kit.cylUp(v, "SpawnPad", 1, 14, Vector3.new(0, Kit.ground(0, 122) + 0.15, 122), C.beige, Enum.Material.Slate)

	-- casas (abrigo do lado sul = protegido do espirro que vem do norte)
	local walls = { C.cream, C.pink, C.paleBlue }
	local roofs = { C.roofTeal, C.roofCoral, C.roofLav, C.roofMustard }
	local houses = { { -46, 62 }, { -52, 100 }, { -42, 140 }, { 46, 62 }, { 52, 100 }, { 42, 140 } }
	for i, hp in houses do
		local hx, hz = hp[1], hp[2]
		local hg = Kit.ground(hx, hz)
		local m = Kit.model(v, "House" .. i)
		-- estilo "cabana de explorador": base de placa de pedra, enxaimel, telhado com beiral e cumeeira,
		-- janelas redondas, lâmpada de cristal, floreira e chaminé com fumaça
		local tall = (i % 3 == 2)
		local W, Hh, D = 20, tall and 18 or 13, 18
		local B = Vector3.new(hx, hg + Hh / 2 + 0.6, hz)
		Kit.ellipsoid(m, "Foundation", Vector3.new(W + 5, 4, D + 5), CFrame.new(hx, hg + 0.2, hz), Color3.fromRGB(150, 134, 182), Enum.Material.Slate, true)
		Kit.block(m, "Body", Vector3.new(W, Hh, D), CFrame.new(B), walls[(i - 1) % 3 + 1])
		for _, cx2 in { -1, 1 } do
			for _, cz2 in { -1, 1 } do
				Kit.block(m, "Timber", Vector3.new(1.2, Hh, 1.2), CFrame.new(hx + cx2 * (W / 2), B.Y, hz + cz2 * (D / 2)), C.woodDark, Enum.Material.Wood)
			end
		end
		Kit.block(m, "Beam", Vector3.new(W + 0.6, 1, D + 0.6), CFrame.new(hx, hg + 0.6 + (tall and 9 or Hh), hz), C.woodDark, Enum.Material.Wood)
		local roofC = roofs[(i - 1) % 4 + 1]
		local ry = B.Y + Hh / 2 + 4
		Kit.wedge(m, "RoofL", Vector3.new(D + 4, 8, W / 2 + 2.5), CFrame.new(hx - (W / 4 + 1.25), ry, hz) * CFrame.Angles(0, math.rad(90), 0), roofC)
		Kit.wedge(m, "RoofR", Vector3.new(D + 4, 8, W / 2 + 2.5), CFrame.new(hx + (W / 4 + 1.25), ry, hz) * CFrame.Angles(0, math.rad(-90), 0), roofC)
		Kit.cyl(m, "RidgeCap", D + 5, 1.6, CFrame.new(hx, ry + 4, hz) * CFrame.Angles(0, math.rad(90), 0), roofC:Lerp(Color3.new(0, 0, 0), 0.25))
		local chim = Kit.block(m, "Chimney", Vector3.new(2.8, 7, 2.8), CFrame.new(hx + 5, ry + 2.5, hz - 4), Color3.fromRGB(150, 134, 182), Enum.Material.Slate)
		local smoke = Instance.new("Smoke")
		smoke.Color = Color3.fromRGB(235, 235, 245)
		smoke.Opacity = 0.08
		smoke.RiseVelocity = 3
		smoke.Size = 2
		smoke.Parent = chim
		local face = hx < 0 and 1 or -1 -- porta virada para a praça
		local fx = hx + face * (W / 2 + 0.15)
		Kit.block(m, "Door", Vector3.new(0.6, 7, 4.5), CFrame.new(fx, hg + 4.1, hz), C.woodDark, Enum.Material.Wood)
		Kit.cyl(m, "DoorArch", 0.62, 4.5, CFrame.new(fx, hg + 7.6, hz), C.woodDark, Enum.Material.Wood)
		Kit.block(m, "Step", Vector3.new(2.5, 1, 6), CFrame.new(fx + face * 1.2, hg + 0.6, hz), C.rockLight, Enum.Material.Slate)
		local lamp = Kit.block(m, "DoorLamp", Vector3.new(1, 1.6, 1), CFrame.new(fx + face * 0.8, hg + 9, hz + 3.6), C.turq, Enum.Material.Neon)
		Kit.light(lamp, 10, 0.7, C.turq)
		for _, wz in { -5.5, 5.5 } do
			Kit.cyl(m, "WindowFrame", 0.5, 4.4, CFrame.new(fx, hg + 8, hz + wz), C.woodDark, Enum.Material.Wood)
			local w = Kit.cyl(m, "Window", 0.6, 3.4, CFrame.new(fx + face * 0.05, hg + 8, hz + wz), C.lamp, Enum.Material.Neon)
			w.Transparency = 0.3
			Kit.block(m, "FlowerBox", Vector3.new(1.4, 1, 4.2), CFrame.new(fx + face * 0.8, hg + 5.4, hz + wz), C.wood, Enum.Material.Wood)
			Kit.ball(m, "BoxFlowers", 1.6, Vector3.new(fx + face * 0.8, hg + 6.1, hz + wz), i % 2 == 0 and Color3.fromRGB(255, 150, 190) or Color3.fromRGB(255, 225, 110))
		end
		if tall then
			for _, wz in { -5, 5 } do
				local w2 = Kit.cyl(m, "WindowUp", 0.6, 3, CFrame.new(fx, hg + 14, hz + wz), C.lamp, Enum.Material.Neon)
				w2.Transparency = 0.3
			end
		end
		-- alpendre ao sul
		Kit.block(m, "Awning", Vector3.new(W + 2, 1, 10), CFrame.new(hx, hg + 10, hz + D / 2 + 5) * CFrame.Angles(math.rad(-8), 0, 0), roofC)
		for _, ax in { -W / 2, W / 2 } do
			Kit.cylUp(m, "Post", 9.5, 1, Vector3.new(hx + ax, hg + 4.5, hz + D / 2 + 9), C.wood, Enum.Material.Wood)
		end
		Kit.block(m, "Bench", Vector3.new(8, 1, 2.5), CFrame.new(hx, hg + 1.6, hz + D / 2 + 1.8), C.wood, Enum.Material.Wood)
		shelter(shel, "HouseShelter" .. i, Vector3.new(W + 2, 12, 11), CFrame.new(hx, hg + 5.5, hz + D / 2 + 5), 12)
	end

	-- lanternas
	for i = 0, 5 do
		local a = math.rad(i * 60)
		local x, z = cx + math.cos(a) * 34, cz + math.sin(a) * 34
		local lg = Kit.ground(x, z)
		local m = Kit.model(v, "Lantern")
		Kit.cylUp(m, "Pole", 10, 0.8, Vector3.new(x, lg + 5, z), C.woodDark, Enum.Material.Wood)
		local dir = Vector3.new(cx - x, 0, cz - z).Unit
		Kit.block(m, "Arm", Vector3.new(0.5, 0.5, 3.4), CFrame.lookAt(Vector3.new(x, lg + 9.6, z) + dir * 1.5, Vector3.new(x, lg + 9.6, z) + dir * 3), C.woodDark, Enum.Material.Wood)
		local lp = Vector3.new(x, lg + 8.4, z) + dir * 3
		Kit.block(m, "Chain", Vector3.new(0.15, 1.2, 0.15), CFrame.new(lp + Vector3.new(0, 0.9, 0)), C.woodDark)
		local lamp = Kit.block(m, "Lamp", Vector3.new(1.3, 2, 1.3), CFrame.new(lp) * CFrame.Angles(0, math.rad(45), 0), C.turq, Enum.Material.Glass)
		lamp.Transparency = 0.15
		local core = Kit.block(m, "LampCore", Vector3.new(0.6, 1.2, 0.6), CFrame.new(lp), C.lamp, Enum.Material.Neon)
		Kit.light(core, 16, 0.9, C.lamp)
	end
	-- quadro "como sobreviver" na praça
	Kit.sign(v, "SurviveBoard", "WHEN IT INHALES: HIDE!", Vector3.new(cx + 16, g, cz - 20), math.rad(-20), C.roofCoral)

	-- árvores, flores, cercas, bancos
	for _, tp in { { -28, 40 }, { 30, 36 }, { -70, 80 }, { 72, 120 }, { -24, 160 }, { 26, 165 }, { -75, 130 }, { 78, 78 } } do
		tree(v, tp[1], tp[2], rng, 1)
	end
	flowers(v, -20, 75, 10, 10, rng)
	flowers(v, 22, 108, 10, 10, rng)
	flowers(v, -10, 140, 12, 10, rng)
	flowers(v, 15, 60, 8, 8, rng)
	for i = 0, 2 do
		local a = math.rad(200 + i * 70)
		local x, z = cx + math.cos(a) * 24, cz + math.sin(a) * 24
		Kit.block(v, "PlazaBench", Vector3.new(7, 1, 2.5), CFrame.lookAt(Kit.groundPos(x, z, 1.4), Vector3.new(cx, g + 1.4, cz)) * CFrame.Angles(0, math.rad(90), 0), C.wood, Enum.Material.Wood)
	end
	for i = -3, 3 do
		if math.abs(i) > 0 then
			local x = i * 7
			local fz = 172
			local fg = Kit.ground(x, fz)
			Kit.cylUp(v, "FencePost", 4, 0.8, Vector3.new(x, fg + 1.8, fz), C.wood, Enum.Material.Wood)
			Kit.block(v, "FenceRail", Vector3.new(7, 0.6, 0.5), CFrame.new(x + 3.5, fg + 2.6, fz), C.wood, Enum.Material.Wood)
		end
	end

	-- cristal brilhante do tutorial (não esgota; cada jogador minera 1x)
	Kit.cylUp(v, "CrystalPedestal", 2, 9, Vector3.new(0, g + 0.6, 70), C.rockLight, Enum.Material.Slate)
	crystal(v, "Tutorial", 0, 70, g + 1.6)
	-- Sino calmante
	local bell = Kit.model(v, "CalmBell")
	local bx, bz = -20, 96
	local bg = Kit.ground(bx, bz)
	for _, s in { -1, 1 } do
		Kit.cylUp(bell, "Post", 11, 1, Vector3.new(bx + s * 4, bg + 5.5, bz), C.wood, Enum.Material.Wood)
	end
	Kit.block(bell, "Beam", Vector3.new(10, 1.2, 1.2), CFrame.new(bx, bg + 11, bz), C.woodDark, Enum.Material.Wood)
	local b = Kit.ellipsoid(bell, "Bell", Vector3.new(4.5, 5, 4.5), CFrame.new(bx, bg + 8, bz), C.gold, Enum.Material.Metal, true)
	b.CanQuery = true
	bell.PrimaryPart = b
	CS:AddTag(bell, "CalmBell")
	Kit.sign(v, "BellSign", "CALMING BELL", Vector3.new(bx - 7, bg, bz + 3), 0, C.roofTeal)

	-- NPC guia (feito de partes)
	local npc = Kit.model(v, "GuideNPC")
	local nx, nz = 14, 112
	local ng = Kit.ground(nx, nz)
	Kit.ellipsoid(npc, "Cloak", Vector3.new(4, 5.5, 4), CFrame.new(nx, ng + 2.7, nz), C.leaf3, nil, true)
	local nh = Kit.ball(npc, "Head", 3.2, Vector3.new(nx, ng + 6.2, nz), C.beige)
	Kit.ellipsoid(npc, "Beard", Vector3.new(2.6, 2.2, 1.2), CFrame.new(nx, ng + 5.2, nz - 1.3), C.white)
	Kit.ellipsoid(npc, "Hat", Vector3.new(4.4, 1, 4.4), CFrame.new(nx, ng + 7.6, nz), C.leaf1)
	Kit.ellipsoid(npc, "HatTop", Vector3.new(2.2, 2.4, 2.2), CFrame.new(nx, ng + 8.6, nz), C.leaf1)
	for _, s in { -1, 1 } do
		Kit.ball(npc, "Eye", 0.5, Vector3.new(nx + s * 0.6, ng + 6.5, nz - 1.5), C.dark)
	end
	npc.PrimaryPart = nh
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(160, 40)
	bb.StudsOffset = Vector3.new(0, 3, 0)
	bb.MaxDistance = 60
	bb.AlwaysOnTop = false
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = "Old Moss"
	t.TextColor3 = C.cream
	local st = Instance.new("UIStroke")
	st.Thickness = 2
	st.Parent = t
	t.Parent = bb
	bb.Parent = nh
	CS:AddTag(npc, "GuideNPC")

	-- bancada de ferramentas (decorativa)
	local tx, tz = -16, 116
	local tg = Kit.ground(tx, tz)
	Kit.block(v, "ToolTable", Vector3.new(8, 1, 4), CFrame.new(tx, tg + 3, tz), C.wood, Enum.Material.Wood)
	for _, s in { -1, 1 } do
		Kit.block(v, "TableLeg", Vector3.new(1, 3, 3.5), CFrame.new(tx + s * 3.4, tg + 1.4, tz), C.woodDark, Enum.Material.Wood)
		Kit.block(v, "PickDisplay", Vector3.new(0.5, 0.5, 4), CFrame.new(tx + s * 1.6, tg + 3.8, tz) * CFrame.Angles(0, 0.3 * s, 0), C.wood)
		Kit.block(v, "PickHead", Vector3.new(2.5, 0.6, 0.6), CFrame.new(tx + s * 1.6, tg + 3.8, tz - 1.8), C.turq, Enum.Material.Glass)
	end
	Kit.sign(v, "ToolSign", "DREAM PICKS", Vector3.new(tx - 6, tg, tz), 0, C.roofCoral)

	-- placas de direção
	Kit.sign(v, "SignHead", "GIANT'S HEAD (north)", Kit.groundPos(-6, 52), 0, C.roofLav)
	Kit.sign(v, "SignForest", "WHISPERING FOREST (east)", Kit.groundPos(34, 74), 0, C.roofTeal)
	Kit.sign(v, "SignCave", "HEART CAVE (west)", Kit.groundPos(-34, 74), 0, C.roofMustard)
	Kit.sign(v, "WelcomeSign", "THE SLEEPING VILLAGE", Kit.groundPos(8, 150), 0, C.roofCoral)

	-- pistas de que a ilha está viva: rachaduras luminosas na praça
	for i = 1, 4 do
		local a = i * 1.6
		local crack = Kit.block(v, "GlowCrack", Vector3.new(0.6, 0.3, 6 + i), CFrame.new(cx + math.cos(a) * 14, g + 0.32, cz + math.sin(a) * 14) * CFrame.Angles(0, a, 0), C.turq, Enum.Material.Neon)
		crack.Transparency = 0.35
		crack.CanCollide = false
		crack:SetAttribute("PulseFX", true)
	end

	crystal(v, "Dream", -60, 40)
	crystal(v, "Dream", 62, 150)
	crystal(v, "Dream", -64, 168)

	-- córrego + lagoa + ponte (balança durante o espirro: tag SwayBridge)
	local T = workspace.Terrain
	local creek = { Vector2.new(-118, 150), Vector2.new(-104, 118), Vector2.new(-92, 84), Vector2.new(-96, 52) }
	for ci = 1, #creek - 1 do
		local a, b = creek[ci], creek[ci + 1]
		for k = 0, 8 do
			local p = a:Lerp(b, k / 8)
			local pg = Kit.ground(p.X, p.Y)
			T:FillBall(Vector3.new(p.X, pg + 1, p.Y), 7, Enum.Material.Air)
			T:FillBlock(CFrame.new(p.X, pg - 3.2, p.Y), Vector3.new(8, 3, 8), Enum.Material.Water)
		end
	end
	local pondC = Vector3.new(-120, Kit.ground(-120, 158), 158)
	T:FillCylinder(CFrame.new(pondC + Vector3.new(0, 2, 0)), 8, 16, Enum.Material.Air)
	T:FillCylinder(CFrame.new(pondC - Vector3.new(0, 3.5, 0)), 3, 15, Enum.Material.Water)
	for _ = 1, 6 do
		local a = rng:NextNumber(0, 6.28)
		local lily = Kit.cylUp(v, "LilyPad", 0.3, rng:NextNumber(2, 3.2), pondC + Vector3.new(math.cos(a) * 8, -3.3, math.sin(a) * 8), C.leaf2)
		lily.CanCollide = false
	end
	local bridge = Kit.model(v, "CreekBridge")
	local bp = Vector3.new(-92, 0, 82)
	local bg = math.max(Kit.ground(-80, 81), Kit.ground(-104, 82))
	for k = -4, 4 do
		local plank = Kit.block(bridge, "Plank", Vector3.new(2.2, 0.6, 7), CFrame.new(bp.X + k * 2.4, bg + 1 + math.cos(k / 4 * 1.3) * 1.2, bp.Z), k % 2 == 0 and C.wood or C.woodDark, Enum.Material.Wood)
		plank:SetAttribute("Plank", k)
	end
	for _, s in { -1, 1 } do
		for _, e in { -1, 1 } do
			Kit.cylUp(bridge, "Post", 5, 0.8, Vector3.new(bp.X + e * 11, bg + 2.5, bp.Z + s * 3.6), C.woodDark, Enum.Material.Wood)
		end
		local rail = Kit.block(bridge, "Rope", Vector3.new(22, 0.3, 0.3), CFrame.new(bp.X, bg + 4.4, bp.Z + s * 3.6), C.beige)
		rail.CanCollide = false
	end
	CS:AddTag(bridge, "SwayBridge")
	return "village ok"
end

----------------------------------------------------------------------------- FOREST
function M.BuildForest(world, isPathNear)
	Kit.clear(world, "Forest")
	local f = Kit.model(world, "Forest")
	local shel = Kit.folder(world, "Shelters")
	local rng = Random.new(42)
	local cx, cz = 140, -10
	local placed = {}
	local function free(x, z, r)
		if isPathNear(x, z, 9) then return false end
		for _, p in placed do
			if (p - Vector2.new(x, z)).Magnitude < r then return false end
		end
		return true
	end
	-- cogumelos gigantes (abrigos)
	for i, mp in { { 108, 22 }, { 168, -48 }, { 160, 40 } } do
		local x, z = mp[1], mp[2]
		local g = Kit.ground(x, z)
		local m = Kit.model(f, "GiantMushroom" .. i)
		Kit.cylUp(m, "Stem", 15, 5, Vector3.new(x, g + 7, z), C.cream)
		local cap = Kit.ellipsoid(m, "Cap", Vector3.new(32, 11, 32), CFrame.new(x, g + 15.5, z), i == 2 and C.purple or C.softRed, nil, true)
		cap.CanQuery = true
		for j = 1, 5 do
			local a = j * 1.25
			Kit.ellipsoid(m, "Spot", Vector3.new(4, 1.4, 4), CFrame.new(x + math.cos(a) * 9, g + 19.6, z + math.sin(a) * 9) * CFrame.Angles(math.sin(a) * 0.3, 0, math.cos(a) * 0.3), C.cream)
		end
		shelter(shel, "MushroomShelter" .. i, Vector3.new(24, 13, 24), CFrame.new(x, g + 6.5, z), 24)
		table.insert(placed, Vector2.new(x, z))
	end
	-- árvores
	local n = 0
	local tries = 0
	while n < 34 and tries < 400 do
		tries += 1
		local a, r = rng:NextNumber(0, 6.28), math.sqrt(rng:NextNumber()) * 88
		local x, z = cx + math.cos(a) * r, cz + math.sin(a) * r
		if free(x, z, 13) then
			tree(f, x, z, rng)
			table.insert(placed, Vector2.new(x, z))
			n += 1
		end
	end
	-- arbustos, pedras, cogumelos pequenos
	for _ = 1, 26 do
		local a, r = rng:NextNumber(0, 6.28), rng:NextNumber(0, 92)
		local x, z = cx + math.cos(a) * r, cz + math.sin(a) * r
		if free(x, z, 5) then
			local b = Kit.ball(f, "Bush", rng:NextNumber(4, 7), Kit.groundPos(x, z, 0.8), rng:NextNumber() < 0.5 and C.leaf1 or C.leaf4)
			b.CanCollide = false
		end
	end
	for _ = 1, 12 do
		local a, r = rng:NextNumber(0, 6.28), rng:NextNumber(10, 92)
		local x, z = cx + math.cos(a) * r, cz + math.sin(a) * r
		if free(x, z, 6) then rock(f, x, z, rng:NextNumber(4, 9), rng) end
	end
	local mushC = { C.softRed, C.purple, Color3.fromRGB(255, 160, 200), C.orange }
	for _ = 1, 14 do
		local a, r = rng:NextNumber(0, 6.28), rng:NextNumber(5, 90)
		local x, z = cx + math.cos(a) * r, cz + math.sin(a) * r
		if free(x, z, 3) then mushroom(f, x, z, rng:NextNumber(1, 1.8), mushC[rng:NextInteger(1, #mushC)]) end
	end
	flowers(f, 120, -30, 20, 14, rng)
	flowers(f, 165, 20, 18, 12, rng)
	-- vaga-lumes / espíritos da floresta (animados no cliente: tag Wisp)
	for _ = 1, 16 do
		local a, r = rng:NextNumber(0, 6.28), rng:NextNumber(5, 85)
		local x, z = cx + math.cos(a) * r, cz + math.sin(a) * r
		local w = Kit.ball(f, "Wisp", 0.9, Kit.groundPos(x, z, rng:NextNumber(3, 9)), rng:NextNumber() < 0.5 and C.turq or Color3.fromRGB(255, 230, 140), Enum.Material.Neon)
		w.CanCollide = false
		w.CanQuery = false
		CS:AddTag(w, "Wisp")
	end

	-- Árvore Sussurrante (segredo)
	local wx, wz = 196, -58
	local wg = Kit.ground(wx, wz)
	local wt = Kit.model(f, "WhisperingTree")
	Kit.cylUp(wt, "Trunk", 26, 7, Vector3.new(wx, wg + 12, wz), C.woodDark, Enum.Material.Wood)
	for i, d in { { 0, 30, 0, 22 }, { -7, 26, 5, 15 }, { 8, 27, -4, 16 }, { 2, 36, 2, 13 } } do
		Kit.ball(wt, "Canopy", d[4], Vector3.new(wx + d[1], wg + d[2], wz + d[3]), i % 2 == 0 and C.roofLav or C.purple)
	end
	for i = 1, 6 do
		local a = i * 1.05
		local o = Kit.ball(wt, "Wisp", 1.4, Vector3.new(wx + math.cos(a) * 11, wg + 22 + (i % 3) * 4, wz + math.sin(a) * 11), C.turq, Enum.Material.Neon)
		o.CanCollide = false
	end
	local trunk = wt:FindFirstChild("Trunk")
	wt.PrimaryPart = trunk
	wt:SetAttribute("SecretId", "WhisperingTree")
	CS:AddTag(wt, "SecretProp")

	-- Pedra Viva (segredo)
	local lx, lz = 92, -52
	local lg = Kit.ground(lx, lz)
	local lr = Kit.model(f, "LivingRock")
	local body = Kit.ball(lr, "Body", 7, Vector3.new(lx, lg + 2.6, lz), C.rock, Enum.Material.Slate)
	Kit.ellipsoid(lr, "Moss", Vector3.new(5.5, 2, 5.5), CFrame.new(lx, lg + 5.8, lz), C.grass)
	for _, s in { -1, 1 } do
		local e = Kit.ellipsoid(lr, "Eye", Vector3.new(1.1, 0.25, 0.5), CFrame.new(lx + s * 1.3, lg + 3.6, lz + 3.3), C.dark)
		e:SetAttribute("RockEye", true)
	end
	lr.PrimaryPart = body
	lr:SetAttribute("SecretId", "LivingRock")
	CS:AddTag(lr, "SecretProp")

	-- tronco oco (abrigo extra no caminho)
	local ox, oz = 74, 52
	local og = Kit.ground(ox, oz)
	local log = Kit.model(f, "HollowLog")
	Kit.cyl(log, "LogTop", 22, 3, CFrame.new(ox, og + 9, oz), C.wood, Enum.Material.Wood)
	Kit.block(log, "Roof", Vector3.new(22, 1.5, 11), CFrame.new(ox, og + 8, oz + 1), C.woodDark, Enum.Material.Wood)
	for _, s in { -1, 1 } do
		Kit.block(log, "Wall", Vector3.new(1.5, 8, 9), CFrame.new(ox + s * 10, og + 3.5, oz + 1), C.wood, Enum.Material.Wood)
	end
	Kit.ellipsoid(log, "Moss", Vector3.new(18, 3, 6), CFrame.new(ox, og + 10.5, oz), C.grass)
	shelter(shel, "LogShelter", Vector3.new(18, 8, 10), CFrame.new(ox, og + 3.5, oz + 1), 12)

	-- cristais
	for _, cp in { { 110, -20 }, { 130, 20 }, { 150, -70 }, { 175, 5 }, { 190, -25 }, { 125, -55 }, { 85, 0 }, { 200, 30 }, { 145, 60 } } do
		crystal(f, "Dream", cp[1], cp[2])
	end
	crystal(f, "Glowing", 206, -70)
	return "forest ok"
end

----------------------------------------------------------------------------- CAVE
function M.BuildCave(world)
	Kit.clear(world, "HeartCave")
	local cv = Kit.model(world, "HeartCave")
	local shel = Kit.folder(world, "Shelters")
	local cx, cz = -150, -20
	local g = Kit.ground(cx, cz)
	for deg = 0, 345, 22.5 do
		local off = ((deg + 180) % 360) - 180
		local SK, SKD = Color3.fromRGB(168, 152, 198), Color3.fromRGB(126, 110, 162)
		if math.abs(off) > 30 then -- entrada para +X (leste)
			local a = math.rad(deg)
			Kit.ball(cv, "Wall", 27, Vector3.new(cx + math.cos(a) * 34, g + 8, cz + math.sin(a) * 34), deg % 45 == 0 and SK or SKD)
		end
		local a2 = math.rad(deg + 11)
		Kit.ball(cv, "Upper", 24, Vector3.new(cx + math.cos(a2) * 29, g + 24, cz + math.sin(a2) * 29), SK)
	end
	for i = 0, 3 do
		local a = math.rad(i * 90 + 45)
		Kit.ball(cv, "Roof", 30, Vector3.new(cx + math.cos(a) * 13, g + 34, cz + math.sin(a) * 13), Color3.fromRGB(126, 110, 162))
	end
	Kit.ball(cv, "RoofTop", 32, Vector3.new(cx, g + 40, cz), Color3.fromRGB(168, 152, 198))
	Kit.ellipsoid(cv, "RoofMoss", Vector3.new(44, 12, 44), CFrame.new(cx, g + 54, cz), C.grass)
	Kit.ellipsoid(cv, "RoofPlate", Vector3.new(30, 8, 22), CFrame.new(cx + 6, g + 56, cz - 4) * CFrame.Angles(0, 0.6, 0.15), Color3.fromRGB(126, 110, 162))
	-- arco da entrada com "costelas" (como entrar no corpo da criatura)
	Kit.ball(cv, "ArchTop", 20, Vector3.new(cx + 36, g + 26, cz), Color3.fromRGB(126, 110, 162))
	for r = -1, 1, 2 do
		for k = 0, 2 do
			local rib = Kit.ellipsoid(cv, "Rib", Vector3.new(3, 26, 4), CFrame.new(cx + 30 + k * 5, g + 13, cz + r * (11 - k)) * CFrame.Angles(math.rad(-22 * r), 0, 0), C.beige)
			rib.CanCollide = false
		end
	end
	local mouthGlow = Kit.cylUp(cv, "EntranceGlow", 0.3, 18, Vector3.new(cx + 34, g + 0.4, cz), C.purple, Enum.Material.Neon)
	mouthGlow.Transparency = 0.6
	mouthGlow.CanCollide = false
	mouthGlow:SetAttribute("PulseFX", true)
	Kit.sign(cv, "CaveSign", "HEART CAVE", Vector3.new(cx + 50, g, cz + 14), math.rad(90), C.roofMustard)

	-- coração
	local heart = Kit.model(cv, "Heart")
	local hp = Vector3.new(cx - 12, g + 11, cz)
	Kit.ellipsoid(heart, "Pedestal", Vector3.new(16, 8, 16), CFrame.new(hp.X, g + 1.5, hp.Z), C.purple, nil, true)
	local core = Kit.ellipsoid(heart, "Core", Vector3.new(13, 16, 12), CFrame.new(hp) * CFrame.Angles(0, 0, math.rad(8)), Color3.fromRGB(228, 74, 124))
	local shell = Kit.ellipsoid(heart, "Glow", Vector3.new(18, 21, 17), CFrame.new(hp), Color3.fromRGB(255, 115, 165), Enum.Material.Neon)
	shell.Transparency = 0.78
	Kit.light(core, 34, 2, Color3.fromRGB(255, 110, 160))
	heart.PrimaryPart = core
	CS:AddTag(heart, "Heart")
	for i = 0, 5 do
		local a = i * 1.05
		local target = Vector3.new(cx + math.cos(a) * 26, g + 2 + (i % 2) * 14, cz + math.sin(a) * 26)
		local mid = (hp + target) / 2
		local len = (target - hp).Magnitude
		local vein = Kit.part(heart, "Vein", Vector3.new(0.8, 0.8, len), CFrame.lookAt(mid, target), C.purple, Enum.Material.Neon)
		vein.CanCollide = false
		vein.Transparency = 0.3
	end
	-- plataformas até o cristal especial
	for i, pp in { { -138, -40, 4 }, { -148, -47, 8.5 }, { -160, -45, 13 } } do
		Kit.cylUp(cv, "Ledge" .. i, 2, 9, Vector3.new(pp[1], g + pp[3], pp[2]), C.rockLight, Enum.Material.Slate)
	end
	crystal(cv, "Glowing", -160, -45, g + 14)
	for _, cp in { { -140, -5 }, { -165, 5 }, { -150, 8 } } do
		local c = crystal(cv, "Dream", cp[1], cp[2])
		Kit.light(c.PrimaryPart, 12, 0.8, C.turq)
	end
	for _, cp in { { -102, -30 }, { -118, 30 }, { -190, 30 } } do
		crystal(cv, "Dream", cp[1], cp[2])
	end
	shelter(shel, "CaveShelter", Vector3.new(50, 26, 50), CFrame.new(cx - 3, g + 11, cz), nil)
	secretZone(cv, "HiddenHeart", Vector3.new(26, 22, 26), hp)
	return "cave ok"
end

----------------------------------------------------------------------------- HEAD SURROUNDINGS + ZONES
function M.BuildHeadArea(world)
	Kit.clear(world, "HeadArea")
	local ha = Kit.model(world, "HeadArea")
	local shel = Kit.folder(world, "Shelters")
	local rng = Random.new(99)
	-- tambor do trovão (acorda a criatura)
	local dx, dz = 12, -62
	local dg = Kit.ground(dx, dz)
	local drum = Kit.model(ha, "WakeDrum")
	local body = Kit.cylUp(drum, "Drum", 6, 9, Vector3.new(dx, dg + 3, dz), C.softRed)
	Kit.cylUp(drum, "Skin", 0.4, 8.6, Vector3.new(dx, dg + 6.1, dz), C.cream)
	Kit.cylUp(drum, "RimTop", 0.8, 9.4, Vector3.new(dx, dg + 5.8, dz), C.gold, Enum.Material.Metal)
	Kit.cylUp(drum, "RimBottom", 0.8, 9.4, Vector3.new(dx, dg + 0.4, dz), C.gold, Enum.Material.Metal)
	drum.PrimaryPart = body
	CS:AddTag(drum, "WakeDrum")
	Kit.sign(ha, "DrumSign", "THUNDER DRUM - DON'T!", Vector3.new(dx + 9, dg, dz + 2), 0, C.softRed)
	-- arco de pedra perto da cabeça (abrigo)
	local ax, az = -48, -128
	local ag = Kit.ground(ax, az)
	for _, s in { -1, 1 } do
		Kit.block(ha, "ArchPillar", Vector3.new(5, 12, 6), CFrame.new(ax + s * 8, ag + 5, az) * CFrame.Angles(0, 0, math.rad(4 * s)), C.rockDark, Enum.Material.Slate)
	end
	Kit.block(ha, "ArchSlab", Vector3.new(22, 4, 14), CFrame.new(ax, ag + 12.5, az + 2), C.rock, Enum.Material.Slate)
	Kit.ellipsoid(ha, "ArchMoss", Vector3.new(18, 3, 11), CFrame.new(ax, ag + 14.8, az + 2), C.grass)
	shelter(shel, "RockArchShelter", Vector3.new(14, 10, 12), CFrame.new(ax, ag + 5, az + 4), 13)
	-- arco de pedra oeste
	local bx, bz = -84, 38
	local bg = Kit.ground(bx, bz)
	for _, s in { -1, 1 } do
		Kit.block(ha, "ArchPillar", Vector3.new(5, 11, 6), CFrame.new(bx + s * 7, bg + 4.5, bz), C.rock, Enum.Material.Slate)
	end
	Kit.block(ha, "ArchSlab", Vector3.new(20, 3.5, 13), CFrame.new(bx, bg + 11.5, bz + 2), C.rockDark, Enum.Material.Slate)
	shelter(shel, "WestArchShelter", Vector3.new(12, 10, 11), CFrame.new(bx, bg + 5, bz + 3), 12)
	-- pedras e cristais na base da montanha
	for _ = 1, 10 do
		local x, z = rng:NextNumber(-90, 90), rng:NextNumber(-185, -120)
		if math.abs(x) > 14 then rock(ha, x, z, rng:NextNumber(4, 10), rng) end
	end
	for _, cp in { { -38, -168 }, { 40, -160 }, { 28, -110 }, { -25, -95 } } do
		crystal(ha, "Dream", cp[1], cp[2])
	end
	crystal(ha, "Glowing", 62, -150)
	for _, tp in { { -70, -90 }, { 70, -95 }, { -95, -140 }, { 95, -130 }, { 55, -40 }, { -50, -30 } } do
		tree(ha, tp[1], tp[2], rng)
	end
	flowers(ha, 0, -150, 30, 14, rng)

	-- zonas
	local zones = Kit.folder(world, "Zones")
	zones:ClearAllChildren()
	region(zones, "Village", Vector3.new(140, 70, 140), Vector3.new(0, 10, 100))
	region(zones, "Forest", Vector3.new(200, 90, 200), Vector3.new(140, 15, -10))
	region(zones, "Cave", Vector3.new(90, 60, 90), Vector3.new(-150, 15, -20))
	region(zones, "Head", Vector3.new(260, 140, 160), Vector3.new(0, 40, -200))
	-- na frente das narinas (queixo apoiado na borda norte)
	secretZone(zones, "GiantsBreath", Vector3.new(46, 26, 26), Vector3.new(0, Kit.ground(0, -212) + 8, -212))
	return "head area ok"
end

function M.Init(kit)
	Kit = kit
	C = kit.C
end

return M
