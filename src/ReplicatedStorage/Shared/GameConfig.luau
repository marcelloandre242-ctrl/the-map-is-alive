--!strict
-- GameConfig: TODOS os números de balanceamento ficam aqui (ajustar após testes com jogadores reais).
local Config = {}

-- FEATURE FLAG (Diretiva 5.0): "Survival" = mundo contínuo cooperativo; "Rounds" = jogo antigo de rodadas (rollback).
Config.Mode = "Survival"

Config.Round = {
	Exploration = 150,
	Warning = 45,
	Awakening = 75,
	Results = 20,
}

Config.Awakening = {
	Start = 12, -- nível no início de cada rodada
	Max = 100,
	PerPlayerRoundCap = 45, -- quanto UM jogador pode aumentar por rodada (anti-griefing)
	Thresholds = { 25, 50, 75 },
	Sources = {
		Dream = 1,
		Glowing = 4,
		Tutorial = 3,
		Drum = 10,
		Bell = -8,
		ChoiceCalm = -12,
		ChoiceWake = 12,
	},
}

Config.Mining = {
	Range = 14,
	Cooldown = 0.5,
	Hits = { Dream = 2, Glowing = 3, Tutorial = 1 },
	Respawn = { Dream = 25, Glowing = 60 },
	Shards = { Dream = 2, Glowing = 6, Tutorial = 5 },
}

Config.Interact = {
	Range = 14,
	BellCooldown = 14,
	DrumCooldown = 20,
	GlobalCooldown = 2.5,
}

Config.Tutorial = {
	ExploreTime = 7, -- s até pedir o cristal
	RevealFallback = 40, -- revelação garantida mesmo sem coletar o cristal
	RevealAfterCrystal = 3.5,
	ChoiceAfterReveal = 5,
}

Config.Sneeze = {
	InhaleTime = 5,
	WaveSpeed = 130, -- studs/s
	WaveLength = 640,
	Knockback = 65,
	Upward = 40,
	Recover = 3,
	CountByLevel = { { below = 35, count = 1 }, { below = 70, count = 2 }, { below = 1000, count = 3 } },
}

-- BALANCEAMENTO DE DIFICULDADE (Fase 6). Ajustar aqui após playtests reais.
Config.Balance = {
	StartCourage = 3,
	MaxCourage = 3,
	SneezeDamage = 1,
	ItchDamage = 1,
	MaxDamagePerEvent = 1, -- um evento NUNCA tira mais que isso (ITCHY BACK tem 2 ondas)
	SpawnProtection = 3, -- s após entrar/renascer sem poder ser atingido
	ItchWarn = 3.5, -- s de aviso dos círculos
	ItchRadius = 16, -- raio desenhado
	MinInhale = 4.0, -- nenhum humor pode avisar o espirro com menos que isso
	MinGapBetweenEvents = 8, -- s mínimos entre ataques (reposicionar / respirar)
	MaxEventsPerRound = 4,
	-- recuperação: +1 coragem após ficar sem dano por Delay s (Warning/Awakening). Não revive quem zerou.
	Regen = { Enabled = true, Delay = 30, Amount = 1 },
	HeartHeal = 1, -- acalmar o coração da caverna também recupera 1 coragem (cooldown do coração)
	-- tolerância de latência (limitada: não permite escapar de tudo)
	-- Medido no Studio com IncomingReplicationLag 0.25: o servidor vê o movimento do cliente ~0,48s depois.
	-- Janela ~0,4-0,45s cobre até ~300 ms de ping sem permitir escapar de tudo.
	Latency = { ShelterPad = 2.5, ShelterRecheck = 0.45, ItchRadiusSlack = 1.5, ItchRecheck = 0.4 },
	-- escala por número de jogadores (1-8)
	Players = {
		ItchSpotsBase = 3, -- círculos aleatórios extras
		ItchSpotsMax = 9, -- círculos totais (1 perto de cada jogador + extras)
		SoloStrength = 0.85, -- força do empurrão com 1 jogador
		SmallGroupStrength = 0.95, -- 2-3 jogadores
	},
}

Config.Survival = {
	Courage = Config.Balance.StartCourage,
}

Config.Rewards = {
	Survive = 15,
	Participation = 5,
	CalmBonus = 10,
	CalmBonusBelow = 30,
	Discovery = 25,
	MaxShardGrant = 500, -- trava de sanidade por concessão
}

