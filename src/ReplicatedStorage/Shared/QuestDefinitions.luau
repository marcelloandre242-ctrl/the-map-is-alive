--!strict
-- QuestDefinitions: missões ligadas a ações REAIS do mundo (nada depende de NPC/estrutura inexistente).
-- Tipos de objetivo (QuestService avalia):
--   talk {npc}            falar com um NPC (InteractionService)
--   visit {island}        entrar numa ilha (IslandDefinitions.At)
--   near {path, r}        chegar perto de um lugar físico (caminho no Workspace)
--   above {path, dy}      subir acima de um ponto (ex.: deque da torre)
--   dungeon {id}          entrar numa caverna (atributo InDungeon)
--   flag {flag}           flag da campanha da EQUIPE (ex.: ForestCore) — progresso compartilhado
--   shrines {island, n}   santuários ativados na ilha (estado da EQUIPE) — compartilhado
--   kill {n, island?}     derrotar inimigos (EnemyService.Died)
--   gather {item, n}      coletar recurso (HarvestService.Harvested)
--   build {n}             construir peças (BuildingService.Placed)
-- Textos em pt-BR (Fase 6 move para a tabela de localização pelos mesmos ids).
local M = {}

export type Step = { kind: string, text: string, [string]: any }
export type Quest = { Id: string, Type: string, Name: string, Desc: string, Region: string, Steps: { Step }, Reward: { Shards: number?, Items: { [string]: number }? }, Requires: string?, Order: number }

local HOLLOW = "World.Expansion.East.HollowRoot"

