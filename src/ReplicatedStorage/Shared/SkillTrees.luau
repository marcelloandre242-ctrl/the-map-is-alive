--!strict
-- SkillTrees (RPG, 2026-11-09): 3 ramos por classe, 5 nós por ramo (tier 1-5). Fonte única de custo, pré-requisito,
-- nível mínimo e ranks. Efeitos = { [Stat] = valor por rank } lidos pelo Shared.Stats; Flag = efeito único (capstone)
-- lido pelo código de combate/defesa. O servidor (ProgressionService) valida TUDO; o cliente só mostra.
export type Node = {
	Id: string,
	Branch: number,
	Tier: number,
	Name: string,
	MaxRank: number,
	Cost: number, -- pontos por rank
	Level: number, -- nível mínimo da classe
	Requires: string?, -- nó anterior do ramo (precisa de >= 1 rank)
	Effects: { [string]: number },
	Flag: string?,
	FlagText: string?,
}
export type Tree = { Class: string, Branches: { { Name: string, Desc: string, Color: Color3 } }, Nodes: { Node } }

local M = {}
M.TierLevel = { 1, 5, 12, 20, 30 } -- nível mínimo por tier
M.TierRanks = { 5, 5, 3, 3, 1 }
M.TierCost = { 1, 1, 1, 1, 3 }

-- nós compactos: { nome, efeitos, flag?, textoDaFlag?, maxRank? } (valores sempre em % inteiros: o texto é traduzido por modelo "#")
local function tree(class: string, branches, spec): Tree
	local nodes = {}
	for b, list in spec do
		local prev: string? = nil
		for t, n in list do
			local id = class .. "_" .. b .. "_" .. t
			table.insert(nodes, {
				Id = id, Branch = b, Tier = t, Name = n[1], Effects = n[2], Flag = n[3], FlagText = n[4],
				MaxRank = n[5] or M.TierRanks[t], Cost = M.TierCost[t], Level = M.TierLevel[t], Requires = prev,
			})
			prev = id
		end
	end
	return { Class = class, Branches = branches, Nodes = nodes }
end

