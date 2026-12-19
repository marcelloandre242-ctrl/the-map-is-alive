--!strict
-- LandmarkBuilder (EDIT-TIME): estruturas FÍSICAS reais nas ilhas (sem portais) + entradas físicas no lugar dos portais.
--   Floresta: Torre de Observação (escada de treliça escalável, plataforma com parapeito, telhado).
--   Highlands: Altar dos Ventos (plataforma em degraus, menires com runas, cristal flutuante, estandartes).
--   Ruins: Templo Antigo (plataforma em 3 níveis, colunata com colunas partidas, cámara interna com estátua).
--   Scar: Catedral Corrompida (nave com arcos góticos partidos, fachada com rosácea, crescimento orgânico).
--   Entradas: Infected Roots passa para DENTRO da Árvore Oca (poço com raízes descendo); Crystal Mines = boca de mina
--   tapada com tábuas; Titan Veins = porta de pedra rúnica; Heart Chamber = alçapão de pedra com raízes.
--   O portal genérico fica invisível (não apagado); o PrimaryPart continua sendo o gatilho do DungeonService.
-- Uso: require(ServerStorage.Dev.LandmarkBuilder:Clone()).Build()   |   .Clear()
local CollectionService = game:GetService("CollectionService")

local M = {}
local rgb = Color3.fromRGB
local V = Vector3.new
local CF = CFrame.new
local ANG = CFrame.Angles
local rad = math.rad

local tparams = RaycastParams.new()
tparams.FilterType = Enum.RaycastFilterType.Include
tparams.FilterDescendantsInstances = { workspace.Terrain }
local function gy(x: number, z: number): number
	local h = workspace:Raycast(V(x, 400, z), V(0, -800, 0), tparams)
	return h and h.Position.Y or 0
end

type Opt = { shape: Enum.PartType?, collide: boolean?, t: number?, wedge: boolean?, truss: boolean?, shadow: boolean? }
local function P(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, o: Opt?): BasePart
	local opt: Opt = o or {}
	local p: BasePart
	if opt.truss then p = Instance.new("TrussPart") elseif opt.wedge then p = Instance.new("WedgePart") else p = Instance.new("Part") end
	if opt.shape and p:IsA("Part") then p.Shape = opt.shape end
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CanCollide = opt.collide ~= false
	p.CanQuery = opt.collide ~= false
	p.CanTouch = false
	p.CastShadow = opt.shadow ~= false
	p.Transparency = opt.t or 0
	p.Parent = parent
	return p
end
local function cylY(parent, name, d: number, h: number, cf: CFrame, color, mat, o: Opt?): BasePart
	local opt = o or {}
	opt.shape = Enum.PartType.Cylinder
	return P(parent, name, V(h, d, d), cf * ANG(0, 0, rad(90)), color, mat, opt)
end
local function beam(parent, name, a: Vector3, b: Vector3, w: number, color, mat, o: Opt?): BasePart
	return P(parent, name, V(w, w, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), color, mat, o)
end
local function light(part: BasePart, color: Color3, range: number, bright: number, night: boolean?)
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness, l.Shadows = color, range, bright, false
	l.Parent = part
	if night then CollectionService:AddTag(part, "NightLight") end
end
local function sign(parent: Instance, text: string, cf: CFrame)
	local post = P(parent, "SignPost", V(0.5, 5, 0.5), cf * CF(0, 2.5, 0), rgb(110, 80, 52), Enum.Material.Wood)
	local board = P(parent, "SignBoard", V(6, 1.8, 0.3), cf * CF(0, 4.6, 0.3), rgb(150, 110, 70), Enum.Material.WoodPlanks)
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 40
	g.LightInfluence = 1
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = rgb(255, 240, 210)
	t.Text = text
	t.Parent = g
	g.Parent = board
	local back = g:Clone()
	back.Face = Enum.NormalId.Back
	back.Parent = board
	_ = post
end
local function poi(part: BasePart, label: string, color: Color3)
	part:SetAttribute("POILabel", label)
	part:SetAttribute("POIColor", color)
	CollectionService:AddTag(part, "POI")
end
local function model(name: string, attrs: { [string]: any }): Model
	local root = workspace.World:FindFirstChild("Landmarks") or Instance.new("Folder")
	root.Name = "Landmarks"
	root.Parent = workspace.World
	local m = Instance.new("Model")
	m.Name = name
	for k, v in attrs do m:SetAttribute(k, v) end
	m.Parent = root
	return m
end

local WOOD = rgb(124, 86, 56)
local WOOD_D = rgb(86, 58, 40)
local STONE = rgb(150, 146, 140)
local MOSS = rgb(88, 128, 70)

