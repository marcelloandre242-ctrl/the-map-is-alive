--!nonstrict
-- ClassOutfits: visual "Bacon" de cada classe (só dentro do jogo; o avatar da conta não é tocado).
-- Base: HumanoidDescription com o cabelo "Pal Hair" (asset 63690008, "Cabelo de Parceiro", criador Roblox,
-- verificado com MarketplaceService:GetProductInfo) + cores do corpo. Roupas/armaduras: peças nativas criadas por
-- código, presas às partes do R15 por Weld (C0 fixo) => acompanham as animações; Massless, sem colisão, sem
-- consulta e sem toque => não mudam a hitbox nem a física. Usado pelo servidor (personagens e prévias da UI).
-- Medidas de referência (R15 blocky escala 1): UpperTorso 1.94x1.70x1.0, LowerTorso 1.99x0.40x1.0,
-- UpperArm 1.0x1.24x1.0, LowerArm 1.0x1.12x1.0, UpperLeg 0.99x1.36x0.97, LowerLeg 0.99x1.30x0.97, Head 1.16.
-- Eixos locais: +X direita, +Y cima, -Z frente.
local Visuals = require(script.Parent.ItemVisuals)
local M = {}
M.HairAssetId = 63690008
M.FaceAssetId = 144075659 -- "Sorriso" (Smile), Face, criador Roblox (verificado com GetProductInfo)
-- A cabeça padrão atual é dinâmica (rosto neutro na textura) e ignora Face. Para o sorriso clássico do Bacon,
-- a textura da cabeça é limpa e recebe o decal da imagem do Smile (144080495 "IMG_Plainsmile3", criador Roblox).
M.FaceImageId = 144080495
M.Skin = Color3.fromRGB(234, 184, 146)

local R = math.rad
local C3 = Color3.fromRGB
local V = Vector3.new
local CF = CFrame.new
local A = CFrame.Angles
local MAT = Enum.Material

-- peça: p = parte do corpo, k = Block|Ellipsoid|Cyl|Ball|Wedge, s = tamanho, o = offset, c = cor, m = material,
-- rel = índice (na lista) de outra peça usada como base (montagens: escudo, aljava, cajado), glow = luz/partículas
local function P(p, k, s, o, c, m, extra)
	local t = { p = p, k = k, s = s, o = o, c = c, m = m or MAT.SmoothPlastic }
	if extra then
		for key, v in extra do t[key] = v end
	end
	return t
end

-- Diretriz 9.0: modelo multi-peça do Blender (ItemVisuals/Visuals3D). o = CFrame do ponto de fixação no espaço da
-- parte do corpo. fallback = peça antiga usada só se o modelo novo faltar.
local function VIS(p, visual, o, fallback)
	return { p = p, k = "Visual", visual = visual, o = o, fallback = fallback, c = Color3.new(1, 1, 1), m = MAT.SmoothPlastic }
end

local function both(list, fn)
	for _, side in { "Left", "Right" } do
		for _, pc in fn(side, side == "Right" and 1 or -1) do table.insert(list, pc) end
	end
end

local function add(list, pc): number
	table.insert(list, pc)
	return #list
end

-- peça 3D real (MeshPart em ReplicatedStorage.Assets3D, gerada no Studio). s = tamanho final em studs.
-- fb = asset alternativo se o principal não existir. helm = some quando o jogador esconde o capacete.
local function MESH(p, asset, s, o, extra)
	local t = { p = p, k = "Mesh", asset = asset, s = s, o = o, c = Color3.new(1, 1, 1), m = MAT.SmoothPlastic }
	if extra then
		for key, v in extra do t[key] = v end
	end
	return t
end

----------------------------------------------------------------------------- GUARDIAN (azul e prata)
local function guardian()
	local SILVER, SILVER_D, BLUE, BLUE_L, GOLD, LEATHER = C3(178, 186, 200), C3(118, 126, 142), C3(22, 46, 112), C3(38, 82, 175), C3(205, 160, 60), C3(80, 50, 32)
	local L = {}
	-- Diretiva 7.0: capacete, peitoral (com ombreiras) e escudo são malhas 3D reais (Assets3D)
	-- 2026-11-09: elmo envolve a cabeça inteira (antes o rosto vazava pela lateral do visor)
	add(L, MESH("Head", "GuardianHelmetClosed", V(1.86, 1.66, 1.8), CF(0, 0.2, 0.08), { helm = true, fb = "GuardianHelmet" }))
	add(L, MESH("UpperTorso", "GuardianChest", V(3.55, 2.3, 1.95), CF(0, 0.05, 0.05)))
	-- capa curta com fechos dourados
	local gcape = add(L, P("UpperTorso", "Block", V(1.74, 1.95, 0.08), CF(0, -0.13, 0.6) * A(R(-6), 0, 0), BLUE_L, MAT.Fabric))
	add(L, P("UpperTorso", "Block", V(1.74, 0.12, 0.1), CF(0, -0.92, 0), GOLD, MAT.Fabric, { rel = gcape }))
	add(L, P("UpperTorso", "Ball", V(0.24, 0.24, 0.24), CF(0.72, 0.74, 0.54), GOLD, MAT.Metal))
	add(L, P("UpperTorso", "Ball", V(0.24, 0.24, 0.24), CF(-0.72, 0.74, 0.54), GOLD, MAT.Metal))
	-- cinto
	add(L, P("LowerTorso", "Block", V(2.06, 0.3, 1.1), CF(0, 0, 0), LEATHER, MAT.Leather))
	add(L, P("LowerTorso", "Block", V(0.42, 0.26, 0.08), CF(0, 0, -0.58), GOLD, MAT.Metal))
	both(L, function(side, sx)
		return {
			-- braçal (as ombreiras vêm no peitoral 3D)
			P(side .. "UpperArm", "Block", V(1.06, 0.5, 1.06), CF(0, -0.25, 0), SILVER_D, MAT.Metal),
			-- manoplas
			P(side .. "LowerArm", "Block", V(1.12, 0.72, 1.12), CF(0, -0.18, 0), SILVER, MAT.Metal),
			P(side .. "LowerArm", "Block", V(1.18, 0.14, 1.18), CF(0, 0.16, 0), GOLD, MAT.Metal),
			-- coxote, joelheira e greva
			P(side .. "UpperLeg", "Block", V(0.95, 0.6, 0.14), CF(0, 0.32, -0.56) * A(R(5), 0, 0), SILVER, MAT.Metal),
			P(side .. "LowerLeg", "Block", V(1.08, 0.8, 1.08), CF(0, -0.25, 0), SILVER_D, MAT.Metal),
			P(side .. "LowerLeg", "Block", V(1.04, 0.14, 1.04), CF(0, 0.2, 0), GOLD, MAT.Metal),
		}
	end)
	-- escudo 3D no antebraço esquerdo, face para fora (-X)
	add(L, VIS("LeftLowerArm", "GuardianShield", CF(-0.62, -0.05, 0) * A(0, R(90), 0),
		MESH("LeftLowerArm", "GuardianShield", V(1.7, 1.9, 0.3), CF(-0.68, -0.05, 0) * A(0, R(90), 0))))
	return {
		torso = BLUE, arms = BLUE, legs = C3(88, 92, 108),
		hand = SILVER, handMat = MAT.Metal, foot = C3(70, 75, 92),
		pieces = L,
	}
