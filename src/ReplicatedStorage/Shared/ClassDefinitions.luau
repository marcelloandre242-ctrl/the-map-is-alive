--!strict
-- ClassDefinitions: as 4 classes (identidade, função, habilidades PLANEJADAS). As habilidades ainda não existem
-- (Fase D — combate); a UI mostra isso explicitamente. Visual de cada classe: Shared.ClassOutfits.
export type ClassDef = {
	Id: string,
	Name: string,
	Role: string,
	Desc: string,
	Abilities: { string },
	Color: Color3,
	Order: number,
	Premium: boolean?,
}

local Classes: { [string]: ClassDef } = {
	Guardian = {
		Id = "Guardian", Name = "Guardian", Role = "Tank / Defense", Order = 1,
		Desc = "Sword and shield. Holds the line and protects allies and the Vital Beacon.",
		Abilities = { "Shield Bash", "Taunt", "Guardian Barrier" },
		Color = Color3.fromRGB(70, 130, 230),
	},
	Ranger = {
		Id = "Ranger", Name = "Ranger", Role = "Ranged DPS / Explorer", Order = 2,
		Desc = "Bow and traps. Fast, sharp-eyed and the first to spot danger.",
		Abilities = { "Piercing Shot", "Hunter Trap", "Weak Point Mark" },
		Color = Color3.fromRGB(110, 190, 80),
	},
	Engineer = {
		Id = "Engineer", Name = "Engineer", Role = "Builder / Technology", Order = 3,
		Desc = "Hammer and gadgets. Builds turrets and repairs the fortress.",
		Abilities = { "Deploy Turret", "Emergency Repair", "Overcharge" },
		Color = Color3.fromRGB(235, 140, 50),
	},
	Druid = {
		Id = "Druid", Name = "Druid", Role = "Healer / Support", Order = 4,
		Desc = "Staff and nature magic. Heals the team and purifies the Corruption.",
		Abilities = { "Nature Heal", "Entangling Roots", "Purification Field" },
		Color = Color3.fromRGB(60, 215, 190),
		Premium = true, -- Game Pass (Diretiva 6.0). Conteúdo nunca exige o Druida.
	},
}

local M = {}
M.Classes = Classes
M.AbilitiesImplemented = false -- habilidades completas ainda não; hoje: 1ª habilidade de cada classe (WeaponDefinitions)
M.FirstAbilityLive = true

function M.Get(id: any): ClassDef?
	if type(id) ~= "string" then return nil end
	return Classes[id]
end

function M.List(): { ClassDef }
	local l = {}
	for _, c in Classes do table.insert(l, c) end
	table.sort(l, function(a, b) return a.Order < b.Order end)
	return l
end

return M
