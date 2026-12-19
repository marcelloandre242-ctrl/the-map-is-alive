--!nonstrict
-- WorldBuilder: orquestra a geração procedural do mapa (ferramenta de desenvolvimento, modo Edit).
-- Uso (barra de comando do Studio):
--   require(game.ServerStorage.Dev.WorldBuilder:Clone()).Build("all")   -- ou "terrain", "creature", "village", "forest", "cave", "head"
-- Os módulos são clonados antes do require para evitar o cache de require do Studio.
local M = {}

local function load(name)
	return require(game.ServerStorage.Dev[name]:Clone())
end

function M.Build(what: string)
	local Kit = load("BuildKit")
	local TB = load("TerrainBuilder")
	local CB = load("CreatureBuilder")
	local RB = load("RegionsBuilder")
	RB.Init(Kit)
	local world = Kit.folder(workspace, "World")
	Kit.folder(workspace, "Temporary")
	local out = {}
	local function step(name, f)
		if what == "all" or what == name then
			table.insert(out, f())
			task.wait()
		end
	end
	step("terrain", function() return TB.Build() end)
	if what == "all" then
		local s = world:FindFirstChild("Shelters")
		if s then s:ClearAllChildren() end
	end
	step("creature", function() return CB.Build(Kit, TB.Layout) end)
	step("village", function() return RB.BuildVillage(world) end)
	step("forest", function()
		return RB.BuildForest(world, function(x, z, r) return TB.pathDist(x, z) < r end)
	end)
	step("cave", function() return RB.BuildCave(world) end)
	step("head", function() return RB.BuildHeadArea(world) end)
	local n = 0
	for _, d in world:GetDescendants() do
		if d:IsA("BasePart") then n += 1 end
	end
	table.insert(out, "parts=" .. n)
	return table.concat(out, " | ")
end

return M
