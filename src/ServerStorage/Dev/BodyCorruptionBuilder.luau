--!strict
-- BodyCorruptionBuilder (EDIT-TIME): a corrupção das ilhas ESCORRE pelo corpo do gigante.
--   • Veios de Terrain (Pavement dominado / Salt podre) descendo o penhasco do flanco no setor voltado para cada ilha,
--     mais densos onde a ilha é mais corrompida (Scar > Ruins = Floresta > Highlands). Gravados como manchas nível 5 no
--     Folder "Heart" da ilha: quando o coração da ilha é purificado, o CorruptionTerrainService devolve o flanco à PELE.
--   • Crescimentos orgânicos (tumores + cristais) na borda, tag TitanCorruption com CureAt = ordem da ilha:
--     somem com a onda de cura quando o Núcleo Vital correspondente é recuperado (TitanCorruptionController).
-- Uso: require(ServerStorage.Dev.BodyCorruptionBuilder:Clone()).Build()
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Islands = require(ReplicatedStorage.Shared.IslandDefinitions)

local M = {}
local V = Vector3.new
local T = workspace.Terrain
local AX, AZ, ZC, P = 720, 760, 20, 2.6

-- raio da borda (s=1) da superelipse na direção ang
local function edgeRadius(ang: number): number
	local c, s = math.abs(math.cos(ang)), math.abs(math.sin(ang))
	return ((c / AX) ^ P + (s / AZ) ^ P) ^ (-1 / P)
end

local PROFILE = {
	Scar = { spread = 38, streaks = 16, growths = 9 },
	Ruins = { spread = 26, streaks = 9, growths = 5 },
	Forest = { spread = 24, streaks = 9, growths = 5 },
	Highlands = { spread = 16, streaks = 5, growths = 3 },
}
local ORDER = { Forest = 1, Highlands = 2, Ruins = 3, Scar = 4 }

local function growth(parent: Instance, pos: Vector3, size: number, cure: number, rng: Random)
	local tumor = Instance.new("Part")
	tumor.Name = "BodyTumor"
	tumor.Shape = Enum.PartType.Ball
	tumor.Size = Vector3.one * size
	tumor.CFrame = CFrame.new(pos)
	tumor.Material = Enum.Material.Slate
	tumor.Color = Color3.fromRGB(92, 34, 104)
	tumor.Anchored, tumor.CanTouch = true, false
	tumor:SetAttribute("CureAt", cure)
	tumor:SetAttribute("CorruptKind", "Growth")
	CollectionService:AddTag(tumor, "TitanCorruption")
	tumor.Parent = parent
	local glow = Instance.new("Part")
	glow.Name = "BodyTumorGlow"
	glow.Shape = Enum.PartType.Ball
	glow.Size = Vector3.one * size * 0.55
	glow.CFrame = CFrame.new(pos + V(0, size * 0.28, 0))
	glow.Material = Enum.Material.Neon
	glow.Color = Color3.fromRGB(220, 70, 255)
	glow.Transparency = 0.25
	glow.Anchored, glow.CanCollide, glow.CanQuery, glow.CanTouch = true, false, false, false
	glow:SetAttribute("CureAt", cure)
	glow:SetAttribute("CorruptKind", "Crack")
	CollectionService:AddTag(glow, "TitanCorruption")
	glow.Parent = parent
	for k = 1, 3 do
		local c = Instance.new("Part")
		c.Name = "BodyCrystal"
		c.Size = V(size * 0.16, size * rng:NextNumber(0.5, 0.9), size * 0.16)
		c.CFrame = CFrame.new(pos + V(rng:NextNumber(-1, 1) * size * 0.4, size * 0.35, rng:NextNumber(-1, 1) * size * 0.4)) * CFrame.Angles(rng:NextNumber(-0.5, 0.5), rng:NextNumber() * 6, rng:NextNumber(-0.5, 0.5))
		c.Material = Enum.Material.Glass
		c.Color = Color3.fromRGB(180, 80, 255)
		c.Anchored, c.CanCollide, c.CanTouch = true, false, false
		c:SetAttribute("CureAt", cure)
		CollectionService:AddTag(c, "TitanCorruption")
		c.Parent = parent
	end
