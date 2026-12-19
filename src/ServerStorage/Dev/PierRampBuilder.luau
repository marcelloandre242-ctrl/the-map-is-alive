--!strict
-- PierRampBuilder (EDIT-TIME): trilha em rampa do fim do Píer de Chegada (nível do mar) até o planalto.
-- O deque fica em y≈-39 e o barranco sobe ~50 studs logo atrás; a trilha é ESCAVADA no Terrain (Air acima,
-- Ground no piso, Rock embaixo) em linha reta na direção do PathTop, ~22°, 14 studs de largura, com cerca e lanternas.
-- Desfazer: o Terrain anterior fica em ServerStorage._Arquivado.Fase8_PierRampTerrain (TerrainRegion) -> Restore().
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local M = {}
local V = Vector3.new
local CF = CFrame.new
local rgb = Color3.fromRGB

local WIDTH = 14
local STEP = 2

local function plan()
	local pier = workspace.World.Landmarks:FindFirstChild("PierDeChegada")
	local deck = pier and pier:FindFirstChild("Deck")
	local top = pier and pier:GetAttribute("PathTop")
	assert(deck and deck:IsA("BasePart") and typeof(top) == "Vector3", "píer sem Deck/PathTop")
	local deckEnd = (deck.CFrame * CF(0, 0, deck.Size.Z / 2)).Position
	local flat = V(top.X - deckEnd.X, 0, top.Z - deckEnd.Z).Unit
	local startY = deckEnd.Y + deck.Size.Y / 2
	-- termina onde a rampa (≈22°) encontra o chão natural
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { workspace.Terrain }
	local slope = math.tan(math.rad(22))
	local len = 40
	for d = 40, 220, 2 do
		local p = deckEnd + flat * d
		local h = workspace:Raycast(V(p.X, 400, p.Z), V(0, -600, 0), rp)
		local gy = h and h.Position.Y or -40
		if startY + d * slope >= gy - 0.5 then len = d break end
		len = d
	end
	return deckEnd, flat, startY, slope, len
end

function M.Build(): string
	local lm = workspace.World.Landmarks
	if lm:FindFirstChild("TrilhaDoPier") then return "já construída" end
	local deckEnd, flat, startY, slope, len = plan()
	local T = workspace.Terrain
	-- backup do Terrain da área
	local endP = deckEnd + flat * len
	local minP = V(math.min(deckEnd.X, endP.X) - 20, -60, math.min(deckEnd.Z, endP.Z) - 20)
	local maxP = V(math.max(deckEnd.X, endP.X) + 20, startY + len * slope + 70, math.max(deckEnd.Z, endP.Z) + 20)
	local function cell(v: Vector3): Vector3int16
		return Vector3int16.new(math.floor(v.X / 4), math.floor(v.Y / 4), math.floor(v.Z / 4))
	end
	local cMin, cMax = cell(minP), cell(maxP)
	local arch = ServerStorage:FindFirstChild("_Arquivado") or Instance.new("Folder")
	arch.Name = "_Arquivado"
	arch.Parent = ServerStorage
	if not arch:FindFirstChild("Fase8_PierRampTerrain") then
		local tr = T:CopyRegion(Region3int16.new(cMin, cMax))
		tr.Name = "Fase8_PierRampTerrain"
		tr:SetAttribute("CornerCell", V(cMin.X, cMin.Y, cMin.Z))
		tr.Parent = arch
	end
	local yaw = math.atan2(-flat.X, -flat.Z)
	for d = 0, len + 6, STEP do
		local y = startY + math.min(d, len) * slope
		local c = deckEnd + flat * d
		local rot = CF(c.X, 0, c.Z) * CFrame.Angles(0, yaw, 0)
		-- ar acima do piso (corta o barranco) e piso de terra + base de rocha
		T:FillBlock(rot + V(0, y + 20, 0), V(WIDTH, 40, STEP + 1), Enum.Material.Air)
		T:FillBlock(rot + V(0, y - 2, 0), V(WIDTH, 4, STEP + 1), Enum.Material.Ground)
		T:FillBlock(rot + V(0, y - 10, 0), V(WIDTH + 6, 12, STEP + 1), Enum.Material.Rock)
	end
	-- cerca e lanternas
	local m = Instance.new("Model")
	m.Name = "TrilhaDoPier"
	m:SetAttribute("Landmark", "Trilha do Píer")
	local side = flat:Cross(V(0, 1, 0))
	local i = 0
	for d = 4, len, 8 do
		i += 1
		local y = startY + d * slope
		for _, s in { -1, 1 } do
			local base = deckEnd + flat * d + side * s * (WIDTH / 2 - 2.0) -- dentro do corte (o Terrain liso invade a borda)
			local post = Instance.new("Part")
			post.Name = "FencePost"
			post.Anchored, post.Size = true, V(0.6, 3.4, 0.6)
			post.CFrame = CF(base.X, y + 1.5, base.Z)
			post.Color, post.Material = rgb(110, 78, 52), Enum.Material.Wood
			post.Parent = m
			if d + 8 <= len then
				local nb = deckEnd + flat * (d + 8) + side * s * (WIDTH / 2 - 2.0)
				local a, b = V(base.X, y + 2.6, base.Z), V(nb.X, startY + (d + 8) * slope + 2.6, nb.Z)
				local rail = Instance.new("Part")
				rail.Name = "FenceRail"
				rail.Anchored, rail.Size = true, V(0.3, 0.3, (b - a).Magnitude)
				rail.CFrame = CFrame.lookAt((a + b) / 2, b)
				rail.Color, rail.Material = rgb(124, 88, 58), Enum.Material.Wood
				rail.Parent = m
			end
			if i % 3 == 1 and s == 1 then
				local lamp = Instance.new("Part")
				lamp.Name = "Lantern"
				lamp.Anchored, lamp.CanCollide, lamp.Size = true, false, V(0.7, 0.9, 0.7)
				lamp.CFrame = CF(base.X, y + 3.7, base.Z)
				lamp.Color, lamp.Material = rgb(255, 205, 120), Enum.Material.Neon
				local l = Instance.new("PointLight")
				l.Color, l.Range, l.Brightness, l.Shadows = rgb(255, 200, 120), 18, 1.3, false
				l.Parent = lamp
				lamp.Parent = m
				CollectionService:AddTag(lamp, "NightLight")
			end
		end
	end
	m.Parent = lm
	return string.format("trilha: %.0f studs, de y=%.1f até y=%.1f (%.0f°), %d peças de cerca/luz", len, startY, startY + len * slope, math.deg(math.atan(slope)), #m:GetChildren())
end

function M.Restore(): string
	local arch = ServerStorage:FindFirstChild("_Arquivado")
	local tr = arch and arch:FindFirstChild("Fase8_PierRampTerrain")
	if not (tr and tr:IsA("TerrainRegion")) then return "sem backup" end
	local c = tr:GetAttribute("CornerCell") :: Vector3
	workspace.Terrain:PasteRegion(tr, Vector3int16.new(c.X, c.Y, c.Z), true)
	local m = workspace.World.Landmarks:FindFirstChild("TrilhaDoPier")
	if m then m.Parent = arch end
	return "terreno restaurado"
end

return M
