--!nonstrict
-- ExpansionTerrain (Diretiva 6.0, só Edit): acrescenta 4 "placas externas do casco" ao redor da ilha original
-- (que NÃO é tocada: colunas dentro da elipse original são puladas). Lobos posicionados entre as patas, a cabeça
-- e a cauda para não enterrar a anatomia. Área total ≈ 3x a original.
-- Uso: require(game.ServerStorage.Dev.ExpansionTerrain:Clone()).Build("East"|"West"|"South"|"Scar"|"Bridges")
local M = {}

M.Lobes = {
	East = { c = Vector2.new(420, 0), r = 170 }, -- Explorer's Forest
	West = { c = Vector2.new(-420, 40), r = 170 }, -- Ancient Ruins
	South = { c = Vector2.new(190, 470), r = 170 }, -- Crystal Highlands
	Scar = { c = Vector2.new(-420, -420), r = 170 }, -- The Corrupted Scar
}
-- pontes de terra (istmos) ilha -> lobo
M.Bridges = {
	{ a = Vector2.new(200, 10), b = Vector2.new(290, 0), w = 34 },
	{ a = Vector2.new(-200, 40), b = Vector2.new(-290, 40), w = 34 },
	{ a = Vector2.new(110, 236), b = Vector2.new(150, 330), w = 32 },
	{ a = Vector2.new(-150, -190), b = Vector2.new(-310, -320), w = 34 },
}
M.RiftCenter = Vector2.new(-430, -440)
M.ScarLine = { Vector2.new(-560, -300), Vector2.new(-430, -440), Vector2.new(-300, -560) }
M.Creek = { Vector2.new(330, -140), Vector2.new(400, -60), Vector2.new(440, 30), Vector2.new(520, 120) }
M.Ravine = { Vector2.new(-480, -110), Vector2.new(-430, 20), Vector2.new(-460, 160) }
M.MinePlateau = Vector2.new(250, 540)

local function mainD(x, z)
	return math.sqrt((x / 235) ^ 2 + (z / 265) ^ 2)
end

local function distToSeg(p: Vector2, a: Vector2, b: Vector2): number
	local ab = b - a
	local t = math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1)
	return (p - (a + ab * t)).Magnitude
end
local function polyDist(p: Vector2, pts): number
	local best = math.huge
	for i = 1, #pts - 1 do best = math.min(best, distToSeg(p, pts[i], pts[i + 1])) end
	return best
end
M.polyDist = polyDist

-- trilhas novas (chão batido) — também usadas pelos props para placas/postes
M.Paths = {
	{ Vector2.new(170, 60), Vector2.new(250, 10), Vector2.new(330, 0), Vector2.new(420, -20), Vector2.new(500, 40) },
	{ Vector2.new(-170, 60), Vector2.new(-250, 40), Vector2.new(-330, 40), Vector2.new(-410, 70), Vector2.new(-500, 60) },
	{ Vector2.new(90, 225), Vector2.new(130, 290), Vector2.new(170, 370), Vector2.new(200, 450), Vector2.new(240, 520) },
	{ Vector2.new(-120, -150), Vector2.new(-220, -250), Vector2.new(-320, -330), Vector2.new(-400, -400) },
}
local function pathD(x, z)
	local p = Vector2.new(x, z)
	local best = math.huge
	for _, pts in M.Paths do best = math.min(best, polyDist(p, pts)) end
	return best
end
M.pathD = pathD

