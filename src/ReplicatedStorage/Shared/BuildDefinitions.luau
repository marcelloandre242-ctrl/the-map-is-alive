--!strict
-- BuildDefinitions: peças construíveis da fortaleza + construtor visual compartilhado (servidor cria a peça real,
-- cliente usa o mesmo modelo como pré-visualização). Size = caixa de colisão (posição = centro dessa caixa).
export type Build = {
	Id: string,
	Name: string,
	Category: string,
	Size: Vector3,
	Cost: { [string]: number },
	Max: number,
	Station: string?,
	Order: number,
	Desc: string,
	Requires: string?, -- marco de campanha
}

local Builds: { [string]: Build } = {
	Workbench = { Id = "Workbench", Name = "Workbench", Category = "Production", Size = Vector3.new(6, 3.5, 3), Cost = { Wood = 12, Stone = 4 }, Max = 2, Station = "Workbench", Order = 1, Desc = "Unlocks better recipes." },
	WoodFloor = { Id = "WoodFloor", Name = "Wooden Floor", Category = "Structure", Size = Vector3.new(8, 1, 8), Cost = { Wood = 4 }, Max = 120, Order = 2, Desc = "Base of every shelter." },
	WoodWall = { Id = "WoodWall", Name = "Wooden Wall", Category = "Structure", Size = Vector3.new(8, 8, 1), Cost = { Wood = 4 }, Max = 160, Order = 3, Desc = "Place on floor edges." },
	WoodRoof = { Id = "WoodRoof", Name = "Wooden Roof", Category = "Structure", Size = Vector3.new(8, 1, 8), Cost = { Wood = 3, Fiber = 2 }, Max = 120, Order = 4, Desc = "Rests on top of walls." },
	Campfire = { Id = "Campfire", Name = "Campfire", Category = "Production", Size = Vector3.new(4, 2, 4), Cost = { Wood = 6, Stone = 4 }, Max = 4, Order = 5, Desc = "Light for the night. Restores courage nearby." },
	CrystalLantern = { Id = "CrystalLantern", Name = "Crystal Lantern", Category = "Crystal", Size = Vector3.new(1.6, 6, 1.6), Cost = { Crystal = 6, Wood = 3 }, Max = 20, Order = 6, Desc = "Crystal light for your fortress." },
	Purifier = { Id = "Purifier", Name = "Basic Purifier", Category = "Crystal", Size = Vector3.new(4, 5, 4), Cost = { Crystal = 12, Stone = 6, Fiber = 4 }, Max = 2, Station = "Purifier", Order = 7, Desc = "Slowly lowers Corruption. Purifies crystals." },
	GreaterPurifier = { Id = "GreaterPurifier", Name = "Greater Purifier", Category = "Crystal", Size = Vector3.new(5, 7, 5), Cost = { PureCrystal = 6, Crystal = 20, IronOre = 6 }, Max = 1, Station = "Purifier", Order = 8, Requires = "ForestCore", Desc = "Strong purification. Unlocked by the first Vital Core." },
}

local M = {}
M.Builds = Builds

function M.Get(id: any): Build?
	if type(id) ~= "string" then return nil end
	return Builds[id]
end

function M.List(): { Build }
	local l = {}
	for _, b in Builds do table.insert(l, b) end
	table.sort(l, function(a, b) return a.Order < b.Order end)
	return l
end

-- tamanho efetivo após rotação (0..3 = 0/90/180/270 graus)
function M.RotatedSize(size: Vector3, rot: number): Vector3
	if rot % 2 == 1 then return Vector3.new(size.Z, size.Y, size.X) end
	return size
end

-- Encaixe compartilhado (cliente pré-visualiza, servidor decide): X/Z na grade relativa ao centro da placa, Y em 0,25
-- (alturas como 3,5 da Workbench exigem centro em .25)
function M.Snap(pos: Vector3, plate: BasePart, grid: number): Vector3
	local o = plate.Position
	local x = math.round((pos.X - o.X) / grid) * grid + o.X
	local z = math.round((pos.Z - o.Z) / grid) * grid + o.Z
	return Vector3.new(x, math.round(pos.Y * 4) / 4, z)
end

