--!nonstrict
-- TerrainBuilder: gera o oceano e a ilha (as costas da criatura) com Terrain.
-- Determinístico (sem aleatoriedade), pode ser re-executado: limpa o terreno antes.
local M = {}

M.Layout = {
	Head = Vector3.new(0, 72, -335),
	HeadLook = Vector3.new(-30, 20, 90),
	HeadScale = 1.5,
	Village = Vector2.new(0, 90),
	Forest = Vector2.new(140, -10),
	Cave = Vector2.new(-150, -20),
}

-- trilhas curvas (v2)
local PATHS = {
	{ Vector2.new(0, 125), Vector2.new(0, 62), Vector2.new(7, 5), Vector2.new(-7, -55), Vector2.new(5, -125), Vector2.new(0, -200) }, -- vila -> cabeça
	{ Vector2.new(22, 84), Vector2.new(74, 81), Vector2.new(108, 45), Vector2.new(128, 10), Vector2.new(152, -14) }, -- vila -> floresta
	{ Vector2.new(-22, 84), Vector2.new(-74, 81), Vector2.new(-104, 38), Vector2.new(-116, -8) }, -- vila -> caverna
	{ Vector2.new(112, 40), Vector2.new(140, 80), Vector2.new(150, 120) }, -- floresta sul
}

-- colinas suaves: {x, z, raio, altura}
local HILLS = {
	{ -95, 20, 42, 8 }, { 78, 150, 34, 6 }, { -130, 125, 40, 7 }, { 62, -108, 46, 9 },
	{ -62, -165, 40, 6 }, { 175, 60, 36, 7 }, { -175, -95, 34, 6 }, { 120, -150, 40, 8 },
}

local function distToSeg(p: Vector2, a: Vector2, b: Vector2): number
	local ab = b - a
	local t = math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1)
	return (p - (a + ab * t)).Magnitude
end

local function pathDist(x: number, z: number): number
	local p = Vector2.new(x, z)
	local best = math.huge
	for _, path in PATHS do
		for i = 1, #path - 1 do
			best = math.min(best, distToSeg(p, path[i], path[i + 1]))
		end
	end
	return best
end

M.pathDist = pathDist

function M.heightAt(x: number, z: number): number?
	local d = math.sqrt((x / 235) ^ 2 + (z / 265) ^ 2)
	if d > 1.16 then return nil end
	local h
	local flank = d > 0.9
	if not flank then
		h = 3 + 13 * (1 - d * d)
	else
		-- flanco arredondado da criatura descendo para o mar (sem praia de areia)
		h = 5.47 - ((d - 0.9) / 0.22) ^ 2 * 28
	end
	h += (math.noise(x / 70, z / 70, 3.1) * 4 + math.noise(x / 24, z / 24, 7.7) * 1.1) * (flank and 0.5 or 1)
	-- crista da coluna (espinha da criatura) subindo em direção à cabeça
	h += 8 * math.exp(-(x / 45) ^ 2) * math.clamp(-z / 200, 0, 1)
	for _, hl in HILLS do
		local dd2 = ((x - hl[1]) ^ 2 + (z - hl[2]) ^ 2) / (hl[3] * hl[3])
		h += hl[4] * math.exp(-dd2 * 2)
	end
	local function flat(cx, cz, r, target)
		local dd = math.sqrt((x - cx) ^ 2 + (z - cz) ^ 2)
		if dd < r then
			local t = math.clamp((r - dd) / (r * 0.45), 0, 1)
			h = h + (target - h) * t
		end
	end
	flat(0, 90, 82, 11)
	flat(-150, -20, 52, 12)
	-- caminhos levemente rebaixados
	local pd = pathDist(x, z)
	if pd < 7 and h > 4 then h -= (7 - pd) * 0.08 end
	return h
end

function M.Build()
	local T = workspace.Terrain
	T:Clear()
	T.WaterColor = Color3.fromRGB(22, 104, 132)
	T.WaterTransparency = 0.18
	T.WaterWaveSize = 0.18
	T.WaterWaveSpeed = 7
	T.WaterReflectance = 0.35
	pcall(function() T.Decoration = false end)
	T:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(118, 200, 92))
	T:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromRGB(96, 184, 110))
	T:SetMaterialColor(Enum.Material.Sand, Color3.fromRGB(60, 120, 140)) -- fundo do mar
	T:SetMaterialColor(Enum.Material.Rock, Color3.fromRGB(176, 160, 200))
	T:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(214, 188, 140))
	T:SetMaterialColor(Enum.Material.Slate, Color3.fromRGB(150, 134, 182)) -- "pele" da criatura
	T:SetMaterialColor(Enum.Material.Basalt, Color3.fromRGB(96, 80, 130)) -- costuras entre placas
	local clouds = T:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
	clouds.Cover = 0.55
	clouds.Density = 0.55
	clouds.Color = Color3.fromRGB(255, 250, 245)
	clouds.Parent = T

	-- oceano
	T:FillBlock(CFrame.new(0, -22, 0), Vector3.new(2400, 44, 2400), Enum.Material.Water)
	T:FillBlock(CFrame.new(0, -42, 0), Vector3.new(2400, 4, 2400), Enum.Material.Sand)
	task.wait()

	local STEP = 8
	for x = -272, 272, STEP do
		for z = -304, 304, STEP do
			local h = M.heightAt(x, z)
			if h then
				local mat = Enum.Material.Grass
				local pd = pathDist(x, z)
				local d = math.sqrt((x / 235) ^ 2 + (z / 265) ^ 2)
				local skinEdge = 0.9 + math.noise(x / 40, z / 40, 11) * 0.05
				if d > skinEdge or h < 2.5 then
					-- pele com placas: costuras radiais em Basalt
					local a = math.atan2(z / 265, x / 235)
					mat = (math.sin(a * 18) > 0.86 or math.abs(d - 1.0) < 0.012) and Enum.Material.Basalt or Enum.Material.Slate
				elseif pd < 6 then
					mat = Enum.Material.Ground
				elseif math.sqrt((x - 140) ^ 2 + (z + 10) ^ 2) < 95 then
					mat = Enum.Material.LeafyGrass
				elseif h > 21 then
					mat = Enum.Material.Rock
				end
				local bottom = -44
				T:FillBlock(CFrame.new(x, (h + bottom) / 2, z), Vector3.new(STEP, h - bottom, STEP), mat)
			end
		end
		task.wait()
	end

	-- peito sob o queixo da criatura
	T:FillBall(Vector3.new(0, -16, -292), 46, Enum.Material.Slate)
	-- ilhas distantes (escala / horizonte)
	for _, isl in { { 760, -520, 70 }, { -820, 180, 90 }, { 320, 940, 55 }, { -560, -860, 75 }, { 980, 380, 50 } } do
		T:FillBall(Vector3.new(isl[1], -isl[3] * 0.45, isl[2]), isl[3], Enum.Material.Rock)
		T:FillBall(Vector3.new(isl[1], -isl[3] * 0.45 + isl[3] * 0.25, isl[2]), isl[3] * 0.85, Enum.Material.Grass)
		task.wait()
	end
	return "terrain ok"
end

return M