end

----------------------------------------------------------------------------- RANGER (verde e couro)
local function ranger()
	local GREEN, GREEN_D, LEATHER, LEATHER_D, LEATHER_L, BRASS = C3(46, 104, 48), C3(28, 70, 36), C3(104, 62, 32), C3(58, 36, 22), C3(132, 88, 48), C3(190, 145, 60)
	local L = {}
	-- Diretiva 7.0: robe de arqueiro = capa curta com capuz caído (3D) + túnica-saia em abas (3D) + aljava 3D
	add(L, MESH("UpperTorso", "RangerCapelet", V(3.1, 1.9, 2.1), CF(0, 0.38, 0.1)))
	-- 2026-11-09: saia justa ao quadril e na cor da classe (antes larga demais e branca)
	add(L, MESH("LowerTorso", "RangerSkirt", V(2.22, 1.7, 1.3), CF(0, -0.6, 0), { tint = GREEN_D }))
	-- túnica com amarração de couro (abaixo da capa)
	for _, y in { -0.2, -0.45 } do
		add(L, P("UpperTorso", "Block", V(1.98, 0.1, 1.04), CF(0, y, 0), LEATHER_D, MAT.Leather))
	end
	-- tira da aljava cruzando o peito
	add(L, P("UpperTorso", "Block", V(0.22, 2.1, 1.1), CF(0, -0.1, 0) * A(0, 0, R(38)), LEATHER_D, MAT.Leather))
	-- aljava 3D nas costas, inclinada (flechas para cima/direita)
	add(L, MESH("UpperTorso", "RangerQuiver", V(0.72, 2.25, 0.74), CF(0.42, 0.05, 0.78) * A(0, 0, R(-24))))
	-- ombreira de couro só à esquerda (silhueta assimétrica de arqueiro)
	add(L, P("LeftUpperArm", "Ellipsoid", V(1.26, 0.7, 1.22), CF(-0.1, 0.48, 0), LEATHER, MAT.Leather))
	add(L, P("LeftUpperArm", "Ellipsoid", V(1.0, 0.5, 1.0), CF(-0.14, 0.64, 0), LEATHER_L, MAT.Leather))
	-- faca na coxa direita
	add(L, P("RightUpperLeg", "Block", V(1.03, 0.14, 1.01), CF(0, 0.12, 0), LEATHER_D, MAT.Leather))
	add(L, P("RightUpperLeg", "Block", V(0.18, 0.62, 0.24), CF(0.56, -0.02, 0), LEATHER, MAT.Leather))
	both(L, function(side)
		return {
			-- braçadeiras de arqueiro
			P(side .. "LowerArm", "Block", V(1.1, 0.7, 1.1), CF(0, -0.15, 0), LEATHER, MAT.Leather),
			P(side .. "LowerArm", "Block", V(1.12, 0.08, 1.12), CF(0, -0.02, 0), LEATHER_D, MAT.Leather),
			-- botas de explorador com cano dobrado
			P(side .. "LowerLeg", "Block", V(1.08, 0.95, 1.08), CF(0, -0.18, 0), LEATHER, MAT.Leather),
			P(side .. "LowerLeg", "Block", V(1.14, 0.2, 1.14), CF(0, 0.32, 0), LEATHER_L, MAT.Leather),
		}
	end)
	return {
		torso = GREEN, arms = GREEN, legs = C3(96, 76, 56),
		hand = C3(86, 56, 36), handMat = MAT.Leather, foot = C3(90, 58, 36),
		pieces = L,
	}
end

