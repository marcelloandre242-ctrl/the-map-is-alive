--!strict
-- RecipeDefinitions: receitas de fabricação. O cliente só PEDE pelo Id; o servidor valida tudo.
-- Station: nil = fabrica em qualquer lugar; "Workbench" = precisa estar perto de uma Workbench construída.
-- Unique: ferramenta que só se possui uma vez.
export type Recipe = {
	Id: string,
	Result: string,
	Amount: number,
	Cost: { [string]: number },
	Station: string?,
	Unique: boolean?,
	Order: number,
	Effect: string?, -- receita sem item: efeito aplicado pelo CrystalEconomyService
	Requires: string?, -- marco de campanha necessário
	LevelReq: number?, -- RPG: nível de CONTA mínimo (ProgressionService)
	Desc: string?,
}

local Recipes: { [string]: Recipe } = {
	StoneAxe = { Id = "StoneAxe", Result = "StoneAxe", Amount = 1, Cost = { Wood = 6, Stone = 4, Fiber = 3 }, Station = nil, Unique = true, Order = 1 },
	StonePickaxe = { Id = "StonePickaxe", Result = "StonePickaxe", Amount = 1, Cost = { Wood = 6, Stone = 6, Fiber = 3 }, Station = "Workbench", Unique = true, Order = 2 },
	-- economia de cristais (Diretiva 6.0) — valores iniciais, ajustar com a velocidade real de coleta
	CrystalScanner = { Id = "CrystalScanner", Result = "CrystalScanner", Amount = 1, Cost = { Crystal = 10, Stone = 5, IronOre = 2 }, Station = "Workbench", Unique = true, Order = 3, Desc = "Reveals crystals, nests and treasure." },
	BeaconCharge = { Id = "BeaconCharge", Result = "", Amount = 0, Cost = { Crystal = 8 }, Station = "VitalBeacon", Order = 4, Effect = "BeaconShield", Desc = "+25 Vital Beacon shield." },
	-- RPG (2026-11-09): ferramentas por tier (custos crescem com o tier; nunca só grind: nível + material da ilha)
	IronAxe = { Id = "IronAxe", Result = "IronAxe", Amount = 1, Cost = { Wood = 10, IronOre = 8, Fiber = 4 }, Station = "Workbench", Unique = true, Order = 6, LevelReq = 4 },
	IronPickaxe = { Id = "IronPickaxe", Result = "IronPickaxe", Amount = 1, Cost = { Wood = 10, IronOre = 10, Fiber = 4 }, Station = "Workbench", Unique = true, Order = 7, LevelReq = 4 },
	ForestAxe = { Id = "ForestAxe", Result = "ForestAxe", Amount = 1, Cost = { Wood = 30, IronOre = 8, Crystal = 10 }, Station = "Workbench", Unique = true, Order = 8, LevelReq = 10, Requires = "ForestCore" },
	CrystalPickaxe = { Id = "CrystalPickaxe", Result = "CrystalPickaxe", Amount = 1, Cost = { IronOre = 12, Crystal = 16, PureCrystal = 1 }, Station = "Workbench", Unique = true, Order = 9, LevelReq = 10, Requires = "ForestCore" },
	AncestralAxe = { Id = "AncestralAxe", Result = "AncestralAxe", Amount = 1, Cost = { Stone = 30, IronOre = 20, PureCrystal = 4 }, Station = "Workbench", Unique = true, Order = 10, LevelReq = 20 },
	AncestralPickaxe = { Id = "AncestralPickaxe", Result = "AncestralPickaxe", Amount = 1, Cost = { Stone = 30, IronOre = 24, PureCrystal = 4 }, Station = "Workbench", Unique = true, Order = 11, LevelReq = 20 },
	PurificationAxe = { Id = "PurificationAxe", Result = "PurificationAxe", Amount = 1, Cost = { Crystal = 30, IronOre = 20, PureCrystal = 8 }, Station = "Workbench", Unique = true, Order = 12, LevelReq = 30 },
	PurifiedPickaxe = { Id = "PurifiedPickaxe", Result = "PurifiedPickaxe", Amount = 1, Cost = { Crystal = 30, IronOre = 24, PureCrystal = 8 }, Station = "Workbench", Unique = true, Order = 13, LevelReq = 30 },
	PurifyCrystal = { Id = "PurifyCrystal", Result = "PureCrystal", Amount = 1, Cost = { CorruptedCrystal = 3 }, Station = "Purifier", Order = 5, Effect = "PurifyCrystal", Desc = "3 Corrupted -> 1 Pure. Lowers Corruption." },
}

local M = {}
M.Recipes = Recipes

function M.Get(id: any): Recipe?
	if type(id) ~= "string" then return nil end
	return Recipes[id]
end

function M.List(): { Recipe }
	local l = {}
	for _, r in Recipes do table.insert(l, r) end
	table.sort(l, function(a, b) return a.Order < b.Order end)
	return l
end

return M
