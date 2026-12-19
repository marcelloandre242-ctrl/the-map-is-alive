--!strict
-- Localization (Fase 6): tabela única de textos + 8 idiomas. Fonte = o texto como aparece no jogo (EN ou PT).
-- Cada idioma é Shared.Locales.<código> = array PARALELO a Sources (mesma ordem; "=" = igual à fonte).
-- T(texto) resolve: exato -> modelo com números ("DIA #") -> sufixo " (x/y)" -> prefixo conhecido ("MISSÃO CONCLUÍDA: " + resto).
-- O servidor publica tudo num LocalizationTable (LocaleService); o cliente traduz a UI (LocalizeController).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = {}

M.Languages = {
	{ code = "pt-BR", name = "Português", roblox = "pt-br" },
	{ code = "en", name = "English", roblox = "en-us" },
	{ code = "es", name = "Español", roblox = "es-es" },
	{ code = "fr", name = "Français", roblox = "fr-fr" },
	{ code = "de", name = "Deutsch", roblox = "de-de" },
	{ code = "ja", name = "日本語", roblox = "ja-jp" },
	{ code = "ko", name = "한국어", roblox = "ko-kr" },
	{ code = "zh-CN", name = "简体中文", roblox = "zh-cn" },
}

M.Sources = {
	-- HUD
	"SHELTER", "OBJECTIVE", "SKIP TUTORIAL", "IT'S LOOKING AT YOU... WHAT WILL YOU DO?", "CALM THE CREATURE", "WAKE IT UP!", "YOU SURVIVED!", "SETTINGS",
	"CAMERA SHAKE: ", "REDUCE EFFECTS: ", "SOUND: #%", "OPTIONS", "ON", "OFF", "MUSIC: #%", "AMBIENCE: #%", "GRAPHICS: ", "AUTO", "LOW", "MEDIUM", "HIGH", "LANGUAGE: ",
	-- relógio / estado
	"DIA #", "MANHÃ ☀  #:#", "TARDE ☀  #:#", "NOITE ☾  #:#", "SECRETS #/#", "AWAKENING #%  •  ASLEEP", "AWAKENING #%  •  DROWSY", "AWAKENING #%  •  STIRRING", "AWAKENING #%  •  WAKING!",
	"PLAYFUL", "GRUMPY", "SLEEPY", "*sniff sniff*  SOMETHING TICKLES ITS NOSE...", "ACHOOOO!!!", "SECRET FOUND: ", "Test mode: progress is not saved in this session.",
	-- tutorial / construção / criação
	"WELCOME BACK, EXPLORER!", "EXPLORE THE ISLAND!", "COLLECT THE GLOWING CRYSTAL!", "BUILD", "CRAFT", "CRAFTING", "BUILD YOUR FORTRESS", "REMOVE MODE", "PLACE", "ROTATE", "DONE", "OWNED", "REMOVE",
	"REMOVE: aim at one of your pieces", "The fortress area is not available.", "Bare hands are slow! Craft a Stone Axe / Pickaxe to gather 3x faster.",
	-- classes
	"Abilities unlock in a future update - the look is yours now!", "CHOOSE YOUR CLASS", "CHOOSE CLASS", "BECOME ", "FREE",
	"Tank / Defense", "Sword and shield. Holds the line and protects allies and the Vital Beacon.", "Shield Bash", "Taunt", "Guardian Barrier",
	"Ranged DPS / Explorer", "Bow and traps. Fast, sharp-eyed and the first to spot danger.", "Piercing Shot", "Hunter Trap", "Weak Point Mark",
	"Builder / Technology", "Hammer and gadgets. Builds turrets and repairs the fortress.", "Deploy Turret", "Emergency Repair", "Overcharge",
	"Healer / Support", "Staff and nature magic. Heals the team and purifies the Corruption.", "Nature Heal", "Entangling Roots", "Purification Field",
	-- mundo / purificação / equipe
	"CORRUPTION", "WORLD", "NEXT?", "HEAL THE WORLD", "WHAT SHOULD I DO NEXT?", "PURIFICATION SHRINE", "SECTOR PURIFIED", "SECTOR PURIFIED - ", "TEAM",
	"The fortress, the stash and every purified sector belong to the TEAM. Leaving the game never deletes them - come back and the world is as you left it.",
	"PROMOTE", "MAKE LEADER", "SURE?", "TEAM STASH", "LEAVE TEAM", "PUT #", "TAKE #",
	-- missões / abertura
	"MISSÕES", "MISSÕES (J)", "DIÁRIO DE MISSÕES", "MISSÃO CONCLUÍDA: ", "Objetivo concluído: ", "PULAR ▸", "As costas do Guardião — um arquipélago vivo sobre um gigante ancestral.",
	"Velho Musgo: ", "REVER ABERTURA", "OBJETIVO: CONVERSE COM O CHEFE DA VILA", "Conversar", "ESQUIVA", "ESCUDO",
	-- definições de missões
	"A Floresta Está Morrendo", "O chefe da vila teme que a corrupção tenha chegado às raízes do gigante. Descubra a origem e purifique o primeiro Núcleo Vital.",
	"Fale com o chefe da vila", "Investigue a Floresta", "Encontre a árvore oca roxa", "Entre nas Raízes Infectadas", "Descubra a origem da corrupção e purifique o núcleo",
	"Os Ventos das Highlands", "Com a Floresta curada, as Highlands se abrem. Os santuários das montanhas precisam de vocês.", "Conte ao chefe da vila o que aconteceu", "Suba às Highlands", "Encontre o Altar dos Ventos", "Ative os 3 santuários das Highlands",
	"Ruínas Esquecidas", "Uma civilização antiga viveu nas costas do gigante. Seus templos guardam pistas sobre a corrupção.", "Chegue às Ruins", "Explore o Templo Antigo", "Ative os 3 santuários das Ruins",
	"O Coração da Corrupção", "Tudo aponta para a Scar, a ferida aberta nas costas do gigante. A origem da infecção está lá.", "Entre na Scar", "Alcance a Catedral Corrompida", "Ative os 3 santuários da Scar",
	"Raízes que Curam", "Os santuários da Floresta podem conter a corrupção se forem reacendidos.", "Ative os 3 santuários da Floresta",
	"Pragas da Floresta", "Criaturas corrompidas ameaçam quem trabalha na Floresta.", "Derrote criaturas corrompidas na Floresta",
	"Suprimentos da Vila", "A vila precisa de material para resistir às noites.", "Colete madeira", "Colete pedra",
	"Um Abrigo Seguro", "Construa defesas perto do Vital Beacon antes que a noite chegue.", "Construa 3 peças na fortaleza",
	"Vigia da Floresta", "Do alto da Torre de Observação dá para ver quase todas as costas do gigante.", "Suba ao topo da Torre de Observação",
	-- diálogos do chefe
	"Então vocês finalmente chegaram...", "Bem-vindos às costas do Guardião.", "Estas terras já foram um refúgio de vida.", "Mas algo está crescendo sob nossos pés.",
	"Se a corrupção alcançar o coração do gigante, talvez não reste um lugar seguro para nós.", "Vão à Floresta, a leste. Procurem a árvore oca roxa: as raízes doentes começam ali.",
	"Vocês curaram a Floresta! Sinto o gigante respirar mais leve.", "Mas a corrupção não nasceu ali. Os ventos das Highlands trazem cheiro de podridão.",
	"Subam às montanhas ao sul e reacendam os santuários.", "Sigam o marcador dourado. E voltem antes do anoitecer!", "Venham. Há muito que precisam descobrir.",
	-- ilhas
	"INFECTED FOREST", "Fungal roots & spores", "Spore Matriarch", "Infected Roots (Hollow Root, forest heart)", "Enter INFECTED ROOTS, defeat the SPORE MATRIARCH and recover the 1st Vital Core", "1st Vital Core, Greater Purifier, healed forest, -Corruption",
	"CRYSTAL HIGHLANDS", "Mineral corruption", "Crystal Colossus (sealed)", "Crystal Mines (sealed)", "The Crystal Mines and the CRYSTAL COLOSSUS are sealed - coming in a future update", "Blue crystals, safe mines, better equipment", "Purify the Infected Forest (100%) first",
	"FORGOTTEN RUINS", "Ancient corruption", "Corrupted Guardian (sealed)", "Titan Veins (sealed)", "The Titan Veins puzzles are sealed - coming in a future update", "Ancient technology, restored monuments, lore", "Activate the 3 Crystal Highlands shrines first",
	"THE CORRUPTED SCAR", "The source of the infection", "??? (sealed)", "The Giant's Heart (sealed)", "The origin of the infection and the path to the giant's heart are sealed - final chapter coming later", "The giant's heart, the end of the Corruption", "Activate the 3 Forgotten Ruins shrines first",
	"THE LAST REFUGE", "ALMOST RESTORED", "NATURE RETURNING", "FIRST RECOVERY", "FULLY INFECTED",
	-- itens / construções
	"Wood", "Floors, walls, tools.", "Stone", "Tools, workbench, purifiers.", "Fiber", "Roofs, bindings, purifiers.", "Crystal", "ENERGY: lanterns, purifiers, Beacon shield, scanner.",
	"Iron Ore", "Crystal Highlands. Scanner and advanced gear.", "Corrupted Crystal", "Dangerous. Purify it into Pure Crystal.", "Pure Crystal", "Rare. Upgrades and superior devices.",
	"Crystal Scanner", "Click to reveal crystals, nests and treasure nearby.", "Stone Axe", "Chops trees 3x faster.", "Stone Pickaxe", "Breaks rocks 3x faster.",
	"Workbench", "Unlocks better recipes.", "Wooden Floor", "Base of every shelter.", "Wooden Wall", "Place on floor edges.", "Wooden Roof", "Rests on top of walls.",
	"Campfire", "Light for the night. Restores courage nearby.", "Crystal Lantern", "Crystal light for your fortress.", "Basic Purifier", "Slowly lowers Corruption. Purifies crystals.",
	"Greater Purifier", "Strong purification. Unlocked by the first Vital Core.", "Outside the fortress area", "Too high or too low", "Needs support below", "Blocked by something",
	-- avisos do servidor
	"Your save is open in another server. Progress here won't be saved.", "Could not load your save. Progress this session won't be saved.", "THE ISLAND IS BREATHING...", "THE GIANT IS STIRRING!", "IT'S ALMOST AWAKE!",
	"NEW SECRET DISCOVERED!  ", "Your arms are tired. Try again soon!", "SHAKEN! Your courage is gone. Rest by a campfire or wait for dawn.", "Whoa! The giant scooped you back to the village.",
	"DAY #  -  GATHER, CRAFT AND BUILD!", "DAWN OF DAY #", "THE SUN IS SETTING...", "NIGHT FALLS  -  THE GIANT IS RESTLESS!", "You survived the night! +# Dream Shards", "The campfire warms you. Courage restored (#)",
	"Crafted: ", "You are now a ", "FOREST VITAL CORE RECOVERED!  THE GIANT'S HEART BEATS STRONGER", "NEST DESTROYED!  +# Crystal  +# Corrupted Crystal", "Nest destroyed! (reward already claimed recently)",
	"It's sealed. Find a way to open it.", "You already looted this chest. It refills later.", "TREASURE!  ", "A hidden passage!", "INFECTED ROOTS  -  find the source of the spores",
	"MATRIARCH DEFEATED!  +# Pure Crystal  +# Crystal  +# Dream Shards", "Matriarch defeated again!  +# Pure Crystal  +# Crystal", "Matriarch defeated! (repeat reward on cooldown)", "THE SPORE MATRIARCH AWAKENS!",
	"The roots recede... the path is open.", "The nest is gone. The way to the heart of the roots is open.", "Destroy the ROOT NEST to open the gate!", "All valves purified! The root gate opens.",
	"The Matriarch retreats into the roots... try again!", "The premium unlock isn't available yet.", "Purchase cancelled - no Robux spent.", "Welcome back! Saving is active again.",
	"You left the team. You are now a visitor in this world.", "NEXT: return to the Vital Beacon, build a GREATER PURIFIER, then heal the CRYSTAL HIGHLANDS (Chapter 3).",
	"IT'S GONNA SNEEZE!  TAKE COVER!", "SAFE! The sneeze blew right past you!", "ITCHY BACK!  GET OUT OF THE RED CIRCLES!", "Phew! Just made it out!",
	-- moradores
	"Lia, a mercadora: ", "Bruno, o ferreiro: ", "Guarda Tomás: ", "Guarda Ina: ", "Tia Rosa: ", "Pip: ",
	"Frutas frescas da Floresta! Bem, quase frescas.", "Desde que o gigante se mexeu, ninguém vem mais das Highlands.", "Purifique as ilhas e os mercadores voltam, prometo.",
	"Ferro bom vem das Ruínas. Ferro ruim vem de quem não sabe forjar.", "Essa forja nunca apaga. Nem quando a terra treme.", "Traga pedra e madeira, e você constrói qualquer coisa.",
	"Fique dentro da vila à noite. Lá fora a corrupção acorda.", "Vi luzes roxas perto da Scar.", "Nada passa por mim. Bom, quase nada.",
	"O sino acalma o gigante. Use com sabedoria.", "Patrulho a estrada até o píer todas as noites.", "Se ouvir o tambor, corra para o abrigo.",
	"A horta cresceu mais depois que você purificou a floresta!", "Meu avô dizia que o gigante sonha com a gente.", "Água do poço é a melhor da ilha.",
	"Quando eu crescer vou ser Guardião!", "Sabia que o gigante tem cosquinha nas costas?", "Shhh! Acho que ouvi ele roncar.",
	-- marcos
	"TORRE DE OBSERVAÇÃO", "ALTAR DOS VENTOS", "TEMPLO ANTIGO", "CATEDRAL CORROMPIDA", "MINA DE CRISTAL - INTERDITADA", "VEIAS DO TITÃ - SELADO", "CÂMARA DO CORAÇÃO - SELADA",
	"Torre de Observação", "Altar dos Ventos", "Templo Antigo", "Catedral Corrompida",
	-- extras (tipos/regiões de missão, painel de corrupção, classes)
	"Principal", "Purificação", "Combate", "Coleta", "Secundária", "Exploração", "Floresta", "Vila", "Highlands", "Ruins", "Scar",
	"Recompensa: ", "# fragmentos", "clique ou ESPAÇO para continuar", "toque para continuar",
	"Pick a hero. Everyone in the world will see your new look.", "Choose your class with the CLASS button (left side).", "CHAPTER #", "TITAN ♥ #%   CORES #/#   SHIELD #", "Beacon Shield Charge", "Destroy the nearby NEST first!",
	"CONTAINED", "SPREADING", "DANGEROUS", "CRITICAL", "CORRUPTION #%",
	"Guardian", "Ranger", "Engineer", "Druid", "CLASS: ", "UNLOCK ", "PREMIUM",
	-- água (Fase 7)
	"OXYGEN", "You're drowning! Swim to the surface!", "Strong current! Head back to the islands.", "BLOWN AWAY",
	-- prompts da caverna
	"Enter", "Infected Roots", "Leave", "Back to the Forest", "Return to Fortress", "Root Portal", "Purify", "Purification Valve",
	-- RPG (2026-11-09): talentos, niveis, atributos, ferramentas por tier, estado do gigante
	"TALENTOS", "TALENTOS (K)", "NV #", "CONTA NV #", "# PONTOS", "+# XP", "# / # XP", "NÍVEL #!", "NÍVEL DE CONTA #!", "NÍVEL MÁXIMO", "Escolha uma classe para ganhar níveis e talentos.", "APRENDER (# ponto)", "APRENDER (# pontos)", "RANK MÁXIMO", "BLOQUEADO", "Requer nível #", "Requer: ", "REDISTRIBUIR (# fragmentos)", "REDISTRIBUIR (GRÁTIS)", "Clique de novo para confirmar", "Atual", "Próximo rank", "ATRIBUTOS", "EQUIPAMENTO", "Machado: ", "Picareta: ", "nenhum", "Próximo: ", "poder # → # (+#%)", "poder #", "Requer nível de conta #", "Selecione um talento.", "rank #/#", "Vida máx.", "Redução de dano", "Dano corpo a corpo", "Dano à distância", "Dano de habilidade", "Chance de crítico", "Cura", "Dano da torre", "Poder de purificação", "Poder de coleta", "Velocidade", "Recarga reduzida", "+#% dano corpo a corpo", "+#% dano à distância", "+#% dano de habilidade", "+#% chance de crítico", "+#% dano crítico", "+#% redução de dano", "+#% cura", "+#% raio da cura", "+#% força do escudo", "+#% proteção de aliados perto", "+#% duração de atordoamento", "-#% recarga da habilidade", "+#% alcance da habilidade", "+#% alcance da arma", "+#% dano contra elites e chefes", "+#% dano contra ninhos e chefes", "+#% dano da torre", "+#% duração da torre", "+#% cadência da torre", "+#% alcance da torre", "+#% poder de purificação", "+#% velocidade", "-#% recarga da esquiva", "+# vida máxima", "+# poder de coleta", "+# ms de invulnerabilidade na esquiva", "+# ms segurando o escudo", "Fortaleza", "Aguenta qualquer golpe.", "Protetor", "Protege os aliados.", "Vanguarda", "Abre caminho à força.", "Precisão", "Cada flecha conta.", "Caçador", "Derruba presas grandes.", "Sobrevivente", "Nunca é pego.", "Inventor", "Torres mais fortes.", "Mecânico", "Mão pesada, ferramenta certa.", "Tecnologia", "Mais rápido, mais longe.", "Vida", "Cura que não acaba.", "Raízes", "Prende e protege.", "Luz contra a corrupção.", "Pele de Pedra", "Postura Firme", "Escudo Longo", "Couraça Viva", "Último Bastião", "Presença", "Golpe Atordoante", "Guarda Coletiva", "Braço Protetor", "Escudo Compartilhado", "Lâmina Afiada", "Investida Pesada", "Ritmo de Batalha", "Carrasco", "Investida Sísmica", "Mão Firme", "Olho Atento", "Ponto Vital", "Disparo Certeiro", "Olho de Águia", "Rastreador", "Flecha Perfurante", "Caça Grossa", "Recarga Rápida", "Marca do Caçador", "Fôlego", "Pés Leves", "Rolamento Ágil", "Pele Curtida", "Instinto", "Canos Reforçados", "Bateria Extra", "Munição Pesada", "Engrenagens Finas", "Torre Dupla", "Braço Forte", "Mãos Calejadas", "Avental de Couro", "Ferramenteiro", "Martelo Sísmico", "Circuitos", "Mira Laser", "Gatilho Rápido", "Otimização", "Sobrecarga", "Seiva", "Círculo Amplo", "Raízes Profundas", "Bênção da Mata", "Florescer", "Casca Grossa", "Espinhos", "Nós Firmes", "Tronco Antigo", "Raízes Enredantes", "Luz Interior", "Toque Puro", "Cajado Radiante", "Canal Sagrado", "Luz Purificadora", "Abaixo de 30% de vida: +20% de redução de dano.", "Investida de Escudo dá 30% de redução de dano por 4 s aos aliados perto.", "Investida de Escudo com +60% de alcance e acerta em volta.", "Alcance do arco +30% e crítico garantido em alvos vulneráveis.", "Tiro Perfurante marca os alvos: +15% de dano neles por 6 s.", "Esquiva fica +0,2 s invulnerável.", "Mantém 2 torres ativas ao mesmo tempo.", "Golpes do martelo atordoam por 0,6 s (1 vez a cada 4 s por alvo).", "Tiros da torre explodem em área (raio 5).", "A cura deixa uma regeneração de 3% da vida por segundo por 5 s.", "Cura da Natureza prende inimigos em volta por 2 s.", "+20% de dano em ninhos e chefes; santuários reduzem mais a corrupção.", "Talento aprendido: ", "Talentos redistribuídos. Pontos devolvidos!", "Escolha uma classe primeiro", "Seu perfil ainda está carregando", "Rank máximo", "Desbloqueie o talento anterior", "Pontos insuficientes", "Nenhum talento para redistribuir", "Precisa de # fragmentos", "Precisa do nível #", "Precisa de uma picareta de pedra ou melhor", "Precisa de uma picareta de ferro ou melhor", "GIGANTE", "Sereno", "Preocupado", "Irritado", "Furioso", "CORRUPÇÃO #%", "Corrupção do Gigante reduzida em #%", "Corrupção do Gigante reduzida em #.#%", "Iron Axe", "Iron Pickaxe", "Forest Axe", "Crystal Pickaxe", "Ancestral Axe", "Ancestral Pickaxe", "Purification Axe", "Purified Pickaxe", "Forged iron. Chops faster.", "Forged iron. Breaks Corrupted Crystal.", "Blessed by the healed forest.", "Crystal edge. Mines anything fast.", "Runes of the old builders.", "Pure light. The best axe.", "Pure light. The best pickaxe.", "Breaks rocks 3x faster. Mines Iron Ore.",
	-- moradores: reação ao gigante/anoitecer
	"O gigante está se mexendo! Para dentro!", "Todos para os abrigos!", "Está escurecendo... hora de ir para casa.",
	"Velho Musgo",
	-- lobby / grupos (2026-11-09)
	"[Studio] Teleporte simulado (só funciona no jogo publicado).", "Falha no teleporte. Tente de novo pelo painel GRUPO.", "O servidor do grupo está cheio.", "Código inválido ou grupo encerrado.", "Você foi removido deste grupo.", "O grupo está cheio.", "Rede instável. Tente de novo.", "Você já está em um grupo.", "Vocês já estão no servidor do grupo.", "Grupo criado! Convide amigos ou passe o código.", "Você já está neste grupo.", "Saia do seu grupo atual primeiro.", "Entrou no grupo: ", "Você entrou no grupo!", "Partindo para o servidor do grupo...", "Você não está em um grupo.", "Saiu do grupo: ", "Você saiu do grupo.", "Voltando para um servidor público...", "Só o líder pode fazer isso.", "Você foi removido do grupo.", "Crie um grupo primeiro.", "Esse jogador não está neste servidor.", "Esse jogador já está em um grupo.", "Convite já enviado. Aguarde.", "Convite enviado para ", "O convite expirou.", "O grupo já começou. Use VOLTAR AO GRUPO.", "Há membros da sua equipe neste servidor fora do grupo. Convide-os antes de começar.", "Aguarde...", "Não foi possível reservar o servidor. Tente de novo.", "O grupo ainda não começou.", "Devagar...", "Este é um servidor privado de grupo. Voltando para um servidor público...", "O grupo foi encerrado.", "Abrindo o mundo da equipe...", "CERTEZA?", "Vocês estão no servidor privado do grupo.", "O grupo já está jogando. Use VOLTAR AO GRUPO.", "Quando todos estiverem prontos, aperte COMEÇAR.", "Aguardando o líder começar...", "GRUPO", "SERVIDOR PRIVADO", "MEMBROS #/#", "LÍDER", "AQUI", "Convites da Roblox não estão disponíveis agora. Passe o código.", "Jogue com amigos em um servidor só de vocês (até 8). O mundo carregado é o da equipe do líder.", "CRIAR GRUPO", "OU ENTRE COM UM CÓDIGO", "ENTRAR", "CÓDIGO DO GRUPO", "REMOVER", "COMEÇAR", "VOLTAR AO GRUPO", "CONVIDAR AMIGOS", "SAIR DO GRUPO", "NESTE SERVIDOR", "CONVIDAR", "CONVITE DE GRUPO", "convidou você para o grupo", "ACEITAR", "RECUSAR",
}