----------------------------------------------------------------------------- ENGINEER (cobre, marrom e laranja)
local function engineer()
	local ORANGE, COPPER, COPPER_D, LEATHER, LEATHER_D, STEEL, DARK = C3(205, 88, 26), C3(168, 92, 44), C3(116, 60, 30), C3(92, 56, 32), C3(52, 34, 22), C3(132, 136, 146), C3(50, 50, 58)
	local L = {}
	-- óculos de inventor na testa (lentes de cobre com vidro brilhante)
	for _, sx in { -1, 1 } do
		add(L, P("Head", "Cyl", V(0.22, 0.48, 0.48), CF(sx * 0.27, 0.34, -0.64) * A(R(-14), R(90), 0), COPPER, MAT.Metal))
		add(L, P("Head", "Cyl", V(0.24, 0.34, 0.34), CF(sx * 0.27, 0.34, -0.66) * A(R(-14), R(90), 0), C3(255, 96, 60), MAT.Neon))
		add(L, P("Head", "Block", V(0.14, 0.2, 0.5), CF(sx * 0.62, 0.3, -0.36), LEATHER_D, MAT.Leather))
	end
	add(L, P("Head", "Block", V(0.16, 0.1, 0.1), CF(0, 0.36, -0.69), COPPER, MAT.Metal))
	-- colete mecânico aberto + placa de cobre com rebites + manômetro
	add(L, P("UpperTorso", "Block", V(2.04, 1.42, 1.1), CF(0, -0.08, 0), LEATHER, MAT.Leather))
	add(L, P("UpperTorso", "Block", V(0.5, 1.1, 0.04), CF(0, 0.05, -0.56), ORANGE, MAT.Fabric))
	for _, sx in { -1, 1 } do
		add(L, P("UpperTorso", "Block", V(0.1, 1.38, 0.06), CF(sx * 0.3, -0.08, -0.57), LEATHER_D, MAT.Leather))
	end
	add(L, P("UpperTorso", "Block", V(0.6, 0.46, 0.1), CF(0.52, 0.25, -0.6), COPPER, MAT.Metal))
	add(L, P("UpperTorso", "Ball", V(0.1, 0.1, 0.1), CF(0.3, 0.42, -0.66), DARK, MAT.Metal))
	add(L, P("UpperTorso", "Ball", V(0.1, 0.1, 0.1), CF(0.74, 0.08, -0.66), DARK, MAT.Metal))
	add(L, P("UpperTorso", "Cyl", V(0.08, 0.32, 0.32), CF(-0.52, 0.3, -0.6) * A(0, R(90), 0), COPPER, MAT.Metal))
	add(L, P("UpperTorso", "Cyl", V(0.09, 0.22, 0.22), CF(-0.52, 0.3, -0.62) * A(0, R(90), 0), C3(160, 230, 225), MAT.Glass))
	-- alças + mochila tecnológica com tanques, luz e escape
	for _, sx in { -1, 1 } do
		add(L, P("UpperTorso", "Block", V(0.22, 1.5, 1.14), CF(sx * 0.52, 0.05, 0), LEATHER_D, MAT.Leather))
	end
	-- Diretiva 7.0: mochila tecnológica 3D (tanques de cobre, manômetros, canos)
	add(L, MESH("UpperTorso", "EngineerBackpack", V(1.6, 1.8, 0.95), CF(0, 0.05, 0.96) * A(0, math.pi, 0)))
	-- cinto de ferramentas com bolsas e chave inglesa
	add(L, P("LowerTorso", "Block", V(2.08, 0.32, 1.12), CF(0, 0, 0), C3(95, 62, 36), MAT.Leather))
	add(L, P("LowerTorso", "Block", V(0.3, 0.24, 0.06), CF(0, 0, -0.58), STEEL, MAT.Metal))
	for _, sx in { -1, 1 } do
		add(L, P("LowerTorso", "Block", V(0.42, 0.42, 0.3), CF(sx * 0.72, -0.12, -0.48), LEATHER, MAT.Leather))
	end
	add(L, P("LowerTorso", "Block", V(0.12, 0.72, 0.07), CF(1.07, -0.36, -0.12), STEEL, MAT.Metal))
	add(L, P("LowerTorso", "Block", V(0.32, 0.14, 0.07), CF(1.07, -0.72, -0.12), STEEL, MAT.Metal))
	both(L, function(side, sx)
		return {
			-- ombreiras mecânicas arredondadas (meio-cilindro de cobre sobre placa escura) com parafuso
			P(side .. "UpperArm", "Cyl", V(1.16, 1.06, 1.06), CF(sx * 0.08, 0.38, 0) * A(0, R(90), 0), COPPER, MAT.Metal),
			P(side .. "UpperArm", "Cyl", V(1.22, 0.7, 0.7), CF(sx * 0.12, 0.52, 0) * A(0, R(90), 0), COPPER_D, MAT.Metal),
			P(side .. "UpperArm", "Ball", V(0.2, 0.2, 0.2), CF(sx * 0.58, 0.5, -0.5), DARK, MAT.Metal),
			P(side .. "UpperArm", "Ball", V(0.2, 0.2, 0.2), CF(sx * 0.58, 0.5, 0.5), DARK, MAT.Metal),
			-- luvas
			P(side .. "LowerArm", "Block", V(1.1, 0.44, 1.1), CF(0, -0.34, 0), LEATHER_D, MAT.Leather),
			-- botas de trabalho e joelheiras
			P(side .. "LowerLeg", "Block", V(1.08, 0.8, 1.1), CF(0, -0.25, 0), C3(72, 46, 30), MAT.Leather),
			P(side .. "LowerLeg", "Block", V(0.76, 0.46, 0.18), CF(0, 0.45, -0.52), COPPER, MAT.Metal),
		}
	end)
	return {
		torso = ORANGE, arms = ORANGE, legs = C3(92, 64, 42),
		hand = C3(58, 52, 50), handMat = MAT.Leather, foot = C3(62, 40, 28),
		pieces = L,
	}
end