Config.Score = {
	Crystal = 10,
	Survive = 50,
	Discovery = 25,
	Action = 5,
}

Config.Data = {
	StoreName = "TMIA_Players_v1",
	SchemaVersion = 3, -- v2: Inventory (survival); v3 (2026-11-09): Progress (conta + nível/XP/talentos por classe)
	AutosaveInterval = 120,
	LockTimeout = 600, -- lock é renovado a cada autosave (120s); 10 min sem renovação = servidor morto
	LoadRetries = 5,
}

Config.World = {
	FallY = -150, -- Fase 7: mar em y=-40 e leito em y≈-118; o mar agora é nadável (WaterService). Abaixo disto = fora do mundo
	SneezeDirection = Vector3.new(0, 0, 1), -- a cabeça olha para +Z (vila)
}

Config.Secrets = {
	{ Id = "SleepingEye", Name = "The Sleeping Eye", Hint = "The mountain is watching..." },
	{ Id = "HiddenHeart", Name = "The Hidden Heart", Hint = "Something beats in the west." },
	{ Id = "LivingRock", Name = "The Living Rock", Hint = "One rock in the forest blinks." },
	{ Id = "WhisperingTree", Name = "The Whispering Tree", Hint = "A purple tree hums at the forest edge." },
	{ Id = "GiantsBreath", Name = "The Giant's Breath", Hint = "Stand before its nose while it sleeps." },
	{ Id = "FirstAwakening", Name = "The First Awakening", Hint = "Survive a full awakening." },
}

-- ============================== SURVIVAL (Fase A/B) ==============================
-- Ciclo de mundo contínuo: 12 min (7 dia / 1 crepúsculo / 4 noite). Eventos do gigante só à noite.
Config.DayNight = {
	Day = 420,
	Dusk = 60,
	Night = 240,
	Clock = { DayStart = 6.5, DayEnd = 17.6, DuskEnd = 19.2, NightEnd = 30.4 }, -- 30.4 = 6.4h do dia seguinte
	NightEvents = { Min = 1, Max = 3 }, -- eventos do gigante por noite (escala com o nível de despertar)
	AwakeningDecayPerMin = 2, -- o gigante se acalma devagar durante o dia
	NightAwakeningBoost = 12, -- a noite deixa o gigante inquieto
	-- Fase 3 (relógio global contínuo, servidor = fonte da verdade; ver Shared.WorldClock)
	CycleSeconds = 1440, -- 24 min reais = 24 h no jogo (1 h = 60 s)
	StartHour = 7, -- hora ao iniciar o servidor
	Hours = { Morning = 6, Afternoon = 12, Night = 18, Dusk = 18, NightGameplay = 19 }, -- Dusk 18-19 = aviso; eventos do gigante 19h-6h
}

-- Fase 4: defesa (DefenseService). Esquiva = todas as classes menos o Guardião; Bloqueio = Guardião.
Config.Defense = {
	DodgeIFrames = 0.4, -- s de invulnerabilidade (ForceField invisível no servidor)
	DodgeCooldown = 1.4,
	DodgeSpeed = 52, -- impulso do rolamento (aplicado pelo cliente dono do personagem)
	BlockMax = 1.5, -- s segurando o escudo
	BlockCooldown = 2.5, -- depois de soltar
	BlockWalkSpeed = 6,
}

-- Fase 3: fauna viva (FaunaService). População limitada, ativa só perto de jogadores; corrupção de animais.
Config.Fauna = {
	MaxTotal = 30,
	MaxCorrupted = 8, -- teto de animais corrompidos simultâneos no mundo
	ActivationRange = 260, -- habitat a menos disso de um jogador = população ativa
	DespawnRange = 340, -- animal longe de todos por DespawnAfter s volta para a contagem virtual
	DespawnAfter = 20,
	Tick = 0.2, -- IA a 5 Hz (cliente interpola)
	SenseEvery = 1, -- exposição/percepção a 1 Hz
	HomeRadius = 42,
	ExposureMin = 0.45, -- intensidade mínima (CorruptionLevels) para contaminar
	ExposurePerSec = 0.009, -- ~110 s até transformar (à noite ou perto de ninho)
	ExposureDecay = 0.006,
	NestRange = 38,
	SpawnCorruptedShare = 0.35, -- fração de nascimentos já corrompidos = intensidade * isto
	RespawnDelay = 25,
}

