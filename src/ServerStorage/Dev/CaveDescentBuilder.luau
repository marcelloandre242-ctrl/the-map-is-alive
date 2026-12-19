--!strict
-- CaveDescentBuilder (EDIT-TIME, Fase 5/7): profundidade real nas Raízes Infectadas.
-- Antes: o jogador surgia direto no corredor plano (y≈203). Agora surge no ALTO de um poço vertical (y≈270) dentro
-- da raiz-mãe e desce ~68 studs por uma rampa em espiral de raiz até a boca do corredor original.
--  * Poço: parede de rocha em anel (abertura para +X na base), raiz central com veias, raízes penduradas,
--    fungos luminosos, feixes de luz fraca vindos do teto (lembrança da superfície), esporos.
--  * EndWall do início do corredor -> _Arquivado; no lugar, um arco com passagem.
--  * DungeonStart sobe para o patamar do topo (posição original guardada no atributo OrigCFrame). Saída (ExitToRift) fica na base.
-- Uso: require(ServerStorage.Dev.CaveDescentBuilder:Clone()).Build()
local ServerStorage = game:GetService("ServerStorage")

local M = {}
local V = Vector3.new
local CF = CFrame.new
local ANG = CFrame.Angles
local rad = math.rad
local rgb = Color3.fromRGB
local MAT = Enum.Material

local C = V(2968, 0, 0) -- eixo do poço
local BOTTOM, TOP = 199, 274
local R_WALL, R_IN, R_OUT = 27, 8, 21

local function P(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, o: { [string]: any }?): BasePart
	local opt = o or {}
	local p = Instance.new("Part")
	if opt.shape then p.Shape = opt.shape end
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
local function light(part: BasePart, color: Color3, range: number, b: number)
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness, l.Shadows = color, range, b, false
	l.Parent = part
end
local function beam(parent: Instance, name: string, a: Vector3, b: Vector3, w: number, color: Color3, mat: Enum.Material, o: { [string]: any }?): BasePart
	return P(parent, name, V(w, w, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), color, mat, o)
end

local ROCK = rgb(52, 40, 62)
local ROCK2 = rgb(66, 50, 76)
local ROOT = rgb(70, 40, 58)
local VEIN = rgb(200, 70, 255)
local GLOW = rgb(120, 255, 200)