----------------------------------------------------------------------------- Floresta: Torre de Observação
local function tower(pos: Vector3): Model
	local m = model("TorreDeObservacao", { Island = "Forest", Landmark = "Torre de Observação" })
	local y = gy(pos.X, pos.Z)
	local base = CF(pos.X, y, pos.Z) * ANG(0, rad(20), 0)
	-- fundação de pedra (afunda no terreno: sem vãos)
	P(m, "Foundation", V(15, 5, 15), base * CF(0, -1.5, 0), STONE, Enum.Material.Cobblestone)
	for _, c in { V(-7.5, 0, -7.5), V(7.5, 0, -7.5), V(-7.5, 0, 7.5), V(7.5, 0, 7.5) } do
		P(m, "CornerStone", V(3.4, 2.6, 3.4), base * CF(c) * CF(0, 0.6, 0) * ANG(0, rad(30), rad(6)), rgb(128, 124, 118), Enum.Material.Rock)
		P(m, "Moss", V(3, 0.3, 2.6), base * CF(c) * CF(0, 1.95, 0) * ANG(0, rad(30), 0), MOSS, Enum.Material.Grass, { collide = false, shadow = false })
	end
	local H = 26
	local legs = { V(-5, 0, -5), V(5, 0, -5), V(5, 0, 5), V(-5, 0, 5) }
	for i, l in legs do
		local top = l * 0.82
		beam(m, "Leg", (base * CF(l + V(0, 1, 0))).Position, (base * CF(top + V(0, H, 0))).Position, 1.6, WOOD_D, Enum.Material.Wood)
		local n = legs[i % 4 + 1]
		for _, hh in { 9, 18 } do
			local k = hh / H
			local a = (base * CF(l:Lerp(top, k) + V(0, hh, 0))).Position
			local b = (base * CF(n:Lerp(n * 0.82, k) + V(0, hh, 0))).Position
			beam(m, "Beam", a, b, 0.8, WOOD, Enum.Material.Wood)
			local a2 = (base * CF(l:Lerp(top, k - 0.33) + V(0, hh - 8.6, 0))).Position
			beam(m, "Brace", a2, b, 0.55, WOOD, Enum.Material.Wood, { collide = false })
		end
	end
	-- escada de treliça (escalável por humanoides) + patamar
	local ladder = base * CF(0, 0, -6.4)
	P(m, "Ladder", V(2, H + 1, 2), ladder * CF(0, (H + 1) / 2 + 0.5, 0), WOOD_D, Enum.Material.Wood, { truss = true })
	P(m, "Landing", V(4, 0.6, 3), base * CF(4.5, 13, -4.6), WOOD, Enum.Material.WoodPlanks) -- descanso ao lado da escada (não bloqueia a subida)
	-- plataforma com parapeito (abertura onde a escada chega)
	local deck = base * CF(0, H + 1, 0)
	P(m, "Deck", V(13, 0.8, 13), deck, WOOD, Enum.Material.WoodPlanks)
	for _, s in { { V(0, 0, 6.3), 0 }, { V(6.3, 0, 0), 90 }, { V(-6.3, 0, 0), 90 } } do
		P(m, "Rail", V(13, 0.4, 0.4), deck * CF(s[1] + V(0, 3, 0)) * ANG(0, rad(s[2]), 0), WOOD_D, Enum.Material.Wood)
		P(m, "RailLow", V(13, 0.3, 0.3), deck * CF(s[1] + V(0, 1.6, 0)) * ANG(0, rad(s[2]), 0), WOOD_D, Enum.Material.Wood, { collide = false })
		P(m, "Guard", V(13, 3.2, 0.2), deck * CF(s[1] + V(0, 1.6, 0)) * ANG(0, rad(s[2]), 0), WOOD, Enum.Material.Wood, { t = 1 })
	end
	P(m, "RailFrontL", V(2.8, 0.4, 0.4), deck * CF(-4.9, 3, -6.3), WOOD_D, Enum.Material.Wood)
	P(m, "RailFrontR", V(2.8, 0.4, 0.4), deck * CF(4.9, 3, -6.3), WOOD_D, Enum.Material.Wood)
	for _, c in { V(-6.3, 0, -6.3), V(6.3, 0, -6.3), V(6.3, 0, 6.3), V(-6.3, 0, 6.3) } do
		P(m, "Post", V(0.7, 8, 0.7), deck * CF(c + V(0, 4, 0)), WOOD_D, Enum.Material.Wood)
	end
	-- telhado piramidal com beiral
	local roofY = 8.4
	local R = 8.2
	for i = 0, 3 do
		local rot = deck * ANG(0, rad(90 * i), 0)
		P(m, "Roof", V(R * 2, 4.2, R), rot * CF(0, roofY + 2.1, R / 2) * ANG(0, math.pi, 0), rgb(146, 58, 46), Enum.Material.ClayRoofTiles, { wedge = true })
	end
	P(m, "RoofCap", V(1.2, 1.2, 1.2), deck * CF(0, roofY + 4.4, 0), rgb(200, 170, 80), Enum.Material.Metal, { shape = Enum.PartType.Ball })
	local pole = P(m, "FlagPole", V(0.25, 5, 0.25), deck * CF(0, roofY + 6.8, 0), WOOD_D, Enum.Material.Wood, { collide = false })
	local flag = P(m, "Flag", V(3.2, 1.8, 0.1), pole.CFrame * CF(1.7, 1.4, 0), rgb(60, 140, 90), Enum.Material.Fabric, { collide = false })
	CollectionService:AddTag(flag, "WindBanner")
	-- lanterna (acende à noite) e luneta
	local lamp = P(m, "Lantern", V(0.9, 1.2, 0.9), deck * CF(0, 7.2, 0), rgb(255, 210, 120), Enum.Material.Neon, { collide = false })
	light(lamp, rgb(255, 200, 120), 22, 1.6, true)
	beam(m, "Spyglass", (deck * CF(2, 3.6, 5.6)).Position, (deck * CF(2.4, 4.2, 7.4)).Position, 0.35, rgb(170, 140, 70), Enum.Material.Metal, { collide = false })
	sign(m, "TORRE DE OBSERVAÇÃO", base * CF(-4, 0, -11) * ANG(0, rad(180), 0))
	poi(P(m, "POIAnchor", V(1, 1, 1), deck * CF(0, 12, 0), WOOD, Enum.Material.Wood, { t = 1, collide = false }), "Torre de Observação", rgb(180, 240, 160))
	m.PrimaryPart = m:FindFirstChild("Foundation") :: BasePart
	return m
end