-- Fase 3: atmosfera local (cada cliente), música e densidades. Valores centrais (sem números mágicos espalhados).
Config.Ambience = {
	BlendSeconds = 3.5, -- transição de atmosfera ao entrar/sair de região corrompida
	MinBrightness = 0.9, -- piso de luz para navegação (mesmo no nível 4 à noite)
	NightCorruptionBoost = 0.25, -- a corrupção fica mais ameaçadora à noite
	ParticleRadius = 40, -- emissores locais seguem a câmera nesse raio
	MusicFade = 3, -- s de crossfade
	MusicVolume = 0.45,
	AmbienceVolume = 0.55,
	CombatMemory = 6, -- s que o contexto de combate persiste após o último golpe
	Quality = { Low = 0.35, Medium = 0.7, High = 1 }, -- multiplicador de partículas por qualidade gráfica
}

-- Coleta: dano por golpe = poder (mão 1, ferramenta certa 3). Cada ponto de dano = 1 unidade do recurso.
Config.Harvest = {
	Range = 13,
	Cooldown = 0.45,
	HandPower = 1,
	Nodes = {
		Tree = { Item = "Wood", HP = 10, Tool = "Axe", Respawn = 45, Text = "Tree", Action = "Chop" },
		Rock = { Item = "Stone", HP = 10, Tool = "Pickaxe", Respawn = 50, Text = "Rock", Action = "Mine" },
		Fiber = { Item = "Fiber", HP = 3, Tool = nil, Respawn = 30, Text = "Fiber Bush", Action = "Gather" },
		Iron = { Item = "IronOre", HP = 6, Tool = "Pickaxe", Respawn = 70, Text = "Iron Ore", Action = "Mine" },
		CorruptedCrystal = { Item = "CorruptedCrystal", HP = 4, Tool = "Pickaxe", Respawn = 90, Text = "Corrupted Crystal", Action = "Break" },
	},
	CrystalPerBreak = { Dream = 2, Glowing = 4, Tutorial = 1 }, -- cristais também viram recurso no Survival
}

Config.Inventory = {
	MaxStack = 500, -- teto por recurso
	MaxGrant = 50, -- trava de sanidade por concessão
	StarterItems = {}, -- itens mantidos/concedidos ao iniciar uma partida nova (equipamentos/recursos antigos são limpos)
}

-- Construção: grade, limites e área (FortressPlate em Workspace.World.Survival)
Config.Build = {
	Grid = 4,
	Range = 34, -- distância máx. jogador -> peça
	MaxHeight = 40, -- acima do topo da placa
	MaxPieces = 400, -- por mundo (equipe)
	RefundFull = 30, -- s: desfazer recente devolve 100%
	RefundRate = 0.5, -- depois disso devolve 50%
	StationRange = 16, -- distância até a Workbench para receitas que exigem estação
}

-- ============================== DIRETIVA 6.0 ==============================
-- Mundo expandido: limite de queda/fuga (antes 430) e zona segura
-- Fase 7: oxigênio/afogamento e correnteza da borda (WaterService)
Config.Water = { MaxOxygen = 100, DrainPerSec = 6, RefillPerSec = 40, DrownTick = 2.5, SoftRadius = 980 }
Config.WorldBounds = { Radius = 1100 } -- 2026-11-09: costas do gigante fundidas (~±760) + cabeça ao norte (z≈-990)

-- Corrupção (0-100). Estado do MUNDO da equipe (hoje em memória do servidor: persistência coletiva = Fase C).
Config.Corruption = {
	Start = 35,
	Cap = 100, -- teto (permite colapso em 100%; cai para CapAfterForestCore depois do 1º Núcleo Vital)
	CapAfterForestCore = 70,
	Stages = { 25, 50, 75 }, -- CONTAINED / SPREADING / DANGEROUS / CRITICAL
	NestPerMin = 0.5, -- cada ninho ativo
	NightPerMin = 0.5,
	PurifierPerMin = 0.6, -- cada Basic Purifier construído
	GreaterPurifierPerMin = 1.5,
	NestDestroyed = -6,
	CrystalPurified = -1,
	ForestCore = -20,
	Tick = 5,
}

Config.Nest = {
	HP = 420,
	ExtraPlayerHP = 0.3, -- +30% por jogador extra por perto (máx. 8)
	Respawn = 480, -- 8 min
	RewardCooldown = 600, -- mesmo jogador / mesmo ninho
	GuardRange = 70,
	MaxGuards = 3,
	GuardEvery = 8,
}

