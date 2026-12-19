--!strict
-- IslandDefinitions (Diretiva 7.0 — HEAL THE WORLD): as 4 ilhas externas começam corrompidas.
-- Progresso de purificação por ilha (0-100, da campanha da EQUIPE — não é a Corrupção global):
--   cada Santuário de Purificação ativado = +25% (3 por ilha => 75%), o objetivo final (chefe/Núcleo) = +25%.
-- 100% só com o objetivo principal (nunca só coletando). Derrotas não apagam santuários/núcleos.
-- Diretriz 8.0 (ordem oficial): CH1 The Last Refuge (fortaleza) -> CH2 INFECTED FOREST (Infected Roots + Spore Matriarch,
-- 1º Núcleo) -> CH3 CRYSTAL HIGHLANDS -> CH4 FORGOTTEN RUINS -> CH5 THE CORRUPTED SCAR (última; origem da infecção).
-- Unlock: santuários de uma ilha só funcionam quando a ilha anterior atingiu a meta (regra da campanha, servidor valida).
-- Chefes/cavernas das ilhas 2-4 ainda NÃO existem: ficam "(sealed)" e nunca são apresentados como prontos.
local M = {}

export type Island = {
	Id: string,
	Name: string,
	Order: number,
	Center: Vector3,
	Radius: number,
	Color: Color3,
	CorruptionType: string,
	Boss: string,
	Cave: string,
	FinalFlag: string?, -- flag de campanha que completa os últimos 25% (nil = ainda selado)
	FinalText: string,
	Rewards: string,
	ShrineCost: { [string]: number },
	Chapter: number,
	ChapterTitle: string,
	Unlock: { Island: string, Pct: number?, Shrines: number? }?, -- pré-requisito (nil = livre)
	LockedText: string?,
}

M.List = {
	{
		Id = "Forest", Name = "INFECTED FOREST", Order = 1, Center = Vector3.new(420, 18, 6), Radius = 190,
		Color = Color3.fromRGB(120, 220, 110), CorruptionType = "Fungal roots & spores",
		Boss = "Spore Matriarch", Cave = "Infected Roots (Hollow Root, forest heart)", FinalFlag = "ForestCore",
		FinalText = "Enter INFECTED ROOTS, defeat the SPORE MATRIARCH and recover the 1st Vital Core",
		Rewards = "1st Vital Core, Greater Purifier, healed forest, -Corruption",
		ShrineCost = { Crystal = 4 },
		Chapter = 2, ChapterTitle = "INFECTED FOREST",
	},
	{
		Id = "Highlands", Name = "CRYSTAL HIGHLANDS", Order = 2, Center = Vector3.new(185, 30, 497), Radius = 170,
		Color = Color3.fromRGB(90, 200, 255), CorruptionType = "Mineral corruption",
		Boss = "Crystal Colossus (sealed)", Cave = "Crystal Mines (sealed)", FinalFlag = nil,
		FinalText = "The Crystal Mines and the CRYSTAL COLOSSUS are sealed - coming in a future update",
		Rewards = "Blue crystals, safe mines, better equipment",
		ShrineCost = { Crystal = 5 },
		Chapter = 3, ChapterTitle = "CRYSTAL HIGHLANDS",
		Unlock = { Island = "Forest", Pct = 100 }, LockedText = "Purify the Infected Forest (100%) first",
	},
	{
		Id = "Ruins", Name = "FORGOTTEN RUINS", Order = 3, Center = Vector3.new(-417, 21, 49), Radius = 170,
		Color = Color3.fromRGB(240, 210, 130), CorruptionType = "Ancient corruption",
		Boss = "Corrupted Guardian (sealed)", Cave = "Titan Veins (sealed)", FinalFlag = nil,
		FinalText = "The Titan Veins puzzles are sealed - coming in a future update",
		Rewards = "Ancient technology, restored monuments, lore",
		ShrineCost = { Crystal = 6 },
		Chapter = 4, ChapterTitle = "FORGOTTEN RUINS",
		Unlock = { Island = "Highlands", Shrines = 3 }, LockedText = "Activate the 3 Crystal Highlands shrines first",
	},
	{
		Id = "Scar", Name = "THE CORRUPTED SCAR", Order = 4, Center = Vector3.new(-428, 14, -425), Radius = 190,
		Color = Color3.fromRGB(190, 90, 255), CorruptionType = "The source of the infection",
		Boss = "??? (sealed)", Cave = "The Giant's Heart (sealed)", FinalFlag = nil,
		FinalText = "The origin of the infection and the path to the giant's heart are sealed - final chapter coming later",
		Rewards = "The giant's heart, the end of the Corruption",
		ShrineCost = { Crystal = 6 },
		Chapter = 5, ChapterTitle = "THE CORRUPTED SCAR",
		Unlock = { Island = "Ruins", Shrines = 3 }, LockedText = "Activate the 3 Forgotten Ruins shrines first",
	},
} :: { Island }

M.ChapterTitles = { [1] = "THE LAST REFUGE", [2] = "INFECTED FOREST", [3] = "CRYSTAL HIGHLANDS", [4] = "FORGOTTEN RUINS", [5] = "THE CORRUPTED SCAR" }

M.ShrinesPerIsland = 3
M.ShrineValue = 25
M.FinalValue = 25

local byId: { [string]: Island } = {}
for _, i in M.List do byId[i.Id] = i end

function M.Get(id: string?): Island?
	return id and byId[id] or nil
end

-- ilha que contém a posição (plano XZ)
function M.At(pos: Vector3): Island?
	for _, i in M.List do
		local d = Vector3.new(pos.X - i.Center.X, 0, pos.Z - i.Center.Z).Magnitude
		if d <= i.Radius then return i end
	end
	return nil
end

-- regra da campanha: a ilha está liberada? getPct(id) / getShrines(id) vêm do estado replicado ou do servidor
function M.IsUnlocked(id: string, getPct: (string) -> number, getShrines: (string) -> number): boolean
	local isl = byId[id]
	if not isl then return false end
	local u = isl.Unlock
	if not u then return true end
	if u.Pct and getPct(u.Island) < u.Pct then return false end
	if u.Shrines and getShrines(u.Island) < u.Shrines then return false end
	return true
end

function M.StageName(pct: number): string
	if pct >= 100 then return "PURIFIED"
	elseif pct >= 75 then return "ALMOST RESTORED"
	elseif pct >= 50 then return "NATURE RETURNING"
	elseif pct >= 25 then return "FIRST RECOVERY"
	end
	return "FULLY INFECTED"
end

return M