----------------------------------------------------------------------------- Highlands: Altar dos Ventos
local function windAltar(pos: Vector3): Model
	local m = model("AltarDosVentos", { Island = "Highlands", Landmark = "Altar dos Ventos" })
	local y = gy(pos.X, pos.Z)
	local base = CF(pos.X, y, pos.Z)
	local SL = rgb(158, 164, 176)
	-- plataforma em 3 anéis (afundada para cobrir o declive)
	for i, r in { { 34, 6, -2.2 }, { 26, 1.6, 1.4 }, { 18, 1.4, 2.9 } } do
		cylY(m, "Tier" .. i, r[1], r[2] + (i == 1 and 4 or 0), base * CF(0, r[3] - (i == 1 and 2 or 0), 0), SL:Lerp(rgb(120, 126, 140), i * 0.15), Enum.Material.Slate)
	end
	local top = base * CF(0, 3.6, 0)
	-- degraus até o topo
	for i = 0, 2 do
		P(m, "Step", V(6, 1.5, 3), base * CF(0, -0.2 + i * 1.5, -16 + i * 3.6) , SL, Enum.Material.Slate)
	end
	-- menires com runas
	for i = 0, 6 do
		local a = i / 7 * math.pi * 2 + 0.25
		local h = 9 + (i % 3) * 2.2
		local cf = base * CF(math.cos(a) * 14.2, 1.4 + h / 2, math.sin(a) * 14.2) * ANG(rad((i % 2) * 5 - 2), -a, rad((i % 3) * 3 - 3))
		local s = P(m, "Menhir", V(2.6, h, 1.6), cf, rgb(132, 136, 150), Enum.Material.Rock)
		P(m, "Rune", V(0.5, h * 0.6, 0.1), cf * CF(0, 0.4, -0.82), rgb(120, 220, 255), Enum.Material.Neon, { collide = false, shadow = false })
		P(m, "Moss", V(2.7, 0.5, 1.7), cf * CF(0, h / 2 - 0.2, 0), MOSS, Enum.Material.Grass, { collide = false, shadow = false })
		_ = s
	end
	-- altar central + cristal dos ventos flutuante
	P(m, "AltarBase", V(5, 2.6, 3.4), top * CF(0, 1.3, 0), rgb(120, 124, 138), Enum.Material.Slate)
	P(m, "AltarTop", V(6, 0.6, 4.2), top * CF(0, 2.9, 0), rgb(170, 176, 188), Enum.Material.Marble)
	local crystal = P(m, "WindCrystal", V(1.6, 3.4, 1.6), top * CF(0, 6, 0) * ANG(0, rad(45), rad(8)), rgb(150, 230, 255), Enum.Material.Glass, { collide = false, t = 0.15 })
	light(crystal, rgb(150, 230, 255), 18, 1.4)
	CollectionService:AddTag(crystal, "FloatingCrystal")
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(rgb(230, 245, 255))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 2.4) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.8), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(2, 3)
	e.Speed = NumberRange.new(6, 10)
	e.Rate = 6
	e.SpreadAngle = Vector2.new(15, 60)
	e.EmissionDirection = Enum.NormalId.Right
	e.Parent = crystal
	-- estandartes ao vento
	for i = 0, 2 do
		local a = i / 3 * math.pi * 2 + 1.1
		local pcf = base * CF(math.cos(a) * 9, 0, math.sin(a) * 9)
		local pole = P(m, "BannerPole", V(0.4, 12, 0.4), pcf * CF(0, 9, 0), WOOD_D, Enum.Material.Wood)
		P(m, "BannerArm", V(3.4, 0.3, 0.3), pole.CFrame * CF(1.5, 5.6, 0), WOOD_D, Enum.Material.Wood, { collide = false })
		local b = P(m, "Banner", V(2.6, 5, 0.1), pole.CFrame * CF(1.9, 3, 0), rgb(70, 130, 200), Enum.Material.Fabric, { collide = false })
		CollectionService:AddTag(b, "WindBanner")
	end
	sign(m, "ALTAR DOS VENTOS", base * CF(4, 0, -20) * ANG(0, rad(180), 0))
	poi(P(m, "POIAnchor", V(1, 1, 1), top * CF(0, 10, 0), SL, Enum.Material.Slate, { t = 1, collide = false }), "Altar dos Ventos", rgb(150, 220, 255))
	m.PrimaryPart = m:FindFirstChild("Tier1") :: BasePart
	return m
end

