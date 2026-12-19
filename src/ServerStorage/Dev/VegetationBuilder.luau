--!strict
-- VegetationBuilder (EDIT-TIME): troca as árvores-esfera por malhas estilizadas por bioma (ReplicatedStorage.Assets3D.Vegetation)
-- e espalha vegetação rasteira. Mantém a COLETA: o Model do nó (tag ResourceNode, NodeType=Tree) continua o mesmo,
-- só as peças visuais mudam (novas MeshParts "Trunk"/"Leaves", PrimaryPart = Trunk). Peças antigas vão para
-- ServerStorage._Arquivado.Fase2_OldTreeParts (não são apagadas).
--   Floresta / ilha principal / vila: Carvalho (70%) e Bétula • Highlands: Pinheiro do vento • Ruins: Oliveira antiga
--   • Scar: Árvore morta corrompida • Árvores infectadas (tag InfectedTree): forma corrompida ativa + forma saudável
--     guardada invisível em "HealthyForm" (CorruptionTerrainService troca as duas na purificação).
-- Uso: require(ServerStorage.Dev.VegetationBuilder:Clone()).Build()
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Islands = require(ReplicatedStorage.Shared.IslandDefinitions)

local M = {}
local V = Vector3.new
local VEG = ReplicatedStorage.Assets3D.Vegetation

local tparams = RaycastParams.new()
tparams.FilterType = Enum.RaycastFilterType.Include
tparams.FilterDescendantsInstances = { workspace.Terrain }
local function ground(x: number, z: number): (number?, Enum.Material?)
	local h = workspace:Raycast(V(x, 400, z), V(0, -800, 0), tparams)
	if not h then return nil, nil end
	return h.Position.Y, h.Material
end

-- espécie + faixa de escala (altura final ~13-20 studs)
local BIOME = {
	Forest = { { "Oak", 0.7, 0.75, 1.05 }, { "Birch", 0.3, 1.25, 1.6 } },
	Main = { { "Oak", 0.65, 0.7, 1.0 }, { "Birch", 0.35, 1.2, 1.5 } },
	Highlands = { { "WindPine", 1, 1.4, 1.85 } },
	Ruins = { { "Olive", 1, 0.75, 1.0 } },
	Scar = { { "DeadCorrupt", 1, 0.8, 1.05 } },
}

local function biomeAt(pos: Vector3): string
	local isl = Islands.At(pos)
	return isl and isl.Id or "Main"
end

local function pick(rng: Random, list)
	local r = rng:NextNumber()
	for _, e in list do
		r -= e[2]
		if r <= 0 then return e end
	end
	return list[1]
end

-- clona a malha, escala, gira e assenta no chão (base levemente enterrada: sem flutuar)
local function placed(species: string, scale: number, yaw: number, pos: Vector3): Model
	local src = VEG:FindFirstChild(species) :: Model
	local c = src:Clone()
	c:ScaleTo(scale)
	local y = ground(pos.X, pos.Z) or pos.Y
	c:PivotTo(CFrame.new(pos.X, y, pos.Z) * CFrame.Angles(0, yaw, 0))
	local cf, size = c:GetBoundingBox()
	c:PivotTo(c:GetPivot() + V(0, (y - 0.5) - (cf.Position.Y - size.Y / 2), 0))
	-- achata: as malhas geradas vêm dentro de sub-modelos; Trunk/Leaves precisam ser filhos diretos
	for _, p in c:GetDescendants() do
		if p:IsA("BasePart") and p.Parent ~= c then p.Parent = c end
	end
	for _, ch in c:GetChildren() do
		if not ch:IsA("BasePart") then ch:Destroy() end
	end
	for _, p in c:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanTouch = false
			if p.Name == "Trunk" then
				p.CanCollide = true
				p.CanQuery = true
				if p:IsA("MeshPart") then p.CollisionFidelity = Enum.CollisionFidelity.Hull end
			else
				p.CanCollide = false
				p.CanQuery = false
			end
		end
	end
	return c
end

local function archive(parts: { Instance }, origin: string)
	local arch = ServerStorage:FindFirstChild("_Arquivado") or Instance.new("Folder")
	arch.Name = "_Arquivado"
	arch.Parent = ServerStorage
	local f = arch:FindFirstChild("Fase2_OldTreeParts") or Instance.new("Folder")
	f.Name = "Fase2_OldTreeParts"
	f.Parent = arch
	for _, p in parts do
		p:SetAttribute("ArchivedFrom", origin)
		p.Parent = f
	end
end

