--!strict
-- ItemDefinitions: todos os itens do Survival. Recursos são empilháveis; ferramentas viram Tool na mochila.
-- Kind: "Resource" | "Tool". Harvest = { [ToolClass] = poder } (ex.: Axe 3 em árvores).
export type Item = {
	Id: string,
	Name: string,
	Kind: string,
	Color: Color3,
	Order: number,
	ToolClass: string?,
	Power: number?,
	Tier: number?, -- RPG: 1 madeira/pedra, 2 ferro, 3 cristal/floresta, 4 ancestral, 5 purificada (BalanceConfig.NodeMinTier)
	Desc: string?,
}

local Items: { [string]: Item } = {
	Wood = { Id = "Wood", Name = "Wood", Kind = "Resource", Color = Color3.fromRGB(176, 120, 72), Order = 1, Desc = "Floors, walls, tools." },
	Stone = { Id = "Stone", Name = "Stone", Kind = "Resource", Color = Color3.fromRGB(160, 160, 172), Order = 2, Desc = "Tools, workbench, purifiers." },
	Fiber = { Id = "Fiber", Name = "Fiber", Kind = "Resource", Color = Color3.fromRGB(130, 200, 90), Order = 3, Desc = "Roofs, bindings, purifiers." },
	Crystal = { Id = "Crystal", Name = "Crystal", Kind = "Resource", Color = Color3.fromRGB(70, 228, 215), Order = 4, Desc = "ENERGY: lanterns, purifiers, Beacon shield, scanner." },
	IronOre = { Id = "IronOre", Name = "Iron Ore", Kind = "Resource", Color = Color3.fromRGB(196, 120, 70), Order = 5, Desc = "Crystal Highlands. Scanner and advanced gear." },
	CorruptedCrystal = { Id = "CorruptedCrystal", Name = "Corrupted Crystal", Kind = "Resource", Color = Color3.fromRGB(160, 70, 230), Order = 6, Desc = "Dangerous. Purify it into Pure Crystal." },
	PureCrystal = { Id = "PureCrystal", Name = "Pure Crystal", Kind = "Resource", Color = Color3.fromRGB(235, 250, 255), Order = 7, Desc = "Rare. Upgrades and superior devices." },
	CrystalScanner = {
		Id = "CrystalScanner", Name = "Crystal Scanner", Kind = "Tool", ToolClass = "Scanner", Power = 0, Order = 12,
		Color = Color3.fromRGB(90, 200, 255), Desc = "Click to reveal crystals, nests and treasure nearby.",
	},
	StoneAxe = {
		Id = "StoneAxe", Name = "Stone Axe", Kind = "Tool", ToolClass = "Axe", Power = 3, Tier = 1, Order = 10,
		Color = Color3.fromRGB(150, 150, 160), Desc = "Chops trees 3x faster.",
	},
	StonePickaxe = {
		Id = "StonePickaxe", Name = "Stone Pickaxe", Kind = "Tool", ToolClass = "Pickaxe", Power = 3, Tier = 1, Order = 11,
		Color = Color3.fromRGB(120, 120, 135), Desc = "Breaks rocks 3x faster. Mines Iron Ore.",
	},
	-- RPG (2026-11-09): ferramentas por tier. Poder maior = menos golpes; o rendimento por nó continua o mesmo.
	IronAxe = { Id = "IronAxe", Name = "Iron Axe", Kind = "Tool", ToolClass = "Axe", Power = 4, Tier = 2, Order = 13, Color = Color3.fromRGB(110, 112, 120), Desc = "Forged iron. Chops faster." },
	IronPickaxe = { Id = "IronPickaxe", Name = "Iron Pickaxe", Kind = "Tool", ToolClass = "Pickaxe", Power = 4, Tier = 2, Order = 14, Color = Color3.fromRGB(100, 100, 112), Desc = "Forged iron. Breaks Corrupted Crystal." },
	ForestAxe = { Id = "ForestAxe", Name = "Forest Axe", Kind = "Tool", ToolClass = "Axe", Power = 5, Tier = 3, Order = 15, Color = Color3.fromRGB(90, 170, 80), Desc = "Blessed by the healed forest." },
	CrystalPickaxe = { Id = "CrystalPickaxe", Name = "Crystal Pickaxe", Kind = "Tool", ToolClass = "Pickaxe", Power = 5, Tier = 3, Order = 16, Color = Color3.fromRGB(80, 220, 235), Desc = "Crystal edge. Mines anything fast." },
	AncestralAxe = { Id = "AncestralAxe", Name = "Ancestral Axe", Kind = "Tool", ToolClass = "Axe", Power = 6, Tier = 4, Order = 17, Color = Color3.fromRGB(205, 160, 80), Desc = "Runes of the old builders." },
	AncestralPickaxe = { Id = "AncestralPickaxe", Name = "Ancestral Pickaxe", Kind = "Tool", ToolClass = "Pickaxe", Power = 6, Tier = 4, Order = 18, Color = Color3.fromRGB(200, 150, 70), Desc = "Runes of the old builders." },
	PurificationAxe = { Id = "PurificationAxe", Name = "Purification Axe", Kind = "Tool", ToolClass = "Axe", Power = 7, Tier = 5, Order = 19, Color = Color3.fromRGB(250, 240, 200), Desc = "Pure light. The best axe." },
	PurifiedPickaxe = { Id = "PurifiedPickaxe", Name = "Purified Pickaxe", Kind = "Tool", ToolClass = "Pickaxe", Power = 7, Tier = 5, Order = 20, Color = Color3.fromRGB(250, 245, 215), Desc = "Pure light. The best pickaxe." },
}

local M = {}
M.Items = Items

function M.Get(id: string): Item?
	return Items[id]
end

function M.IsValid(id: any): boolean
	return type(id) == "string" and Items[id] ~= nil
end

-- recursos ordenados (para HUD)
function M.Resources(): { Item }
	local list = {}
	for _, it in Items do
		if it.Kind == "Resource" then table.insert(list, it) end
	end
	table.sort(list, function(a, b) return a.Order < b.Order end)
	return list
end

-- atributo replicado no Player com a quantidade
function M.Attr(id: string): string
	return "Inv_" .. id
end

return M
