--!strict
-- GiantBackBuilder (EDIT-TIME): funde as 4 ilhas ao corpo do gigante. As costas viram um terreno contínuo:
--   • só colunas de ÁGUA viram costas (ilhas, disco central e tudo que é jogável ficam intactos);
--   • altura parte da praia vizinha (sem valas) e sobe até um dorso suave longe da terra; flancos de rocha/pele
--     descem ao mar na borda (superelipse ~±720 x ±760);
--   • materiais: grama, folhagem, PELE do gigante (Slate) aflorando, afloramentos de rocha.
-- Backup completo em ServerStorage._Backup_v6_2026-11-09_pre-giant-rebuild (Creature + TerrainRegion).
-- Uso: local B = require(ServerStorage.Dev.GiantBackBuilder:Clone()); B.Plan() (simulação) / B.Terrain() / B.MoveBody()
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Islands = require(ReplicatedStorage.Shared.IslandDefinitions)

local M = {}
local T = workspace.Terrain
local V = Vector3.new

M.AX, M.AZ, M.ZC, M.P = 720, 760, 20, 2.6
local CELL = 8
local X0, X1 = -768, 768
local Z0, Z1 = -760, 800
local NX, NZ = (X1 - X0) // CELL, (Z1 - Z0) // CELL
local Y0, Y1 = -120, 40
M.SeaLevel = -40 -- mar rebaixado: o corpo do gigante aparece 50-70 studs acima da água

-- forma efetiva: superelipse com COSTELAS avançando pelo flanco e borda irregular (mesma forma em todos os passos)
local function shape(x: number, z: number): number
	local s = (math.abs(x) / M.AX) ^ M.P + (math.abs(z - M.ZC) / M.AZ) ^ M.P
	local ang = math.atan2(z - M.ZC, x)
	local rib = math.max(0, math.cos(ang * 11)) ^ 6
	return s * (1 - 0.07 * rib) - 0.03 * math.noise(x / 90, z / 90, 4.4)
end
M.Shape = shape

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { T }
rp.IgnoreWater = true

local function protected(x: number, z: number): boolean
	if (V(x, 0, z) - V(0, 0, 20)).Magnitude < 205 then return true end -- disco central (vila)
	for _, isl in Islands.List do
		if (V(x - isl.Center.X, 0, z - isl.Center.Z)).Magnitude < isl.Radius - 28 then return true end
	end
	return false
end

-- grade: alturas de terra existentes e alvo das células de água
type Grid = { land: { [number]: number? }, h: { [number]: number }, fill: { [number]: boolean }, dist: { [number]: number } }
local function idx(i: number, j: number): number return j * NX + i end

local function scan(): Grid
	local g: Grid = { land = {}, h = {}, fill = {}, dist = {} }
	local k = 0
	for j = 0, NZ - 1 do
		for i = 0, NX - 1 do
			local x, z = X0 + (i + 0.5) * CELL, Z0 + (j + 0.5) * CELL
			local hit = workspace:Raycast(V(x, 300, z), V(0, -360, 0), rp)
			local top = hit and hit.Position.Y or -60
			local id = idx(i, j)
			if top >= 1 or protected(x, z) then
				g.land[id] = math.clamp(top, 1, 16)
			elseif shape(x, z) < 1.0 then
				g.fill[id] = true
			end
		end
		k += 1
		if k % 12 == 0 then task.wait() end
	end
	return g
end

local function solve(g: Grid)
	-- BFS multi-fonte: distância (células) e altura da terra mais próxima
	local q, head = {}, 1
	for id, h in g.land do
		g.dist[id] = 0
		g.h[id] = h :: number
		table.insert(q, id)
	end
	while head <= #q do
		local id = q[head]
		head += 1
		local i, j = id % NX, id // NX
		for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local ni, nj = i + d[1], j + d[2]
			if ni >= 0 and ni < NX and nj >= 0 and nj < NZ then
				local nid = idx(ni, nj)
				if g.fill[nid] and g.dist[nid] == nil then
					g.dist[nid] = g.dist[id] + 1
					g.h[nid] = g.h[id]
					table.insert(q, nid)
				end
			end
		end
	end
	-- suavização (terra fixa): emenda sem degraus com as praias
	for it = 1, 30 do
		local nh = {}
		for id in g.fill do
			local i, j = id % NX, id // NX
			local s, n = 0, 0
			for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
				local v = g.h[idx(i + d[1], j + d[2])]
				if v then s += v n += 1 end
			end
			nh[id] = n > 0 and s / n or (g.h[id] or 6)
		end
		for id, v in nh do g.h[id] = v end
		if it % 10 == 0 then task.wait() end
	end
	-- dorso + ruído + queda dos flancos na borda
	for id in g.fill do
		local i, j = id % NX, id // NX
		local x, z = X0 + (i + 0.5) * CELL, Z0 + (j + 0.5) * CELL
		local d = (g.dist[id] or 20) * CELL
		local dome = math.min(14, d * 0.11)
		local n = math.noise(x / 140, z / 140, 3.1) * 4 + math.noise(x / 48, z / 48, 7.7) * 1.6
		local s = shape(x, z)
		-- espinha: crista ao longo do eixo norte-sul, fora do disco central
		local spine = 0
		if z < -230 or z > 270 then
			spine = 13 * math.exp(-(x / 26) ^ 2) * math.clamp((math.abs(z - 20) - 250) / 80, 0, 1) * math.clamp((0.93 - s) / 0.1, 0, 1)
		end
		-- costelas: saliências radiais que descem pelo flanco
		local ang = math.atan2(z - M.ZC, x)
		local rib = 7 * (math.max(0, math.cos(ang * 11)) ^ 10) * math.clamp((s - 0.62) / 0.2, 0, 1) * math.clamp((1.0 - s) / 0.08, 0, 1)
		local base = (g.h[id] or 6) + dome + n * math.clamp(d / 40, 0, 1) + spine + rib
		-- flanco: dorso mantém a altura até s=0.9 e cai em penhasco de pele até o mar
		local e = math.clamp((s - 0.9) / 0.1, 0, 1)
		e = e * e * (3 - 2 * e)
		g.h[id] = base * (1 - e) + (-110) * e
	end