----------------------------------------------------------------------------- DRUID (esmeralda e turquesa)
local function druid()
	local EMERALD, EMERALD_D, TURQ, LEAF, LEAF_D, WOOD = C3(16, 106, 72), C3(12, 62, 44), C3(40, 190, 175), C3(78, 160, 62), C3(44, 118, 50), C3(96, 62, 36)
	local CRYSTAL = C3(70, 235, 215)
	local L = {}
	-- Diretiva 7.0: robe místico longo (3D, até os tornozelos) + manto de folhas (3D) + cajado 3D nas costas.
	-- Completamente diferente do Ranger (que usa capa curta e túnica em abas).
	add(L, P("UpperTorso", "Block", V(2.02, 1.62, 1.08), CF(0, -0.04, 0), EMERALD, MAT.Fabric))
	add(L, P("UpperTorso", "Block", V(0.24, 1.6, 0.04), CF(0, -0.05, -0.56), TURQ, MAT.Fabric))
	add(L, MESH("UpperTorso", "DruidMantle", V(3.4, 1.7, 2.2), CF(0, 0.55, 0.05)))
	-- 2026-11-09: robe longo na cor da classe (antes branco destoando do verde) e menos aberto no quadril
	add(L, MESH("LowerTorso", "DruidSkirt", V(2.45, 3.0, 1.7), CF(0, -1.3, 0), { tint = EMERALD_D }))
	-- manto nas costas com barra turquesa
	local cape = add(L, P("UpperTorso", "Block", V(1.8, 2.5, 0.08), CF(0, -0.4, 0.62) * A(R(-7), 0, 0), EMERALD_D, MAT.Fabric))
	add(L, P("UpperTorso", "Block", V(1.8, 0.14, 0.1), CF(0, -1.2, 0), TURQ, MAT.Fabric, { rel = cape }))
	-- cajado 3D nas costas (o equipado é a arma)
	-- (2026-11-09) BackWeapon: some quando a arma está equipada na mão — nunca dois cajados ao mesmo tempo
	local backStaff = VIS("UpperTorso", "DruidStaff", CF(0, 0.2, 0.86) * A(0, 0, R(-28)) * CF(0, -0.67, 0),
		MESH("UpperTorso", "DruidStaff", V(1.0, 5.0, 1.0), CF(0, 0.2, 0.86) * A(0, 0, R(-28)), { glow = true, glowColor = CRYSTAL, back = true }))
	backStaff.back = true
	add(L, backStaff)
	-- cinto de cipó com fivela de cristal
	add(L, P("LowerTorso", "Block", V(2.06, 0.26, 1.1), CF(0, 0, 0), C3(96, 70, 40), MAT.Wood))
	add(L, P("LowerTorso", "Block", V(0.22, 0.22, 0.22), CF(0, 0, -0.58) * A(0, 0, R(45)), CRYSTAL, MAT.Neon))
	-- folha e grampo de cristal no cabelo
	add(L, P("Head", "Ellipsoid", V(0.56, 0.08, 0.32), CF(-0.6, 0.6, -0.1) * A(0, R(20), R(32)), LEAF, MAT.Grass))
	add(L, P("Head", "Block", V(0.12, 0.22, 0.12), CF(-0.64, 0.66, -0.02) * A(0, R(45), R(20)), CRYSTAL, MAT.Neon))
	both(L, function(side, sx)
		return {
			-- cristais nos ombros sobre folhas
			P(side .. "UpperArm", "Ellipsoid", V(1.2, 0.36, 1.16), CF(sx * 0.1, 0.56, 0), LEAF_D, MAT.Grass),
			P(side .. "UpperArm", "Block", V(0.18, 0.38, 0.18), CF(sx * 0.18, 0.84, 0) * A(R(45), 0, R(45)), CRYSTAL, MAT.Neon),
			P(side .. "UpperArm", "Block", V(0.14, 0.26, 0.14), CF(sx * 0.4, 0.78, 0.18) * A(R(30), 0, R(60 * sx)), CRYSTAL, MAT.Neon),
			-- braçadeiras de madeira com cipó
			P(side .. "LowerArm", "Block", V(1.1, 0.5, 1.1), CF(0, -0.2, 0), WOOD, MAT.Wood),
			P(side .. "LowerArm", "Block", V(1.12, 0.08, 1.12), CF(0, -0.02, 0), LEAF_D, MAT.Grass),
			-- (botas removidas: o robe 3D longo cobre as pernas)
		}
	end)
	return {
		torso = EMERALD, arms = EMERALD, legs = C3(26, 78, 56),
		hand = M.Skin, foot = C3(86, 60, 40),
		pieces = L,
	}
end

----------------------------------------------------------------------------- BACON padrão (sem classe)
local function bacon()
	local L = {}
	add(L, P("LowerTorso", "Block", V(2.04, 0.26, 1.08), CF(0, 0, 0), C3(96, 64, 40), MAT.Leather))
	add(L, P("LowerTorso", "Block", V(0.3, 0.2, 0.06), CF(0, 0, -0.56), C3(200, 170, 90), MAT.Metal))
	return {
		torso = C3(210, 178, 122), arms = C3(210, 178, 122), lowerArm = M.Skin, legs = C3(72, 64, 54),
		hand = M.Skin, foot = C3(70, 48, 32),
		pieces = L,
	}
end

local BUILDERS = { Guardian = guardian, Ranger = ranger, Engineer = engineer, Druid = druid, Bacon = bacon }
local cache = {}
local function look(classId: string?)
	local id = (classId and BUILDERS[classId]) and classId or "Bacon"
	if not cache[id] then cache[id] = BUILDERS[id]() end
	return cache[id], id
end

