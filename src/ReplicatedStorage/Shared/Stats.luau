--!strict
-- Stats (RPG, 2026-11-09): sistema CENTRAL de modificadores. Atributo final = base da classe + nível + equipamento
-- + talentos + temporários, sempre limitado pelos caps de BalanceConfig.StatCaps. Função pura: o servidor usa para o
-- jogo real (ProgressionService) e o cliente usa só para mostrar "antes/depois" na árvore.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local B = require(ReplicatedStorage.Shared.BalanceConfig)
local Trees = require(ReplicatedStorage.Shared.SkillTrees)

export type StatTable = { [string]: number }

local M = {}

local function addInto(t: StatTable, src: { [string]: number }?, k: number?)
	if not src then return end
	for key, v in src do
		if B.StatCaps[key] then t[key] = (t[key] or 0) + v * (k or 1) end
	end
end

-- class: id da classe ("" / nil = Bacon); level: nível da classe; ranks: talentos; equip/temp: somas extras
function M.Compute(class: string?, level: number, ranks: { [string]: number }?, equip: StatTable?, temp: StatTable?): StatTable
	local cdef = B.Classes[class or ""] or B.Classes.Bacon
	local out: StatTable = {}
	for key, cap in B.StatCaps do out[key] = cap[1] end
	-- base da classe substitui o padrão (ex.: MaxHealth 150)
	for key, v in cdef.Base do
		if B.StatCaps[key] then out[key] = v end
	end
	addInto(out, cdef.PerLevel, math.max(0, (level or 1) - 1))
	addInto(out, equip)
	if ranks then
		for id, r in ranks do
			local n = Trees.Get(id)
			if n and r > 0 then addInto(out, n.Effects, math.min(r, n.MaxRank)) end
		end
	end
	addInto(out, temp)
	for key, cap in B.StatCaps do
		out[key] = math.clamp(out[key], cap[2], cap[3])
	end
	out.MaxHealth = math.floor(out.MaxHealth + 0.5)
	return out
end

-- texto de um efeito (pt-BR; o LocalizeController traduz pelo modelo com "#")
local PCT = {
	MeleeDamage = "+#% dano corpo a corpo", RangedDamage = "+#% dano à distância", AbilityDamage = "+#% dano de habilidade",
	CritChance = "+#% chance de crítico", CritMult = "+#% dano crítico", DamageReduction = "+#% redução de dano",
	Healing = "+#% cura", HealRadius = "+#% raio da cura", ShieldPower = "+#% força do escudo", AllyAura = "+#% proteção de aliados perto",
	StunDuration = "+#% duração de atordoamento", AbilityCooldown = "-#% recarga da habilidade", AbilityRange = "+#% alcance da habilidade",
	WeaponRange = "+#% alcance da arma", BonusVsElite = "+#% dano contra elites e chefes", BonusVsCorrupt = "+#% dano contra ninhos e chefes",
	TurretDamage = "+#% dano da torre", TurretDuration = "+#% duração da torre", TurretFireRate = "+#% cadência da torre",
	TurretRange = "+#% alcance da torre", PurifyPower = "+#% poder de purificação", MoveSpeed = "+#% velocidade",
	DodgeCooldown = "-#% recarga da esquiva",
}
local FLAT = {
	MaxHealth = "+# vida máxima", HarvestPower = "+# poder de coleta", DodgeIFrames = "+# ms de invulnerabilidade na esquiva",
	BlockDuration = "+# ms segurando o escudo",
}
M.EffectTemplates = { Pct = PCT, Flat = FLAT }

function M.Describe(key: string, value: number): string
	if PCT[key] then
		local n = math.floor(value * 1000 + 0.5) / 10
		local s = (n == math.floor(n)) and tostring(math.floor(n)) or string.format("%.1f", n)
		return (string.gsub(PCT[key], "#", s))
	end
	if FLAT[key] then
		local n = (key == "DodgeIFrames" or key == "BlockDuration") and math.floor(value * 1000 + 0.5) or math.floor(value * 100 + 0.5) / 100
		return (string.gsub(FLAT[key], "#", tostring(n)))
	end
	return key
end

-- atributos mostrados na ficha (ordem)
M.SheetOrder = { "MaxHealth", "DamageReduction", "MeleeDamage", "RangedDamage", "AbilityDamage", "CritChance", "Healing", "TurretDamage", "PurifyPower", "HarvestPower", "MoveSpeed", "AbilityCooldown" }

return M