end

local function cellAt(g: Grid, x: number, z: number): number?
	local i, j = math.floor((x - X0) / CELL), math.floor((z - Z0) / CELL)
	if i < 0 or i >= NX or j < 0 or j >= NZ then return nil end
	return idx(i, j)
end

local function topMaterial(x: number, z: number, h: number, e: number): Enum.Material
	if e > 0.45 or h < 1.5 then
		-- penhasco do flanco: pele do gigante com faixas de rocha
		return (math.noise(x / 40, z / 40, 2.2) > 0.25) and Enum.Material.Rock or Enum.Material.Slate
	end
	local skin = math.noise(x / 105 + 31, z / 105 - 17, 1.3)
	if skin > 0.34 then return Enum.Material.Slate end -- pele do gigante aflorando
	local rock = math.noise(x / 60 - 9, z / 60 + 4, 5.5)
	if rock > 0.4 then return Enum.Material.Rock end
	local leafy = math.noise(x / 80 + 2, z / 80 + 11, 9.9)
	if leafy > 0.12 then return Enum.Material.LeafyGrass end
	return Enum.Material.Grass
end

-- volta o Terreno ao backup (antes da reconstrução) para poder regerar com outro perfil
function M.Restore(): string
	local b = game:GetService("ServerStorage"):FindFirstChild("_Backup_v6_2026-11-09_pre-giant-rebuild")
	local tr = b and b:FindFirstChild("Terrain_pre_rebuild")
	if not tr then return "backup do terreno não encontrado" end
	T:PasteRegion(tr :: TerrainRegion, Vector3int16.new(-300, -40, -300), true)
	return "terreno restaurado do backup"
end

-- rebaixa o oceano: água acima de SeaLevel vira ar em todo o mapa (±1200); abaixo, o mar continua
function M.LowerSea(): string
	local CH = 128
	local n = 0
	for cx = -1216, 1216 - 1, CH do
		for cz = -1216, 1216 - 1, CH do
			local reg = Region3.new(V(cx, M.SeaLevel, cz), V(cx + CH, 8, cz + CH))
			local mats, occ = T:ReadVoxels(reg, 4)
			local changed = false
			for ix = 1, mats.Size.X do
				for iy = 1, mats.Size.Y do
					for iz = 1, mats.Size.Z do
						if mats[ix][iy][iz] == Enum.Material.Water then
							mats[ix][iy][iz] = Enum.Material.Air
							occ[ix][iy][iz] = 0
							changed = true
						end
					end
				end
			end
			if changed then T:WriteVoxels(reg, 4, mats, occ) n += 1 end
		end
		task.wait()
	end
	return "oceano rebaixado para y=" .. M.SeaLevel .. " (blocos=" .. n .. ")"
end

-- oceano profundo ao redor do corpo: fora da superelipse, coluna = água até SeaLevel (leito a -120);
-- ilhotas (topo original >= -5) ficam como rochedos
function M.Ocean(): string
	local CH = 128
	local n = 0
	local YB = -124
	for cx = -1280, 1280 - 1, CH do
		for cz = -1280, 1280 - 1, CH do
			local reg = Region3.new(V(cx, YB, cz), V(cx + CH, 12, cz + CH))
			local mats, occ = T:ReadVoxels(reg, 4)
			local sx, sy, sz = mats.Size.X, mats.Size.Y, mats.Size.Z
			local changed = false
			for ix = 1, sx do
				for iz = 1, sz do
					local x, z = cx + (ix - 0.5) * 4, cz + (iz - 0.5) * 4
					if shape(x, z) >= 1.0 then
						local top = YB
						for iy = sy, 1, -1 do
							local m = mats[ix][iy][iz]
							if m ~= Enum.Material.Air and m ~= Enum.Material.Water and occ[ix][iy][iz] > 0.3 then top = YB + iy * 4 break end
						end
						if top < -5 then
							for iy = 1, sy do
								local yb = YB + (iy - 1) * 4
								if iy == 1 then
									mats[ix][iy][iz] = Enum.Material.Sand
									occ[ix][iy][iz] = 1
								elseif yb + 4 <= M.SeaLevel then
									mats[ix][iy][iz] = Enum.Material.Water
									occ[ix][iy][iz] = 1
								else
									mats[ix][iy][iz] = Enum.Material.Air
									occ[ix][iy][iz] = 0
								end
							end
							changed = true
						end
					end
				end
			end
			if changed then T:WriteVoxels(reg, 4, mats, occ) n += 1 end
			task.wait()
		end
	end
	return "oceano profundo escrito (blocos=" .. n .. ")"