-- Descrição base (cabelo Bacon + cores). Sem roupas/acessórios do avatar da conta.
function M.Description(classId: string?): HumanoidDescription
	local lk = look(classId)
	local d = Instance.new("HumanoidDescription")
	d.HairAccessory = tostring(M.HairAssetId)
	d.Face = M.FaceAssetId
	d.HeadColor = M.Skin
	d.TorsoColor = lk.torso
	d.LeftArmColor = lk.arms
	d.RightArmColor = lk.arms
	d.LeftLegColor = lk.legs
	d.RightLegColor = lk.legs
	return d
end

function M.Strip(character: Model)
	for _, c in character:GetChildren() do
		if (c.Name == "ClassOutfit" or c.Name == "CosmeticExtras") and c:IsA("Model") then c:Destroy() end
	end
end

local AURA_SPECS = {
	AncestralMantle = {
		Rate = 20, Speed = NumberRange.new(1.6, 3.2),
		ColorA = C3(255, 120, 175), ColorB = C3(255, 215, 105),
		Light = C3(255, 150, 195), Ring = nil,
	},
	SolarHaloAura = {
		Rate = 22, Speed = NumberRange.new(1.8, 3.6),
		ColorA = C3(255, 225, 110), ColorB = C3(255, 145, 45),
		Light = C3(255, 205, 85), Ring = C3(255, 210, 95),
	},
	FrostPetalAura = {
		Rate = 22, Speed = NumberRange.new(1.4, 2.8),
		ColorA = C3(95, 245, 205), ColorB = C3(145, 255, 150),
		Light = C3(110, 240, 205), Ring = C3(105, 240, 210),
	},
}

local WING_SPECS = {
	AngelicWings = {
		Core = C3(255, 250, 240), CoreMat = MAT.SmoothPlastic,
		Trim = C3(255, 222, 120), TrimTransp = 0.2,
		Halo = true, HaloColor = C3(255, 225, 115),
		Light = C3(255, 232, 165),
		ParticleA = C3(255, 245, 200), ParticleB = C3(255, 215, 110),
	},
	AbyssalWings = {
		Core = C3(72, 38, 125), CoreMat = MAT.Glass,
		Trim = C3(115, 225, 255), TrimTransp = 0.16,
		Halo = false, HaloColor = nil,
		Light = C3(155, 115, 255),
		ParticleA = C3(165, 115, 255), ParticleB = C3(90, 235, 255),
	},
}

local WING_FEATHERS = {
	{ len = 2.45, h = 0.42, x = 1.65, y = 0.98, z = 0.88, rx = 10, ry = -18, rz = 30, trim = true },
	{ len = 2.15, h = 0.38, x = 1.56, y = 0.54, z = 0.92, rx = 8, ry = -20, rz = 16, trim = true },
	{ len = 1.82, h = 0.34, x = 1.38, y = 0.12, z = 0.94, rx = 6, ry = -22, rz = 2, trim = false },
	{ len = 1.44, h = 0.30, x = 1.16, y = -0.26, z = 0.94, rx = 4, ry = -22, rz = -14, trim = false },
	{ len = 1.02, h = 0.28, x = 0.88, y = -0.56, z = 0.90, rx = 2, ry = -20, rz = -30, trim = false },
}

local function weldDecorative(parentPart: BasePart, offset: CFrame, props: { [string]: any }, container: Instance): Part
	local pt = Instance.new("Part")
	for k, v in props do
		(pt :: any)[k] = v
	end
	pt.Anchored, pt.CanCollide, pt.CanQuery, pt.CanTouch, pt.Massless = false, false, false, false, true
	pt.CFrame = parentPart.CFrame * offset
	pt.Parent = container
	local w = Instance.new("Weld")
	w.Part0, w.Part1, w.C0, w.Parent = parentPart, pt, offset, pt
	return pt
end

local function applyAuraFX(extras: Instance, upper: BasePart, auraId: any)
	local spec = type(auraId) == "string" and AURA_SPECS[auraId] or nil
	if not spec then return false end
	local core = weldDecorative(upper, CF(0, -0.4, 0), {
		Name = "CosmeticAuraCore",
		Size = V(0.2, 0.2, 0.2),
		Transparency = 1,
	}, extras)

	local pe = Instance.new("ParticleEmitter")
	pe.Rate = spec.Rate
	pe.Lifetime = NumberRange.new(1.0, 1.8)
	pe.Speed = spec.Speed
	pe.EmissionDirection = Enum.NormalId.Top
	pe.SpreadAngle = Vector2.new(65, 65)
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.34),
		NumberSequenceKeypoint.new(0.5, 0.50),
		NumberSequenceKeypoint.new(1, 0),
	})
	pe.LightEmission = 1
	pe.Color = ColorSequence.new(spec.ColorA, spec.ColorB)
	pe.Transparency = NumberSequence.new(0.12, 1)
	pe.Parent = core

	local light = Instance.new("PointLight")
	light.Color = spec.Light
	light.Range = 13
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = core

	if spec.Ring then
		weldDecorative(upper, CF(0, -1.55, 0) * A(0, 0, R(90)), {
			Name = "CosmeticAuraRing",
			Shape = Enum.PartType.Cylinder,
			Size = V(0.06, 4.1, 4.1),
			Color = spec.Ring,
			Material = MAT.Neon,
			Transparency = 0.55,
		}, extras)
	end
	return true
end

