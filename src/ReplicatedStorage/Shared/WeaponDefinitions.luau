--!strict
-- WeaponDefinitions: arma básica de cada classe + 1 habilidade funcional (Diretiva 6.0, combate inicial).
-- Melee: acerta até 3 alvos no arco à frente. Ranged: mira automática no alvo mais alinhado dentro do cone.
local M = {}

M.Weapons = {
	Bacon = { Name = "Basic Sword", Kind = "Melee", Damage = 12, Range = 8, Arc = 100, Cooldown = 0.7, Color = Color3.fromRGB(150, 100, 60) },
	Guardian = { Name = "Knight Sword", Kind = "Melee", Damage = 20, Range = 9, Arc = 110, Cooldown = 0.65, Color = Color3.fromRGB(200, 210, 225) },
	Ranger = { Name = "Hunter Bow", Kind = "Ranged", Damage = 16, Range = 75, Cone = 34, Cooldown = 0.6, Color = Color3.fromRGB(130, 85, 45) },
	Engineer = { Name = "Engineer Hammer", Kind = "Melee", Damage = 18, Range = 8.5, Arc = 120, Cooldown = 0.7, Color = Color3.fromRGB(190, 118, 58) },
	Druid = { Name = "Grove Staff", Kind = "Ranged", Damage = 14, Range = 55, Cone = 30, Cooldown = 0.6, Color = Color3.fromRGB(70, 235, 215) },
}

-- uma habilidade por classe (as demais da árvore ficam para depois)
M.Abilities = {
	Guardian = { Id = "ShieldBash", Name = "Shield Bash", Cooldown = 8, Desc = "Cone hit + stun." },
	Ranger = { Id = "PiercingShot", Name = "Piercing Shot", Cooldown = 7, Desc = "Hits every enemy in a line." },
	Engineer = { Id = "DeployTurret", Name = "Deploy Turret", Cooldown = 16, Desc = "Turret shoots for 15 s." },
	Druid = { Id = "NatureHeal", Name = "Nature Heal", Cooldown = 12, Desc = "Heals you and nearby allies." },
}

function M.For(classId: string?)
	return M.Weapons[classId or "Bacon"] or M.Weapons.Bacon
end

return M