end

function M.Build(): string
	local L = workspace.World:FindFirstChild("CorruptionLayer")
	if not L then return "sem CorruptionLayer" end
	local gf = workspace.World:FindFirstChild("BodyCorruption") or Instance.new("Folder")
	gf.Name = "BodyCorruption"
	gf.Parent = workspace.World
	local rng = Random.new(66)
	local out = {}
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { T }
	for _, isl in Islands.List do
		local prof = PROFILE[isl.Id]
		local heart = L:FindFirstChild(isl.Id) and L[isl.Id]:FindFirstChild("Heart")
		if prof and heart then
			if heart:GetAttribute("BodyStreaks2") then
				table.insert(out, isl.Id .. ": já feito")
			else
				local ang0 = math.atan2(isl.Center.Z - ZC, isl.Center.X)
				local blobs = {}
				for i = 1, prof.streaks do
					local ang = ang0 + math.rad(rng:NextNumber(-prof.spread, prof.spread))
					local R = edgeRadius(ang)
					local w = rng:NextNumber(12, 22) * (1 - math.abs(ang - ang0) / math.rad(prof.spread + 1) * 0.5)
					-- veio desce do alto da borda até o mar: 4 trechos que se estreitam (o penhasco fica entre 0.955R e 1.01R)
					for k = 0, 3 do
						local r = R * (0.955 + k * 0.018)
						local x, z = math.cos(ang) * r, ZC + math.sin(ang) * r
						local ww = w * (1 - k * 0.18)
						local reg = Region3.new(V(x - ww / 2, -110, z - ww / 2), V(x + ww / 2, 40, z + ww / 2)):ExpandToGrid(4)
						local dom = (k <= 1) and (i % 3 ~= 0)
						T:ReplaceMaterial(reg, 4, Enum.Material.Slate, dom and Enum.Material.CrackedLava or Enum.Material.Salt) -- rachaduras roxas luminosas no alto, podridão escura abaixo
						T:ReplaceMaterial(reg, 4, Enum.Material.Rock, Enum.Material.Salt)
						local c = reg.CFrame.Position
						table.insert(blobs, string.format("5,%d,%d,%d,%d,%d,%d", math.floor(c.X), -110, math.floor(c.Z), math.floor(reg.Size.X), math.floor(reg.Size.Z), 150))
					end
				end
				-- grava junto das manchas do coração (mesma purificação)
				local prev = heart:GetAttribute("Blobs") or ""
				heart:SetAttribute("Blobs", (prev ~= "" and (prev .. ";") or "") .. table.concat(blobs, ";"))
				heart:SetAttribute("BodyStreaks2", #blobs)
				-- crescimentos na borda do flanco (só na primeira execução)
				if gf:FindFirstChild(isl.Id) then
					table.insert(out, string.format("%s: veios=%d trechos (crescimentos já existiam)", isl.Id, #blobs))
					continue
				end
				local sub = Instance.new("Folder")
				sub.Name = isl.Id
				sub.Parent = gf
				local g = 0
				for _ = 1, prof.growths * 4 do
					if g >= prof.growths then break end
					local ang = ang0 + math.rad(rng:NextNumber(-prof.spread, prof.spread))
					local R = edgeRadius(ang) * rng:NextNumber(0.9, 0.95)
					local x, z = math.cos(ang) * R, ZC + math.sin(ang) * R
					local hit = workspace:Raycast(V(x, 300, z), V(0, -600, 0), rp)
					if hit and hit.Position.Y > -20 then
						local size = rng:NextNumber(7, 16)
						growth(sub, hit.Position + V(0, size * 0.15, 0), size, ORDER[isl.Id] or 4, rng)
						g += 1
					end
				end
				table.insert(out, string.format("%s: veios=%d trechos, crescimentos=%d", isl.Id, #blobs, g))
			end
		end
		task.wait()
	end
	return table.concat(out, "\n")
end

return M