----------------------------------------------------------------------------- Ruins: Templo Antigo
local function temple(pos: Vector3): Model
	local m = model("TemploAntigo", { Island = "Ruins", Landmark = "Templo Antigo" })
	local y = gy(pos.X, pos.Z)
	local base = CF(pos.X, y, pos.Z) * ANG(0, rad(-90), 0) -- frente voltada para leste (centro da ilha)
	local SS = rgb(214, 190, 140)
	local SS2 = rgb(190, 166, 120)
	-- plataforma em 3 níveis
	for i, t in { { 36, 44, 0 }, { 32, 40, 1.6 }, { 28, 36, 3.2 } } do
		P(m, "Stylobate" .. i, V(t[1], i == 1 and 6 or 1.6, t[2]), base * CF(0, (i == 1 and -2.2 or t[3]) , 0), i % 2 == 0 and SS2 or SS, Enum.Material.Sandstone)
	end
	local floor = base * CF(0, 4, 0)
	-- escadaria frontal
	for i = 0, 4 do
		P(m, "Stair", V(14, 0.8, 2), base * CF(0, 0.4 + i * 0.8, -22.5 + i * 1.1), SS, Enum.Material.Sandstone)
	end
	-- colunata (3 colunas partidas, tambores caídos)
	local broken = { [3] = 0.45, [7] = 0.3, [10] = 0.6 }
	local cols = {}
	for i = 0, 4 do table.insert(cols, V(-12 + i * 6, 0, -16)) table.insert(cols, V(-12 + i * 6, 0, 16)) end
	for _, z in { -8, 0, 8 } do table.insert(cols, V(-12, 0, z)) table.insert(cols, V(12, 0, z)) end
	for i, c in cols do
		local h = 16 * (broken[i] or 1)
		P(m, "ColBase", V(3.4, 0.8, 3.4), floor * CF(c + V(0, 0.4, 0)), SS2, Enum.Material.Sandstone)
		cylY(m, "Column", 2.6, h, floor * CF(c + V(0, 0.8 + h / 2, 0)), SS, Enum.Material.Sandstone)
		if broken[i] then
			cylY(m, "FallenDrum", 2.6, 3, base * CF(c.X + 3, 0.9, c.Z + (c.Z < 0 and -7 or 7)) * ANG(rad(90), rad(i * 40), 0), SS, Enum.Material.Sandstone)
		else
			P(m, "Capital", V(3.6, 1, 3.6), floor * CF(c + V(0, 0.8 + h + 0.5, 0)), SS2, Enum.Material.Sandstone)
		end
		if i % 3 == 0 then P(m, "Vine", V(0.3, h * 0.7, 0.3), floor * CF(c + V(1.2, 0.8 + h * 0.6, 0)), rgb(70, 120, 60), Enum.Material.Grass, { collide = false, shadow = false }) end
	end
	-- entablamento (parcialmente desabado) sobre a frente e laterais
	P(m, "Architrave", V(28, 1.6, 3.6), floor * CF(0, 18.6, 16), SS2, Enum.Material.Sandstone)
	P(m, "ArchitraveL", V(3.6, 1.6, 30), floor * CF(-12, 18.6, 1), SS2, Enum.Material.Sandstone)
	P(m, "ArchitraveFrontPart", V(10, 1.6, 3.6), floor * CF(-7, 18.6, -16), SS2, Enum.Material.Sandstone)
	P(m, "PedimentL", V(3.6, 5, 14), floor * CF(0, 21.9, 16) * ANG(0, rad(90), 0) * CF(0, 0, -7), SS, Enum.Material.Sandstone, { wedge = true })
	P(m, "PedimentR", V(3.6, 5, 14), floor * CF(0, 21.9, 16) * ANG(0, rad(-90), 0) * CF(0, 0, -7), SS, Enum.Material.Sandstone, { wedge = true })
	P(m, "FallenBlock", V(6, 1.6, 3.4), base * CF(7, 1.2, -25) * ANG(rad(8), rad(25), rad(4)), SS2, Enum.Material.Sandstone)
	-- cámara interna (cella) com porta e teto partido
	local cw = rgb(200, 176, 128)
	P(m, "CellaBack", V(16, 12, 1.6), floor * CF(0, 6, 10), cw, Enum.Material.Sandstone)
	P(m, "CellaL", V(1.6, 12, 18), floor * CF(-8, 6, 2), cw, Enum.Material.Sandstone)
	P(m, "CellaR", V(1.6, 9, 18), floor * CF(8, 4.5, 2), cw, Enum.Material.Sandstone)
	P(m, "CellaFrontL", V(5.5, 12, 1.6), floor * CF(-5.25, 6, -7), cw, Enum.Material.Sandstone)
	P(m, "CellaFrontR", V(5.5, 12, 1.6), floor * CF(5.25, 6, -7), cw, Enum.Material.Sandstone)
	P(m, "Lintel", V(6, 3, 1.8), floor * CF(0, 10.5, -7), SS2, Enum.Material.Sandstone)
	P(m, "RoofSlabA", V(17, 1.2, 9), floor * CF(0, 12.6, 5.5), SS2, Enum.Material.Sandstone)
	P(m, "RoofSlabB", V(8, 1.2, 8), floor * CF(-4.5, 12.6, -3), SS2, Enum.Material.Sandstone)
	local glyph = P(m, "Glyphs", V(10, 2, 0.1), floor * CF(0, 7, 9.15), rgb(255, 210, 110), Enum.Material.Neon, { collide = false, shadow = false, t = 0.4 })
	light(glyph, rgb(255, 200, 120), 16, 0.8)
	-- estátua do guardião antigo
	local st = floor * CF(0, 0, 5.5) * ANG(0, rad(180), 0)
	local gs = rgb(170, 170, 160)
	P(m, "Pedestal", V(4, 2, 4), st * CF(0, 1, 0), SS2, Enum.Material.Sandstone)
	P(m, "StatueLegs", V(2.2, 3, 1.4), st * CF(0, 3.5, 0), gs, Enum.Material.Granite)
	P(m, "StatueBody", V(3, 3.6, 1.8), st * CF(0, 6.8, 0), gs, Enum.Material.Granite)
	P(m, "StatueHead", V(1.6, 1.8, 1.6), st * CF(0, 9.6, 0), gs, Enum.Material.Granite)
	P(m, "StatueArmL", V(0.9, 3.2, 0.9), st * CF(-1.9, 6.8, -0.4) * ANG(rad(-30), 0, 0), gs, Enum.Material.Granite)
	P(m, "StatueArmR", V(0.9, 3.2, 0.9), st * CF(1.9, 6.8, -0.6) * ANG(rad(-50), 0, 0), gs, Enum.Material.Granite)
	beam(m, "StatueStaff", (st * CF(2.1, 2.2, -1.4)).Position, (st * CF(2.1, 11.5, -1.4)).Position, 0.4, gs, Enum.Material.Granite)
	local eyes = P(m, "StatueEyes", V(1.1, 0.25, 0.1), st * CF(0, 9.8, -0.82), rgb(255, 210, 110), Enum.Material.Neon, { collide = false })
	_ = eyes
	sign(m, "TEMPLO ANTIGO", base * CF(10, 0, -27) * ANG(0, rad(180), 0))
	poi(P(m, "POIAnchor", V(1, 1, 1), floor * CF(0, 26, 0), SS, Enum.Material.Sandstone, { t = 1, collide = false }), "Templo Antigo", rgb(255, 220, 150))
	m.PrimaryPart = m:FindFirstChild("Stylobate1") :: BasePart
	return m