----------------------------------------------------------------------------- carga
local maps: { [string]: { [string]: string } } = {}
local prefixes: { string }? = nil

function M.Load(code: string): { [string]: string }?
	if maps[code] then return maps[code] end
	local folder = ReplicatedStorage.Shared:FindFirstChild("Locales")
	local mod = folder and folder:FindFirstChild(code)
	if not (mod and mod:IsA("ModuleScript")) then return nil end
	local ok, arr = pcall(require, mod)
	if not ok or type(arr) ~= "table" then
		warn("[Localization] falha ao carregar " .. code)
		return nil
	end
	if #arr ~= #M.Sources then
		warn(string.format("[Localization] %s tem %d entradas, esperado %d (desativado)", code, #arr, #M.Sources))
		return nil
	end
	local map = {}
	for i, src in M.Sources do
		local v = (arr :: any)[i]
		map[src] = (v == "=" or type(v) ~= "string") and src or v
	end
	maps[code] = map
	return map
end

local function getPrefixes(): { string }
	if prefixes then return prefixes end
	local p = {}
	for _, s in M.Sources do
		if s:sub(-1) == " " and not s:find("#") then table.insert(p, s) end
	end
	table.sort(p, function(a, b) return #a > #b end)
	prefixes = p
	return p
end

-- "Auto" -> idioma da conta Roblox (padrão: inglês)
function M.Resolve(pref: string?, robloxLocale: string?): string
	if pref and pref ~= "Auto" then
		for _, l in M.Languages do if l.code == pref then return pref end end
	end
	local loc = string.lower(robloxLocale or "en-us")
	if loc:sub(1, 2) == "pt" then return "pt-BR" end
	if loc:sub(1, 2) == "zh" then return "zh-CN" end
	for _, l in M.Languages do if loc:sub(1, 2) == l.code then return l.code end end
	return "en"
end

function M.Name(code: string): string
	for _, l in M.Languages do if l.code == code then return l.name end end
	return code
end

-- maiúsculas com acentos (string.upper não mexe em UTF-8)
local UPMAP = {
	["á"] = "Á", ["à"] = "À", ["â"] = "Â", ["ã"] = "Ã", ["ä"] = "Ä", ["ç"] = "Ç", ["é"] = "É", ["è"] = "È",
	["ê"] = "Ê", ["ë"] = "Ë", ["í"] = "Í", ["î"] = "Î", ["ï"] = "Ï", ["ñ"] = "Ñ", ["ó"] = "Ó", ["ô"] = "Ô",
	["õ"] = "Õ", ["ö"] = "Ö", ["ú"] = "Ú", ["û"] = "Û", ["ü"] = "Ü", ["œ"] = "Œ",
}
function M.Upper(s: string): string
	local u = string.upper(s)
	return (u:gsub("[\xC3\xC5][\x80-\xBF]", function(c) return UPMAP[c] or c end))
end

local upMaps: { [{ [string]: string }]: { [string]: string } } = setmetatable({}, { __mode = "k" }) :: any
local function upIndex(map: { [string]: string }): { [string]: string }
	local u = upMaps[map]
	if u then return u end
	u = {}
	for src, tr in map do
		local k = M.Upper(src)
		if u[k] == nil then u[k] = M.Upper(tr) end
	end
	upMaps[map] = u
	return u
end

local function direct(map: { [string]: string }, text: string): string?
	local v = map[text] or upIndex(map)[text]
	if v then return v end
	if text:find("%d") then
		local nums = {}
		local key = text:gsub("%d+", function(n) table.insert(nums, n) return "#" end)
		local tv = map[key] or upIndex(map)[key]
		if tv then
			local i = 0
			return (tv:gsub("#", function() i += 1 return nums[i] or "" end))
		end
	end
	return nil
end

local MARKERS = { "▶  ", "▶ ", "•  ", "• ", "★ ", "◆ ", "▸ " }
local SEPS = { "  •  ", " • ", " - ", ", " }

local lookup: (map: { [string]: string }, text: string, depth: number) -> string?
lookup = function(map, text, depth)
	local v = direct(map, text)
	if v then return v end
	if depth > 3 or #text > 400 then return nil end
	-- marcador no início (▶ • ★ ◆ / "1. ")
	local num, restN = text:match("^(%d+%.%s+)(.+)$")
	if num then
		local r = lookup(map, restN, depth + 1)
		if r then return num .. r end
	end
	for _, mk in MARKERS do
		if #text > #mk and text:sub(1, #mk) == mk then
			local r = lookup(map, text:sub(#mk + 1), depth + 1)
			if r then return mk .. r end
		end
	end
	-- atalho no fim "BUILD [B]" e progresso " (1/3)"
	local body, suf = text:match("^(.-)(%s*%[%w+%])$")
	if not body then body, suf = text:match("^(.-)(%s*%(%d+/%d+%))$") end
	if body and body ~= "" then
		local b = lookup(map, body, depth + 1)
		if b then return b .. suf end
	end
	-- prefixo conhecido + resto
	for _, p in getPrefixes() do
		if #text > #p and text:sub(1, #p) == p then
			local rest = text:sub(#p + 1)
			return map[p] .. (lookup(map, rest, depth + 1) or rest)
		end
		local up = M.Upper(p)
		if up ~= p and #text > #up and text:sub(1, #up) == up then
			local rest = text:sub(#up + 1)
			return M.Upper(map[p]) .. (lookup(map, rest, depth + 1) or rest)
		end
	end
	-- partes separadas (•, " - ", ", "): traduz cada uma; só aceita se ao menos uma mudou
	for _, sep in SEPS do
		if text:find(sep, 1, true) then
			local parts, changed = {}, false
			for part in (text .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do
				local r = lookup(map, part, depth + 1)
				if r and r ~= part then changed = true end
				table.insert(parts, r or part)
			end
			if changed then return table.concat(parts, sep) end
		end
	end
	-- "6 Crystal" -> número + item
	local n, item = text:match("^(%d+)%s+(.+)$")
	if n then
		local r = direct(map, item)
		if r then return n .. " " .. r end
	end
	return nil
end

-- traduz; devolve o próprio texto se não houver tradução
function M.T(text: string, code: string): string
	if text == "" then return text end
	local map = M.Load(code)
	if not map then return text end
	return lookup(map, text, 0) or text
end

-- só para checar se um texto já é uma tradução conhecida (evita retraduzir)
function M.Has(text: string, code: string): boolean
	local map = M.Load(code)
	return map ~= nil and lookup(map, text, 0) ~= nil
end

return M