local function applyWingFX(extras: Instance, upper: BasePart, character: Model, wingId: any)
	local spec = type(wingId) == "string" and WING_SPECS[wingId] or nil
	if not spec then return false end

	local wingHub = weldDecorative(upper, CF(0, 0.35, 0.66), {
		Name = "CosmeticWingHub",
		Size = V(0.4, 0.4, 0.2),
		Color = spec.Trim,
		Material = MAT.Neon,
		Transparency = 0.2,
	}, extras)

	local wLight = Instance.new("PointLight")
	wLight.Color = spec.Light
	wLight.Range = 14
	wLight.Brightness = 1.15
	wLight.Shadows = false
	wLight.Parent = wingHub

	local wPe = Instance.new("ParticleEmitter")
	wPe.Rate = 10
	wPe.Lifetime = NumberRange.new(0.9, 1.6)
	wPe.Speed = NumberRange.new(0.6, 1.5)
	wPe.SpreadAngle = Vector2.new(180, 180)
	wPe.Size = NumberSequence.new(0.24, 0)
	wPe.LightEmission = 1
	wPe.Color = ColorSequence.new(spec.ParticleA, spec.ParticleB)
	wPe.Transparency = NumberSequence.new(0.15, 1)
	wPe.Parent = wingHub

	for _, side in { -1, 1 } do
		-- haste escapular da asa
		weldDecorative(upper, CF(side * 0.56, 0.48, 0.72) * A(0, side * R(-16), side * R(22)), {
			Name = "WingPinion",
			Size = V(0.85, 0.28, 0.18),
			Color = spec.Core,
			Material = spec.CoreMat,
		}, extras)
		for idx, f in WING_FEATHERS do
			local off = CF(side * f.x, f.y, f.z) * A(R(f.rx), side * R(f.ry), side * R(f.rz))
			weldDecorative(upper, off, {
				Name = "WingFeather_" .. tostring(idx),
				Size = V(f.len, f.h, 0.12),
				Color = spec.Core,
				Material = spec.CoreMat,
			}, extras)
			if f.trim then
				local trimOff = off * CF(side * (f.len * 0.16), f.h * 0.38, -0.02)
				weldDecorative(upper, trimOff, {
					Name = "WingTrim_" .. tostring(idx),
					Size = V(f.len * 0.72, 0.11, 0.14),
					Color = spec.Trim,
					Material = MAT.Neon,
					Transparency = spec.TrimTransp,
				}, extras)
			end
		end
	end

	if spec.Halo then
		local head = character:FindFirstChild("Head")
		local anchor = (head and head:IsA("BasePart")) and (head :: BasePart) or upper
		local haloOffset = anchor == upper and (CF(0, 2.85, 0) * A(R(-8), 0, R(90))) or (CF(0, 1.18, 0.05) * A(R(-8), 0, R(90)))
		weldDecorative(anchor, haloOffset, {
			Name = "AngelicHalo",
			Shape = Enum.PartType.Cylinder,
			Size = V(0.08, 1.45, 1.45),
			Color = spec.HaloColor or C3(255, 225, 115),
			Material = MAT.Neon,
			Transparency = 0.25,
		}, extras)
	end
	return true
end