end

----------------------------------------------------------------------------- Scar: Catedral Corrompida
local function cathedral(pos: Vector3): Model
	local m = model("CatedralCorrompida", { Island = "Scar", Landmark = "Catedral Corrompida" })
	local y = gy(pos.X, pos.Z)
	local base = CF(pos.X, y, pos.Z) * ANG(0, rad(35), 0)
	local DS = rgb(70, 62, 78)
	local DS2 = rgb(52, 46, 60)
	local FLESH = rgb(96, 34, 104)
	P(m, "Floor", V(28, 5, 48), base * CF(0, -1.8, 0), DS2, Enum.Material.Slate)
	local f = base * CF(0, 0.7, 0)
	-- paredes laterais com janelas góticas (algumas partidas)
	for side = -1, 1, 2 do
		for i = 0, 4 do
			local z = -18 + i * 9
			local broken = (i == 1 and side == 1) or (i == 3 and side == -1)
			local h = broken and 7 or 18
			P(m, "Pier", V(2.2, h, 2.6), f * CF(side * 13, h / 2, z), DS, Enum.Material.Slate)
			if i < 4 then
				local zc = z + 4.5
				P(m, "WallLow", V(1.4, 5, 6.6), f * CF(side * 13, 2.5, zc), DS2, Enum.Material.Slate)
				if not broken then
					-- arco ogival: duas cunhas
					P(m, "ArchL", V(1.4, 4, 3.3), f * CF(side * 13, 15, zc - 1.65) * ANG(0, rad(180), 0), DS, Enum.Material.Slate, { wedge = true })
					P(m, "ArchR", V(1.4, 4, 3.3), f * CF(side * 13, 15, zc + 1.65), DS, Enum.Material.Slate, { wedge = true })
					P(m, "Glass", V(0.3, 8, 4.2), f * CF(side * 13, 9.5, zc), rgb(150, 50, 190), Enum.Material.Neon, { collide = false, t = 0.45, shadow = false })
				else
					P(m, "Rubble", V(4, 2, 3), f * CF(side * 16, 0.4, zc) * ANG(rad(12), rad(30), rad(8)), DS, Enum.Material.Slate)
				end
			end
		end
		P(m, "WallTop", V(1.6, 2, 36), f * CF(side * 13, 18.5, 0), DS2, Enum.Material.Slate)
	end
	-- fachada com porta ogival e rosácea
	local fa = f * CF(0, 0, -22)
	P(m, "FacadeL", V(9, 26, 3), fa * CF(-8.5, 13, 0), DS, Enum.Material.Slate)
	P(m, "FacadeR", V(9, 26, 3), fa * CF(8.5, 13, 0), DS, Enum.Material.Slate)
	P(m, "FacadeTop", V(8, 14, 3), fa * CF(0, 19, 0), DS, Enum.Material.Slate)
	P(m, "DoorArchL", V(4, 4, 3), fa * CF(-2, 10, 0) * ANG(0, rad(-90), 0), DS2, Enum.Material.Slate, { wedge = true })
	P(m, "DoorArchR", V(4, 4, 3), fa * CF(2, 10, 0) * ANG(0, rad(90), 0), DS2, Enum.Material.Slate, { wedge = true })
	-- relevo da fachada: pilastras, friso, moldura ogival em degraus e raízes que a escalam
	for _, x in { -12.2, -4.8, 4.8, 12.2 } do
		P(m, "Pilaster", V(1.6, 24, 1.2), fa * CF(x, 12, -1.9), DS2, Enum.Material.Slate)
		P(m, "PilasterCap", V(2.2, 1, 1.8), fa * CF(x, 24.4, -1.9), DS, Enum.Material.Slate)
	end
	P(m, "Frieze", V(26, 1.2, 1.6), fa * CF(0, 13.4, -1.9), DS2, Enum.Material.Slate)
	for k = 0, 2 do
		local w = 9.6 - k * 1.2
		P(m, "DoorFrameL", V(1, 12 - k, 0.8), fa * CF(-w / 2, (12 - k) / 2, -1.6 - k * 0.3), DS2:Lerp(DS, k * 0.3), Enum.Material.Slate)
		P(m, "DoorFrameR", V(1, 12 - k, 0.8), fa * CF(w / 2, (12 - k) / 2, -1.6 - k * 0.3), DS2:Lerp(DS, k * 0.3), Enum.Material.Slate)
		P(m, "DoorArchA", V(1, w * 0.62, 0.8), fa * CF(-w * 0.22, 12 - k + w * 0.2, -1.6 - k * 0.3) * ANG(0, 0, rad(-38)), DS2, Enum.Material.Slate)
		P(m, "DoorArchB", V(1, w * 0.62, 0.8), fa * CF(w * 0.22, 12 - k + w * 0.2, -1.6 - k * 0.3) * ANG(0, 0, rad(38)), DS2, Enum.Material.Slate)
	end
	for _, s in { -1, 1 } do
		P(m, "Buttress", V(2.4, 14, 5), f * CF(s * 15.4, 7, -8) * ANG(rad(-6), 0, 0), DS2, Enum.Material.Slate)
		P(m, "Buttress", V(2.4, 14, 5), f * CF(s * 15.4, 7, 10) * ANG(rad(-6), 0, 0), DS2, Enum.Material.Slate)
	end
	for k = 0, 4 do
		local x0 = -11 + k * 5.2
		local a0 = (fa * CF(x0, 0, -2.6)).Position
		local a1 = (fa * CF(x0 + (k % 2 == 0 and 2.5 or -2.5), 9 + k * 2.4, -2.4)).Position
		local a2 = (fa * CF(x0 + (k % 2 == 0 and -1 or 1.5), 17 + k * 1.6, -2.2)).Position
		beam(m, "FacadeRoot", a0, a1, 1.1 - k * 0.1, rgb(52, 22, 62), Enum.Material.Wood, { collide = false })
		beam(m, "FacadeRoot", a1, a2, 0.8 - k * 0.08, rgb(52, 22, 62), Enum.Material.Wood, { collide = false })
		beam(m, "FacadeVein", a0 + V(0, 0.6, 0), a1 + V(0, 0.6, 0), 0.22, rgb(220, 70, 255), Enum.Material.Neon, { collide = false, shadow = false })
	end
	local rose = cylY(m, "RoseWindow", 7, 0.5, fa * CF(0, 18, -1.6) * ANG(rad(90), 0, 0), rgb(200, 60, 240), Enum.Material.Neon, { collide = false })
	light(rose, rgb(200, 70, 255), 24, 1.5)
	for k = 0, 3 do P(m, "RoseBar", V(0.4, 7.4, 0.4), fa * CF(0, 18, -1.9) * ANG(0, 0, rad(45 * k)), DS2, Enum.Material.Slate, { collide = false }) end
	-- torres (uma com pináculo quebrado e inclinado)
	for side = -1, 1, 2 do
		local tw = fa * CF(side * 15, 0, 1)
		P(m, "Tower", V(6, 32, 6), tw * CF(0, 16, 0), DS, Enum.Material.Slate)
		if side == -1 then
			for k = 0, 3 do P(m, "Spire", V(5 - k * 1.2, 4, 5 - k * 1.2), tw * CF(0, 34 + k * 4, 0), DS2, Enum.Material.Slate) end
		else
			P(m, "BrokenSpire", V(4, 10, 4), tw * CF(1.5, 35, 0) * ANG(0, 0, rad(-28)), DS2, Enum.Material.Slate)
		end
	end
	-- crescimento orgânico consumindo a estrutura
	local rng = Random.new(77)
	for k = 1, 9 do
		local s = rng:NextNumber(2.5, 6)
		local t = P(m, "Growth", V(s, s * 0.8, s), f * CF(rng:NextNumber(-14, 14), rng:NextNumber(0, 16), rng:NextNumber(-22, 20)), FLESH, Enum.Material.Slate, { shape = Enum.PartType.Ball })
		if k % 3 == 0 then P(m, "GrowthGlow", V(s * 0.5, s * 0.4, s * 0.5), t.CFrame * CF(0, s * 0.25, 0), rgb(220, 70, 255), Enum.Material.Neon, { collide = false, shape = Enum.PartType.Ball }) end
	end
	for k = 1, 7 do
		local a = f * CF(rng:NextNumber(-16, 16), 0, rng:NextNumber(-24, 22))
		beam(m, "CorruptRoot", a.Position, (a * CF(rng:NextNumber(-3, 3), rng:NextNumber(8, 20), rng:NextNumber(-3, 3))).Position, rng:NextNumber(0.8, 1.6), rgb(52, 22, 62), Enum.Material.Wood)
	end
	-- altar profanado com núcleo pulsante
	local alt = f * CF(0, 0, 15)
	P(m, "Altar", V(7, 3, 4), alt * CF(0, 1.5, 0), DS2, Enum.Material.Slate)
	local pod = Instance.new("Model")
	pod.Name = "SporePod"
	P(pod, "Stalk", V(1.2, 2.6, 1.2), alt * CF(0, 4.2, 0), rgb(52, 22, 62), Enum.Material.Wood)
	local bulb = P(pod, "Bulb", V(3.6, 3.6, 3.6), alt * CF(0, 6.6, 0), rgb(190, 60, 240), Enum.Material.Neon, { shape = Enum.PartType.Ball, collide = false, t = 0.2 })
	light(bulb, rgb(200, 60, 255), 20, 2)
	pod.Parent = m
	CollectionService:AddTag(pod, "CorruptPod")
	sign(m, "CATEDRAL CORROMPIDA", base * CF(6, 0, -30) * ANG(0, rad(180), 0))
	poi(P(m, "POIAnchor", V(1, 1, 1), fa * CF(0, 30, 0), DS, Enum.Material.Slate, { t = 1, collide = false }), "Catedral Corrompida", rgb(220, 140, 255))
	m.PrimaryPart = m:FindFirstChild("Floor") :: BasePart
	return m