-- peça construída (modelo direto dentro da pasta Fortress com PieceId)
local function pieceOf(p: Instance, fortress: Instance): Model?
	local m = p.Parent
	if m and m:IsA("Model") and m.Parent == fortress and m:GetAttribute("PieceId") ~= nil then return m end
	return nil
end
M.PieceOf = pieceOf

-- Regras geométricas (mesmas no cliente e no servidor). exclude = personagens/fantasma a ignorar.
-- Retorna (ok, motivo, cframe, tamanho)
function M.Validate(id: string, center: Vector3, rot: number, plate: BasePart, fortress: Instance, maxHeight: number, exclude: { Instance }, ignore: Model?): (boolean, string?, CFrame?, Vector3?)
	local def = Builds[id]
	if not def then return false, "invalid" end
	local size = M.RotatedSize(def.Size, rot)
	local cf = CFrame.new(center) * CFrame.Angles(0, rot * math.pi / 2, 0)
	local top = plate.Position.Y + plate.Size.Y / 2
	local rel = plate.CFrame:PointToObjectSpace(center)
	if math.abs(rel.X) + size.X / 2 > plate.Size.X / 2 + 0.01 or math.abs(rel.Z) + size.Z / 2 > plate.Size.Z / 2 + 0.01 then
		return false, "Outside the fortress area", cf, size
	end
	local bottom = center.Y - size.Y / 2
	if bottom < top - 0.01 or center.Y + size.Y / 2 > top + maxHeight then
		return false, "Too high or too low", cf, size
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { plate, fortress }
	local supported = false
	local ix, iz = math.max(0, size.X / 2 - 0.3), math.max(0, size.Z / 2 - 0.3)
	for _, off in { Vector3.zero, Vector3.new(ix, 0, iz), Vector3.new(-ix, 0, iz), Vector3.new(ix, 0, -iz), Vector3.new(-ix, 0, -iz) } do
		local hit = workspace:Raycast(Vector3.new(center.X + off.X, bottom + 0.3, center.Z + off.Z), Vector3.new(0, -0.8, 0), rp)
		if hit and not (ignore and hit.Instance:IsDescendantOf(ignore)) then
			supported = true
			break
		end
	end
	if not supported then return false, "Needs support below", cf, size end
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = exclude
	for _, p in workspace:GetPartBoundsInBox(cf, size - Vector3.new(0.2, 0.2, 0.2), op) do
		if p ~= plate and not (ignore and p:IsDescendantOf(ignore)) then
			if pieceOf(p, fortress) or p.CanCollide then
				return false, "Blocked by something", cf, size
			end
		end
	end
	return true, nil, cf, size
end

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, collide: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.Anchored = true
	p.CanCollide = collide ~= false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local WOOD = Color3.fromRGB(176, 122, 76)
local WOOD_DARK = Color3.fromRGB(120, 80, 50)
local THATCH = Color3.fromRGB(196, 170, 96)
local STONE = Color3.fromRGB(140, 140, 150)

