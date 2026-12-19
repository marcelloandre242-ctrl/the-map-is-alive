--!nonstrict
-- CreatureBuilder v2: "Mossback", guardião ancestral cuja COSTAS é a ilha.
-- Cabeça (Model animado no cliente) apoia o queixo na borda norte e olha para trás, para a vila;
-- pescoço curvado sai do ombro nordeste; 4 patas com ombro/cotovelo/pata; placas (escamas de pedra) na borda;
-- cauda enrolada ao sul; respiradouros vivos nas costas. Colisão da cabeça = esferas estáticas invisíveis.
-- Atributos: Role (Rigid, Lid, EyeWhite, Iris, Pupil, Brow, Jaw, Nostril, Pivot, Hinge), Side (L/R),
-- BodyRole (Breath, Leg, Neck, Seam), LegId.
local CS = game:GetService("CollectionService")
local M = {}

function M.Build(Kit, Layout)
	local C = Kit.C
	local SKIN = Color3.fromRGB(168, 152, 198)
	local SKIN_D = Color3.fromRGB(126, 110, 162)
	local SKIN_L = Color3.fromRGB(196, 184, 220)
	local BELLY = Color3.fromRGB(222, 204, 178)
	local world = Kit.folder(workspace, "World")
	Kit.clear(world, "Creature")
	local root = Kit.model(world, "Creature")
	local body = Kit.model(root, "Body")
	local head = Kit.model(root, "Head")
	local coll = Kit.folder(root, "Collision")
	local E = Kit.ellipsoid

	local S = Layout.HeadScale or 1.5
	local H: Vector3 = Layout.Head
	local headCF = CFrame.lookAt(H, Layout.HeadLook or (H + Vector3.new(0, 0, 1)))
	local function L(x, y, f) return headCF * CFrame.new(x * S, y * S, -f * S) end
	local function V(x, y, z) return Vector3.new(x * S, y * S, z * S) end
	local function tag(p, role, side)
		p:SetAttribute("Role", role)
		if side then p:SetAttribute("Side", side) end
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		return p
	end
	local function HE(name, size, cf, color, mat, role, side)
		return tag(E(head, name, size * S, cf, color, mat), role or "Rigid", side)
	end

	---------------------------------------------------------------- CABEÇA
	local pivot = Kit.block(head, "Pivot", Vector3.new(4, 4, 4), L(0, -30, -30), C.rock)
	pivot.Transparency = 1
	tag(pivot, "Pivot")
	head.PrimaryPart = pivot

	HE("Skull", Vector3.new(124, 86, 112), L(0, 0, 0), SKIN)
	-- focinho na cor da pele (bege só no queixo) para o rosto não parecer "um rosto dentro do rosto"
	HE("Snout", Vector3.new(78, 40, 52), L(0, -19, 44), SKIN_L)
	HE("SnoutTop", Vector3.new(58, 16, 40), L(0, -4, 46), SKIN)
	HE("MouthLine", Vector3.new(64, 3, 24), L(0, -33, 57), Color3.fromRGB(70, 40, 80))
	HE("Chin", Vector3.new(70, 22, 44), L(0, -40, 34), BELLY)
	HE("MossCap", Vector3.new(92, 26, 82), L(0, 32, -12), C.grass)
	HE("MossCap2", Vector3.new(58, 18, 50), L(-18, 38, -22), C.leaf2)
	HE("Forehead", Vector3.new(84, 30, 40), L(0, 22, 30), SKIN)
	-- placas (escamas) no topo/nuca: continuam o tema do corpo
	for i = 0, 3 do
		HE("NapePlate", Vector3.new(44 - i * 4, 14, 30), L(0, 40 - i * 7, -30 - i * 18) * CFrame.Angles(math.rad(25 + i * 10), 0, 0), i % 2 == 0 and SKIN_D or SKIN)
	end
	for _, s in { -1, 1 } do
		-- bochechas: placas de pedra com costura luminosa
		HE("CheekPlate", Vector3.new(30, 38, 10), L(54 * s, -8, 22) * CFrame.Angles(0, math.rad(52 * s), math.rad(8 * s)), SKIN_D)
		local seam = HE("CheekSeam", Vector3.new(24, 2, 3), L(57 * s, -8, 24) * CFrame.Angles(0, math.rad(52 * s), math.rad(8 * s)), C.turq, Enum.Material.Neon)
		seam.Transparency = 0.2
		local glow = HE("CheekGlow", Vector3.new(9, 6, 3), L(46 * s, -16, 33) * CFrame.Angles(0, math.rad(45 * s), 0), C.purple, Enum.Material.Neon)
		glow.Transparency = 0.25
		-- chifres naturais curvos (3 segmentos) com ponta de cristal
		local base = L(42 * s, 38, -4)
		HE("HornBase", Vector3.new(16, 24, 16), base * CFrame.Angles(math.rad(-20), 0, math.rad(-30 * s)) * CFrame.new(0, 6 * S, 0), SKIN_L)
		HE("HornMid", Vector3.new(11, 20, 11), base * CFrame.Angles(math.rad(-45), 0, math.rad(-38 * s)) * CFrame.new(0, 20 * S, -2 * S), SKIN_L)
		local tip = Kit.block(head, "HornTip", V(6, 14, 6), base * CFrame.Angles(math.rad(-70), 0, math.rad(-44 * s)) * CFrame.new(0, 31 * S, -8 * S), C.turq, Enum.Material.Glass)
		tip.Transparency = 0.1
		tag(tip, "Rigid")
		-- orelhas/barbatanas
		HE("Fin", Vector3.new(10, 30, 34), L(62 * s, 12, -14) * CFrame.Angles(0, math.rad(-10 * s), math.rad(-26 * s)), SKIN_D)
	end
	-- árvores no topo da cabeça (parece uma montanha dormindo)
	for i, d in { { -24, 46, -38 }, { 28, 45, -30 }, { 4, 49, -54 }, { -40, 40, -4 } } do
		tag(Kit.cylUp(head, "TopTrunk", 10 * S, 2.2 * S, L(d[1], d[2] + 4, d[3]).Position, C.woodDark), "Rigid")
		tag(Kit.ball(head, "TopLeaves", (11 + (i % 2) * 3) * S, L(d[1], d[2] + 11, d[3]).Position, i % 2 == 0 and C.leaf1 or C.leaf4), "Rigid")
	end
	-- olhos
	for _, s in { -1, 1 } do
		local side = s < 0 and "L" or "R"
		local ex, ey = 31 * s, 13
		HE("Socket", Vector3.new(34, 31, 10), L(ex, ey, 41), C.dark, nil, "Rigid", side)
		HE("EyeWhite", Vector3.new(27, 24, 14), L(ex, ey, 44), C.white, nil, "EyeWhite", side)
		HE("Iris", Vector3.new(14, 14, 4), L(ex, ey, 50.5), Color3.fromRGB(60, 210, 195), Enum.Material.Neon, "Iris", side)
		HE("Pupil", Vector3.new(6.5, 8.5, 3), L(ex, ey, 52), C.dark, nil, "Pupil", side)
		HE("Spark", Vector3.new(2.8, 2.8, 1.2), L(ex + 2.8, ey + 3, 53.4), C.white, Enum.Material.Neon, "Pupil", side)
		HE("Lid", Vector3.new(33, 30, 16), L(ex, ey, 47), SKIN, nil, "Lid", side)
		HE("Brow", Vector3.new(36, 9, 15), L(ex, 30, 44) * CFrame.Angles(0, 0, math.rad(7 * s)), SKIN_D, nil, "Brow", side)
		HE("Nostril", Vector3.new(7, 2.6, 3), L(10 * s, -14, 68) * CFrame.Angles(math.rad(-20), 0, math.rad(-18 * s)), SKIN_D, nil, "Nostril", side)
		-- linha dos cílios: deixa claro que são OLHOS FECHADOS quando dorme
		HE("Lash", Vector3.new(26, 2.4, 4), L(ex, ey - 3, 54.5), Color3.fromRGB(60, 40, 85), nil, "Lash", side)
		for k = -1, 1 do
			HE("LashTip", Vector3.new(2, 5, 2), L(ex + k * 8, ey - 6.5, 54) * CFrame.Angles(0, 0, math.rad(k * 20)), Color3.fromRGB(60, 40, 85), nil, "Lash", side)
		end
	end
	local so = Kit.block(head, "SneezeOrigin", Vector3.new(1, 1, 1), L(0, -12, 80), C.white)
	so.Transparency = 1
	tag(so, "Rigid")
	-- olhos começam fechados (o animador do cliente mostra quando abrem)
	for _, p in head:GetChildren() do
		local r = p:GetAttribute("Role")
		if r == "EyeWhite" or r == "Iris" or r == "Pupil" then p.Transparency = 1 end
	end
	-- boca
	HE("MouthInner", Vector3.new(66, 26, 40), L(0, -33, 46), Color3.fromRGB(70, 30, 70))
	HE("Jaw", Vector3.new(76, 18, 54), L(0, -40, 42), BELLY, nil, "Jaw")
	HE("Tongue", Vector3.new(40, 8, 28), L(0, -36, 46), Color3.fromRGB(240, 130, 160), nil, "Jaw")
	for i = -2, 2 do
		local t = Kit.wedge(head, "Tooth", V(3, 5, 4), L(i * 9, -31, 64 - math.abs(i) * 3) * CFrame.Angles(0, math.pi, 0), C.white)
		tag(t, "Jaw")
	end
	local hinge = Kit.block(head, "JawHinge", Vector3.new(2, 2, 2), L(0, -34, 18), C.white)
	hinge.Transparency = 1
	tag(hinge, "Hinge")

	-- colisão estática da cabeça
	local function collBall(name, d, pos)
		local b = Kit.ball(coll, name, d, pos, C.rock)
		b.Transparency = 1
		b.CastShadow = false
		return b
	end
	collBall("HeadCore", 84 * S, H)
	collBall("HeadL", 70 * S, L(-24, 0, 0).Position)
	collBall("HeadR", 70 * S, L(24, 0, 0).Position)
	collBall("Snout", 44 * S, L(0, -22, 44).Position)

	---------------------------------------------------------------- CORPO
	local function bodyPart(p, role)
		p:SetAttribute("BodyRole", role or "Breath")
		return p
	end
	-- pescoço curvado (bolas com colisão = caminhável) do ombro NE até a nuca
	local neck = Kit.model(body, "Neck")
	local NECK_KEYS = {
		{ 150, -14, -195, 86 }, { 180, -8, -246, 84 }, { 172, -2, -298, 80 },
		{ 136, 6, -346, 76 }, { 90, 18, -380, 72 }, { 45, 34, -395, 66 },
	}
	-- interpola pontos intermediários para um pescoço liso (sem efeito "colar de contas")
	local NECK = {}
	for i = 1, #NECK_KEYS - 1 do
		local a, b = NECK_KEYS[i], NECK_KEYS[i + 1]
		for k = 0, 2 do
			local t = k / 3
			table.insert(NECK, { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, a[4] + (b[4] - a[4]) * t, k == 0 })
		end
	end
	table.insert(NECK, { 45, 34, -395, 66, true })
	for i, n in NECK do
		local pos = Vector3.new(n[1], n[2], n[3])
		local b = Kit.ball(neck, "NeckSeg" .. i, n[4], pos, SKIN)
		bodyPart(b, "Neck")
		b:SetAttribute("Index", i)
		if not n[5] then continue end
		local top = pos + Vector3.new(0, n[4] * 0.42, 0)
		local nxt = NECK[math.min(i + 1, #NECK)]
		local dir = (Vector3.new(nxt[1], 0, nxt[3]) - Vector3.new(n[1], 0, n[3]))
		if dir.Magnitude < 1 then dir = Vector3.new(-1, 0, 0) end
		local cf = CFrame.lookAt(top, top + dir.Unit)
		bodyPart(E(neck, "NeckMoss", Vector3.new(n[4] * 0.6, 8, n[4] * 0.7), cf * CFrame.new(0, 2, 0), i % 2 == 0 and C.grass or C.leaf3), "Neck")
		bodyPart(E(neck, "NeckPlate", Vector3.new(n[4] * 0.42, 9, n[4] * 0.35), cf * CFrame.new(0, 6, 6), SKIN_D), "Neck")
		local seam = Kit.block(neck, "NeckSeam", Vector3.new(n[4] * 0.36, 0.6, 1), cf * CFrame.new(0, 7.5, 12), C.turq, Enum.Material.Neon)
		seam.CanCollide = false
		bodyPart(seam, "Seam")
	end

	-- patas: ombro (emerge da borda) -> cotovelo -> pata com dedos e garras
	local LEGS = {
		{ id = "FL", sh = Vector3.new(-212, -16, -150), el = Vector3.new(-262, -4, -168), paw = Vector3.new(-284, -3, -200), yaw = math.rad(-20) },
		{ id = "FR", sh = Vector3.new(222, -16, -96), el = Vector3.new(268, -4, -112), paw = Vector3.new(288, -3, -142), yaw = math.rad(20) },
		{ id = "BL", sh = Vector3.new(-200, -16, 172), el = Vector3.new(-248, -4, 190), paw = Vector3.new(-266, -3, 158), yaw = math.rad(-35) },
		{ id = "BR", sh = Vector3.new(204, -16, 178), el = Vector3.new(252, -4, 196), paw = Vector3.new(270, -3, 164), yaw = math.rad(35) },
	}
	for _, lg in LEGS do
		local m = Kit.model(body, "Leg_" .. lg.id)
		m:SetAttribute("LegId", lg.id)
		local function legPart(p) p:SetAttribute("BodyRole", "Leg") p:SetAttribute("LegId", lg.id) return p end
		legPart(Kit.ball(m, "Shoulder", 82, lg.sh, SKIN))
		legPart(E(m, "ShoulderPlate", Vector3.new(50, 12, 44), CFrame.lookAt(lg.sh + Vector3.new(0, 33, 0), lg.el + Vector3.new(0, 30, 0)) * CFrame.Angles(math.rad(-15), 0, 0), SKIN_D))
		legPart(E(m, "ShoulderMoss", Vector3.new(36, 8, 30), CFrame.new(lg.sh + Vector3.new(0, 39, 0)), C.grass))
		local mid = (lg.sh + lg.el) / 2
		legPart(E(m, "UpperArm", Vector3.new(44, 44, (lg.el - lg.sh).Magnitude + 30), CFrame.lookAt(mid, lg.el), SKIN))
		legPart(Kit.ball(m, "Elbow", 40, lg.el, SKIN_L))
		local mid2 = (lg.el + lg.paw) / 2
		legPart(E(m, "Forearm", Vector3.new(30, 26, (lg.paw - lg.el).Magnitude + 18), CFrame.lookAt(mid2, lg.paw), SKIN))
		local pcf = CFrame.new(lg.paw) * CFrame.Angles(0, lg.yaw + (lg.id:sub(1, 1) == "B" and math.pi or 0) * 0, 0)
		local fwd = (Vector3.new(lg.paw.X, 0, lg.paw.Z) - Vector3.new(lg.el.X, 0, lg.el.Z)).Unit
		pcf = CFrame.lookAt(lg.paw, lg.paw + fwd)
		legPart(E(m, "Paw", Vector3.new(46, 18, 54), pcf, SKIN_L))
		legPart(E(m, "PawMoss", Vector3.new(26, 6, 30), pcf * CFrame.new(0, 8, 4), C.leaf2))
		for t = -1, 1 do
			local toe = pcf * CFrame.new(t * 14, 1, -24)
			legPart(E(m, "Toe", Vector3.new(14, 12, 16), toe, BELLY))
			local claw = Kit.wedge(m, "Claw", Vector3.new(4.5, 7, 9), toe * CFrame.new(0, 1, -9) * CFrame.Angles(math.rad(-15), 0, 0), C.white)
			legPart(claw)
		end
		local seam = Kit.block(m, "GlowSeam", Vector3.new(1.4, 1, 34), CFrame.lookAt(lg.sh + Vector3.new(0, 38.5, 0), lg.el + Vector3.new(0, 38.5, 0)), C.turq, Enum.Material.Neon)
		seam.Transparency = 0.15
		seam.CanCollide = false
		legPart(seam)
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") and p.Name ~= "Shoulder" then p.CanCollide = false end
		end
	end

	-- placas de pedra (escamas) ao longo da borda das costas
	local rim = Kit.model(body, "RimPlates")
	for deg = 0, 359, 15 do
		local a = math.rad(deg)
		local north = math.abs(((deg - 270 + 180) % 360) - 180) < 26 -- cabeça
		local south = math.abs(((deg - 90 + 180) % 360) - 180) < 14 -- cauda
		if not north and not south then
			local x, z = 235 * 0.95 * math.cos(a), 265 * 0.95 * math.sin(a)
			local g = Kit.ground(x, z)
			local n = Vector3.new(math.cos(a) / 235, 0, math.sin(a) / 265).Unit
			local t = Vector3.new(-n.Z, 0, n.X)
			local up = (Vector3.yAxis * 0.8 + n * 0.6).Unit
			local cf = CFrame.fromMatrix(Vector3.new(x, g - 0.6, z), t, up)
			local plate = E(rim, "RimPlate", Vector3.new(62, 7, 42), cf, (deg / 15) % 2 == 0 and SKIN_D or SKIN)
			bodyPart(plate, "Breath")
			local seam = Kit.block(rim, "RimSeam", Vector3.new(50, 0.7, 1.2), cf * CFrame.new(0, 2.6, 18), C.turq, Enum.Material.Neon)
			seam.CanCollide = false
			seam.Transparency = 0.25
			bodyPart(seam, "Seam")
		end
	end

	-- cauda enrolada (animação leve no cliente)
	local tail = Kit.model(root, "Tail")
	local TAIL_KEYS = { { 0, -14, 262, 72 }, { -32, -10, 302, 60 }, { -72, -8, 330, 50 }, { -116, -6, 344, 42 }, { -160, -5, 344, 34 }, { -196, -4, 328, 26 }, { -222, -3, 304, 18 } }
	local TAIL = {}
	for i = 1, #TAIL_KEYS - 1 do
		local a, b = TAIL_KEYS[i], TAIL_KEYS[i + 1]
		for k = 0, 1 do
			local t = k / 2
			table.insert(TAIL, { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, a[4] + (b[4] - a[4]) * t })
		end
	end
	table.insert(TAIL, TAIL_KEYS[#TAIL_KEYS])
	for i, t in ipairs(TAIL) do
		local pos = Vector3.new(t[1], t[2], t[3])
		local seg = Kit.ball(tail, "Seg" .. i, t[4], pos, SKIN)
		seg.CanCollide = i <= 3
		seg:SetAttribute("Index", i)
		if i % 2 == 0 then continue end
		local plate = Kit.block(tail, "Spike" .. i, Vector3.new(3, t[4] * 0.36, t[4] * 0.3), CFrame.new(pos + Vector3.new(0, t[4] * 0.47, 0)), C.turq, Enum.Material.Glass)
		plate.CanCollide = false
		plate.Transparency = 0.1
		plate:SetAttribute("Index", i)
	end

	-- placas da espinha (flanqueiam a trilha até a cabeça)
	local spine = Kit.model(root, "Spine")
	for i = 0, 6 do
		for _, s in { -1, 1 } do
			local z = -175 + i * 22
			local x = 19 * s + (i % 2) * 3 * s
			local g = Kit.ground(x, z)
			local plate = E(spine, "SpinePlate", Vector3.new(7, 12 + (i % 3) * 3, 16), CFrame.new(x, g + 3, z) * CFrame.Angles(0, 0, math.rad(-12 * s)), i % 2 == 0 and SKIN_D or SKIN, nil, true)
			bodyPart(plate, "Breath")
			local cr = Kit.block(spine, "SpineCrystal", Vector3.new(2.5, 8 + (i % 3) * 3, 2.5), CFrame.new(x + s * 3, g + 7, z + 4) * CFrame.Angles(0, i, math.rad(14 * s)), C.turq, Enum.Material.Glass)
			cr.Transparency = 0.15
			cr.CanCollide = false
		end
	end

	-- respiradouros vivos nas costas (soltam vapor ao expirar)
	local vents = Kit.model(root, "Vents")
	for i, vp in { { -92, 32 }, { 62, -48 }, { -38, -92 }, { 104, 118 }, { -118, 150 }, { 150, -110 } } do
		local g = Kit.ground(vp[1], vp[2])
		local m = Kit.model(vents, "Vent" .. i)
		Kit.cylUp(m, "Ring", 1.6, 9, Vector3.new(vp[1], g + 0.3, vp[2]), SKIN_D, Enum.Material.Slate)
		local core = Kit.cylUp(m, "Core", 1.7, 5, Vector3.new(vp[1], g + 0.35, vp[2]), C.turq, Enum.Material.Neon)
		core.CanCollide = false
		core.Transparency = 0.2
		m.PrimaryPart = core
		CS:AddTag(m, "BreathVent")
	end
	return "creature v2 ok"
end

return M