M.List = {
	{ Id = "MQ1", Type = "Principal", Order = 1, Name = "A Floresta Está Morrendo", Region = "Floresta",
		Desc = "O chefe da vila teme que a corrupção tenha chegado às raízes do gigante. Descubra a origem e purifique o primeiro Núcleo Vital.",
		Steps = {
			{ kind = "talk", npc = "Chief", text = "Fale com o chefe da vila" },
			{ kind = "visit", island = "Forest", text = "Investigue a Floresta" },
			{ kind = "near", path = HOLLOW, r = 32, text = "Encontre a árvore oca roxa" },
			{ kind = "dungeon", id = "InfectedRoots", text = "Entre nas Raízes Infectadas" },
			{ kind = "flag", flag = "ForestCore", text = "Descubra a origem da corrupção e purifique o núcleo" },
		},
		Reward = { Shards = 150, Items = { Crystal = 6 } } },
	{ Id = "MQ2", Type = "Principal", Order = 2, Requires = "MQ1", Name = "Os Ventos das Highlands", Region = "Highlands",
		Desc = "Com a Floresta curada, as Highlands se abrem. Os santuários das montanhas precisam de vocês.",
		Steps = {
			{ kind = "talk", npc = "Chief", text = "Conte ao chefe da vila o que aconteceu" },
			{ kind = "visit", island = "Highlands", text = "Suba às Highlands" },
			{ kind = "near", path = "World.Landmarks.AltarDosVentos", r = 24, text = "Encontre o Altar dos Ventos" },
			{ kind = "shrines", island = "Highlands", n = 3, text = "Ative os 3 santuários das Highlands" },
		},
		Reward = { Shards = 180, Items = { IronOre = 6 } } },
	{ Id = "MQ3", Type = "Principal", Order = 3, Requires = "MQ2", Name = "Ruínas Esquecidas", Region = "Ruins",
		Desc = "Uma civilização antiga viveu nas costas do gigante. Seus templos guardam pistas sobre a corrupção.",
		Steps = {
			{ kind = "visit", island = "Ruins", text = "Chegue às Ruins" },
			{ kind = "near", path = "World.Landmarks.TemploAntigo", r = 26, text = "Explore o Templo Antigo" },
			{ kind = "shrines", island = "Ruins", n = 3, text = "Ative os 3 santuários das Ruins" },
		},
		Reward = { Shards = 200, Items = { PureCrystal = 1 } } },
	{ Id = "MQ4", Type = "Principal", Order = 4, Requires = "MQ3", Name = "O Coração da Corrupção", Region = "Scar",
		Desc = "Tudo aponta para a Scar, a ferida aberta nas costas do gigante. A origem da infecção está lá.",
		Steps = {
			{ kind = "visit", island = "Scar", text = "Entre na Scar" },
			{ kind = "near", path = "World.Landmarks.CatedralCorrompida", r = 30, text = "Alcance a Catedral Corrompida" },
			{ kind = "shrines", island = "Scar", n = 3, text = "Ative os 3 santuários da Scar" },
		},
		Reward = { Shards = 250, Items = { PureCrystal = 2 } } },

	-- secundárias (disponíveis desde o início ou após um passo da principal)
	{ Id = "SQ_Shrines", Type = "Purificação", Order = 10, Name = "Raízes que Curam", Region = "Floresta",
		Desc = "Os santuários da Floresta podem conter a corrupção se forem reacendidos.",
		Steps = { { kind = "shrines", island = "Forest", n = 3, text = "Ative os 3 santuários da Floresta" } },
		Reward = { Shards = 80, Items = { Crystal = 4 } } },
	{ Id = "SQ_Hunt", Type = "Combate", Order = 11, Name = "Pragas da Floresta", Region = "Floresta",
		Desc = "Criaturas corrompidas ameaçam quem trabalha na Floresta.",
		Steps = { { kind = "kill", n = 6, island = "Forest", text = "Derrote criaturas corrompidas na Floresta" } },
		Reward = { Shards = 60, Items = { Fiber = 6 } } },
	{ Id = "SQ_Gather", Type = "Coleta", Order = 12, Name = "Suprimentos da Vila", Region = "Vila",
		Desc = "A vila precisa de material para resistir às noites.",
		Steps = {
			{ kind = "gather", item = "Wood", n = 20, text = "Colete madeira" },
			{ kind = "gather", item = "Stone", n = 10, text = "Colete pedra" },
		},
		Reward = { Shards = 40, Items = { Crystal = 2 } } },
	{ Id = "SQ_Build", Type = "Secundária", Order = 13, Name = "Um Abrigo Seguro", Region = "Vila",
		Desc = "Construa defesas perto do Vital Beacon antes que a noite chegue.",
		Steps = { { kind = "build", n = 3, text = "Construa 3 peças na fortaleza" } },
		Reward = { Shards = 50, Items = { Wood = 10 } } },
	{ Id = "SQ_Tower", Type = "Exploração", Order = 14, Name = "Vigia da Floresta", Region = "Floresta",
		Desc = "Do alto da Torre de Observação dá para ver quase todas as costas do gigante.",
		Steps = { { kind = "above", path = "World.Landmarks.TorreDeObservacao", dy = 23, r = 9, text = "Suba ao topo da Torre de Observação" } },
		Reward = { Shards = 40 } },
} :: { Quest }

local byId: { [string]: Quest } = {}
for _, q in M.List do byId[q.Id] = q end
function M.Get(id: string): Quest? return byId[id] end

-- falas do chefe da vila por momento da campanha
M.ChiefLines = {
	Intro = {
		"Então vocês finalmente chegaram...",
		"Bem-vindos às costas do Guardião.",
		"Estas terras já foram um refúgio de vida.",
		"Mas algo está crescendo sob nossos pés.",
		"Se a corrupção alcançar o coração do gigante, talvez não reste um lugar seguro para nós.",
		"Vão à Floresta, a leste. Procurem a árvore oca roxa: as raízes doentes começam ali.",
	},
	AfterForest = {
		"Vocês curaram a Floresta! Sinto o gigante respirar mais leve.",
		"Mas a corrupção não nasceu ali. Os ventos das Highlands trazem cheiro de podridão.",
		"Subam às montanhas ao sul e reacendam os santuários.",
	},
	Hint = "Sigam o marcador dourado. E voltem antes do anoitecer!",
}

return M