function M.ApplyCosmetics(character: Model)
	for _, c in character:GetChildren() do
		if c.Name == "CosmeticExtras" and c:IsA("Model") then c:Destroy() end
	end
	local outfit = character:FindFirstChild("ClassOutfit")
	if outfit then
		for _, d in outfit:GetDescendants() do
			if d.Name == "CosmeticArmorFX" then d:Destroy() end
		end
	end
	local player = game:GetService("Players"):GetPlayerFromCharacter(character)
	if not player then return end
	local upper = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if not (upper and upper:IsA("BasePart")) then return end
	local extras = Instance.new("Model")
	extras.Name = "CosmeticExtras"
	local hasAny = false
	local equippedTool = character:FindFirstChildOfClass("Tool") ~= nil

	-- 1) FOGO-FÁTUO DE CRISTAL (Companion)
	if player:GetAttribute("Cosmetic_Companion") == "CrystalWisp" then
		hasAny = true
		local orb = Instance.new("Part")
		orb.Name = "CrystalWispOrb"
		orb.Shape = Enum.PartType.Ball
		orb.Size = V(0.76, 0.76, 0.76)
		orb.Color = C3(185, 130, 255)
		orb.Material = MAT.Neon
		orb.Transparency = 0.05
		orb.Anchored, orb.CanCollide, orb.CanQuery, orb.CanTouch, orb.Massless = false, false, false, false, true
		orb.CFrame = upper.CFrame * CF(1.75, 1.45, 0.35)
		orb.Parent = extras
		local w = Instance.new("Weld")
		w.Part0, w.Part1, w.C0, w.Parent = upper, orb, CF(1.75, 1.45, 0.35), orb

		local ring = Instance.new("Part")
		ring.Name = "WispHalo"
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = V(0.08, 1.35, 1.35)
		ring.Color = C3(110, 240, 255)
		ring.Material = MAT.Neon
		ring.Transparency = 0.28
		ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch, ring.Massless = false, false, false, false, true
		ring.CFrame = orb.CFrame * A(R(25), 0, R(90))
		ring.Parent = extras
		local rw = Instance.new("Weld")
		rw.Part0, rw.Part1, rw.C0, rw.Parent = orb, ring, A(R(25), 0, R(90)), ring

		local light = Instance.new("PointLight")
		light.Color = C3(190, 145, 255)
		light.Range = 16
		light.Brightness = 1.6
		light.Shadows = false
		light.Parent = orb

		local pe = Instance.new("ParticleEmitter")
		pe.Rate = 11
		pe.Lifetime = NumberRange.new(0.8, 1.4)
		pe.Speed = NumberRange.new(0.6, 1.4)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Size = NumberSequence.new(0.24, 0)
		pe.LightEmission = 1
		pe.Color = ColorSequence.new(C3(195, 145, 255), C3(95, 240, 255))
		pe.Transparency = NumberSequence.new(0.1, 1)
		pe.Parent = orb
	end

	-- 2) AURAS E ASAS (Aura & Wings)
	if applyAuraFX(extras, upper, player:GetAttribute("Cosmetic_Aura")) then
		hasAny = true
	end
	if applyWingFX(extras, upper, character, player:GetAttribute("Cosmetic_Wings")) then
		hasAny = true
	end

	-- 3) ESCUDO SOLAR NO BRAÇO DO GUARDIÃO & CAJADO MÃE-TERRA NAS COSTAS DO DRUIDA
	local classId = player:GetAttribute("Class")
	if classId == "Guardian" and player:GetAttribute("Cosmetic_Guardian") == "SolarBlade" then
		local lArm = character:FindFirstChild("LeftLowerArm")
		if lArm and lArm:IsA("BasePart") then
			hasAny = true
			local sun = Instance.new("Part")
			sun.Name = "SolarShieldGlow"
			sun.Shape = Enum.PartType.Ball
			sun.Size = V(0.48, 0.48, 0.48)
			sun.Color = C3(255, 205, 75)
			sun.Material = MAT.Neon
			sun.Transparency = 0.12
			sun.Anchored, sun.CanCollide, sun.CanQuery, sun.CanTouch, sun.Massless = false, false, false, false, true
			sun.CFrame = lArm.CFrame * CF(-0.78, -0.05, 0)
			sun.Parent = extras
			local sw = Instance.new("Weld")
			sw.Part0, sw.Part1, sw.C0, sw.Parent = lArm, sun, CF(-0.78, -0.05, 0), sun
			local sl = Instance.new("PointLight")
			sl.Color, sl.Range, sl.Brightness, sl.Shadows = C3(255, 205, 80), 12, 1.35, false
			sl.Parent = sun
			local spe = Instance.new("ParticleEmitter")
			spe.Rate = 8
			spe.Lifetime = NumberRange.new(0.5, 1.0)
			spe.Speed = NumberRange.new(0.4, 1.1)
			spe.SpreadAngle = Vector2.new(180, 180)
			spe.Size = NumberSequence.new(0.2, 0)
			spe.LightEmission = 1
			spe.Color = ColorSequence.new(C3(255, 225, 105), C3(255, 165, 55))
			spe.Transparency = NumberSequence.new(0.1, 1)
			spe.Parent = sun
		end
		if outfit then
			for _, d in outfit:GetDescendants() do
				if d:IsA("BasePart") and d:GetAttribute("VisualTag") == "GuardianShield" then
					local shl = Instance.new("Highlight")
					shl.Name = "CosmeticArmorFX"
					shl.DepthMode = Enum.HighlightDepthMode.Occluded
					shl.FillColor = C3(255, 195, 70)
					shl.FillTransparency = 0.48
					shl.OutlineColor = C3(255, 245, 170)
					shl.OutlineTransparency = 0
					shl.Parent = d
					break
				end
			end
		end
	elseif classId == "Druid" and player:GetAttribute("Cosmetic_Druid") == "MotherStaff" and outfit then
		for _, d in outfit:GetDescendants() do
			if d:IsA("BasePart") and d:GetAttribute("BackWeapon") == true then
				local bhl = Instance.new("Highlight")
				bhl.Name = "CosmeticArmorFX"
				bhl.DepthMode = Enum.HighlightDepthMode.Occluded
				bhl.FillColor = C3(105, 245, 155)
				bhl.FillTransparency = 0.45
				bhl.OutlineColor = C3(255, 225, 120)
				bhl.OutlineTransparency = 0
				bhl.Enabled = not equippedTool
				bhl.Parent = d
				local bpe = Instance.new("ParticleEmitter")
				bpe.Name = "CosmeticArmorFX"
				bpe.Rate = 9
				bpe.Lifetime = NumberRange.new(0.7, 1.2)
				bpe.Speed = NumberRange.new(0.4, 1.0)
				bpe.SpreadAngle = Vector2.new(180, 180)
				bpe.Size = NumberSequence.new(0.2, 0)
				bpe.LightEmission = 1
				bpe.Color = ColorSequence.new(C3(110, 255, 165), C3(255, 220, 115))
				bpe.Transparency = NumberSequence.new(0.15, 1)
				bpe.Enabled = not equippedTool
				bpe.Parent = d
				break
			end
		end
	end

	if hasAny then
		extras.Parent = character
	else
		extras:Destroy()
	end
end

local ASSETS: Folder? = nil
local function asset(name: string?): MeshPart?
	if not name then return nil end
	ASSETS = ASSETS or game:GetService("ReplicatedStorage"):FindFirstChild("Assets3D") :: Folder?
	local a = ASSETS and ASSETS:FindFirstChild(name)
	return (a and a:IsA("MeshPart")) and a or nil
end
M.Asset = asset

