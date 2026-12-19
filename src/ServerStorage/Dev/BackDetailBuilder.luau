--!strict
-- BackDetailBuilder (EDIT-TIME): dá vida às áreas NOVAS das costas do gigante (criadas pelo GiantBackBuilder).
--   • Bosques com clareiras (ruído) usando as malhas de Assets3D.Vegetation; espécie segue a ilha mais próxima.
--   • Vegetação rasteira só em grama; nada em caminhos, pele, rocha, água, flancos ou perto de construções.
--   • Rochedos de rocha/pele meio enterrados (Terrain: sem colisão estranha nem peças flutuando).
--   • Placas dorsais ao longo da crista da espinha (mesma pele das placas originais), algumas com cristal.
-- Decorativo: nada aqui é coleta. Tudo em workspace.World.BackDetail (.Clear() remove; rochedos de Terrain ficam).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Islands = require(ReplicatedStorage.Shared.IslandDefinitions)

local M = {}
local V = Vector3.new
local T = workspace.Terrain
local VEG = ReplicatedStorage.Assets3D.Vegetation
local SKIN = Color3.fromRGB(126, 110, 162)
local SKIN_D = Color3.fromRGB(98, 84, 132)

local AX, AZ, ZC, P = 720, 760, 20, 2.6
local function shape(x: number, z: number): number
	return (math.abs(x) / AX) ^ P + (math.abs(z - ZC) / AZ) ^ P
end

-- área NOVA = fora do disco central e fora do corpo original das ilhas
local function isNewBack(x: number, z: number): boolean
	if (V(x, 0, z) - V(0, 0, 20)).Magnitude < 235 then return false end
	for _, isl in Islands.List do
		if (V(x - isl.Center.X, 0, z - isl.Center.Z)).Magnitude < isl.Radius + 6 then return false end
	end
	return shape(x, z) < 0.84
end

local function nearestIsland(x: number, z: number): string
	local best, bd = "Main", (V(x, 0, z) - V(0, 0, 20)).Magnitude - 240
	for _, isl in Islands.List do
		local d = (V(x - isl.Center.X, 0, z - isl.Center.Z)).Magnitude - isl.Radius
		if d < bd then best, bd = isl.Id, d end
	end
	return best
end

local SPECIES = {
	Main = { { "Oak", 0.6, 0.75, 1.05 }, { "Birch", 0.4, 1.2, 1.55 } },
	Forest = { { "Oak", 0.65, 0.8, 1.1 }, { "Birch", 0.35, 1.25, 1.6 } },
	Highlands = { { "WindPine", 1, 1.4, 1.9 } },
	Ruins = { { "Olive", 0.75, 0.75, 1.0 }, { "Birch", 0.25, 1.1, 1.4 } },
	Scar = { { "DeadCorrupt", 1, 0.75, 1.0 } },
}

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { T }
local function ground(x: number, z: number): (number?, Enum.Material?, Vector3?)
	local h = workspace:Raycast(V(x, 400, z), V(0, -800, 0), rp)
	if not h or h.Material == Enum.Material.Water then return nil, nil, nil end
	return h.Position.Y, h.Material, h.Normal
end

local op = OverlapParams.new()
op.FilterType = Enum.RaycastFilterType.Exclude
local function clear(pos: Vector3, r: number): boolean
	op.FilterDescendantsInstances = { T, workspace.World:FindFirstChild("BackDetail") or T }
	return #workspace:GetPartBoundsInRadius(pos, r, op) == 0
end

local function flatten(c: Model)
	for _, p in c:GetDescendants() do
		if p:IsA("BasePart") and p.Parent ~= c then p.Parent = c end
	end
	for _, ch in c:GetChildren() do
		if not ch:IsA("BasePart") then ch:Destroy() end
	end
end

local function plant(species: string, scale: number, x: number, y: number, z: number, yaw: number, parent: Instance, collideTrunk: boolean)
	local c = (VEG:FindFirstChild(species) :: Model):Clone()
	flatten(c)
	c:ScaleTo(scale)
	c:PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0))
	local cf, size = c:GetBoundingBox()
	c:PivotTo(c:GetPivot() + V(0, (y - 0.4) - (cf.Position.Y - size.Y / 2), 0))
	for _, p in c:GetChildren() do
		if p:IsA("BasePart") then
			p.Anchored, p.CanTouch = true, false
			local solid = collideTrunk and p.Name == "Trunk"
			p.CanCollide, p.CanQuery = solid, solid
			if solid and p:IsA("MeshPart") then p.CollisionFidelity = Enum.CollisionFidelity.Hull end
		end
	end
	c.Parent = parent