end

----------------------------------------------------------------------------- entradas físicas (substituem o portal genérico)
local function hidePortal(e: Model)
	for _, d in e:GetDescendants() do
		if d:IsA("BasePart") and d ~= e.PrimaryPart then
			if d:GetAttribute("PortalT") == nil then d:SetAttribute("PortalT", d.Transparency) d:SetAttribute("PortalC", d.CanCollide) end
			d.Transparency = 1
			d.CanCollide = false
			d.CanQuery = false
		elseif d:IsA("SurfaceGui") or d:IsA("BillboardGui") or d:IsA("Light") or d:IsA("ParticleEmitter") then
			if d:GetAttribute("PortalOn") == nil then d:SetAttribute("PortalOn", (d :: any).Enabled) end
			(d :: any).Enabled = false
		end
	end
	local pp = e.PrimaryPart
	if pp then
		if pp:GetAttribute("PortalT") == nil then pp:SetAttribute("PortalT", pp.Transparency) pp:SetAttribute("PortalC", pp.CanCollide) end
		pp.Transparency = 1
		pp.CanCollide = false
	end
	e:SetAttribute("PhysicalEntrance", true)
end

local function rootsEntrance()
	local e = workspace.World.Expansion.East:FindFirstChild("Entrance_InfectedRoots") :: Model?
	local hr = workspace.World.Expansion.East:FindFirstChild("HollowRoot") :: Model?
	if not e or not hr or not e.PrimaryPart then return "InfectedRoots: faltando" end
	hidePortal(e)
	local m = model("Entrada_RaizesInfectadas", { Island = "Forest" })
	-- poço dentro do tronco oco: raízes em espiral descendo para a escuridão roxa
	local c = CF(475, gy(475, 20), 20)
	cylY(m, "Pit", 8.5, 0.3, c * CF(0, 0.25, 0), rgb(8, 2, 12), Enum.Material.SmoothPlastic, { collide = false, shadow = false })
	local glow = cylY(m, "PitGlow", 5, 0.2, c * CF(0, 0.2, 0), rgb(150, 40, 200), Enum.Material.Neon, { collide = false, t = 0.55, shadow = false })
	light(glow, rgb(170, 60, 230), 14, 1.6)
	for k = 0, 7 do
		local a = k / 8 * math.pi * 2
		local r0, r1 = 4.6, 2.2
		beam(m, "DescentRoot", (c * CF(math.cos(a) * r0, 1.6, math.sin(a) * r0)).Position, (c * CF(math.cos(a + 0.9) * r1, -0.6, math.sin(a + 0.9) * r1)).Position, 0.9, rgb(70, 40, 60), Enum.Material.Wood, { collide = false })
	end
	local e2 = Instance.new("ParticleEmitter")
	e2.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e2.Color = ColorSequence.new(rgb(220, 110, 255))
	e2.LightEmission = 0.8
	e2.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.4), NumberSequenceKeypoint.new(1, 0) })
	e2.Lifetime = NumberRange.new(2, 4)
	e2.Speed = NumberRange.new(2, 4)
	e2.Rate = 8
	e2.SpreadAngle = Vector2.new(20, 20)
	e2.EmissionDirection = Enum.NormalId.Top
	e2.Parent = glow
	-- o gatilho (PrimaryPart do DungeonEntrance) passa para a boca do poço; a saída do jogador fica diante do arco
	local pp = e.PrimaryPart :: BasePart
	if pp:GetAttribute("OrigCFrame") == nil then pp:SetAttribute("OrigCFrame", pp.CFrame) end
	pp.CFrame = CF(c.Position + V(0, 3, 0)) * (pp.CFrame - pp.CFrame.Position) * CF(0, 0, -3)
	-- esconde o brilho lilás chapado do arco (era a "cara" do portal)
	local rg = hr:FindFirstChild("RootGlow")
	if rg and rg:IsA("BasePart") then rg:SetAttribute("PortalT", rg.Transparency) rg.Transparency = 1 end
	return "InfectedRoots: entrada movida para o poço da Árvore Oca"
