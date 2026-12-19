--!nonstrict
-- Lightweight handcrafted stone sanctuary, matching TMIA's purple/mint/gold palette.
local C = require(game.ReplicatedStorage.Shared.MatchConfig)
local B = {}
local stone = Color3.fromRGB(58, 55, 82)
local dark = Color3.fromRGB(30, 26, 48)
local deepStone = Color3.fromRGB(40, 36, 62)
local sandstone = Color3.fromRGB(168, 158, 178)
local paver = Color3.fromRGB(122, 115, 140)
local gold = Color3.fromRGB(224, 182, 92)
local ivory = Color3.fromRGB(255, 246, 215)
local pureMint = Color3.fromRGB(95, 240, 212)
local warmAmber = Color3.fromRGB(255, 198, 92)
local amethyst = Color3.fromRGB(185, 105, 255)
local grassMain = Color3.fromRGB(48, 118, 94)
local grassMoss = Color3.fromRGB(38, 96, 78)

local function part(parent, name, size, cf, color, material, shape)
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color = name, size, cf, color
	p.Anchored, p.Material = true, material or Enum.Material.Slate
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if shape then p.Shape = shape end
	p.Parent = parent
	return p
end
local function disk(parent, name, pos, radius, height, color, material)
	return part(parent, name, Vector3.new(height, radius * 2, radius * 2), CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2), color, material, Enum.PartType.Cylinder)
end
local function ring(parent, name, pos, radius, width, color, material, segments)
	for i = 1, segments do
		local a = i * math.pi * 2 / segments
		local p = pos + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
		local v = part(parent, name, Vector3.new(width, 0.14, 2 * math.pi * radius / segments + 0.08), CFrame.new(p) * CFrame.Angles(0, -a, 0), color, material)
		v.CanCollide, v.CanTouch, v.CastShadow = false, false, false
	end