-- Constrói o modelo centrado em CFrame.identity (o chamador faz PivotTo). PrimaryPart = caixa de colisão.
function M.Make(id: string): Model?
	local def = Builds[id]
	if not def then return nil end
	local m = Instance.new("Model")
	m.Name = id
	local s = def.Size
	local I = CFrame.identity
	if id == "WoodFloor" then
		m.PrimaryPart = part(m, "Main", s, I, WOOD, Enum.Material.WoodPlanks)
	elseif id == "WoodWall" then
		m.PrimaryPart = part(m, "Main", s, I, WOOD, Enum.Material.WoodPlanks)
		part(m, "Beam", Vector3.new(s.X, 0.6, s.Z + 0.3), CFrame.new(0, s.Y / 2 - 0.3, 0), WOOD_DARK, Enum.Material.Wood, false)
	elseif id == "WoodRoof" then
		m.PrimaryPart = part(m, "Main", s, I, THATCH, Enum.Material.Fabric)
	elseif id == "Workbench" then
		local hb = part(m, "Hitbox", s, I, WOOD, Enum.Material.Wood)
		hb.Transparency = 1
		m.PrimaryPart = hb
		part(m, "Top", Vector3.new(s.X, 0.6, s.Z), CFrame.new(0, s.Y / 2 - 0.3, 0), WOOD, Enum.Material.WoodPlanks, false)
		for _, x in { -1, 1 } do
			part(m, "Leg", Vector3.new(0.6, s.Y - 0.6, s.Z - 0.6), CFrame.new(x * (s.X / 2 - 0.5), -0.3, 0), WOOD_DARK, Enum.Material.Wood, false)
		end
		part(m, "Saw", Vector3.new(1.6, 0.15, 0.8), CFrame.new(1.2, s.Y / 2 + 0.08, 0), STONE, Enum.Material.Slate, false)
	elseif id == "Campfire" then
		local hb = part(m, "Hitbox", s, I, STONE, Enum.Material.Slate)
		hb.Transparency = 1
		hb.CanCollide = false
		m.PrimaryPart = hb
		part(m, "Stones", Vector3.new(0.6, s.X, s.Z), CFrame.new(0, -s.Y / 2 + 0.3, 0) * CFrame.Angles(0, 0, math.rad(90)), STONE, Enum.Material.Slate, false).Shape = Enum.PartType.Cylinder
		for i = 0, 2 do
			local a = math.rad(i * 60)
			part(m, "Log", Vector3.new(3, 0.5, 0.5), CFrame.new(0, -s.Y / 2 + 0.8, 0) * CFrame.Angles(0, a, math.rad(18)), WOOD_DARK, Enum.Material.Wood, false)
		end
		local core = part(m, "Core", Vector3.new(0.6, 0.6, 0.6), CFrame.new(0, -s.Y / 2 + 1.1, 0), Color3.fromRGB(255, 150, 60), Enum.Material.Neon, false)
		local fire = Instance.new("Fire")
		fire.Size = 4
		fire.Heat = 7
		fire.Parent = core
		local light = Instance.new("PointLight")
		light.Range = 22
		light.Brightness = 2
		light.Color = Color3.fromRGB(255, 170, 90)
		light.Shadows = false
		light.Parent = core
	end
	if id == "CrystalLantern" then
		local hb = part(m, "Hitbox", s, I, WOOD_DARK, Enum.Material.Wood)
		hb.Transparency = 1
		m.PrimaryPart = hb
		part(m, "Post", Vector3.new(0.5, s.Y - 1.2, 0.5), CFrame.new(0, -0.6, 0), WOOD_DARK, Enum.Material.Wood, false)
		part(m, "Base", Vector3.new(1.6, 0.4, 1.6), CFrame.new(0, -s.Y / 2 + 0.2, 0), STONE, Enum.Material.Slate, false)
		local gem = part(m, "Gem", Vector3.new(0.8, 1.2, 0.8), CFrame.new(0, s.Y / 2 - 0.8, 0) * CFrame.Angles(0, math.rad(45), 0), Color3.fromRGB(80, 230, 220), Enum.Material.Neon, false)
		local l = Instance.new("PointLight") l.Range = 20 l.Brightness = 1.6 l.Color = Color3.fromRGB(110, 240, 230) l.Shadows = false l.Parent = gem
	elseif id == "Purifier" or id == "GreaterPurifier" then
		local big = id == "GreaterPurifier"
		local hb = part(m, "Hitbox", s, I, STONE, Enum.Material.Slate)
		hb.Transparency = 1
		m.PrimaryPart = hb
		part(m, "Base", Vector3.new(s.X, 1, s.Z), CFrame.new(0, -s.Y / 2 + 0.5, 0), STONE, Enum.Material.Slate, false)
		for _, sx in { -1, 1 } do
			part(m, "Arm", Vector3.new(0.5, s.Y - 1.5, 0.5), CFrame.new(sx * (s.X / 2 - 0.5), 0.2, 0), big and Color3.fromRGB(200, 170, 90) or WOOD_DARK, Enum.Material.Metal, false)
		end
		local orb = part(m, "Orb", Vector3.new(1.8, 1.8, 1.8) * (big and 1.4 or 1), CFrame.new(0, 0.6, 0), big and Color3.fromRGB(240, 255, 255) or Color3.fromRGB(80, 230, 220), Enum.Material.Neon, false)
		orb.Shape = Enum.PartType.Ball
		local l = Instance.new("PointLight") l.Range = big and 26 or 16 l.Brightness = 1.4 l.Color = orb.Color l.Shadows = false l.Parent = orb
	end
	m.WorldPivot = I
	return m
end

return M