end

local function folder(): Folder
	local f = workspace.World:FindFirstChild("BackDetail")
	if not f then
		f = Instance.new("Folder")
		f.Name = "BackDetail"
		f.Parent = workspace.World
	end
	return f :: Folder
end

function M.Groves(): string
	local f = folder()
	local trees = Instance.new("Folder") trees.Name = "Trees" trees.Parent = f
	local under = Instance.new("Folder") under.Name = "Undergrowth" under.Parent = f
	local rng = Random.new(909)
	local nT, nU, k = 0, 0, 0
	for x = -700, 700, 22 do
		for z = -720, 760, 22 do
			local jx, jz = x + rng:NextNumber(-9, 9), z + rng:NextNumber(-9, 9)
			if isNewBack(jx, jz) then
				local y, mat, nrm = ground(jx, jz)
				if y and nrm and nrm.Y > 0.82 and (mat == Enum.Material.Grass or mat == Enum.Material.LeafyGrass) then
					local grove = math.noise(jx / 120, jz / 120, 6.6)
					if grove > 0.12 and rng:NextNumber() < 0.75 and clear(V(jx, y + 6, jz), 6) then
						local list = SPECIES[nearestIsland(jx, jz)]
						local r, e = rng:NextNumber(), list[1]
						for _, it in list do r -= it[2] if r <= 0 then e = it break end end
						plant(e[1], rng:NextNumber(e[3], e[4]), jx, y, jz, rng:NextNumber() * 6.28, trees, true)
						nT += 1
					elseif grove > -0.15 and rng:NextNumber() < 0.55 and clear(V(jx, y + 1.5, jz), 2.5) then
						plant("Undergrowth", rng:NextNumber(1, 1.8), jx, y, jz, rng:NextNumber() * 6.28, under, false)
						nU += 1
					end
				end
			end
		end
		k += 1
		if k % 4 == 0 then task.wait() end
	end
	for _, p in under:GetDescendants() do if p:IsA("BasePart") then p.CastShadow = false end end
	return string.format("árvores=%d rasteira=%d", nT, nU)
end

function M.Boulders(): string
	local rng = Random.new(31)
	local n = 0
	for _ = 1, 900 do
		if n >= 90 then break end
		local x, z = rng:NextNumber(-680, 680), rng:NextNumber(-700, 740)
		if isNewBack(x, z) then
			local y = ground(x, z)
			if y and clear(V(x, y + 3, z), 9) then
				local skin = math.noise(x / 105 + 31, z / 105 - 17, 1.3) > 0.2
				local mat = skin and Enum.Material.Slate or Enum.Material.Rock
				local r = rng:NextNumber(3, 7.5)
				T:FillBall(V(x, y - r * 0.35, z), r, mat)
				if rng:NextNumber() < 0.6 then
					T:FillBall(V(x + rng:NextNumber(-r, r), y - r * 0.5, z + rng:NextNumber(-r, r)), r * rng:NextNumber(0.45, 0.7), mat)
				end
				if not skin and rng:NextNumber() < 0.5 then
					T:FillBall(V(x, y + r * 0.55, z), r * 0.55, Enum.Material.LeafyGrass) -- musgo no topo
				end
				n += 1
			end
		end
	end
	return "rochedos=" .. n
end