end
local function cornerRound(parent, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
	return c
end
local function label(parent, name, text, y, h, color, size)
	local t = Instance.new("TextLabel")
	t.Name, t.Text, t.BackgroundTransparency = name, text, 1
	t.Size, t.Position = UDim2.new(1, -16, 0, h), UDim2.fromOffset(8, y)
	t.Font, t.TextSize, t.TextColor3 = Enum.Font.FredokaOne, size, color
	t.TextStrokeColor3, t.TextStrokeTransparency = dark, 0.25
	t.Parent = parent
	return t
end
local function scaleLabel(parent, name, text, pos, size, color, font)
	local t = Instance.new("TextLabel")
	t.Name, t.Text, t.BackgroundTransparency = name, text, 1
	t.Position, t.Size = pos, size
	t.Font = font or Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = color
	t.TextStrokeColor3, t.TextStrokeTransparency = dark, 0.2
	t.Parent = parent
	return t
end
local function addLight(parent, color, range, brightness)
	local pl = Instance.new("PointLight")
	pl.Color, pl.Range, pl.Brightness = color, range, brightness
	pl.Shadows = false
	pl.Parent = parent
	return pl
end
local function addMoteEmitter(parent, color, rate, lifetime, speed, sizeSeq, spread)
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(color, Color3.new(1, 1, 1):Lerp(color, 0.45))
	pe.Rate = rate
	pe.Lifetime = lifetime
	pe.Speed = speed
	pe.Size = sizeSeq
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.15),
		NumberSequenceKeypoint.new(0.8, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.LightEmission = 0.85
	pe.SpreadAngle = spread or Vector2.new(45, 45)
	pe.Parent = parent
	return pe
end

function B.Build()
	local old = workspace:FindFirstChild("MatchLobby")
	if old then old:Destroy() end
	local root = Instance.new("Model")
	root.Name = "MatchLobby"
	root.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local origin = C.LobbyOrigin

	local decor = Instance.new("Folder")
	decor.Name, decor.Parent = "WorldAestheticDecor", root
	local animatedFolder = Instance.new("Folder")
	animatedFolder.Name, animatedFolder.Parent = "AnimatedProps", decor
	local veinsFolder = Instance.new("Folder")
	veinsFolder.Name, veinsFolder.Parent = "CorruptionVeins", decor

	-- ============================== 1. ILHA FLUTUANTE EM CAMADAS & JARDIM EXTERNO ==============================
	-- Base rochosa escalonada por baixo da ilha (silhueta de santuário aéreo)
	disk(root, "FloatingFoundation", origin - Vector3.new(0, 3.0, 0), 56.8, 5.6, dark, Enum.Material.Basalt)
	disk(decor, "IslandUnderStrata1", origin - Vector3.new(0, 7.2, 0), 47, 4.2, Color3.fromRGB(24, 20, 38), Enum.Material.Basalt)
	disk(decor, "IslandUnderStrata2", origin - Vector3.new(0, 10.6, 0), 31, 3.6, Color3.fromRGB(20, 17, 34), Enum.Material.Slate)
	disk(decor, "IslandUnderStrata3", origin - Vector3.new(0, 13.5, 0), 14, 3.0, Color3.fromRGB(16, 14, 28), Enum.Material.Slate)
	local underCore = part(decor, "UnderCrystalCore", Vector3.new(4.5, 6.5, 4.5), CFrame.new(origin - Vector3.new(0, 16, 0)) * CFrame.Angles(0, math.pi / 4, math.rad(8)), pureMint, Enum.Material.Neon)
	underCore.CanCollide = false
	addLight(underCore, pureMint, 24, 0.8)

	-- Estalactites de rocha penduradas na borda inferior
	for i = 1, 10 do
		local a = i * math.pi * 2 / 10
		local sp = origin + Vector3.new(math.cos(a) * 44, -6.5 - (i % 3) * 1.4, math.sin(a) * 44)
		local rock = part(decor, "CliffStalactite", Vector3.new(5.5 + (i % 3), 7 + (i % 2) * 3, 5.5),
			CFrame.new(sp) * CFrame.Angles(math.rad(6), a, math.rad(12)), Color3.fromRGB(26, 22, 42), Enum.Material.Basalt)
		rock.CanCollide = false
	end

	-- Anel externo de grama musgosa + praça interna de pedra trabalhada
	disk(root, "SanctuaryFloor", origin, 55.2, 0.85, grassMoss, Enum.Material.LeafyGrass)
	local meadowTop = disk(root, "MeadowRim", origin + Vector3.new(0, 0.36, 0), 54.4, 0.25, grassMain, Enum.Material.Grass)
	meadowTop.CastShadow = false
	disk(decor, "PlazaCurb", origin + Vector3.new(0, 0.43, 0), 42.2, 0.32, dark, Enum.Material.Cobblestone)
	disk(root, "InnerStone", origin + Vector3.new(0, 0.50, 0), 41.2, 0.24, deepStone, Enum.Material.Cobblestone)
	disk(decor, "InnerMosaic", origin + Vector3.new(0, 0.56, 0), 33.0, 0.16, stone, Enum.Material.Slate)
	disk(decor, "CentralCourt", origin + Vector3.new(0, 0.61, 0), 17.5, 0.14, Color3.fromRGB(68, 63, 94), Enum.Material.Granite)
	ring(root, "BoundaryInlay", origin + Vector3.new(0, 0.68, 0), 41.5, 0.45, pureMint, Enum.Material.Neon, 44)
	ring(root, "InnerInlay", origin + Vector3.new(0, 0.70, 0), 17.6, 0.3, gold, Enum.Material.Metal, 36)
	ring(decor, "PlazaOuterTrim", origin + Vector3.new(0, 0.65, 0), 33.1, 0.28, paver, Enum.Material.Cobblestone, 40)

	-- Trilhas radiais de pedra em direção às plataformas e monumentos
	local function makeStoneRay(targetOffset, width, steps, accentCol)
		local dir = Vector3.new(targetOffset.X, 0, targetOffset.Z)
		local dist = dir.Magnitude
		if dist < 8 then return end
		local u = dir.Unit
		local startDist = 8.5
		local endDist = dist - 6.0
		if endDist <= startDist then return end
		local n = math.max(3, steps or 6)
		for s = 0, n do
			local d = startDist + (endDist - startDist) * (s / n)
			local p = origin + u * d + Vector3.new(0, 0.65, 0)
			local cf = CFrame.lookAt(p, p + u)
			local tile = part(decor, "WalkStone", Vector3.new(width, 0.12, (endDist - startDist) / n * 0.68), cf, paver, Enum.Material.Cobblestone)
			tile.CanTouch, tile.CastShadow = false, false
			if accentCol and s % 2 == 0 then
				local trim = part(decor, "WalkRune", Vector3.new(width * 0.22, 0.13, 0.45), cf, accentCol, Enum.Material.Neon)
				trim.CanCollide, trim.CanTouch, trim.CastShadow = false, false, false
			end
		end
	end
	for _, mode in C.Modes do
		makeStoneRay(mode.Offset, 3.2, 6, mode.Color)
	end
	makeStoneRay(Vector3.new(-15.5, 0, 22.5), 2.4, 3, warmAmber)
	makeStoneRay(Vector3.new(18, 0, 22), 2.4, 3, amethyst)

	-- Muralha baixa decorativa, obeliscos-lanterna & aglomerados de rochas/flores na borda (sem parecer quadrados soltos!)
	for i = 1, 16 do
		local a = i * math.pi / 8
		local pWall = origin + Vector3.new(math.cos(a) * 54.4, 1.35, math.sin(a) * 54.4)
		local cfWall = CFrame.new(pWall) * CFrame.Angles(0, -a, 0)
		part(root, "EdgeStone", Vector3.new(1.5, 2.0, 17.6), cfWall, dark, Enum.Material.Cobblestone)
		part(decor, "EdgeCoping", Vector3.new(1.9, 0.35, 17.8), cfWall * CFrame.new(0, 1.05, 0), sandstone, Enum.Material.Slate)

		-- Pilar de borda a cada 1/16 de círculo; lanterna quente a cada 2 pilares
		local pilPos = origin + Vector3.new(math.cos(a + math.pi / 16) * 54.2, 2.1, math.sin(a + math.pi / 16) * 54.2)
		part(decor, "PerimeterPillar", Vector3.new(2.2, 3.6, 2.2), CFrame.new(pilPos) * CFrame.Angles(0, -(a + math.pi / 16), 0), deepStone, Enum.Material.Slate)
		part(decor, "PerimeterCap", Vector3.new(2.6, 0.4, 2.6), CFrame.new(pilPos + Vector3.new(0, 1.9, 0)) * CFrame.Angles(0, -(a + math.pi / 16), 0), gold, Enum.Material.Metal)
		if i % 2 == 0 then
			local lamp = part(animatedFolder, "PerimeterCrystalLamp", Vector3.new(1.1, 1.5, 1.1),
				CFrame.new(pilPos + Vector3.new(0, 3.0, 0)) * CFrame.Angles(0, math.pi / 4, 0), pureMint, Enum.Material.Neon)
			lamp:SetAttribute("BaseY", lamp.Position.Y)
			lamp:SetAttribute("Phase", i * 0.7)
			lamp.CanCollide = false
			addLight(lamp, pureMint, 14, 0.45)
		else
			local torch = part(decor, "PerimeterBrazier", Vector3.new(1.2, 0.9, 1.2),
				CFrame.new(pilPos + Vector3.new(0, 2.5, 0)), warmAmber, Enum.Material.Neon, Enum.PartType.Ball)
			torch.CanCollide = false
			addLight(torch, warmAmber, 16, 0.55)
			addMoteEmitter(torch, warmAmber, 6, NumberRange.new(1.0, 1.8), NumberRange.new(1.2, 2.4),
				NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) }), Vector2.new(18, 18))
		end
	end

	-- ============================== 2. ILHOTAS SATÉLITES FLUTUANTES NO CÉU ==============================
	local satelliteDefs = {
		{ Pos = Vector3.new(-66, 6, -34), Rad = 8.5, Color = amethyst },
		{ Pos = Vector3.new(66, 9, -30), Rad = 9.5, Color = pureMint },
		{ Pos = Vector3.new(-62, 4, 34), Rad = 7.2, Color = warmAmber },
		{ Pos = Vector3.new(64, 7, 36), Rad = 8.0, Color = amethyst },
	}
	for idx, sat in satelliteDefs do
		local sm = Instance.new("Model")
		sm.Name = "FloatingIslet_" .. idx
		local basePos = origin + sat.Pos
		disk(sm, "IsletGrass", basePos + Vector3.new(0, 0.45, 0), sat.Rad, 0.85, grassMain, Enum.Material.LeafyGrass)
		disk(sm, "IsletRimStone", basePos - Vector3.new(0, 0.45, 0), sat.Rad * 0.96, 1.0, dark, Enum.Material.Basalt)
		for k = 1, 5 do
			local ka = k * math.pi * 2 / 5 + idx * 0.4
			local rChunk = part(sm, "IsletUnderChunk", Vector3.new(sat.Rad * 0.72, 4.0, sat.Rad * 0.68),
				CFrame.new(basePos + Vector3.new(math.cos(ka) * sat.Rad * 0.34, -2.75, math.sin(ka) * sat.Rad * 0.34)) * CFrame.Angles(math.rad(14), ka, math.rad(10)),
				Color3.fromRGB(26, 22, 42), Enum.Material.Basalt)
			rChunk.CanCollide = false
		end
		local spireTip = part(sm, "IsletSpireBottom", Vector3.new(sat.Rad * 0.65, 4.8, sat.Rad * 0.65),
			CFrame.new(basePos - Vector3.new(0, 4.2, 0)) * CFrame.Angles(math.rad(10), idx, math.rad(8)), Color3.fromRGB(20, 17, 34), Enum.Material.Slate)
		spireTip.CanCollide = false
		local crystal = part(sm, "IsletSpire", Vector3.new(1.5, 5.2, 1.5),
			CFrame.new(basePos + Vector3.new(0, 3.4, 0)) * CFrame.Angles(math.rad(8), idx, math.rad(-10)), sat.Color, Enum.Material.Neon)
		crystal.CanCollide = false
		addLight(crystal, sat.Color, 18, 0.6)
		for k = 1, 2 do
			local sub = part(sm, "IsletShard", Vector3.new(0.85, 2.7, 0.85),
				CFrame.new(basePos + Vector3.new((k == 1 and -2.2 or 2.0), 2.1, (k == 1 and 1.4 or -1.6))) * CFrame.Angles(math.rad(18 * (k == 1 and 1 or -1)), k, math.rad(14)),
				sat.Color, Enum.Material.Neon)
			sub.CanCollide = false
		end
		sm:SetAttribute("BasePos", basePos)
		sm:SetAttribute("Phase", idx * 1.4)
		sm.PrimaryPart = sm:FindFirstChild("IsletGrass")
		sm.Parent = animatedFolder
	end

	-- ============================== 3. PORTAL DE CHEGADA, SPAWN & PASSARELA ==============================
	local spawn = Instance.new("SpawnLocation")
	spawn.Name, spawn.Size, spawn.CFrame = "LobbySpawn", Vector3.new(10, 0.5, 9), CFrame.new(origin + Vector3.new(0, 0.85, 27))
	spawn.Anchored, spawn.Neutral, spawn.Transparency, spawn.Duration = true, true, 1, 0
	spawn.Parent = root

	-- Medalhão de piso sob o Spawn
	disk(decor, "SpawnMedallionOuter", origin + Vector3.new(0, 0.64, 27), 6.4, 0.16, dark, Enum.Material.Slate)
	disk(decor, "SpawnMedallionGold", origin + Vector3.new(0, 0.69, 27), 5.6, 0.14, gold, Enum.Material.Metal)
	disk(decor, "SpawnMedallionCenter", origin + Vector3.new(0, 0.72, 27), 4.8, 0.12, stone, Enum.Material.Granite)
	ring(decor, "SpawnRuneRing", origin + Vector3.new(0, 0.75, 27), 5.2, 0.2, pureMint, Enum.Material.Neon, 28)

	-- Grande Portal / Arco de Entrada atrás do Spawn
	local gateModel = Instance.new("Model")
	gateModel.Name = "SanctuaryArrivalGate"
	local gatePos = origin + Vector3.new(0, 0.5, 38.5)
	for _, s in { -1, 1 } do
		local pPos = gatePos + Vector3.new(s * 6.8, 0, 0)
		part(gateModel, "GatePlinth", Vector3.new(3.4, 1.4, 3.6), CFrame.new(pPos + Vector3.new(0, 0.7, 0)), dark, Enum.Material.Cobblestone)
		part(gateModel, "GateColumn", Vector3.new(2.2, 10.5, 2.2), CFrame.new(pPos + Vector3.new(0, 6.4, 0)), deepStone, Enum.Material.Slate)
		part(gateModel, "GateGoldBand", Vector3.new(2.6, 0.5, 2.6), CFrame.new(pPos + Vector3.new(0, 3.0, 0)), gold, Enum.Material.Metal)
		part(gateModel, "GateGoldCrown", Vector3.new(2.8, 0.6, 2.8), CFrame.new(pPos + Vector3.new(0, 11.7, 0)), gold, Enum.Material.Metal)
		local finial = part(animatedFolder, "GateFinialGem", Vector3.new(1.2, 2.1, 1.2),
			CFrame.new(pPos + Vector3.new(0, 13.5, 0)) * CFrame.Angles(0, math.pi / 4, 0), pureMint, Enum.Material.Neon)
		finial:SetAttribute("BaseY", finial.Position.Y)
		finial:SetAttribute("Phase", s * 0.9)
		finial.CanCollide = false
		addLight(finial, pureMint, 16, 0.6)
	end
	part(gateModel, "GateArchLintel", Vector3.new(16.4, 1.8, 2.6), CFrame.new(gatePos + Vector3.new(0, 12.6, 0)), dark, Enum.Material.Slate)
	part(gateModel, "GateArchTrim", Vector3.new(15.2, 0.45, 2.8), CFrame.new(gatePos + Vector3.new(0, 11.6, 0)), gold, Enum.Material.Metal)
	part(gateModel, "GateCrest", Vector3.new(4.2, 2.4, 3.0), CFrame.new(gatePos + Vector3.new(0, 14.3, 0)), deepStone, Enum.Material.Slate)
	local crestJewel = part(gateModel, "GateCrestGem", Vector3.new(1.5, 1.5, 3.2), CFrame.new(gatePos + Vector3.new(0, 14.3, 0)) * CFrame.Angles(0, 0, math.pi / 4), pureMint, Enum.Material.Neon)
	crestJewel.CanCollide = false
	gateModel.Parent = decor

	-- Passarela central calçada com bordas douradas até o Coração do Santuário (sem invadir o medalhão do Spawn!)
	for i = 1, 6 do
		local z = 6.9 + i * 2.0
		local stepPart = part(root, "ArrivalPath", Vector3.new(7.0, 0.14, 1.45), CFrame.new(origin + Vector3.new(0, 0.68, z)), sandstone, Enum.Material.Cobblestone)
		stepPart.CastShadow = false
		for _, s in { -1, 1 } do
			local edge = part(decor, "PathEdge", Vector3.new(0.42, 0.18, 1.85), CFrame.new(origin + Vector3.new(s * 3.7, 0.70, z)), gold, Enum.Material.Metal)
			edge.CanTouch, edge.CastShadow = false, false
		end
	end

	-- ============================== 4. FONTE CORAÇÃO DO SANTUÁRIO (CENTRO ESCULTURAL) ==============================
	disk(root, "HeartPlinth", origin + Vector3.new(0, 1.0, 0), 7.2, 1.2, dark, Enum.Material.Cobblestone)
	disk(decor, "HeartBasinRim", origin + Vector3.new(0, 1.75, 0), 6.5, 0.45, sandstone, Enum.Material.Slate)
	disk(root, "HeartGold", origin + Vector3.new(0, 1.98, 0), 6.2, 0.16, gold, Enum.Material.Metal)
	local water = disk(decor, "HeartDreamPool", origin + Vector3.new(0, 1.88, 0), 5.6, 0.18, Color3.fromRGB(68, 215, 200), Enum.Material.Neon)
	water.Transparency, water.CanCollide = 0.25, false
	disk(decor, "HeartInnerPedestal", origin + Vector3.new(0, 2.25, 0), 2.3, 0.9, deepStone, Enum.Material.Marble)

	local heartModel = Instance.new("Model")
	heartModel.Name = "AnimatedHeart"
	local crystal = part(heartModel, "SanctuaryHeart", Vector3.new(2.8, 6.8, 2.8),
		CFrame.new(origin + Vector3.new(0, 6.2, 0)) * CFrame.Angles(0, math.pi / 4, math.rad(10)), pureMint, Enum.Material.Neon)
	crystal.CanCollide = false
	addLight(crystal, pureMint, 28, 0.85)
	addMoteEmitter(crystal, pureMint, 14, NumberRange.new(1.8, 3.0), NumberRange.new(1.5, 3.2),
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.32), NumberSequenceKeypoint.new(1, 0) }), Vector2.new(45, 45))
	-- 4 prismas satélites em volta do cristal principal
	for s = 1, 4 do
		local sa = s * math.pi / 2
		local sp = origin + Vector3.new(math.cos(sa) * 2.8, 5.2, math.sin(sa) * 2.8)
		local subCrystal = part(heartModel, "HeartSubCrystal_" .. s, Vector3.new(0.85, 2.7, 0.85),
			CFrame.lookAt(sp, origin + Vector3.new(0, 8.2, 0)) * CFrame.Angles(math.rad(12), math.pi / 4, 0),
			s % 2 == 0 and amethyst or pureMint, Enum.Material.Neon)
		subCrystal.CanCollide = false
	end
	heartModel:SetAttribute("Center", origin + Vector3.new(0, 6.2, 0))
	heartModel.PrimaryPart = crystal
	heartModel.Parent = root

	-- Anel orbital flutuante ao redor do Coração do Santuário
	local orbitRing = Instance.new("Model")
	orbitRing.Name = "HeartOrbitRing"
	for i = 1, 16 do
		local a = i * math.pi * 2 / 16
		local r = 4.6
		local seg = part(orbitRing, "OrbitSeg", Vector3.new(0.32, 0.22, 1.65),
			CFrame.new(origin + Vector3.new(math.cos(a) * r, 5.6 + math.sin(a) * 0.55, math.sin(a) * r)) * CFrame.Angles(0, -a, math.rad(8)),
			i % 2 == 0 and gold or pureMint, i % 2 == 0 and Enum.Material.Metal or Enum.Material.Neon)
		seg.CanCollide, seg.CastShadow = false, false
	end
	orbitRing:SetAttribute("Origin", origin + Vector3.new(0, 5.6, 0))
	orbitRing.Parent = animatedFolder

	-- Letreiro central em escala de mundo com fundo translúcido de alto contraste
	local welcome = part(root, "WelcomeAnchor", Vector3.one, CFrame.new(origin + Vector3.new(0, 13.0, 0)), dark)
	welcome.Transparency, welcome.CanCollide, welcome.CanQuery = 1, false, false
	local board = Instance.new("BillboardGui")
	board.Name, board.Size, board.MaxDistance, board.AlwaysOnTop = "Welcome", UDim2.new(17.5, 0, 4.3, 0), 90, false
	board.Parent = welcome
	local wBackdrop = Instance.new("Frame")
	wBackdrop.Name, wBackdrop.Size, wBackdrop.BackgroundColor3, wBackdrop.BackgroundTransparency, wBackdrop.ZIndex = "Backdrop", UDim2.fromScale(1, 1), Color3.fromRGB(20, 16, 38), 0.28, 0
	wBackdrop.BorderSizePixel = 0
	wBackdrop.Parent = board
	cornerRound(wBackdrop, 16)
	local wStroke = Instance.new("UIStroke")
	wStroke.Color, wStroke.Thickness, wStroke.Transparency = pureMint, 2, 0.35
	wStroke.Parent = wBackdrop
	scaleLabel(board, "Title", "THE MAP IS ALIVE", UDim2.fromScale(0.03, 0.04), UDim2.fromScale(0.94, 0.42), ivory, Enum.Font.FredokaOne).ZIndex = 2
	scaleLabel(board, "Subtitle", "ESCOLHA SUA EQUIPE E DESPERTE O GIGANTE", UDim2.fromScale(0.04, 0.47), UDim2.fromScale(0.92, 0.27), pureMint, Enum.Font.FredokaOne).ZIndex = 2
	scaleLabel(board, "Hint", "Entre em um portal • Bônus Diário e Próximo Update ao seu redor", UDim2.fromScale(0.05, 0.75), UDim2.fromScale(0.9, 0.20), Color3.fromRGB(224, 218, 242), Enum.Font.GothamBold).ZIndex = 2

	-- ============================== 5. PLATAFORMAS DE FILA (PORTAIS ARCADOS) ==============================
	local platforms = Instance.new("Folder") platforms.Name, platforms.Parent = "Platforms", root
	for idx, mode in C.Modes do
		local model = Instance.new("Model") model.Name = mode.Name
		local pos = origin + mode.Offset
		local faceCF = CFrame.lookAt(pos, Vector3.new(origin.X, pos.Y, origin.Z + 12))
		disk(model, "LowerStep", pos + Vector3.new(0, 0.72, 0), 9.6, 0.6, dark, Enum.Material.Cobblestone)
		disk(model, "MetalTrim", pos + Vector3.new(0, 1.08, 0), 8.9, 0.26, mode.Color:Lerp(dark, 0.45), Enum.Material.Metal)
		local surface = disk(model, "Surface", pos + Vector3.new(0, 1.32, 0), 8.15, 0.36, stone, Enum.Material.Granite)
		model.PrimaryPart = surface
		ring(model, "Glow", pos + Vector3.new(0, 1.54, 0), 7.85, 0.28, mode.Color, Enum.Material.Neon, 40)
		ring(model, "Etching", pos + Vector3.new(0, 1.53, 0), 6.6, 0.14, gold, Enum.Material.Metal, 32)
		local zone = disk(model, "Zone", pos + Vector3.new(0, 1.54, 0), C.ZoneRadius, 0.1, mode.Color)
		zone.Transparency, zone.CanCollide, zone.CanTouch, zone.CanQuery = 1, false, false, false
		for i = 1, mode.Capacity do
			local x = (i - (mode.Capacity + 1) / 2) * 2.55
			disk(model, "Slot" .. i, (faceCF * CFrame.new(x, 1.55, 0.8)).Position, 0.74, 0.1, mode.Color:Lerp(dark, 0.7), Enum.Material.Neon)
		end

		-- Arco portal atrás de cada plataforma
		for _, side in { -1, 1 } do
			local postCF = faceCF * CFrame.new(side * 6.8, 0, -4.6)
			part(model, "PortalBase", Vector3.new(2.2, 1.2, 2.2), postCF * CFrame.new(0, 1.8, 0), dark, Enum.Material.Cobblestone)
			part(model, "Runestone", Vector3.new(1.5, 6.2, 1.5), postCF * CFrame.new(0, 5.4, 0), deepStone, Enum.Material.Slate)
			part(model, "PortalCollar", Vector3.new(1.85, 0.4, 1.85), postCF * CFrame.new(0, 8.4, 0), gold, Enum.Material.Metal)
			local gem = part(model, "Gem", Vector3.new(1.0, 2.0, 1.0), postCF * CFrame.new(0, 9.9, 0) * CFrame.Angles(0, math.pi / 4, 0), mode.Color, Enum.Material.Neon)
			gem.CanCollide = false
			gem:SetAttribute("BaseY", gem.Position.Y)
			gem:SetAttribute("Phase", idx + side * 0.6)
			addLight(gem, mode.Color, 14, 0.55)
		end
		part(model, "PortalLintel", Vector3.new(15.2, 1.15, 1.6), faceCF * CFrame.new(0, 8.9, -4.6), dark, Enum.Material.Slate)
		local portalCrown = part(model, "PortalCrownRune", Vector3.new(12.8, 0.28, 1.75), faceCF * CFrame.new(0, 8.9, -4.6), mode.Color, Enum.Material.Neon)
		portalCrown.CanCollide = false

		local anchor = part(model, "Sign", Vector3.one, faceCF * CFrame.new(0, 11.7, -4.6), dark)
		anchor.CanCollide, anchor.CanQuery, anchor.Transparency = false, false, 1
		local gui = Instance.new("BillboardGui")
		gui.Name, gui.Size, gui.MaxDistance, gui.AlwaysOnTop = "Billboard", UDim2.new(10.4, 0, 4.4, 0), 80, false
		gui.Parent = anchor
		local pBack = Instance.new("Frame")
		pBack.Name, pBack.Size, pBack.BackgroundColor3, pBack.BackgroundTransparency, pBack.ZIndex = "Backdrop", UDim2.fromScale(1, 1), Color3.fromRGB(20, 16, 38), 0.22, 0
		pBack.BorderSizePixel = 0
		pBack.Parent = gui
		cornerRound(pBack, 14)
		local pStr = Instance.new("UIStroke")
		pStr.Color, pStr.Thickness, pStr.Transparency = mode.Color, 2, 0.25
		pStr.Parent = pBack
		scaleLabel(gui, "Mode", mode.Name .. " — " .. mode.Capacity .. (mode.Capacity == 1 and " PLAYER" or " PLAYERS"),
			UDim2.fromScale(0.04, 0.04), UDim2.fromScale(0.92, 0.28), mode.Color, Enum.Font.FredokaOne).ZIndex = 2
		scaleLabel(gui, "Count", "0 / " .. mode.Capacity,
			UDim2.fromScale(0.05, 0.34), UDim2.fromScale(0.90, 0.38), ivory, Enum.Font.FredokaOne).ZIndex = 2
		scaleLabel(gui, "Status", "AGUARDANDO JOGADORES",
			UDim2.fromScale(0.04, 0.74), UDim2.fromScale(0.92, 0.22), Color3.fromRGB(224, 218, 242), Enum.Font.GothamBold).ZIndex = 2
		model:SetAttribute("Count", 0) model:SetAttribute("State", "WAITING") model:SetAttribute("Seconds", 0)
		model.Parent = platforms
	end

	-- ============================== 6. ÁRVORES ESTILIZADAS, FLORES, BANCOS & FOGUEIRAS ==============================
	local function buildSanctuaryTree(pos, scale, seed)
		local tm = Instance.new("Model")
		tm.Name = "SanctuaryTree"
		disk(tm, "TreePlanter", pos + Vector3.new(0, 0.65, 0), 4.0 * scale, 0.55, dark, Enum.Material.Cobblestone)
		disk(tm, "PlanterMoss", pos + Vector3.new(0, 0.9, 0), 3.4 * scale, 0.25, grassMain, Enum.Material.Grass)
		local trunkH = 9.2 * scale
		part(tm, "TreeTrunk", Vector3.new(1.7 * scale, trunkH, 1.7 * scale),
			CFrame.new(pos + Vector3.new(0, 0.8 + trunkH * 0.5, 0)) * CFrame.Angles(math.rad(3), seed, math.rad(4)),
			Color3.fromRGB(98, 69, 64), Enum.Material.Wood)
		-- Galho secundário + raízes aparentes
		for b = 1, 2 do
			local side = b == 1 and -1 or 1
			local branch = part(tm, "TreeBranch", Vector3.new(0.85 * scale, 4.6 * scale, 0.85 * scale),
				CFrame.new(pos + Vector3.new(side * 1.4 * scale, 0.8 + trunkH * 0.62, side * 0.7 * scale)) * CFrame.Angles(math.rad(20 * side), seed, math.rad(-32 * side)),
				Color3.fromRGB(92, 64, 58), Enum.Material.Wood)
			branch.CanCollide = false
		end
		-- Copa orgânica multi-camada em tons esmeralda/jade
		local canopies = {
			{ Off = Vector3.new(0, trunkH + 1.2 * scale, 0), Sz = Vector3.new(8.6, 5.8, 8.2), Col = Color3.fromRGB(54, 134, 102) },
			{ Off = Vector3.new(-2.8 * scale, trunkH - 0.3 * scale, 1.4 * scale), Sz = Vector3.new(6.4, 4.8, 6.2), Col = Color3.fromRGB(46, 118, 92) },
			{ Off = Vector3.new(2.7 * scale, trunkH + 0.1 * scale, -1.3 * scale), Sz = Vector3.new(6.6, 5.0, 6.4), Col = Color3.fromRGB(68, 150, 114) },
			{ Off = Vector3.new(0.4 * scale, trunkH + 3.1 * scale, 0.5 * scale), Sz = Vector3.new(5.6, 4.2, 5.4), Col = Color3.fromRGB(84, 166, 128) },
		}
		for cIdx, c in canopies do
			local ball = part(tm, "TreeCanopy", c.Sz * scale, CFrame.new(pos + c.Off), c.Col, Enum.Material.Grass, Enum.PartType.Ball)
			if cIdx == 4 then
				addMoteEmitter(ball, Color3.fromRGB(165, 255, 215), 4, NumberRange.new(2.2, 3.6), NumberRange.new(0.5, 1.2),
					NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0) }), Vector2.new(180, 180))
			end
		end
		-- Flores brilhantes na base da árvore
		for f = 1, 3 do
			local fa = seed + f * 2.1
			local fPos = pos + Vector3.new(math.cos(fa) * 2.4 * scale, 1.25, math.sin(fa) * 2.4 * scale)
			local flower = part(tm, "GlowBloom", Vector3.new(0.75, 0.55, 0.75), CFrame.new(fPos),
				(f % 2 == 0) and pureMint or warmAmber, Enum.Material.Neon, Enum.PartType.Ball)
			flower.CanCollide = false
		end
		tm.Parent = decor
	end

	local treeSpots = {
		{ Pos = Vector3.new(-42, 0, 22), Scale = 1.08, Seed = 0.5 },
		{ Pos = Vector3.new(43, 0, 20), Scale = 1.12, Seed = 1.4 },
		{ Pos = Vector3.new(-28, 0, 41), Scale = 0.96, Seed = 2.2 },
		{ Pos = Vector3.new(30, 0, 40), Scale = 1.0, Seed = 3.1 },
		{ Pos = Vector3.new(-45, 0, -6), Scale = 1.15, Seed = 4.0 },
		{ Pos = Vector3.new(45, 0, -4), Scale = 1.1, Seed = 4.9 },
		{ Pos = Vector3.new(-40, 0, -28), Scale = 0.95, Seed = 5.6 },
		{ Pos = Vector3.new(40, 0, -27), Scale = 0.98, Seed = 0.9 },
	}
	for _, ts in treeSpots do
		buildSanctuaryTree(origin + ts.Pos, ts.Scale, ts.Seed)
	end

	-- Duas áreas acolhedoras de descanso (fogueira mágica + bancos reais com Seat!)
	local function buildCozyNook(nookPos, lookTarget)
		local nm = Instance.new("Model")
		nm.Name = "SanctuaryCampNook"
		local cf = CFrame.lookAt(nookPos, Vector3.new(lookTarget.X, nookPos.Y, lookTarget.Z))
		disk(nm, "NookPatio", nookPos + Vector3.new(0, 0.6, 0), 5.6, 0.25, paver, Enum.Material.Cobblestone)
		disk(nm, "FirePitRim", nookPos + Vector3.new(0, 0.85, 0), 1.7, 0.55, dark, Enum.Material.Cobblestone)
		local ember = part(nm, "HearthEmber", Vector3.new(1.5, 0.7, 1.5), CFrame.new(nookPos + Vector3.new(0, 1.1, 0)), warmAmber, Enum.Material.Neon, Enum.PartType.Ball)
		ember.CanCollide = false
		addLight(ember, warmAmber, 18, 0.75)
		addMoteEmitter(ember, Color3.fromRGB(255, 175, 75), 10, NumberRange.new(1.1, 2.0), NumberRange.new(1.8, 3.2),
			NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) }), Vector2.new(25, 25))
		for _, angleDeg in { -55, 55 } do
			local bCF = cf * CFrame.Angles(0, math.rad(angleDeg), 0) * CFrame.new(0, 0, -3.5)
			local bench = Instance.new("Seat")
			bench.Name, bench.Anchored, bench.Material = "SanctuaryBench", true, Enum.Material.Wood
			bench.Color, bench.Size = Color3.fromRGB(115, 78, 62), Vector3.new(4.2, 0.6, 1.5)
			bench.CFrame = bCF * CFrame.new(0, 1.35, 0)
			bench.Parent = nm
			part(nm, "BenchLegL", Vector3.new(0.6, 0.8, 1.3), bCF * CFrame.new(-1.6, 0.9, 0), dark, Enum.Material.Slate)
			part(nm, "BenchLegR", Vector3.new(0.6, 0.8, 1.3), bCF * CFrame.new(1.6, 0.9, 0), dark, Enum.Material.Slate)
		end
		nm.Parent = decor
	end
	buildCozyNook(origin + Vector3.new(-28, 0, 29), origin)
	buildCozyNook(origin + Vector3.new(29, 0, 28), origin)

	-- Lanternas elegantes na passarela de chegada
	for _, side in { -1, 1 } do
		for l = 1, 2 do
			local lPos = origin + Vector3.new(side * 6.4, 0.5, 11 + l * 8)
			part(decor, "ShrineLanternPost", Vector3.new(1.1, 4.4, 1.1), CFrame.new(lPos + Vector3.new(0, 2.2, 0)), deepStone, Enum.Material.Slate)
			part(decor, "ShrineLanternCap", Vector3.new(1.75, 0.38, 1.75), CFrame.new(lPos + Vector3.new(0, 4.5, 0)), gold, Enum.Material.Metal)
			local orb = part(animatedFolder, "PureCrystalOrb", Vector3.new(1.05, 1.5, 1.05),
				CFrame.new(lPos + Vector3.new(0, 5.7, 0)) * CFrame.Angles(0, math.pi / 4, math.rad(12)), warmAmber, Enum.Material.Neon)
			orb:SetAttribute("BaseY", orb.Position.Y)
			orb:SetAttribute("Phase", l * 1.1 + side * 0.5)
			orb.CanCollide = false
			addLight(orb, warmAmber, 16, 0.55)
		end
	end

	-- Aglomerados naturais de arbustos, pedras musgosas e cristais no gramado externo
	local gardenAngles = { 0.35, 0.95, 1.55, 2.25, 2.9, 3.45, 4.7, 5.95 }
	for idx, ang in gardenAngles do
		local gp = origin + Vector3.new(math.cos(ang) * 47.0, 0.65, math.sin(ang) * 47.0)
		local bushCol = idx % 2 == 0 and Color3.fromRGB(48, 128, 96) or Color3.fromRGB(58, 142, 106)
		part(decor, "GardenRock", Vector3.new(2.8, 1.6, 2.4), CFrame.new(gp + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0.1, ang, 0.12), Color3.fromRGB(72, 70, 92), Enum.Material.Rock)
		part(decor, "GardenRockSmall", Vector3.new(1.8, 1.1, 1.7), CFrame.new(gp + Vector3.new(1.5, 0.35, -0.8)) * CFrame.Angles(-0.1, ang + 1, 0), Color3.fromRGB(62, 60, 82), Enum.Material.Rock)
		local bush = part(decor, "SanctuaryBush", Vector3.new(3.0, 2.1, 2.8), CFrame.new(gp + Vector3.new(-1.2, 0.85, 0.8)), bushCol, Enum.Material.Grass, Enum.PartType.Ball)
		bush.CanCollide = false
		local crystalBud = part(decor, "MeadowCrystal", Vector3.new(0.6, 1.5, 0.6), CFrame.new(gp + Vector3.new(0.5, 1.4, 0.6)) * CFrame.Angles(0.2, ang, -0.2),
			idx % 3 == 0 and amethyst or pureMint, Enum.Material.Neon)
		crystalBud.CanCollide = false
	end

	-- ============================== 7. MONÓLITOS & AFLORAMENTOS DE CORRUPÇÃO NA BORDA NORTE (ANCORADOS NA ILHA) ==============================
	local veinDark = Color3.fromRGB(110, 28, 160)
	local veinGlow = Color3.fromRGB(215, 75, 255)
	local corruptRock = Color3.fromRGB(36, 22, 52)
	for _, side in { -1, 1 } do
		for r = 1, 3 do
			local ang = -math.pi / 2 + side * (0.28 + r * 0.22)
			local basePos = origin + Vector3.new(math.cos(ang) * 49.0, 0.5, math.sin(ang) * 49.0)
			local rootRock = disk(decor, "RibSocketRock", basePos + Vector3.new(0, 0.45, 0), 3.0, 1.1, corruptRock, Enum.Material.Basalt)
			local ribH = 8.5 + r * 2.2
			local rib = part(decor, "TitanRibSpire", Vector3.new(2.2, ribH, 2.6),
				CFrame.lookAt(basePos + Vector3.new(0, ribH * 0.45, 0), origin + Vector3.new(0, 4, 0)) * CFrame.Angles(math.rad(-22), 0, side * math.rad(10)),
				deepStone, Enum.Material.Slate)
			local ribVein = part(veinsFolder, "CorruptVein", Vector3.new(0.38, ribH * 0.85, 0.38),
				rib.CFrame * CFrame.new(0, 0, -1.2), veinGlow, Enum.Material.Neon)
			ribVein.CanCollide = false
			ribVein:SetAttribute("PhaseOffset", r * 1.1)
			local _ = rootRock
		end
	end
	for idx, ang in { 3.7, 4.2, 5.25, 5.75 } do
		local edgePos = origin + Vector3.new(math.cos(ang) * 48.5, 0.5, math.sin(ang) * 48.5)
		disk(decor, "CorruptPatch", edgePos, 3.8, 0.25, corruptRock, Enum.Material.CrackedLava)
		for c = 1, 3 do
			local cOff = Vector3.new((c - 2) * 1.05, 1.3 + (c % 2) * 0.7, (c % 2 == 0 and 0.65 or -0.65))
			local shard = part(decor, "CorruptCrystal", Vector3.new(0.85, 3.2 + (c % 2) * 1.1, 0.85),
				CFrame.new(edgePos + cOff) * CFrame.Angles(math.rad((c - 2) * 16), ang + c, math.rad(14)),
				veinGlow, Enum.Material.Neon)
			shard.CanCollide = false
		end
		local pod = part(veinsFolder, "CorruptPod", Vector3.new(1.9, 2.2, 1.9), CFrame.new(edgePos + Vector3.new(0, 1.1, 0)), veinDark, Enum.Material.Neon, Enum.PartType.Ball)
		pod.Transparency, pod.CanCollide = 0.22, false
		addLight(pod, veinGlow, 12, 0.6)
		addMoteEmitter(pod, veinGlow, 6, NumberRange.new(1.5, 2.5), NumberRange.new(0.8, 1.8),
			NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) }), Vector2.new(40, 40))
	end

	-- ============================== 8. MONUMENTOS DE RANKING (TOP NÍVEL & TOP DREAM SHARDS) ==============================
	local boardsFolder = Instance.new("Folder")
	boardsFolder.Name, boardsFolder.Parent = "Leaderboards", root

	local function buildLeaderboardMonument(boardName, titleText, subtitleText, accentColor, pos, lookTarget)
		local m = Instance.new("Model")
		m.Name = boardName
		local cf = CFrame.lookAt(pos, Vector3.new(lookTarget.X, pos.Y, lookTarget.Z))
		part(m, "PedestalBase", Vector3.new(11.8, 1.25, 3.8), cf * CFrame.new(0, 0.62, 0), dark, Enum.Material.Cobblestone)
		part(m, "GoldTrim", Vector3.new(11.0, 0.35, 3.3), cf * CFrame.new(0, 1.38, 0), gold, Enum.Material.Metal)
		for _, s in { -1, 1 } do
			part(m, "Pillar", Vector3.new(1.3, 10.6, 1.5), cf * CFrame.new(s * 5.1, 6.45, 0), deepStone, Enum.Material.Slate)
			part(m, "PillarBand", Vector3.new(1.55, 0.4, 1.75), cf * CFrame.new(s * 5.1, 3.5, 0), gold, Enum.Material.Metal)
			local crown = part(m, "PillarGem", Vector3.new(1.1, 1.9, 1.1), cf * CFrame.new(s * 5.1, 12.6, 0) * CFrame.Angles(0, math.pi / 4, 0), accentColor, Enum.Material.Neon)
			crown.CanCollide = false
			addLight(crown, accentColor, 14, 0.55)
		end
		local boardPart = part(m, "BoardScreen", Vector3.new(9.2, 9.6, 0.6), cf * CFrame.new(0, 6.4, 0), Color3.fromRGB(22, 18, 38), Enum.Material.SmoothPlastic)
		part(m, "TopArch", Vector3.new(11.8, 1.15, 1.8), cf * CFrame.new(0, 11.6, 0), dark, Enum.Material.Slate)
		part(m, "TopCrownRoof", Vector3.new(8.2, 0.9, 2.0), cf * CFrame.new(0, 12.5, 0), deepStone, Enum.Material.Cobblestone)

		local sgui = Instance.new("SurfaceGui")
		sgui.Name = "BoardGui"
		sgui.Face = Enum.NormalId.Front
		sgui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sgui.PixelsPerStud = 48
		sgui.LightInfluence = 0
		sgui.Brightness = 1.18
		sgui.Parent = boardPart

		local bg = Instance.new("Frame")
		bg.Name, bg.Size, bg.BackgroundColor3, bg.BorderSizePixel = "Container", UDim2.fromScale(1, 1), Color3.fromRGB(24, 20, 44), 0
		bg.Parent = sgui
		local st = Instance.new("UIStroke")
		st.Color, st.Thickness = accentColor, 4
		st.Parent = bg

		local hdr = Instance.new("TextLabel")
		hdr.Name, hdr.Size, hdr.Position = "Header", UDim2.new(1, -20, 0, 52), UDim2.fromOffset(10, 8)
		hdr.BackgroundTransparency, hdr.Font, hdr.TextScaled, hdr.TextColor3, hdr.Text = 1, Enum.Font.FredokaOne, true, accentColor, titleText
		hdr.Parent = bg

		local sub = Instance.new("TextLabel")
		sub.Name, sub.Size, sub.Position = "Subheader", UDim2.new(1, -20, 0, 26), UDim2.fromOffset(10, 58)
		sub.BackgroundTransparency, sub.Font, sub.TextScaled, sub.TextColor3, sub.Text = 1, Enum.Font.GothamBold, true, ivory, subtitleText
		sub.Parent = bg

		local rowsFolder = Instance.new("Frame")
		rowsFolder.Name, rowsFolder.BackgroundTransparency = "Rows", 1
		rowsFolder.Position, rowsFolder.Size = UDim2.fromOffset(14, 92), UDim2.new(1, -28, 1, -104)
		rowsFolder.Parent = bg
		local layout = Instance.new("UIListLayout")
		layout.Padding, layout.SortOrder = UDim.new(0, 6), Enum.SortOrder.LayoutOrder
		layout.Parent = rowsFolder

		local rankColors = { [1] = Color3.fromRGB(255, 215, 75), [2] = Color3.fromRGB(210, 220, 235), [3] = Color3.fromRGB(225, 150, 95) }
		for i = 1, 8 do
			local row = Instance.new("Frame")
			row.Name, row.LayoutOrder = "Row" .. i, i
			row.Size, row.BackgroundColor3, row.BorderSizePixel = UDim2.new(1, 0, 0, 38), i <= 3 and Color3.fromRGB(44, 36, 78) or Color3.fromRGB(34, 28, 60), 0
			row.Parent = rowsFolder
			cornerRound(row, 8)

			local rk = Instance.new("TextLabel")
			rk.Name, rk.Size, rk.Position, rk.BackgroundTransparency = "Rank", UDim2.fromOffset(48, 38), UDim2.fromOffset(6, 0), 1
			rk.Font, rk.TextSize, rk.TextColor3, rk.Text = Enum.Font.FredokaOne, 22, rankColors[i] or Color3.fromRGB(165, 160, 190), "#" .. i
			rk.Parent = row

			local nm = Instance.new("TextLabel")
			nm.Name, nm.Size, nm.Position, nm.BackgroundTransparency = "PlayerName", UDim2.new(1, -180, 1, 0), UDim2.fromOffset(58, 0), 1
			nm.Font, nm.TextSize, nm.TextXAlignment, nm.TextTruncate = Enum.Font.GothamBold, 20, Enum.TextXAlignment.Left, Enum.TextTruncate.AtEnd
			nm.TextColor3, nm.Text = i <= 3 and ivory or Color3.fromRGB(220, 215, 235), "Aguardando..."
			nm.Parent = row

			local val = Instance.new("TextLabel")
			val.Name, val.AnchorPoint, val.Size, val.Position = "Value", Vector2.new(1, 0), UDim2.fromOffset(115, 38), UDim2.new(1, -10, 0, 0)
			val.BackgroundTransparency, val.Font, val.TextSize, val.TextXAlignment = 1, Enum.Font.FredokaOne, 21, Enum.TextXAlignment.Right
			val.TextColor3, val.Text = accentColor, "-"
			val.Parent = row
		end
		m.Parent = boardsFolder
		return m
	end

	buildLeaderboardMonument("LevelBoard", "🏆 TOP NÍVEL", "HERÓIS MAIS EXPERIENTES", Color3.fromRGB(255, 210, 85), origin + Vector3.new(-24, 0.5, 3), origin + Vector3.new(0, 0.5, 22))
	buildLeaderboardMonument("ShardsBoard", "◆ TOP DREAM SHARDS", "CAÇADORES DE FRAGMENTOS", pureMint, origin + Vector3.new(24, 0.5, 3), origin + Vector3.new(0, 0.5, 22))

	-- ============================== 9. PLACA DE PRÓXIMO UPDATE (PRÓXIMO AO SPAWN!) ==============================
	local updateModel = Instance.new("Model")
	updateModel.Name = "NextUpdateBoard"
	local uPos = origin + Vector3.new(18, 0.5, 22)
	local uCF = CFrame.lookAt(uPos, origin + Vector3.new(-2, 0.5, 28))
	part(updateModel, "UpdateStep", Vector3.new(12.8, 0.7, 4.4), uCF * CFrame.new(0, 0.35, 0), dark, Enum.Material.Cobblestone)
	part(updateModel, "UpdateBase", Vector3.new(11.8, 0.9, 3.6), uCF * CFrame.new(0, 1.05, 0), deepStone, Enum.Material.Slate)
	part(updateModel, "UpdateGoldTrim", Vector3.new(11.4, 0.3, 3.3), uCF * CFrame.new(0, 1.62, 0), gold, Enum.Material.Metal)
	for _, s in { -1, 1 } do
		part(updateModel, "UpdatePillar", Vector3.new(1.25, 9.6, 1.45), uCF * CFrame.new(s * 5.65, 6.4, 0), deepStone, Enum.Material.Slate)
		part(updateModel, "UpdatePillarBand", Vector3.new(1.5, 0.35, 1.7), uCF * CFrame.new(s * 5.65, 2.8, 0), gold, Enum.Material.Metal)
		part(updateModel, "UpdatePillarTop", Vector3.new(1.5, 0.4, 1.7), uCF * CFrame.new(s * 5.65, 10.9, 0), gold, Enum.Material.Metal)
		local sconce = part(animatedFolder, "UpdateSconceCrystal", Vector3.new(0.95, 1.65, 0.95),
			uCF * CFrame.new(s * 5.65, 12.1, 0) * CFrame.Angles(0, math.pi / 4, 0), s == -1 and pureMint or amethyst, Enum.Material.Neon)
		sconce:SetAttribute("BaseY", sconce.Position.Y)
		sconce:SetAttribute("Phase", s * 1.2)
		sconce.CanCollide = false
		addLight(sconce, sconce.Color, 14, 0.6)
	end
	part(updateModel, "UpdateRoofLower", Vector3.new(13.2, 0.95, 2.3), uCF * CFrame.new(0, 11.4, 0), dark, Enum.Material.Cobblestone)
	part(updateModel, "UpdateRoofUpper", Vector3.new(9.6, 1.15, 2.1), uCF * CFrame.new(0, 12.4, 0), deepStone, Enum.Material.Slate)
	local roofJewel = part(updateModel, "UpdateRoofJewel", Vector3.new(1.6, 1.6, 2.3), uCF * CFrame.new(0, 12.7, 0) * CFrame.Angles(0, 0, math.pi / 4), amethyst, Enum.Material.Neon)
	roofJewel.CanCollide = false
	addLight(roofJewel, amethyst, 16, 0.65)
	addMoteEmitter(roofJewel, amethyst, 8, NumberRange.new(1.4, 2.2), NumberRange.new(1.0, 2.0),
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.28), NumberSequenceKeypoint.new(1, 0) }), Vector2.new(45, 45))

	local uScreen = part(updateModel, "UpdateScreen", Vector3.new(10.2, 8.6, 0.65), uCF * CFrame.new(0, 6.3, 0), Color3.fromRGB(20, 16, 36), Enum.Material.SmoothPlastic)
	local uPrompt = Instance.new("ProximityPrompt")
	uPrompt.Name = "UpdateBoardPrompt"
	uPrompt.ActionText = "Abrir Detalhes do Update"
	uPrompt.ObjectText = "🔮 Quadro de Próximo Update"
	uPrompt.KeyboardKeyCode = Enum.KeyCode.E
	uPrompt.HoldDuration = 0
	uPrompt.MaxActivationDistance = 14
	uPrompt.RequiresLineOfSight = false
	uPrompt.Parent = uScreen

	local uGui = Instance.new("SurfaceGui")
	uGui.Name = "UpdateGui"
	uGui.Face = Enum.NormalId.Front
	uGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	uGui.PixelsPerStud = 52
	uGui.LightInfluence = 0
	uGui.Brightness = 1.16
	uGui.Parent = uScreen

	local uBg = Instance.new("Frame")
	uBg.Name, uBg.Size, uBg.BackgroundColor3, uBg.BorderSizePixel = "Container", UDim2.fromScale(1, 1), Color3.fromRGB(22, 18, 42), 0
	uBg.Parent = uGui
	local uStroke = Instance.new("UIStroke")
	uStroke.Color, uStroke.Thickness = amethyst, 5
	uStroke.Parent = uBg

	local uBanner = Instance.new("Frame")
	uBanner.Size, uBanner.Position, uBanner.BackgroundColor3, uBanner.BorderSizePixel = UDim2.new(1, -16, 0.175, 0), UDim2.fromOffset(8, 8), Color3.fromRGB(48, 30, 82), 0
	uBanner.Parent = uBg
	cornerRound(uBanner, 10)
	scaleLabel(uBanner, "Title", "🔮 PRÓXIMO UPDATE • EM BREVE", UDim2.fromScale(0.03, 0.06), UDim2.fromScale(0.94, 0.56), warmAmber, Enum.Font.FredokaOne)
	scaleLabel(uBanner, "Subtitle", "NOVOS CAPÍTULOS, CHEFES & RECOMPENSAS", UDim2.fromScale(0.05, 0.62), UDim2.fromScale(0.90, 0.34), pureMint, Enum.Font.GothamBold)

	local uList = Instance.new("Frame")
	uList.BackgroundTransparency, uList.Position, uList.Size = 1, UDim2.fromScale(0.03, 0.215), UDim2.fromScale(0.94, 0.685)
	uList.Parent = uBg
	local uLayout = Instance.new("UIListLayout")
	uLayout.Padding, uLayout.SortOrder = UDim.new(0.025, 0), Enum.SortOrder.LayoutOrder
	uLayout.Parent = uList

	local updatesData = {
		{ Title = "⛰️ MINAS DE CRISTAL PROFUNDO", Desc = "Novo bioma, Boss Colosso de Cristal & 2º Núcleo Vital!", Tag = "EM BREVE", Color = pureMint },
		{ Title = "🏛️ VEIAS DO TITÃ ANCESTRAL", Desc = "Masmorra das Ruínas Antigas, Guardião & relíquias", Tag = "CAP. III", Color = Color3.fromRGB(205, 145, 255) },
		{ Title = "✨ NOVAS AURAS, ASAS & CLASSES", Desc = "Mais cosméticos épicos, ajustes de combate e conquistas", Tag = "EXTRA", Color = warmAmber },
		{ Title = "🌊 ARQUIPÉLAGO DOS TITÃS", Desc = "Novo Mapa 2 oceânico em produção — prepare a equipe!", Tag = "MAPA 2", Color = Color3.fromRGB(110, 210, 255) },
	}
	for idx, item in updatesData do
		local card = Instance.new("Frame")
		card.Name, card.LayoutOrder = "UpdateCard" .. idx, idx
		card.Size, card.BackgroundColor3, card.BorderSizePixel = UDim2.fromScale(1, 0.23), Color3.fromRGB(34, 28, 62), 0
		card.Parent = uList
		cornerRound(card, 9)
		local cs = Instance.new("UIStroke")
		cs.Color, cs.Thickness, cs.Transparency = item.Color, 2.2, 0.25
		cs.Parent = card

		local badge = Instance.new("TextLabel")
		badge.AnchorPoint, badge.Position, badge.Size = Vector2.new(1, 0), UDim2.fromScale(0.975, 0.12), UDim2.fromScale(0.20, 0.36)
		badge.BackgroundColor3, badge.Font, badge.TextScaled, badge.TextColor3, badge.Text = item.Color:Lerp(dark, 0.45), Enum.Font.FredokaOne, true, ivory, item.Tag
		badge.Parent = card
		cornerRound(badge, 6)

		local ct = scaleLabel(card, "CardTitle", item.Title, UDim2.fromScale(0.03, 0.08), UDim2.fromScale(0.73, 0.42), item.Color, Enum.Font.FredokaOne)
		ct.TextXAlignment = Enum.TextXAlignment.Left
		local cd = scaleLabel(card, "CardDesc", item.Desc, UDim2.fromScale(0.03, 0.50), UDim2.fromScale(0.94, 0.42), Color3.fromRGB(224, 220, 240), Enum.Font.GothamMedium)
		cd.TextXAlignment = Enum.TextXAlignment.Left
	end
	scaleLabel(uBg, "Footer", "💬 Aperte [E] perto da placa para ver detalhes completos!", UDim2.fromScale(0.04, 0.915), UDim2.fromScale(0.92, 0.07), Color3.fromRGB(210, 204, 232), Enum.Font.GothamBold)
	updateModel.Parent = root

	-- ============================== 10. PAVILHÃO DE RECOMPENSA DIÁRIA (GAZEBO DOURADO) ==============================
	local dailyShrine = Instance.new("Model")
	dailyShrine.Name = "DailyRewardShrine"
	local dPos = origin + Vector3.new(-15.5, 0.5, 22.5)
	disk(dailyShrine, "DailyBase", dPos + Vector3.new(0, 0.42, 0), 4.3, 0.72, dark, Enum.Material.Cobblestone)
	disk(dailyShrine, "DailyGoldTrim", dPos + Vector3.new(0, 0.85, 0), 3.7, 0.22, deepStone, Enum.Material.Granite)
	ring(dailyShrine, "DailyRing", dPos + Vector3.new(0, 0.92, 0), 3.9, 0.26, Color3.fromRGB(255, 215, 95), Enum.Material.Neon, 28)
	disk(dailyShrine, "DailyAltarPedestal", dPos + Vector3.new(0, 1.25, 0), 1.4, 0.65, gold, Enum.Material.Metal)
	for pIdx = 1, 4 do
		local pa = pIdx * math.pi / 2 + math.pi / 4
		local pp = dPos + Vector3.new(math.cos(pa) * 3.15, 0, math.sin(pa) * 3.15)
		part(dailyShrine, "GazeboPillar", Vector3.new(0.65, 5.8, 0.65), CFrame.new(pp + Vector3.new(0, 3.8, 0)), deepStone, Enum.Material.Slate)
		part(dailyShrine, "GazeboCap", Vector3.new(0.95, 0.35, 0.95), CFrame.new(pp + Vector3.new(0, 6.75, 0)), gold, Enum.Material.Metal)
	end
	disk(dailyShrine, "GazeboRoof", dPos + Vector3.new(0, 7.15, 0), 4.1, 0.5, dark, Enum.Material.Slate)
	disk(dailyShrine, "GazeboRoofGold", dPos + Vector3.new(0, 7.52, 0), 2.5, 0.35, gold, Enum.Material.Metal)

	local dCrystal = part(dailyShrine, "RewardCrystal", Vector3.new(1.5, 3.1, 1.5),
		CFrame.new(dPos + Vector3.new(0, 3.95, 0)) * CFrame.Angles(0, math.pi / 4, math.rad(8)),
		Color3.fromRGB(255, 212, 82), Enum.Material.Neon)
	dCrystal.CanCollide = false
	dCrystal:SetAttribute("BasePos", dCrystal.Position)
	addLight(dCrystal, Color3.fromRGB(255, 210, 85), 18, 0.85)
	addMoteEmitter(dCrystal, Color3.fromRGB(255, 220, 105), 10, NumberRange.new(1.4, 2.2), NumberRange.new(1.2, 2.4),
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) }), Vector2.new(40, 40))

	local dPrompt = Instance.new("ProximityPrompt")
	dPrompt.Name = "DailyPrompt"
	dPrompt.ActionText = "Resgatar +35 Dream Shards"
	dPrompt.ObjectText = "🎁 Recompensa Diária"
	dPrompt.KeyboardKeyCode = Enum.KeyCode.E
	dPrompt.HoldDuration = 0.35
	dPrompt.MaxActivationDistance = 12
	dPrompt.RequiresLineOfSight = false
	dPrompt.Parent = dCrystal

	local dSign = part(dailyShrine, "DailySign", Vector3.one, CFrame.new(dPos + Vector3.new(0, 9.4, 0)), dark)
	dSign.Transparency, dSign.CanCollide, dSign.CanQuery = 1, false, false
	local dGui = Instance.new("BillboardGui")
	dGui.Name, dGui.Size, dGui.MaxDistance, dGui.AlwaysOnTop = "DailyBillboard", UDim2.new(7.6, 0, 2.4, 0), 65, false
	dGui.Parent = dSign
	local dBack = Instance.new("Frame")
	dBack.Name, dBack.Size, dBack.BackgroundColor3, dBack.BackgroundTransparency, dBack.ZIndex = "Backdrop", UDim2.fromScale(1, 1), Color3.fromRGB(20, 16, 38), 0.22, 0
	dBack.BorderSizePixel = 0
	dBack.Parent = dGui
	cornerRound(dBack, 12)
	local dStr = Instance.new("UIStroke")
	dStr.Color, dStr.Thickness, dStr.Transparency = warmAmber, 2, 0.25
	dStr.Parent = dBack
	scaleLabel(dGui, "Title", "🎁 BÔNUS DIÁRIO", UDim2.fromScale(0.04, 0.06), UDim2.fromScale(0.92, 0.48), Color3.fromRGB(255, 215, 90), Enum.Font.FredokaOne).ZIndex = 2
	scaleLabel(dGui, "Subtitle", "+35 DREAM SHARDS (2x COM PASSE)", UDim2.fromScale(0.04, 0.56), UDim2.fromScale(0.92, 0.36), pureMint, Enum.Font.FredokaOne).ZIndex = 2
	dailyShrine.Parent = root

	root.Parent = workspace
	return root
end

return B

