--!strict
-- BalanceConfig (RPG, 2026-11-09): ÚNICO lugar com os números de progressão, atributos, escala de inimigos,
-- escala por jogadores, ferramentas e gigante. Ajustar aqui depois de playtests reais (nada de números mágicos espalhados).
local B = {}

----------------------------------------------------------------------------- progressão
B.Progression = {
	MaxClassLevel = 50,
	MaxAccountLevel = 50,
	PointsPerLevel = 1, -- 1 ponto de talento por nível da classe (nível 1 = 0 pontos)
	Classes = { "Guardian", "Ranger", "Engineer", "Druid" },
	-- respec pago em fragmentos (Shards): Base + PerLevel * nível da classe; o 1º de cada classe é grátis
	Respec = { Base = 40, PerLevel = 6, FirstFree = true },
}

-- XP para ir do nível L ao L+1 (curva central, usada por conta e classes)
B.XPCurve = { Base = 100, Exponent = 1.4, Flat = 40 }
function B.XPToNext(level: number): number
	local c = B.XPCurve
	return math.floor(c.Base * level ^ c.Exponent + c.Flat)
end

-- fontes de XP (classe ativa + conta). Valores base; multiplicador da ilha abaixo.
B.XP = {
	Kill = {
		Crawler = 12, SporeSpitter = 14, RootParasite = 20, RootGuardian = 70, Predator = 34, Sentinel = 46,
		Colossus = 160, Aberration = 110, Fauna = 10, Nest = 120, Boss = 650, DungeonNest = 90,
	},
	KillDefault = 10,
	AssistShare = 1, -- quem causou dano recebe XP cheio do abate (co-op nunca é punido)
	NearbyShare = 0.35, -- aliado perto (sem dano) recebe esta fração
	NearbyRange = 70,
	Quest = { Main = 450, Side = 200 },
	Discovery = 80, -- segredo encontrado
	IslandVisit = 60, -- 1ª visita a uma ilha
	Shrine = 260, -- santuário ativado (toda a equipe presente recebe)
	IslandPurified = 900,
	CampaignFlag = 600, -- núcleo vital / marco de campanha
	NightSurvived = 70, -- evento: sobreviver a uma noite
	HarvestPerUnit = 0.5,
	Craft = 6,
	-- crédito de suporte (cura/escudo/reparo/controle) convertido em XP
	Support = { PerHealHP = 0.35, PerShieldHP = 0.3, PerRepairHP = 0.3, PerCCSecond = 3 },
}

-- anti-farm: por jogador, janela deslizante (não persiste; reinicia por sessão de servidor)
B.AntiFarm = {
	Window = 60, -- s
	MaxXPPerWindow = 2400, -- acima disso o XP cai para DiminishedRate
	DiminishedRate = 0.15,
	SameKindKills = 30, -- abates do mesmo tipo por janela antes de reduzir
	SameKindRate = 0.3,
	HarvestXPPerWindow = 60,
	SupportXPPerWindow = 360,
	CraftXPPerWindow = 60,
}

----------------------------------------------------------------------------- atributos
-- chave -> { padrão, mínimo, máximo }. Mult = multiplicador (1 = normal); Add = valor somado.
B.StatCaps = {
	MaxHealth = { 100, 50, 600 },
	MeleeDamage = { 1, 0.5, 3 },
	RangedDamage = { 1, 0.5, 3 },
	AbilityDamage = { 1, 0.5, 3.5 },
	CritChance = { 0, 0, 0.5 },
	CritMult = { 1.5, 1.5, 3 },
	DamageReduction = { 0, 0, 0.6 },
	Healing = { 1, 0.5, 2.5 },
	HealRadius = { 1, 1, 1.8 },
	ShieldPower = { 1, 1, 2.5 },
	AllyAura = { 0, 0, 0.25 }, -- redução de dano para aliados perto (Guardião Protetor)
	StunDuration = { 1, 0.5, 2.5 },
	AbilityCooldown = { 0, 0, 0.4 }, -- redução da recarga
	AbilityRange = { 1, 1, 1.6 },
	WeaponRange = { 1, 1, 1.35 },
	BonusVsElite = { 0, 0, 0.8 }, -- dano extra contra chefes/colossos/guardiões
	BonusVsCorrupt = { 0, 0, 0.8 }, -- dano extra contra ninhos e chefe (Druida Purificação)
	TurretDamage = { 1, 0.5, 3 },
	TurretDuration = { 1, 1, 2.2 },
	TurretFireRate = { 1, 1, 2 },
	TurretRange = { 1, 1, 1.5 },
	PurifyPower = { 1, 1, 2 },
	HarvestPower = { 0, 0, 3 }, -- soma ao poder da ferramenta (mais rápido; rendimento por nó NÃO muda)
	MoveSpeed = { 1, 0.8, 1.25 },
	DodgeCooldown = { 0, 0, 0.45 },
	DodgeIFrames = { 0, 0, 0.3 },
	BlockDuration = { 0, 0, 1.5 },
}