local function makePart(pc): BasePart?
	local part: BasePart
	if pc.k == "Mesh" then
		local src = asset(pc.asset) or asset(pc.fb)
		if not src then return nil end
		local mp = src:Clone()
		mp.Size = pc.s
		mp.Anchored = false
		mp.CanCollide = false
		mp.CanQuery = false
		mp.CanTouch = false
		mp.Massless = true
		mp.CastShadow = true
		mp.Name = pc.helm and "Helmet" or "Cosmetic"
		-- tint: troca a textura por cor sólida (harmonizar peças 3D com a paleta da classe)
		if pc.tint and mp:IsA("MeshPart") then
			mp.TextureID = ""
			local sa = mp:FindFirstChildOfClass("SurfaceAppearance")
			if sa then sa:Destroy() end
			mp.Color = pc.tint
			mp.Material = pc.tintMat or Enum.Material.Fabric
		end
		if pc.glow then
			local light = Instance.new("PointLight")
			light.Range = 8
			light.Brightness = 0.8
			light.Color = pc.glowColor or Color3.new(1, 1, 1)
			light.Shadows = false
			light.Parent = mp
		end
		return mp
	end
	if pc.k == "Wedge" then
		part = Instance.new("WedgePart")
	else
		local p = Instance.new("Part")
		if pc.k == "Cyl" then p.Shape = Enum.PartType.Cylinder elseif pc.k == "Ball" then p.Shape = Enum.PartType.Ball end
		part = p
	end
	part.Size = pc.s
	part.Color = pc.c
	part.Material = pc.m
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = pc.s.Magnitude > 1
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Name = "Cosmetic"
	if pc.k == "Ellipsoid" then
		local sm = Instance.new("SpecialMesh")
		sm.MeshType = Enum.MeshType.Sphere
		sm.Parent = part
	end
	if pc.glow then
		local light = Instance.new("PointLight")
		light.Range = 9
		light.Brightness = 0.9
		light.Color = pc.c
		light.Shadows = false
		light.Parent = part
		local pe = Instance.new("ParticleEmitter")
		pe.Rate = 3
		pe.Lifetime = NumberRange.new(1.2, 1.8)
		pe.Speed = NumberRange.new(0.4, 0.8)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Size = NumberSequence.new(0.18, 0)
		pe.LightEmission = 1
		pe.Color = ColorSequence.new(pc.c)
		pe.Transparency = NumberSequence.new(0.2, 1)
		pe.Parent = part
	end
	return part
end

-- Veste o personagem (ou rig de prévia). Remove a roupa anterior. Retorna o número de peças criadas.
function M.Dress(character: Model, classId: string?): number
	M.Strip(character)
	local lk, id = look(classId)
	local model = Instance.new("Model")
	model.Name = "ClassOutfit"
	model:SetAttribute("ClassId", id)
	local made: { [number]: BasePart } = {}
	local n = 0
	local hideHelm = character:GetAttribute("HideHelmet") == true
	for i, pc in lk.pieces do
		if pc.k == "Visual" then
			local vb = character:FindFirstChild(pc.p)
			local parts = {}
			if vb and vb:IsA("BasePart") and Visuals.Has(pc.visual) then
				parts = Visuals.WeldTo(pc.visual, vb, pc.o, model, "Weld")
			end
			if #parts > 0 then
				for _, vp in parts do
					vp.Name = "Cosmetic"
					vp:SetAttribute("VisualTag", pc.visual)
					if pc.back then vp:SetAttribute("BackWeapon", true) end
				end
				made[i] = parts[1]
				n += #parts
				continue
			end
			if not pc.fallback then continue end
			pc = pc.fallback
		end
		local base: BasePart? = if pc.rel then made[pc.rel] else character:FindFirstChild(pc.p) :: BasePart?
		local part = (base and base:IsA("BasePart") and not (pc.helm and hideHelm)) and makePart(pc) or nil
		if base and part then
			if pc.asset then part:SetAttribute("VisualTag", pc.asset) end
			if pc.back then part:SetAttribute("BackWeapon", true) end
			part.CFrame = base.CFrame * pc.o
			local w = Instance.new("Weld")
			w.Part0 = base
			w.Part1 = part
			w.C0 = pc.o
			w.Parent = part
			part.Parent = model
			made[i] = part
			n += 1
		end
	end
	-- sorriso clássico do Bacon
	local head = character:FindFirstChild("Head")
	if head and head:IsA("MeshPart") then
		pcall(function() head.TextureID = "" end)
		local face = head:FindFirstChild("BaconFace") :: Decal?
		if not face then
			face = Instance.new("Decal")
			face.Name = "BaconFace"
			face.Face = Enum.NormalId.Front
			face.Texture = "rbxassetid://" .. M.FaceImageId
			face.Parent = head
		end
	end
	-- mãos/pés/antebraços (luvas, botas, mangas curtas)
	for _, side in { "Left", "Right" } do
		local hand = character:FindFirstChild(side .. "Hand")
		if hand and hand:IsA("BasePart") then
			-- só a cor muda: material (densidade/massa) do corpo fica igual para todas as classes
			hand.Color = lk.hand
		end
		local foot = character:FindFirstChild(side .. "Foot")
		if foot and foot:IsA("BasePart") then foot.Color = lk.foot end
		local la = character:FindFirstChild(side .. "LowerArm")
		if la and la:IsA("BasePart") then la.Color = lk.lowerArm or lk.arms end
	end
	model.Parent = character
	-- arma "guardada" nas costas só aparece quando nenhuma Tool está equipada (liga uma vez por personagem)
	local function syncBack()
		local equipped = character:FindFirstChildOfClass("Tool") ~= nil
		local outfit = character:FindFirstChild("ClassOutfit")
		if not outfit then return end
		for _, d in outfit:GetDescendants() do
			if d:IsA("BasePart") and d:GetAttribute("BackWeapon") then
				d.Transparency = equipped and 1 or 0
				for _, l in d:GetDescendants() do
					if l:IsA("Light") or l:IsA("ParticleEmitter") or l:IsA("Highlight") then (l :: any).Enabled = not equipped end
				end
			end
		end
	end
	if not character:GetAttribute("BackWeaponHook") and character:FindFirstChildOfClass("Humanoid") then
		character:SetAttribute("BackWeaponHook", true)
		character.ChildAdded:Connect(function(c) if c:IsA("Tool") then syncBack() end end)
		character.ChildRemoved:Connect(function(c) if c:IsA("Tool") then syncBack() end end)
	end
	syncBack()
	M.ApplyCosmetics(character)
	return n
end

function M.PieceCount(classId: string?): number
	return #look(classId).pieces
end

return M