function M.Build(): string
	local dungeons = workspace:FindFirstChild("Dungeons") or workspace.World:FindFirstChild("Dungeons")
	local d = dungeons and dungeons:FindFirstChild("InfectedRoots")
	if not d then return "sem InfectedRoots" end
	if d:FindFirstChild("Descent") then return "já construído" end
	local m = Instance.new("Folder")
	m.Name = "Descent"
	m.Parent = d
	local rng = Random.new(404)
	local H = TOP - BOTTOM

	-- piso da base e teto
	P(m, "ShaftFloor", V(2, R_WALL * 2 + 4, R_WALL * 2 + 4), CF(C.X, BOTTOM, C.Z) * ANG(0, 0, rad(90)), ROCK, MAT.Slate, { shape = Enum.PartType.Cylinder })
	P(m, "ShaftCeiling", V(3, R_WALL * 2 + 6, R_WALL * 2 + 6), CF(C.X, TOP + 1.5, C.Z) * ANG(0, 0, rad(90)), ROCK, MAT.Slate, { shape = Enum.PartType.Cylinder })
	-- parede em anel (24 blocos), abertura em +X na base (passagem para o corredor)
	local N = 24
	for i = 0, N - 1 do
		local a = (i + 0.5) / N * math.pi * 2
		local cf = CF(C.X + math.cos(a) * R_WALL, 0, C.Z + math.sin(a) * R_WALL) * ANG(0, -a, 0)
		local w = 2 * math.pi * R_WALL / N + 1.2
		local facingCorridor = math.cos(a) > 0.93
		if facingCorridor then
			local low = 20
			P(m, "WallUpper", V(4, H - low, w), (cf + V(0, BOTTOM + low + (H - low) / 2, 0)), ROCK2, MAT.Slate)
		else
			P(m, "Wall", V(4 + rng:NextNumber(0, 2), H + 2, w), (cf + V(0, BOTTOM + H / 2, 0)), i % 3 == 0 and ROCK2 or ROCK, MAT.Slate)
		end
	end
	-- túnel curto ligando a abertura ao corredor (x 2995 -> 3000)
	P(m, "TunnelFloor", V(8, 2, 16), CF(2996, BOTTOM, 0), ROCK, MAT.Slate)
	P(m, "TunnelTop", V(8, 3, 18), CF(2996, BOTTOM + 21.5, 0), ROCK2, MAT.Slate)
	for _, s in { -1, 1 } do P(m, "TunnelSide", V(8, 22, 3), CF(2996, BOTTOM + 11, s * 9.5), ROCK2, MAT.Slate) end

	-- raiz-mãe central com veias
	local core = P(m, "RootCore", V(H + 2, R_IN * 2 - 1, R_IN * 2 - 1), CF(C.X, BOTTOM + H / 2, C.Z) * ANG(0, 0, rad(90)), ROOT, MAT.Wood, { shape = Enum.PartType.Cylinder })
	_ = core
	for k = 0, 5 do
		local a0 = k / 6 * math.pi * 2
		local last: Vector3? = nil
		for s = 0, 10 do
			local y = BOTTOM + 2 + s * (H - 4) / 10
			local a = a0 + s * 0.35
			local pt = V(C.X + math.cos(a) * (R_IN - 0.4), y, C.Z + math.sin(a) * (R_IN - 0.4))
			if last then
				local vb = beam(m, "CoreVein", last, pt, 0.35, VEIN, MAT.Neon, { collide = false, shadow = false })
				if s % 4 == 0 then light(vb, VEIN, 12, 0.6) end
			end
			last = pt
		end
	end

	-- rampa em espiral: 1,5 volta, do topo (ângulo 180°) até a base (ângulo 0° = abertura do corredor)
	local SEG = 54
	local turns = 1.5 -- 180° + 1,5 volta = termina em 0° (abertura para o corredor)
	local yTop, yBot = TOP - 7, BOTTOM + 1
	local rMid = (R_IN + R_OUT) / 2
	local function ptAt(t: number, r: number): Vector3
		local a = math.pi + t * turns * math.pi * 2
		return V(C.X + math.cos(a) * r, yTop + (yBot - yTop) * t, C.Z + math.sin(a) * r)
	end
	for i = 0, SEG - 1 do
		local t0, t1 = i / SEG, (i + 1) / SEG
		local a, b = ptAt(t0, rMid), ptAt(t1, rMid)
		local mid = (a + b) / 2
		local look = CFrame.lookAt(mid, b)
		local len = (b - a).Magnitude + 1.4
		local plank = P(m, "Ramp", V(R_OUT - R_IN + 1, 1.2, len), look * CF(0, -0.6, 0), i % 2 == 0 and rgb(96, 62, 54) or rgb(84, 54, 50), MAT.Wood)
		_ = plank
		-- corrimão de raiz na borda interna (não deixa cair no vão da raiz central) e grade baixa externa
		if i % 2 == 0 then
			local ia, ib = ptAt(t0, R_OUT + 0.3), ptAt(math.min(1, t0 + 2 / SEG), R_OUT + 0.3)
			beam(m, "RootRail", ia + V(0, 2.2, 0), ib + V(0, 2.2, 0), 0.7, ROOT, MAT.Wood)
		end
	end
	-- patamar de chegada no topo + vigia de luz
	local landingCF = CF(ptAt(0, rMid)) * ANG(0, 0, 0)
	P(m, "TopLanding", V(14, 1.4, 14), landingCF * CF(-3, -0.8, 0), rgb(96, 62, 54), MAT.Wood)
	local top = ptAt(0, rMid)

	-- feixes de luz do teto (frestas para a superfície)
	for k = 1, 3 do
		local a = rng:NextNumber(0, math.pi * 2)
		local x, z = C.X + math.cos(a) * 15, C.Z + math.sin(a) * 15
		local shaft = P(m, "LightShaft", V(3, H, 3), CF(x, BOTTOM + H / 2, z) * ANG(rad(rng:NextNumber(-4, 4)), 0, rad(rng:NextNumber(-4, 4))), rgb(230, 255, 230), MAT.Neon, { collide = false, shadow = false, t = 0.93 })
		_ = shaft
		local crack = P(m, "SkyCrack", V(4, 0.4, 4), CF(x, TOP - 0.2, z), rgb(220, 255, 220), MAT.Neon, { collide = false, shadow = false })
		light(crack, rgb(200, 255, 220), 26, 0.9)
	end
	-- raízes penduradas
	for k = 1, 14 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(R_IN + 2, R_WALL - 3)
		local x, z = C.X + math.cos(a) * r, C.Z + math.sin(a) * r
		local len = rng:NextNumber(6, 16)
		beam(m, "HangingRoot", V(x, TOP, z), V(x + rng:NextNumber(-2, 2), TOP - len, z + rng:NextNumber(-2, 2)), rng:NextNumber(0.4, 0.9), ROOT, MAT.Wood, { collide = false })
	end
	-- fungos luminosos nas paredes (a cada altura: guia visual da descida)
	for k = 1, 22 do
		local a = rng:NextNumber(0, math.pi * 2)
		local y = rng:NextNumber(BOTTOM + 3, TOP - 6)
		local pos = V(C.X + math.cos(a) * (R_WALL - 2.2), y, C.Z + math.sin(a) * (R_WALL - 2.2))
		local cap = P(m, "GlowCap", V(rng:NextNumber(1.2, 2.4), 0.5, rng:NextNumber(1.2, 2.4)), CF(pos) * ANG(0, -a, rad(rng:NextNumber(-15, 15))), k % 3 == 0 and VEIN or GLOW, MAT.Neon, { collide = false, shadow = false, shape = Enum.PartType.Ball })
		if k % 3 == 0 then light(cap, cap.Color, 10, 0.7) end
	end
	-- esporos no ar
	local spore = P(m, "SporeAir", V(R_WALL * 1.6, H * 0.9, R_WALL * 1.6), CF(C.X, BOTTOM + H / 2, C.Z), rgb(255, 255, 255), MAT.SmoothPlastic, { collide = false, t = 1, shadow = false })
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(rgb(200, 140, 255), rgb(140, 255, 200))
	e.LightEmission = 0.7
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.25), NumberSequenceKeypoint.new(1, 0) })
	e.Lifetime = NumberRange.new(5, 8)
	e.Speed = NumberRange.new(0.3, 1)
	e.Rate = 10
	e.SpreadAngle = Vector2.new(180, 180)
	e.Parent = spore

	-- arco no início do corredor: EndWall -> _Arquivado
	local arch = ServerStorage:FindFirstChild("_Arquivado") or Instance.new("Folder")
	arch.Name = "_Arquivado"
	arch.Parent = ServerStorage
	local moved = 0
	for _, p in d.Shell:GetChildren() do
		if p.Name == "EndWall" and p:IsA("BasePart") and p.Position.X < 3005 then
			local f = arch:FindFirstChild("Fase7_RootsEndWall") or Instance.new("Folder")
			f.Name = "Fase7_RootsEndWall"
			f.Parent = arch
			p.Parent = f
			moved += 1
		end
	end
	for _, s in { -1, 1 } do P(m, "ArchSide", V(2, 22, 13), CF(2999, 211, s * 13.5), ROCK2, MAT.Slate) end
	P(m, "ArchTop", V(2, 4, 14), CF(2999, 220, 0), ROCK2, MAT.Slate)

	-- DungeonStart sobe para o patamar
	local ds = d.Logic:FindFirstChild("DungeonStart")
	if ds and ds:IsA("BasePart") then
		if ds:GetAttribute("OrigCFrame") == nil then ds:SetAttribute("OrigCFrame", ds.CFrame) end
		ds.CFrame = CF(top + V(-3, 3, 0))
	end
	local b = d.Logic:FindFirstChild("DungeonBounds")
	if b and b:IsA("BasePart") then
		if b:GetAttribute("OrigSize") == nil then b:SetAttribute("OrigSize", b.Size) b:SetAttribute("OrigCFrame", b.CFrame) end
		b.Size = V(600, 110, 140)
		b.CFrame = CF(3228, 225, 10)
	end
	local parts = 0
	for _, x in m:GetDescendants() do if x:IsA("BasePart") then parts += 1 end end
	return string.format("poço de descida: %d peças, %.0f studs de profundidade; EndWall arquivada=%d; start=(%.0f,%.0f,%.0f)", parts, yTop - yBot, moved, top.X - 3, top.Y + 3, top.Z)
end

return M