-- altura e material de um lobo (nil = fora)
local function lobe(name: string, x: number, z: number): (number?, Enum.Material?)
	local L = M.Lobes[name]
	local p = Vector2.new(x, z)
	local ang = math.atan2(z - L.c.Y, x - L.c.X)
	local R = L.r * (1 + math.noise(math.cos(ang) * 1.7, math.sin(ang) * 1.7, #name) * 0.16)
	local d = (p - L.c).Magnitude / R
	if d > 1.12 then return nil end
	local flank = d > 0.88
	local h
	if flank then
		h = 6 - ((d - 0.88) / 0.24) ^ 2 * 30
	else
		h = 6 + 8 * (1 - (d / 0.88) ^ 2)
	end
	local mat = Enum.Material.Grass
	local pd = pathD(x, z)
	if name == "East" then
		-- colinas florestais + riacho
		h += (math.noise(x / 55, z / 55, 1.3) * 9 + math.noise(x / 18, z / 18, 4.1) * 1.5) * (flank and 0.4 or 1)
		mat = (math.noise(x / 40, z / 40, 9) > 0.05) and Enum.Material.LeafyGrass or Enum.Material.Grass
		local cd = polyDist(p, M.Creek)
		if cd < 9 and not flank then
			h = math.min(h, 4 + cd * 0.15)
			mat = Enum.Material.Ground
		end
	elseif name == "West" then
		-- planalto das ruínas com ravina
		h += 4 + math.noise(x / 60, z / 60, 2.2) * 5 * (flank and 0.4 or 1)
		local rd = polyDist(p, M.Ravine)
		if rd < 13 and not flank then
			h = -6 + rd * 0.4
			mat = Enum.Material.Rock
		elseif (p - Vector2.new(-400, 40)).Magnitude < 70 and not flank then
			mat = Enum.Material.Sandstone
		end
	elseif name == "South" then
		-- montanhas com picos, platô da mina e trilha
		local peaks = { { 170, 430, 55, 70 }, { 290, 470, 50, 85 }, { 120, 540, 45, 55 }, { 230, 600, 40, 45 } }
		local m = 0
		for _, pk in peaks do
			local dd = ((x - pk[1]) ^ 2 + (z - pk[2]) ^ 2) / (pk[3] * pk[3])
			m = math.max(m, pk[4] * math.exp(-dd * 1.6))
		end
		h += m * (flank and 0.3 or 1) + math.noise(x / 30, z / 30, 5.5) * 3
		local mp = (p - M.MinePlateau).Magnitude
		if mp < 34 then
			h = h + (40 - h) * math.clamp((34 - mp) / 14, 0, 1)
		end
		if m > 22 then mat = Enum.Material.Limestone elseif m > 10 then mat = Enum.Material.Rock end
	elseif name == "Scar" then
		-- cicatriz: transição saudável -> contaminado -> rachado -> corrupção profunda
		h += math.noise(x / 50, z / 50, 6.6) * 4 * (flank and 0.4 or 1)
		local sd = polyDist(p, M.ScarLine)
		local rd = (p - M.RiftCenter).Magnitude
		-- influência maior: a região inteira mostra a infecção avançando a partir da cicatriz/fenda
		local corr = math.max(1 - sd / 150, 1 - rd / 200) + math.noise(x / 26, z / 26, 12) * 0.2
		if corr > 0.72 then
			mat = Enum.Material.CrackedLava
		elseif corr > 0.48 then
			mat = Enum.Material.Asphalt
		elseif corr > 0.25 then
			mat = Enum.Material.Mud
		end
		if sd < 14 and not flank then
			h = math.min(h, -4 + sd * 0.9) -- trincheira da cicatriz
			mat = Enum.Material.CrackedLava
		end
		if rd < 34 then
			h = math.min(h, -8 + rd * 0.25) -- cratera da fenda
			mat = Enum.Material.CrackedLava
		end
	end
	if flank and h < 4 then
		local a = math.atan2(z - L.c.Y, x - L.c.X)
		mat = (math.sin(a * 14) > 0.86) and Enum.Material.Basalt or Enum.Material.Slate
	elseif pd < 5 and h > 2 and mat ~= Enum.Material.CrackedLava then
		mat = Enum.Material.Ground
	end
	return h, mat
end

local function bridge(x: number, z: number): (number?, Enum.Material?)
	local p = Vector2.new(x, z)
	local best
	for _, b in M.Bridges do
		local dd = distToSeg(p, b.a, b.b)
		if dd < b.w / 2 then
			local t = dd / (b.w / 2)
			local h = 9 - t * t * 10 + math.noise(x / 20, z / 20, 3) * 1.2
			if not best or h > best then best = h end
		end
	end
	if not best then return nil end
	local mat = best < 3 and Enum.Material.Slate or Enum.Material.Grass
	if pathD(x, z) < 5 and best > 3 then mat = Enum.Material.Ground end
	return best, mat
end

function M.HeightAt(x: number, z: number): (number?, Enum.Material?)
	local bh, bm = bridge(x, z)
	local lh, lm
	for name in M.Lobes do
		local h, m = lobe(name, x, z)
		if h and (not lh or h > lh) then lh, lm = h, m end
	end
	if bh and (not lh or bh > lh) then return bh, bm end
	return lh, lm
end

function M.Colors()
	local T = workspace.Terrain
	T:SetMaterialColor(Enum.Material.Mud, Color3.fromRGB(104, 96, 86)) -- vegetação contaminada
	T:SetMaterialColor(Enum.Material.Asphalt, Color3.fromRGB(62, 50, 74)) -- solo rachado
	T:SetMaterialColor(Enum.Material.CrackedLava, Color3.fromRGB(150, 60, 225)) -- corrupção profunda (brilho roxo)
	T:SetMaterialColor(Enum.Material.Limestone, Color3.fromRGB(158, 168, 190)) -- montanhas
	T:SetMaterialColor(Enum.Material.Sandstone, Color3.fromRGB(200, 182, 150)) -- praça das ruínas
end

local BOXES = {
	East = { 230, -190, 610, 190 },
	West = { -610, -150, -230, 230 },
	South = { 0, 280, 380, 660 },
	Scar = { -610, -610, -230, -230 },
	Bridges = { -320, -330, 300, 340 },
}

function M.Build(which: string)
	local T = workspace.Terrain
	M.Colors()
	local box = BOXES[which]
	assert(box, "região desconhecida")
	local STEP = 8
	local n = 0
	for x = box[1], box[3], STEP do
		for z = box[2], box[4], STEP do
			if mainD(x, z) > 1.02 then
				local h, mat
				if which == "Bridges" then h, mat = bridge(x, z) else h, mat = M.HeightAt(x, z) end
				if h and h > -40 then
					local bottom = -44
					T:FillBlock(CFrame.new(x, (h + bottom) / 2, z), Vector3.new(STEP, h - bottom, STEP), mat)
					-- remove água acima de colunas abaixo do nível do mar (cratera/ravina secas)
					if h < 0 then T:FillBlock(CFrame.new(x, h / 2 + 1, z), Vector3.new(STEP, -h + 2, STEP), Enum.Material.Air) end
					n += 1
				end
			end
		end
		task.wait()
	end
	-- água do riacho (acima do leito)
	if which == "East" then
		for i = 1, #M.Creek - 1 do
			local a, b = M.Creek[i], M.Creek[i + 1]
			local segs = math.ceil((b - a).Magnitude / 6)
			for s = 0, segs do
				local q = a:Lerp(b, s / segs)
				T:FillBlock(CFrame.new(q.X, 5.2, q.Y), Vector3.new(9, 2.2, 9), Enum.Material.Water)
			end
		end
	end
	return which .. ": " .. n .. " colunas"
end

return M