Config.Beacon = { MaxShield = 100, ChargePerCrystalCharge = 25 }

-- Encerramento da partida (vitória, colapso por corrupção crítica, queda total do grupo e retorno automático ao Lobby)
Config.MatchEnd = {
	Enabled = true,
	VictoryReturnDelay = 35, -- s após concluir o Ato I antes de retornar ao Lobby
	DefeatReturnDelay = 22, -- s após derrota antes de retornar ao Lobby
	CriticalCorruptionThreshold = 100, -- % de corrupção que inicia contagem de colapso
	CriticalCorruptionHold = 25, -- s contínuos em Corrupção crítica para causar derrota
	DefeatConsolationShards = 15, -- bônus mínimo de esforço (se houve progresso)
	DefeatConsolationXP = 60,
}

-- ============================== DIRETRIZ 8.0: EQUIPE PERSISTENTE ==============================
-- Mundo da equipe salvo num DataStore próprio (Studio usa _STUDIO; place não publicado usa store simulado em memória).
Config.Team = {
	StoreName = "TMIA_Teams_v1",
	Schema = 1,
	MaxMembers = 8,
	Autosave = 60, -- s (renova o lock de sessão)
	SaveSoon = 8, -- s após um evento importante (santuário, núcleo, construção, depósito)
	LockTimeout = 600, -- s sem renovação = servidor morto (lock pode ser tomado)
	StashMax = 5000, -- teto por recurso no depósito coletivo
	StashStep = 50, -- máx. por operação
	StashRange = 22, -- distância até o Vital Beacon
	MaxDocBytes = 3500000, -- aviso antes do limite de 4 MB por chave
}

-- Lobby/grupos (2026-11-09): grupo fechado de até 8 -> servidor reservado do mesmo place. Estado vivo em MemoryStore.
Config.Party = {
	MapName = "TMIA_Parties_v1", -- MemoryStore HashMap (sufixo _STUDIO no Studio)
	MaxMembers = 8,
	CodeLength = 6, -- só letras sem I/O (24^6 combinações)
	Expire = 6 * 3600, -- s: TTL do grupo e do índice do jogador (renovado enquanto há alguém online)
	ServerExpire = 24 * 3600, -- s: TTL de ps_<PrivateServerId> (renovado pelo servidor reservado)
	Touch = 300, -- s entre renovações de TTL
	Poll = 3, -- s entre leituras dos grupos com membros neste servidor
	InviteTTL = 60, -- s de validade de um convite no mesmo servidor
	AutoTeleportWindow = 90, -- s após o COMEÇAR em que membros em outros servidores são levados automaticamente
	HostWait = 25, -- s que o servidor reservado espera o líder antes de hospedar o mundo de outra equipe
	LockRetry = 60, -- s tentando pegar o lock do mundo da equipe (o servidor público de origem ainda gravando)
	TeleportRetries = 3,
}

Config.Combat = {
	MaxEnemies = 26,
	ActiveRange = 220, -- inimigos longe de todos os jogadores dormem
	Tick = 0.1,
	Leash = 130,
	LootShareWindow = 20, -- s: quem causou dano recentemente também recebe
}

-- Passes premium (Game Passes). GamePassId = 0 => compra DESATIVADA (o dono cria o passe no Creator Hub e cola o ID aqui).
-- StudioUnlock só vale com RunService:IsStudio() (jamais em servidor público).
Config.Premium = {
	Druid = { GamePassId = 2075897018, Name = "CLASSE DRUIDA", Desc = "Desbloqueia o Druida: cura em área, raízes que prendem inimigos e +poder de purificação.", Order = 1 },
	VIP = { GamePassId = 2074996996, Name = "PASSE VIP & BÔNUS XP", Desc = "+50% de XP, 1 Renascimento Heroico GRÁTIS por partida, Respec grátis ilimitado e tag [VIP].", Order = 2 },
	DoubleShards = { GamePassId = 2074996997, Name = "2x DREAM SHARDS", Desc = "Receba o dobro de Dream Shards ao sobreviver à noite, derrotar chefes, missões e baús.", Order = 3 },
	MasterHarvester = { GamePassId = 2075921049, Name = "MESTRE COLETOR", Desc = "+2 de Poder de Coleta em todas as classes (quebra árvores, rochas, ferro e cristais mais rápido).", Order = 4 },
	StudioUnlock = true,
}

