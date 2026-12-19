--!strict
-- PierBuilder (EDIT-TIME): píer de chegada no flanco do gigante + trilha em zigue-zague subindo o penhasco.
--   • Trilha: blocos de Terrain (Rock/Ground) que acompanham a encosta, subindo ~1 stud a cada 3,5 (andável), com guarda-corpo.
--   • Deque de madeira sobre a água (y do mar = -40), postes, lanternas (acendem à noite) e um barco atracado.
--   • Atributos no Model: Arrival (CFrame do deque) e BoatDock (CFrame do barco) — usados pela cutscene de abertura.
-- Uso: require(ServerStorage.Dev.PierBuilder:Clone()).Build(angleDeg?)
local CollectionService = game:GetService("CollectionService")

local M = {}
local T = workspace.Terrain
local V = Vector3.new
local CF = CFrame.new
local SEA = -40
local WOOD = Color3.fromRGB(122, 84, 54)
local WOOD_D = Color3.fromRGB(84, 56, 38)

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { T }
rp.IgnoreWater = true

local function P(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, collide: boolean?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CanCollide = collide ~= false
	p.CanQuery = collide ~= false
	p.CanTouch = false
	if shape then p.Shape = shape end
	p.Parent = parent
	return p
end

-- ponto da face do penhasco na altura y, na direção ang (raio horizontal de fora para dentro)
local function cliff(ang: number, y: number): Vector3?
	local dir = V(math.cos(ang), 0, math.sin(ang))
	local origin = V(0, y, 20) + dir * 1100
	local hit = workspace:Raycast(origin, -dir * 700, rp)
	return hit and hit.Position or nil
end

function M.Build(angleDeg: number?): string
	local root = workspace.World:FindFirstChild("Landmarks") or Instance.new("Folder")
	root.Name = "Landmarks"
	root.Parent = workspace.World
	if root:FindFirstChild("PierDeChegada") then return "já existe" end
	local m = Instance.new("Model")
	m.Name = "PierDeChegada"
	m:SetAttribute("Landmark", "Píer de Chegada")
	local ang = math.rad(angleDeg or 58)
	local bottom = cliff(ang, SEA + 2)
	if not bottom then return "penhasco não encontrado" end
	local outward = V(math.cos(ang), 0, math.sin(ang))
	local tangent = V(-outward.Z, 0, outward.X)
	-- trilha em zigue-zague: sobe ao longo da face; vira ao fim de cada lance
	local y = SEA + 1.5
	local a = ang
	local dirSign = 1
	local leg = 0
	local pathParts = 0
	local last: Vector3? = nil
	local topReached: Vector3? = nil
	for _ = 1, 400 do
		local c = cliff(a, y + 2)
		if not c then
			topReached = last
			break
		end
		-- bloco da trilha encostado na face (sem vão): 7 de largura, topo em y
		local outw = V(math.cos(a), 0, math.sin(a))
		local center = V(c.X, y - 1.5, c.Z) + outw * 2.5
		T:FillBlock(CFrame.lookAt(center, center + outw), V(7, 3, 5), Enum.Material.Ground)
		T:FillBlock(CFrame.lookAt(center - V(0, 3, 0), center - V(0, 3, 0) + outw), V(7.5, 3.5, 5.5), Enum.Material.Rock)
		pathParts += 1
		last = V(c.X, y, c.Z) + outw * 2.5
		-- guarda-corpo do lado do mar (a cada 3 passos)
		if pathParts % 3 == 0 then
			local pp = last + outw * 3.2
			P(m, "RailPost", V(0.5, 3.4, 0.5), CF(pp + V(0, 1.7, 0)), WOOD_D, Enum.Material.Wood)
		end
		-- avança 3.5 studs ao longo da face e sobe 1
		local R = (V(c.X, 0, c.Z) - V(0, 0, 20)).Magnitude
		a += dirSign * (3.5 / math.max(R, 50))
		y += 1
		leg += 1
		if leg >= 16 then -- vira: zigue-zague
			leg = 0
			dirSign = -dirSign
		end
		task.wait()
	end
	-- deque sobre a água, saindo da base da trilha
	local base = V(bottom.X, SEA, bottom.Z) + outward * 4
	local deckCF = CFrame.lookAt(base + outward * 17 + V(0, 1.2, 0), base + outward * 40 + V(0, 1.2, 0))
	P(m, "Deck", V(10, 0.8, 34), deckCF, WOOD, Enum.Material.WoodPlanks)
	for k = -2, 2 do
		for _, sx in { -1, 1 } do
			P(m, "Pile", V(1, 9, 1), deckCF * CF(sx * 4.6, -4, k * 7.5), WOOD_D, Enum.Material.Wood, true, Enum.PartType.Block)
		end
	end
	for _, sx in { -1, 1 } do
		P(m, "DeckRail", V(0.4, 0.4, 34), deckCF * CF(sx * 4.8, 2.6, 0), WOOD_D, Enum.Material.Wood)
		for k = -2, 2 do P(m, "DeckPost", V(0.5, 2.8, 0.5), deckCF * CF(sx * 4.8, 1.4, k * 8), WOOD_D, Enum.Material.Wood) end
	end
	for _, z in { -14, 14 } do
		local pole = P(m, "LampPole", V(0.5, 7, 0.5), deckCF * CF(4.6, 3.9, z), WOOD_D, Enum.Material.Wood)
		local lamp = P(m, "Lantern", V(0.9, 1.1, 0.9), pole.CFrame * CF(0, 3.6, 0), Color3.fromRGB(255, 210, 130), Enum.Material.Neon, false)
		local l = Instance.new("PointLight")
		l.Color, l.Range, l.Brightness, l.Shadows = Color3.fromRGB(255, 200, 120), 20, 1.6, false
		l.Parent = lamp
		CollectionService:AddTag(lamp, "NightLight")
	end
	-- barco atracado (o mesmo modelo é usado pela cutscene)
	local boatCF = deckCF * CF(-10, -0.6, 6) * CFrame.Angles(0, math.rad(180), 0)
	local boat = Instance.new("Model")
	boat.Name = "Boat"
	local hull = P(boat, "Hull", V(7, 3, 18), boatCF * CF(0, 0, 0), Color3.fromRGB(110, 70, 44), Enum.Material.WoodPlanks)
	P(boat, "Bow", V(7, 3, 5), boatCF * CF(0, 0, -11.5) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(110, 70, 44), Enum.Material.WoodPlanks).Name = "Bow"
	local bow = boat:FindFirstChild("Bow") :: BasePart
	local w = Instance.new("WedgePart")
	w.Name = "BowWedge"
	w.Anchored = true
	w.Size = V(7, 3, 5)
	w.CFrame = bow.CFrame
	w.Color = bow.Color
	w.Material = Enum.Material.WoodPlanks
	w.Parent = boat
	bow:Destroy()
	P(boat, "Trim", V(7.2, 0.4, 18.2), boatCF * CF(0, 1.5, 0), WOOD_D, Enum.Material.Wood)
	local mast = P(boat, "Mast", V(0.7, 14, 0.7), boatCF * CF(0, 8, -1), WOOD_D, Enum.Material.Wood)
	P(boat, "Sail", V(0.2, 9, 8), mast.CFrame * CF(0, 1.5, 0) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(236, 226, 200), Enum.Material.Fabric, false)
	P(boat, "Flag", V(0.1, 1.2, 2.2), mast.CFrame * CF(0, 7.4, 1.1), Color3.fromRGB(60, 140, 200), Enum.Material.Fabric, false)
	boat.PrimaryPart = hull
	boat.Parent = m
	m:SetAttribute("Arrival", deckCF)
	m:SetAttribute("BoatDock", boatCF)
	if topReached then m:SetAttribute("PathTop", topReached) end
	m.PrimaryPart = m:FindFirstChild("Deck") :: BasePart
	m.Parent = root
	return string.format("píer ok: trilha=%d blocos, topo=%s", pathParts, tostring(topReached))
end

return M