end

local cached: Grid? = nil
function M.Plan(): string
	local g = scan()
	solve(g)
	cached = g
	local n, mn, mx, sum = 0, 1e9, -1e9, 0
	for id in g.fill do
		local h = g.h[id]
		n += 1
		mn, mx, sum = math.min(mn, h), math.max(mx, h), sum + h
	end
	return string.format("células a preencher=%d (%.0f mil studs²) altura min=%.1f max=%.1f média=%.1f", n, n * CELL * CELL / 1000, mn, mx, sum / math.max(1, n))
end

function M.Terrain(): string
	local g = cached or (function() local gg = scan() solve(gg) return gg end)()
	local CH = 128
	local written = 0
	for cx = X0, X1 - 1, CH do
		for cz = Z0, Z1 - 1, CH do
			local reg = Region3.new(V(cx, Y0, cz), V(cx + CH, Y1, cz + CH))
			local mats, occ = T:ReadVoxels(reg, 4)
			local sx, sy, sz = mats.Size.X, mats.Size.Y, mats.Size.Z
			local changed = false
			for ix = 1, sx do
				for iz = 1, sz do
					local x, z = cx + (ix - 0.5) * 4, cz + (iz - 0.5) * 4
					local id = cellAt(g, x, z)
					if id and g.fill[id] then
						local h = g.h[id]
						local e = math.clamp((shape(x, z) - 0.86) / 0.14, 0, 1)
						local tm = topMaterial(x, z, h, e)
						for iy = 1, sy do
							local yb = Y0 + (iy - 1) * 4
							if yb + 4 <= h then
								mats[ix][iy][iz] = (h - yb > 8) and Enum.Material.Rock or tm
								occ[ix][iy][iz] = 1
							elseif yb < h then
								mats[ix][iy][iz] = tm
								occ[ix][iy][iz] = math.clamp((h - yb) / 4, 0.05, 1)
							elseif h >= M.SeaLevel + 0.5 and mats[ix][iy][iz] == Enum.Material.Water then
								mats[ix][iy][iz] = Enum.Material.Air
								occ[ix][iy][iz] = 0
							end
						end
						changed = true
					end
				end
			end
			if changed then
				T:WriteVoxels(reg, 4, mats, occ)
				written += 1
			end
			task.wait()
		end
	end
	return "blocos escritos=" .. written
end

-- cabeça/pescoço (e o que depende da posição deles) vão para fora das costas; patas e cauda para o novo perímetro
function M.MoveBody(): string
	local C = workspace.World.Creature
	if C:GetAttribute("Rebuilt") then return "já movido" end
	local out = {}
	local dHead = V(0, 0, -470)
	local function shift(inst: Instance?, d: Vector3, label: string)
		if not inst then table.insert(out, label .. ": faltando") return end
		if inst:IsA("Model") then inst:PivotTo(inst:GetPivot() + d)
		elseif inst:IsA("BasePart") then inst.CFrame += d end
		table.insert(out, label .. " ok")
	end
	shift(C:FindFirstChild("Head"), dHead, "Head")
	shift(C.Body:FindFirstChild("Neck"), dHead, "Neck")
	for _, p in C.Collision:GetChildren() do shift(p, dHead, "Col." .. p.Name) end
	for _, z in CollectionService:GetTagged("SecretZone") do
		if z:IsDescendantOf(workspace) and z:GetAttribute("SecretId") == "GiantsBreath" then shift(z, dHead, "Zone.GiantsBreath") end
	end
	local rh = workspace.World:FindFirstChild("Zones") and workspace.World.Zones:FindFirstChild("Region_Head")
	shift(rh, dHead, "Region_Head")
	-- patas: radialmente para o perímetro, ampliadas 1.7x
	local LEGS = { Leg_FL = V(-700, -52, -330), Leg_FR = V(700, -52, -300), Leg_BL = V(-678, -56, 440), Leg_BR = V(678, -56, 446) }
	for name, target in LEGS do
		local leg = C.Body:FindFirstChild(name) :: Model?
		if leg then
			leg:ScaleTo(1.7)
			leg:PivotTo(CFrame.new(target) * (leg:GetPivot() - leg:GetPivot().Position))
			table.insert(out, name .. " ok")
		end
	end
	local tail = C:FindFirstChild("Tail") :: Model?
	if tail then
		tail:ScaleTo(1.8)
		tail:PivotTo(CFrame.new(-70, -50, 830) * (tail:GetPivot() - tail:GetPivot().Position))
		table.insert(out, "Tail ok")
	end
	C:SetAttribute("Rebuilt", true)
	return table.concat(out, ", ")
end

return M