-- base por classe + crescimento por nível (antes de talentos/equipamento/temporários)
B.Classes = {
	Bacon = { Base = { MaxHealth = 100 }, PerLevel = {} },
	Guardian = { Base = { MaxHealth = 150, DamageReduction = 0.08 }, PerLevel = { MaxHealth = 3, MeleeDamage = 0.008 } },
	Ranger = { Base = { MaxHealth = 100, CritChance = 0.08, MoveSpeed = 1.05 }, PerLevel = { MaxHealth = 1.6, RangedDamage = 0.012 } },
	Engineer = { Base = { MaxHealth = 115, HarvestPower = 1 }, PerLevel = { MaxHealth = 2, MeleeDamage = 0.006, TurretDamage = 0.01 } },
	Druid = { Base = { MaxHealth = 105, Healing = 1.05 }, PerLevel = { MaxHealth = 1.8, Healing = 0.01, RangedDamage = 0.006 } },
}

----------------------------------------------------------------------------- inimigos
-- dificuldade por ilha (a campanha vai Forest -> Highlands -> Ruins -> Scar). XP acompanha o risco.
B.Islands = {
	Forest = { HP = 1, Damage = 1, XP = 1 },
	Highlands = { HP = 1.3, Damage = 1.2, XP = 1.3 },
	Ruins = { HP = 1.65, Damage = 1.4, XP = 1.65 },
	Scar = { HP = 2.1, Damage = 1.65, XP = 2.1 },
	Cave = { HP = 1.2, Damage = 1.1, XP = 1.4 }, -- cavernas (InDungeon)
}
-- 1-8 jogadores: conta só participantes ATIVOS (vivos, mesmo contexto, perto do ponto)
B.PlayerScaling = { Range = 150, HPPerExtra = 0.35, DamagePerExtra = 0.06, MaxPlayers = 8 }
B.Boss = { BaseHP = 1300, PerPlayer = 0.55 } -- Spore Matriarch (BossService)

----------------------------------------------------------------------------- ferramentas
-- Tier: 1 madeira/pedra, 2 ferro, 3 cristal/floresta, 4 ancestral, 5 purificada. Power = dano por golpe no nó.
-- Rendimento por nó é FIXO (HP do nó) => tier maior só coleta mais rápido; economia não infla.
B.NodeMinTier = { Tree = 0, Rock = 0, Fiber = 0, Iron = 1, CorruptedCrystal = 2 }

----------------------------------------------------------------------------- gigante
-- corrupção 0-100 DERIVADA da purificação das ilhas (persistida no mundo da equipe). Peso = gravidade da ilha.
B.Giant = {
	Weights = { Forest = 3, Highlands = 2, Ruins = 3, Scar = 4 },
	Moods = { -- limite inferior (inclusive) de cada estado emocional
		{ Id = "Sereno", Min = 0 }, { Id = "Preocupado", Min = 25 }, { Id = "Irritado", Min = 50 }, { Id = "Furioso", Min = 75 },
	},
}
function B.GiantMood(pct: number): string
	local id = "Sereno"
	for _, m in B.Giant.Moods do
		if pct >= m.Min then id = m.Id end
	end
	return id
end

return B