end

local function minesEntrance()
	local e = workspace.World.Expansion.South:FindFirstChild("Entrance_CrystalMines") :: Model?
	if not e or not e.PrimaryPart then return "CrystalMines: faltando" end
	hidePortal(e)
	local m = model("Entrada_MinaDeCristal", { Island = "Highlands" })
	local cf = e.PrimaryPart.CFrame
	local g = CF(cf.Position.X, gy(cf.Position.X, cf.Position.Z), cf.Position.Z) * (cf - cf.Position)
	for _, s in { -1, 1 } do
		P(m, "Boulder", V(7, 12, 7), g * CF(s * 7.5, 5, 1.5) * ANG(rad(6), rad(s * 20), rad(s * 8)), rgb(120, 118, 124), Enum.Material.Rock)
		P(m, "Post", V(1.2, 9, 1.2), g * CF(s * 3.6, 4.5, 0), WOOD_D, Enum.Material.Wood)
	end
	P(m, "BoulderTop", V(16, 6, 8), g * CF(0, 11.5, 2) * ANG(rad(-5), 0, rad(3)), rgb(112, 110, 118), Enum.Material.Rock)
	P(m, "Lintel", V(9, 1.2, 1.4), g * CF(0, 9.4, 0), WOOD_D, Enum.Material.Wood)
	P(m, "Dark", V(6.2, 8.4, 0.4), g * CF(0, 4.6, 0.9), rgb(10, 8, 14), Enum.Material.SmoothPlastic)
	for k = 0, 3 do
		P(m, "Plank", V(7.4, 0.9, 0.25), g * CF(0, 1.6 + k * 2, -0.6) * ANG(0, 0, rad((k % 2 == 0) and 10 or -8)), WOOD, Enum.Material.WoodPlanks)
	end
	P(m, "Chain", V(0.25, 7, 0.25), g * CF(0, 4.5, -0.85) * ANG(0, 0, rad(40)), rgb(90, 90, 96), Enum.Material.Metal, { collide = false })
	beam(m, "Rail", (g * CF(-1, 0.2, -1)).Position, (g * CF(-1, 0.2, -10)).Position, 0.25, rgb(80, 70, 66), Enum.Material.Metal, { collide = false })
	beam(m, "Rail", (g * CF(1, 0.2, -1)).Position, (g * CF(1, 0.2, -10)).Position, 0.25, rgb(80, 70, 66), Enum.Material.Metal, { collide = false })
	local lamp = P(m, "Lantern", V(0.8, 1, 0.8), g * CF(4.6, 7.4, -0.8), rgb(255, 200, 110), Enum.Material.Neon, { collide = false })
	light(lamp, rgb(255, 190, 110), 14, 1.2, true)
	sign(m, "MINA DE CRISTAL - INTERDITADA", g * CF(-6, 0, -5) * ANG(0, rad(180), 0))
	return "CrystalMines: boca de mina tapada"