Config.CosmeticsOrder = {
	"AngelicWings",
	"SolarHaloAura",
	"FrostPetalAura",
	"AbyssalWings",
	"AncestralMantle",
	"CrystalWisp",
	"SolarBlade",
	"StarlightBow",
	"PureTurret",
	"MotherStaff",
}

Config.Cosmetics = {
	AngelicWings = {
		Id = "AngelicWings",
		Slot = "Wings",
		Title = "ASAS ANGELICAIS",
		Category = "ASAS • CELESTIAL",
		Desc = "Asas angelicais luminosas com penas douradas e auréola sagrada.",
		Price = 1000,
		Color = Color3.fromRGB(255, 232, 155),
		Order = 1,
	},
	SolarHaloAura = {
		Id = "SolarHaloAura",
		Slot = "Aura",
		Title = "AURA DO SOL NASCENTE",
		Category = "AURA & TRAJE",
		Desc = "Anel solar luminoso e fagulhas douradas girando ao redor do herói.",
		Price = 750,
		Color = Color3.fromRGB(255, 200, 75),
		Order = 2,
	},
	FrostPetalAura = {
		Id = "FrostPetalAura",
		Slot = "Aura",
		Title = "AURA DA FLORESTA VIVA",
		Category = "AURA & TRAJE",
		Desc = "Brisa turquesa e pétalas esmeralda dançando ao seu redor.",
		Price = 750,
		Color = Color3.fromRGB(95, 240, 195),
		Order = 3,
	},
	AbyssalWings = {
		Id = "AbyssalWings",
		Slot = "Wings",
		Title = "ASAS DO CREPÚSCULO",
		Category = "ASAS • MÍSTICA",
		Desc = "Asas cristalinas de ametista e energia turquesa do Gigante.",
		Price = 950,
		Color = Color3.fromRGB(165, 115, 255),
		Order = 4,
	},
	AncestralMantle = {
		Id = "AncestralMantle",
		Slot = "Aura",
		Title = "MANTO DOS ANCESTRAIS",
		Category = "AURA & TRAJE",
		Desc = "Partículas de energia pura ao caminhar pelas costas do Gigante.",
		Price = 800,
		Color = Color3.fromRGB(255, 115, 165),
		Order = 5,
	},
	CrystalWisp = {
		Id = "CrystalWisp",
		Slot = "Companion",
		Title = "FOGO-FÁTUO DE CRISTAL",
		Category = "COMPANHEIRO DE LUZ",
		Desc = "Espírito luminoso que flutua ao seu lado durante a noite.",
		Price = 600,
		Color = Color3.fromRGB(175, 125, 255),
		Order = 6,
	},
	SolarBlade = {
		Id = "SolarBlade",
		Slot = "Guardian",
		Title = "LÂMINA & ESCUDO SOLAR",
		Category = "ARMA • GUARDIÃO",
		Desc = "Espada e escudo banhados em cristal dourado com rastro de luz.",
		Price = 350,
		Color = Color3.fromRGB(255, 195, 70),
		Order = 7,
	},
	StarlightBow = {
		Id = "StarlightBow",
		Slot = "Ranger",
		Title = "ARCO ESTELAR DO VENTO",
		Category = "ARMA • PATRULHEIRO",
		Desc = "Dispara flechas com feixes turquesa e efeito de constelação.",
		Price = 350,
		Color = Color3.fromRGB(80, 225, 215),
		Order = 8,
	},
	PureTurret = {
		Id = "PureTurret",
		Slot = "Engineer",
		Title = "TORRETA DE CRISTAL PURO",
		Category = "VISUAL • ENGENHEIRO",
		Desc = "Transforma sua torreta e martelo em tecnologia ancestral.",
		Price = 350,
		Color = Color3.fromRGB(245, 145, 60),
		Order = 9,
	},
	MotherStaff = {
		Id = "MotherStaff",
		Slot = "Druid",
		Title = "CAJADO DA ÁRVORE-MÃE",
		Category = "ARMA • DRUIDA",
		Desc = "Cajado vivo com pétalas flutuantes e círculo de cura dourado.",
		Price = 400,
		Color = Color3.fromRGB(115, 235, 145),
		Order = 10,
	},
}

function Config.SecretById(id: string)
	for _, s in Config.Secrets do
		if s.Id == id then return s end
	end
	return nil
end

return Config