local function reshapeNode(node: Model, rng: Random): string
	if node:GetAttribute("VegSpecies") then return "skip" end
	local pivot = node:GetPivot().Position
	local biome = biomeAt(pivot)
	local infected = CollectionService:HasTag(node, "InfectedTree")
	local e = pick(rng, BIOME[biome] or BIOME.Main)
	local species = e[1]
	local scale = rng:NextNumber(e[3], e[4])
	local yaw = rng:NextNumber() * math.pi * 2
	-- remove as peças antigas (arquivadas), mantém prompts/atributos/tags do nó
	local old = {}
	for _, c in node:GetChildren() do
		if c:IsA("BasePart") or c.Name == "Infection" then table.insert(old, c) end
	end
	for _, c in old do
		for _, pp in c:GetDescendants() do
			if pp:IsA("ProximityPrompt") then pp.Parent = nil end -- recriado pelo HarvestService no PrimaryPart novo
		end
	end
	archive(old, node:GetFullName())
	local active = placed(infected and "DeadCorrupt" or species, infected and rng:NextNumber(0.75, 0.95) or scale, yaw, pivot)
	for _, p in active:GetChildren() do p.Parent = node end
	active:Destroy()
	node.PrimaryPart = node:FindFirstChild("Trunk") :: BasePart
	if infected then
		-- forma saudável guardada (invisível e sem colisão) para a cura
		local healthy = placed(species, scale, yaw, pivot)
		local hf = Instance.new("Folder")
		hf.Name = "HealthyForm"
		for _, p in healthy:GetChildren() do
			if p:IsA("BasePart") then
				p:SetAttribute("HealthyCollide", p.CanCollide)
				p.Transparency = 1
				p.CanCollide = false
				p:SetAttribute("BaseT", 1)
				p:SetAttribute("BaseC", false)
			end
			p.Parent = hf
		end
		healthy:Destroy()
		hf.Parent = node
		node:SetAttribute("HealthySpecies", species)
	end
	node:SetAttribute("VegSpecies", infected and "DeadCorrupt" or species)
	return biome .. ":" .. (infected and "Infected" or species)
end

local function decoTree(old: Model, rng: Random): string
	-- árvores decorativas (vila): mesma posição, malha nova, sem coleta
	local pos = old:GetPivot().Position
	local e = pick(rng, BIOME.Main)
	local m = placed(e[1], rng:NextNumber(e[3], e[4]) * 0.9, rng:NextNumber() * math.pi * 2, pos)
	m.Name = "Tree"
	m:SetAttribute("VegSpecies", e[1])
	m.Parent = old.Parent
	archive({ old }, old:GetFullName())
	return e[1]
end

-- vegetação rasteira: só em Grass/LeafyGrass saudável, fora de caminhos, água, construções e zonas corrompidas
local function undergrowth(rng: Random, center: Vector3, radius: number, n: number, folder: Folder): number
	local placedN = 0
	local src = VEG:FindFirstChild("Undergrowth") :: Model
	local zones = CollectionService:GetTagged("CorruptionZone")
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = { workspace.Terrain }
	for _ = 1, n * 3 do
		if placedN >= n then break end
		local a, d = rng:NextNumber() * math.pi * 2, math.sqrt(rng:NextNumber()) * radius
		local x, z = center.X + math.cos(a) * d, center.Z + math.sin(a) * d
		local y, mat = ground(x, z)
		if y and (mat == Enum.Material.Grass or mat == Enum.Material.LeafyGrass) then
			local ok = true
			for _, zp in zones do
				if zp:IsA("BasePart") and (Vector3.new(zp.Position.X, 0, zp.Position.Z) - V(x, 0, z)).Magnitude < ((zp:GetAttribute("Radius") or 0) :: number) + 4 then ok = false break end
			end
			if ok and #workspace:GetPartBoundsInBox(CFrame.new(x, y + 2, z), V(3, 3, 3), op) == 0 then
				local c = src:Clone()
				c:ScaleTo(rng:NextNumber(0.9, 1.7))
				c:PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, rng:NextNumber() * 6.28, 0))
				local cf, size = c:GetBoundingBox()
				c:PivotTo(c:GetPivot() + V(0, (y - 0.15) - (cf.Position.Y - size.Y / 2), 0))
				for _, p in c:GetDescendants() do
					if p:IsA("BasePart") then p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false end
				end
				c.Parent = folder
				placedN += 1
			end
		end
	end
	return placedN
end