function M.DorsalPlates(): string
	local f = folder()
	local pf = Instance.new("Folder") pf.Name = "DorsalPlates" pf.Parent = f
	local rng = Random.new(5)
	local n = 0
	local function lane(z0: number, z1: number, step: number)
		for z = z0, z1, step do
			local t = (z - z0) / (z1 - z0)
			local x = math.sin(t * 3.1) * 6
			if shape(x, z) < 0.86 then
				local y = ground(x, z)
				if y then
					local h = 16 + math.sin(t * math.pi) * 18 + rng:NextNumber(-3, 3)
					local w = 14 + math.sin(t * math.pi) * 10
					for _, s in { -1, 1 } do
						local cf = CFrame.new(x + s * 5.5, y + h * 0.42 - 2, z) * CFrame.Angles(0, 0, math.rad(-14 * s)) * CFrame.Angles(math.rad(rng:NextNumber(-6, 6)), 0, 0)
						local p = Instance.new("Part")
						p.Name = "DorsalPlate"
						p.Anchored, p.CanTouch = true, false
						p.Size = V(5 + rng:NextNumber(0, 2), h, w)
						p.CFrame = cf
						p.Material = Enum.Material.Slate
						p.Color = (n % 2 == 0) and SKIN or SKIN_D
						p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
						p.Parent = pf
						local tip = Instance.new("WedgePart")
						tip.Name = "PlateTip"
						tip.Anchored, tip.CanCollide, tip.CanTouch = true, false, false
						tip.Size = V(p.Size.X, h * 0.35, w)
						tip.CFrame = cf * CFrame.new(0, h / 2 + h * 0.175, 0)
						tip.Material = Enum.Material.Slate
						tip.Color = p.Color
						tip.Parent = pf
						if rng:NextNumber() < 0.3 then
							local cr = Instance.new("Part")
							cr.Name = "PlateCrystal"
							cr.Anchored, cr.CanCollide, cr.CanTouch = true, false, false
							cr.Size = V(2.4, 9, 2.4)
							cr.CFrame = cf * CFrame.new(s * 3, h * 0.2, rng:NextNumber(-3, 3)) * CFrame.Angles(0, rng:NextNumber() * 3, math.rad(18 * s))
							cr.Material = Enum.Material.Glass
							cr.Color = Color3.fromRGB(70, 228, 215)
							cr.Parent = pf
						end
						n += 1
					end
				end
			end
		end
	end
	lane(-700, -270, 26) -- entre a cabeça e o disco
	lane(300, 740, 26) -- entre o disco e a cauda
	return "placas dorsais=" .. n
end

-- respiradouros na PELE das costas novas: o CreatureAnimator (tag BreathVent) solta vapor ao expirar
function M.Vents(): string
	local f = folder()
	local vf = f:FindFirstChild("BreathVents") or Instance.new("Folder")
	vf.Name = "BreathVents"
	vf.Parent = f
	local rng = Random.new(12)
	local n = 0
	for _ = 1, 2000 do
		if n >= 14 then break end
		local x, z = rng:NextNumber(-660, 660), rng:NextNumber(-680, 720)
		if isNewBack(x, z) then
			local y, mat, nrm = ground(x, z)
			if y and mat == Enum.Material.Slate and nrm and nrm.Y > 0.9 and clear(V(x, y + 2, z), 10) then
				local m = Instance.new("Model")
				m.Name = "BackVent"
				local rim = Instance.new("Part")
				rim.Name = "Rim"
				rim.Shape = Enum.PartType.Cylinder
				rim.Size = V(1.6, 9, 9)
				rim.CFrame = CFrame.new(x, y + 0.4, z) * CFrame.Angles(0, 0, math.rad(90))
				rim.Material = Enum.Material.Slate
				rim.Color = SKIN_D
				rim.Anchored, rim.CanTouch = true, false
				rim.Parent = m
				local core = Instance.new("Part")
				core.Name = "Core"
				core.Shape = Enum.PartType.Cylinder
				core.Size = V(0.4, 5.4, 5.4)
				core.CFrame = CFrame.new(x, y + 1.05, z) * CFrame.Angles(0, 0, math.rad(90))
				core.Material = Enum.Material.Neon
				core.Color = Color3.fromRGB(190, 240, 235)
				core.Transparency = 0.3
				core.Anchored, core.CanCollide, core.CanQuery, core.CanTouch = true, false, false, false
				core.Parent = m
				m.PrimaryPart = core
				m.Parent = vf
				game:GetService("CollectionService"):AddTag(m, "BreathVent")
				n += 1
			end
		end
	end
	return "respiradouros=" .. n
end

function M.Clear(): string
	local f = workspace.World:FindFirstChild("BackDetail")
	if f then f:Destroy() end
	return "BackDetail removido (rochedos de Terrain permanecem)"
end

return M