M.Trees = {
	Guardian = tree("Guardian", {
		{ Name = "Fortaleza", Desc = "Aguenta qualquer golpe.", Color = Color3.fromRGB(90, 140, 235) },
		{ Name = "Protetor", Desc = "Protege os aliados.", Color = Color3.fromRGB(240, 200, 90) },
		{ Name = "Vanguarda", Desc = "Abre caminho à força.", Color = Color3.fromRGB(235, 95, 80) },
	}, {
		{ { "Pele de Pedra", { MaxHealth = 8 } }, { "Postura Firme", { DamageReduction = 0.02 } }, { "Escudo Longo", { BlockDuration = 0.25 } },
			{ "Couroça Viva", { MaxHealth = 12, DamageReduction = 0.01 } }, { "Último Bastião", {}, "LastStand", "Abaixo de 30% de vida: +20% de redução de dano." } },
		{ { "Presença", { AllyAura = 0.01 } }, { "Golpe Atordoante", { StunDuration = 0.08 } }, { "Guarda Coletiva", { AllyAura = 0.02, ShieldPower = 0.1 } },
			{ "Braço Protetor", { ShieldPower = 0.15 } }, { "Escudo Compartilhado", {}, "SharedShield", "Investida de Escudo dá 30% de redução de dano por 4 s aos aliados perto." } },
		{ { "Lâmina Afiada", { MeleeDamage = 0.03 } }, { "Investida Pesada", { AbilityDamage = 0.05 } }, { "Ritmo de Batalha", { AbilityCooldown = 0.04 } },
			{ "Carrasco", { MeleeDamage = 0.04, BonusVsElite = 0.05 } }, { "Investida Sísmica", {}, "QuakeBash", "Investida de Escudo com +60% de alcance e acerta em volta." } },
	}),
	Ranger = tree("Ranger", {
		{ Name = "Precisão", Desc = "Cada flecha conta.", Color = Color3.fromRGB(120, 210, 255) },
		{ Name = "Caçador", Desc = "Derruba presas grandes.", Color = Color3.fromRGB(200, 140, 70) },
		{ Name = "Sobrevivente", Desc = "Nunca é pego.", Color = Color3.fromRGB(110, 200, 90) },
	}, {
		{ { "Mão Firme", { RangedDamage = 0.03 } }, { "Olho Atento", { CritChance = 0.02 } }, { "Ponto Vital", { CritMult = 0.08 } },
			{ "Disparo Certeiro", { RangedDamage = 0.04, CritChance = 0.01 } }, { "Olho de Águia", { WeaponRange = 0.3 }, "EagleEye", "Alcance do arco +30% e crítico garantido em alvos vulneráveis." } },
		{ { "Rastreador", { BonusVsElite = 0.04 } }, { "Flecha Perfurante", { AbilityDamage = 0.06 } }, { "Caça Grossa", { BonusVsElite = 0.06 } },
			{ "Recarga Rápida", { AbilityCooldown = 0.05 } }, { "Marca do Caçador", {}, "HunterMark", "Tiro Perfurante marca os alvos: +15% de dano neles por 6 s." } },
		{ { "Fôlego", { MaxHealth = 5 } }, { "Pés Leves", { MoveSpeed = 0.01 } }, { "Rolamento Ágil", { DodgeCooldown = 0.06 } },
			{ "Pele Curtida", { DamageReduction = 0.02, MaxHealth = 6 } }, { "Instinto", { DodgeIFrames = 0.2 }, "Instinct", "Esquiva fica +0,2 s invulnerável." } },
	}),
	Engineer = tree("Engineer", {
		{ Name = "Inventor", Desc = "Torres mais fortes.", Color = Color3.fromRGB(255, 160, 60) },
		{ Name = "Mecânico", Desc = "Mão pesada, ferramenta certa.", Color = Color3.fromRGB(170, 170, 185) },
		{ Name = "Tecnologia", Desc = "Mais rápido, mais longe.", Color = Color3.fromRGB(90, 220, 255) },
	}, {
		{ { "Canos Reforçados", { TurretDamage = 0.05 } }, { "Bateria Extra", { TurretDuration = 0.08 } }, { "Munição Pesada", { TurretDamage = 0.07 } },
			{ "Engrenagens Finas", { TurretDuration = 0.1, TurretDamage = 0.04 } }, { "Torre Dupla", {}, "TwinTurret", "Mantém 2 torres ativas ao mesmo tempo." } },
		{ { "Braço Forte", { MeleeDamage = 0.03 } }, { "Mãos Calejadas", { HarvestPower = 1 }, nil, nil, 1 }, { "Avental de Couro", { DamageReduction = 0.02, MaxHealth = 5 } },
			{ "Ferramenteiro", { MeleeDamage = 0.04, DamageReduction = 0.01 } }, { "Martelo Sísmico", {}, "StunHammer", "Golpes do martelo atordoam por 0,6 s (1 vez a cada 4 s por alvo)." } },
		{ { "Circuitos", { AbilityCooldown = 0.03 } }, { "Mira Laser", { TurretRange = 0.06 } }, { "Gatilho Rápido", { TurretFireRate = 0.08 } },
			{ "Otimização", { AbilityCooldown = 0.04, TurretRange = 0.05 } }, { "Sobrecarga", {}, "Overcharge", "Tiros da torre explodem em área (raio 5)." } },
	}),
	Druid = tree("Druid", {
		{ Name = "Vida", Desc = "Cura que não acaba.", Color = Color3.fromRGB(120, 235, 140) },
		{ Name = "Raízes", Desc = "Prende e protege.", Color = Color3.fromRGB(150, 110, 70) },
		{ Name = "Purificação", Desc = "Luz contra a corrupção.", Color = Color3.fromRGB(90, 235, 225) },
	}, {
		{ { "Seiva", { Healing = 0.04 } }, { "Círculo Amplo", { HealRadius = 0.06 } }, { "Raízes Profundas", { Healing = 0.06 } },
			{ "Benção da Mata", { Healing = 0.05, AbilityCooldown = 0.03 } }, { "Florescer", {}, "Bloom", "A cura deixa uma regeneração de 3% da vida por segundo por 5 s." } },
		{ { "Casca Grossa", { DamageReduction = 0.02 } }, { "Espinhos", { RangedDamage = 0.03 } }, { "Nós Firmes", { StunDuration = 0.1 } },
			{ "Tronco Antigo", { MaxHealth = 10, DamageReduction = 0.01 } }, { "Raízes Enredantes", {}, "Entangle", "Cura da Natureza prende inimigos em volta por 2 s." } },
		{ { "Luz Interior", { BonusVsCorrupt = 0.05 } }, { "Toque Puro", { PurifyPower = 0.06 } }, { "Cajado Radiante", { RangedDamage = 0.03, BonusVsCorrupt = 0.04 } },
			{ "Canal Sagrado", { PurifyPower = 0.1 } }, { "Luz Purificadora", { BonusVsCorrupt = 0.2 }, "PureLight", "+20% de dano em ninhos e chefes; santuários reduzem mais a corrupção." } },
	}),
} :: { [string]: Tree }

local byId: { [string]: Node } = {}
for _, t in M.Trees do
	for _, n in t.Nodes do byId[n.Id] = n end
end

function M.Get(id: any): Node?
	if type(id) ~= "string" then return nil end
	return byId[id]
end

function M.ClassOf(id: string): string?
	local n = byId[id]
	return n and (string.match(n.Id, "^(%a+)_")) or nil
end

-- pontos gastos num conjunto de ranks
function M.Spent(ranks: { [string]: number }): number
	local s = 0
	for id, r in ranks do
		local n = byId[id]
		if n then s += n.Cost * r end
	end
	return s
end

-- pode comprar +1 rank? (mesma regra no cliente e no servidor; o servidor é quem decide)
function M.CanBuy(class: string, ranks: { [string]: number }, id: string, level: number, points: number): (boolean, string?)
	local n = byId[id]
	if not n or M.ClassOf(id) ~= class then return false, "invalid" end
	local r = ranks[id] or 0
	if r >= n.MaxRank then return false, "Rank máximo" end
	if level < n.Level then return false, "Precisa do nível " .. n.Level end
	if n.Requires and (ranks[n.Requires] or 0) < 1 then return false, "Desbloqueie o talento anterior" end
	if points < n.Cost then return false, "Pontos insuficientes" end
	return true, nil
end

-- flags (capstones) ativas
function M.Flags(ranks: { [string]: number }): { [string]: boolean }
	local f = {}
	for id, r in ranks do
		local n = byId[id]
		if n and n.Flag and r > 0 then f[n.Flag] = true end
	end
	return f
end

return M