-- infecta árvores já convertidas dentro do raio das manchas (forma atual vira HealthyForm; ativa = morta corrompida)
function M.InfectPatches(): string
	local rng = Random.new(77)
	local n = 0
	local L = workspace.World:FindFirstChild("CorruptionLayer")
	if not L then return "sem CorruptionLayer" end
	for _, isl in L:GetChildren() do
		for _, f in isl:GetChildren() do
			local c = f:GetAttribute("Center") :: Vector3
			local r = 0
			for _, z in (f:FindFirstChild("Zones") :: Instance):GetChildren() do r = math.max(r, (z:GetAttribute("Radius") or 0) :: number) end
			for _, node in CollectionService:GetTagged("ResourceNode") do
				if node:IsA("Model") and node:IsDescendantOf(workspace) and node:GetAttribute("NodeType") == "Tree" and not CollectionService:HasTag(node, "InfectedTree") and node:GetAttribute("VegSpecies") ~= "DeadCorrupt" then
					local p = node:GetPivot().Position
					if (V(p.X, 0, p.Z) - V(c.X, 0, c.Z)).Magnitude <= r * 0.95 then
						local hf = Instance.new("Folder")
						hf.Name = "HealthyForm"
						local trunk = node:FindFirstChild("Trunk") :: BasePart?
						local base = trunk and trunk.Position or p
						for _, part in node:GetChildren() do
							if part:IsA("BasePart") then
								part:SetAttribute("HealthyCollide", part.CanCollide)
								part.Transparency = 1
								part.CanCollide = false
								part:SetAttribute("BaseT", 1)
								part:SetAttribute("BaseC", false)
								part.Parent = hf
							end
						end
						local dead = placed("DeadCorrupt", rng:NextNumber(0.7, 0.95), rng:NextNumber() * 6.28, V(base.X, p.Y, base.Z))
						for _, part in dead:GetChildren() do part.Parent = node end
						dead:Destroy()
						hf.Parent = node
						node.PrimaryPart = node:FindFirstChild("Trunk") :: BasePart
						node:SetAttribute("HealthySpecies", node:GetAttribute("VegSpecies"))
						node:SetAttribute("VegSpecies", "DeadCorrupt")
						node:SetAttribute("Island", f:GetAttribute("Island"))
						node:SetAttribute("Sector", f:GetAttribute("Sector"))
						CollectionService:AddTag(node, "InfectedTree")
						n += 1
					end
				end
			end
		end
	end
	return "infectadas agora: " .. n
end

-- correção de nós convertidos antes do achatamento (peças aninhadas em sub-modelos)
function M.FixNested(): string
	local fixed = 0
	local function flattenInto(container: Instance, hidden: boolean)
		for _, p in container:GetDescendants() do
			if p:IsA("BasePart") and p.Parent ~= container then
				p.Parent = container
				if hidden then
					if p:GetAttribute("HealthyCollide") == nil then p:SetAttribute("HealthyCollide", p.CanCollide) end
					p.Transparency = 1
					p.CanCollide = false
					p:SetAttribute("BaseT", 1)
					p:SetAttribute("BaseC", false)
				end
				fixed += 1
			end
		end
		for _, ch in container:GetChildren() do
			if not ch:IsA("BasePart") and ch.Name ~= "HealthyForm" and (ch:IsA("Model") or ch:IsA("Folder")) and #ch:GetDescendants() == 0 then ch:Destroy() end
		end
	end
	for _, m in workspace.World:GetDescendants() do
		if m:IsA("Model") and m:GetAttribute("VegSpecies") then
			local hf = m:FindFirstChild("HealthyForm")
			if hf then
				hf.Parent = nil
				flattenInto(hf, true)
			end
			flattenInto(m, false)
			if hf then hf.Parent = m end
			local trunk = m:FindFirstChild("Trunk")
			if trunk and trunk:IsA("BasePart") then m.PrimaryPart = trunk end
		end
	end
	return "peças achatadas: " .. fixed
end

function M.Build(): string
	local rng = Random.new(2026)
	local stats = {}
	local k = 0
	for _, n in CollectionService:GetTagged("ResourceNode") do
		if n:IsA("Model") and n:IsDescendantOf(workspace) and n:GetAttribute("NodeType") == "Tree" then
			local ok, r = pcall(reshapeNode, n, rng)
			local key = ok and r or ("ERRO " .. tostring(r))
			stats[key] = (stats[key] or 0) + 1
			k += 1
			if k % 15 == 0 then task.wait() end
		end
	end
	local village = workspace.World:FindFirstChild("Village")
	if village then
		for _, t in village:GetChildren() do
			if t:IsA("Model") and t.Name == "Tree" and not t:GetAttribute("VegSpecies") and not CollectionService:HasTag(t, "ResourceNode") then
				local ok, r = pcall(decoTree, t, rng)
				local key = "Village:" .. (ok and r or ("ERRO " .. tostring(r)))
				stats[key] = (stats[key] or 0) + 1
			end
		end
	end
	task.wait()
	-- rasteira (instâncias da mesma malha: barato para renderizar)
	local uf = workspace.World:FindFirstChild("Undergrowth") or Instance.new("Folder")
	uf.Name = "Undergrowth"
	uf.Parent = workspace.World
	local ug = 0
	local forest = Islands.Get("Forest")
	if forest then ug += undergrowth(rng, forest.Center, forest.Radius * 0.9, 90, uf :: Folder) end
	ug += undergrowth(rng, V(0, 0, 60), 230, 60, uf :: Folder)
	local ruins = Islands.Get("Ruins")
	if ruins then ug += undergrowth(rng, ruins.Center, ruins.Radius * 0.85, 25, uf :: Folder) end
	local out = {}
	for key, v in stats do table.insert(out, key .. "=" .. v) end
	table.sort(out)
	table.insert(out, "rasteira=" .. ug)
	return table.concat(out, " ")
end

return M