end

local function stoneDoor(entName: string, folder: string, label: string, island: string): string
	local e = workspace.World.Expansion:FindFirstChild(folder) and workspace.World.Expansion[folder]:FindFirstChild(entName) :: Model?
	if not e or not e.PrimaryPart then return entName .. ": faltando" end
	hidePortal(e)
	local m = model("Entrada_" .. entName:gsub("Entrance_", ""), { Island = island })
	local cf = e.PrimaryPart.CFrame
	local g = CF(cf.Position.X, gy(cf.Position.X, cf.Position.Z), cf.Position.Z) * (cf - cf.Position)
	local SS = island == "Ruins" and rgb(204, 180, 132) or rgb(120, 116, 124)
	P(m, "Mound", V(22, 9, 12), g * CF(0, 2, 5) * ANG(rad(-8), 0, 0), rgb(96, 110, 74), Enum.Material.Ground)
	for _, s in { -1, 1 } do P(m, "Jamb", V(2.4, 11, 2.4), g * CF(s * 4.4, 5.5, 0), SS, Enum.Material.Sandstone) end
	P(m, "Lintel", V(11.5, 2.2, 2.6), g * CF(0, 12, 0), SS, Enum.Material.Sandstone)
	local door = P(m, "StoneDoor", V(6.4, 10, 1.4), g * CF(0, 5, 0.3), SS:Lerp(rgb(80, 80, 80), 0.3), Enum.Material.Slate)
	P(m, "Runes", V(4.6, 7, 0.1), door.CFrame * CF(0, 0, -0.75), rgb(255, 200, 100), Enum.Material.Neon, { collide = false, t = 0.35, shadow = false })
	for k = 1, 4 do beam(m, "Root", (g * CF(-5 + k * 2, 13, 0.6)).Position, (g * CF(-6 + k * 2.4, 2, -1.6)).Position, 0.6, rgb(70, 60, 48), Enum.Material.Wood, { collide = false }) end
	sign(m, label, g * CF(7, 0, -5) * ANG(0, rad(180), 0))
	return entName .. ": porta de pedra rúnica selada"
end

----------------------------------------------------------------------------- API
function M.Build(): string
	local out = {}
	local function run(name: string, f: () -> any)
		local ok, r = pcall(f)
		table.insert(out, name .. ": " .. (ok and tostring(typeof(r) == "Instance" and (#(r :: Instance):GetDescendants() .. " peças") or r) or ("ERRO " .. tostring(r))))
		task.wait()
	end
	run("Torre", function() return tower(V(344, 0, -24)) end)
	run("Altar", function()
		-- ponto alto das Highlands com plataforma que cobre o declive
		local best, by = V(185, 0, 497), -1e9
		for gx = -6, 6 do for gz = -6, 6 do
			local x, z = 185 + gx * 18, 497 + gz * 18
			local ok = (V(x, 0, z) - V(250, 0, 558)).Magnitude > 45 and (V(x, 0, z) - V(185, 0, 497)).Magnitude < 140
			for _, s in { V(175, 0, 510), V(230, 0, 470), V(220, 0, 555) } do if (V(x, 0, z) - s).Magnitude < 50 then ok = false end end
			if ok then
				local h = gy(x, z)
				local mn = math.min(gy(x + 12, z), gy(x - 12, z), gy(x, z + 12), gy(x, z - 12))
				if h - mn < 9 and h > by then best, by = V(x, 0, z), h end
			end
		end end
		return windAltar(best)
	end)
	run("Templo", function() return temple(V(-363, 0, 49)) end)
	run("Catedral", function() return cathedral(V(-413, 0, -379)) end)
	run("Entrada Raízes", rootsEntrance)
	run("Entrada Mina", minesEntrance)
	run("Entrada Veias", function() return stoneDoor("Entrance_TitanVeins", "West", "VEIAS DO TITÃ - SELADO", "Ruins") end)
	run("Entrada Coração", function() return stoneDoor("Entrance_HeartChamber", "Haven", "CÂMARA DO CORAÇÃO - SELADA", "Main") end)
	return table.concat(out, "\n")
end

-- desfaz: remove os marcos e devolve os portais como eram
function M.Clear(): string
	local L = workspace.World:FindFirstChild("Landmarks")
	if L then L:Destroy() end
	for _, e in CollectionService:GetTagged("DungeonEntrance") do
		if e:IsA("Model") and e:GetAttribute("PhysicalEntrance") then
			for _, d in e:GetDescendants() do
				if d:IsA("BasePart") and d:GetAttribute("PortalT") ~= nil then
					d.Transparency = d:GetAttribute("PortalT")
					d.CanCollide = d:GetAttribute("PortalC")
					d.CanQuery = true
					if d:GetAttribute("OrigCFrame") then d.CFrame = d:GetAttribute("OrigCFrame") end
				elseif d:GetAttribute("PortalOn") ~= nil then
					(d :: any).Enabled = d:GetAttribute("PortalOn")
				end
			end
			e:SetAttribute("PhysicalEntrance", nil)
		end
	end
	local rg = workspace.World.Expansion.East:FindFirstChild("HollowRoot") and workspace.World.Expansion.East.HollowRoot:FindFirstChild("RootGlow")
	if rg and rg:GetAttribute("PortalT") ~= nil then rg.Transparency = rg:GetAttribute("PortalT") end
	return "marcos removidos e portais restaurados"
end

return M
