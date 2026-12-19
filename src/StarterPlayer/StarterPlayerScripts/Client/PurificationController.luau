--!nonstrict
-- PurificationController (Diretiva 7.0, cliente): HEAL THE WORLD na tela.
--  * Painel WORLD [M]: as 4 ilhas, % de purificação, estágio, santuários, chefe, recompensas e o que falta.
--  * Botão WHAT NEXT? [N]: sugestões por REGRAS (estado real do jogador/equipe; sem IA, sem aleatório).
--  * Placas dos Santuários (custo / ninho vivo / purificado) e onda azul quando um setor é purificado.
--  * Tom roxo do mundo dentro de ilhas infectadas, que some conforme a ilha é purificada.
-- Só lê atributos replicados; nenhuma decisão de jogo acontece aqui.
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Items = require(ReplicatedStorage.Shared.ItemDefinitions)
local Islands = require(ReplicatedStorage.Shared.IslandDefinitions)
local Settings = require(script.Parent.ClientSettings)
local IS_TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local M = {}
local player = Players.LocalPlayer
local gs
local UI
local ui = {}

local FONT = Enum.Font.FredokaOne
local COL = {
	panel = Color3.fromRGB(28, 24, 52), text = Color3.fromRGB(255, 252, 240), dark = Color3.fromRGB(25, 15, 45),
	turq = Color3.fromRGB(70, 228, 215), mint = Color3.fromRGB(140, 235, 170), gold = Color3.fromRGB(255, 210, 90),
	red = Color3.fromRGB(240, 85, 95), purple = Color3.fromRGB(150, 110, 230), blue = Color3.fromRGB(90, 170, 255),
}

local function new(class, props, children)
	local i = Instance.new(class)
	for k, v in props do
		if k ~= "Parent" then i[k] = v end
	end
	if children then
		for _, c in children do c.Parent = i end
	end
	if props.Parent then i.Parent = props.Parent end
	return i
end
local function corner(r) return new("UICorner", { CornerRadius = UDim.new(0, r) }) end
local function stroke(t, c, tr) return new("UIStroke", { Thickness = t, Color = c or COL.dark, Transparency = tr or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }) end
local function label(props)
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.Font = props.Font or FONT
	props.TextColor3 = props.TextColor3 or COL.text
	if props.TextSize == nil then props.TextScaled = true end
	local l = new("TextLabel", props)
	stroke(2, COL.dark).Parent = l
	return l
end
local function body(props)
	props.BackgroundTransparency = 1
	props.Font = Enum.Font.GothamBold
	props.TextColor3 = props.TextColor3 or COL.text
	props.TextWrapped = true
	props.RichText = true
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	props.TextYAlignment = props.TextYAlignment or Enum.TextYAlignment.Top
	props.TextSize = props.TextSize or 15
	return new("TextLabel", props)
end
local function panel(props)
	props.BackgroundColor3 = props.BackgroundColor3 or COL.panel
	props.BackgroundTransparency = props.BackgroundTransparency or 0.02
	local f = new("Frame", props)
	corner(14).Parent = f
	stroke(2, Color3.new(1, 1, 1), 0.75).Parent = f
	return f
end
local function button(props, color, onClick)
	props.BackgroundColor3 = color
	props.Font = FONT
	props.TextColor3 = COL.text
	props.TextScaled = true
	local b = new("TextButton", props)
	corner(12).Parent = b
	stroke(3, COL.dark).Parent = b
	new("UIPadding", { PaddingTop = UDim.new(0.18, 0), PaddingBottom = UDim.new(0.18, 0), PaddingLeft = UDim.new(0.06, 0), PaddingRight = UDim.new(0.06, 0), Parent = b })
	b.Activated:Connect(function()
		Settings.Play("click", 1, 0.5)
		onClick()
	end)
	return b
end
local function hex(c) return string.format("#%02X%02X%02X", math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255)) end
local function key(k) return IS_TOUCH and "" or (" [" .. k .. "]") end
local function inv(id) return player:GetAttribute(Items.Attr(id)) or 0 end
local function built(id) return gs:GetAttribute("Built_" .. id) or 0 end
local function pct(id) return gs:GetAttribute("Purify_" .. id) or 0 end
local function shrinesOf(id) return gs:GetAttribute("PurifyShrines_" .. id) or 0 end
local function itemName(id)
	local it = Items.Get(id)
	return it and it.Name or id
end

----------------------------------------------------------------------------- WHAT SHOULD I DO NEXT? (regras por prioridade)
local function aliveNestOn(id)
	for _, n in CollectionService:GetTagged("CorruptionNest") do
		if n:GetAttribute("Island") == id and n:GetAttribute("Active") ~= false and not n:GetAttribute("Purged") then return true end
	end
	return false
end

local RULES = {
	function()
		local ph = gs:GetAttribute("Phase")
		if ph == "Night" or ph == "Dusk" then
			return { "Get to your shelter", "Night brings parasites and a restless giant.", "Stand under a roof near the Vital Beacon and your campfire until dawn." }
		end
	end,
	function()
		local c = player:GetAttribute("Class")
		if c == nil or c == "" then
			return { "Choose your class", "Each class fights, explores and helps the team in a different way.", "Press the CLASS button on the left. Guardian, Ranger and Engineer are free." }
		end
	end,
	function()
		if inv("StoneAxe") == 0 then
			return { "Craft a Stone Axe", "An axe collects Wood much faster - Wood builds the fortress.", string.format("Collect Wood %d/6, Stone %d/4, Fiber %d/3 (trees, rocks, bushes), then open CRAFT%s.", math.min(inv("Wood"), 6), math.min(inv("Stone"), 4), math.min(inv("Fiber"), 3), key("C")) }
		end
	end,
	function()
		if inv("Crystal") >= 8 and (gs:GetAttribute("BeaconShield") or 0) <= 0 then
			return { "Power the Vital Beacon", "You have enough Crystals! The Beacon's shield protects the fortress at night.", "Stand by the glowing Vital Beacon and CRAFT a Beacon Shield Charge (8 Crystal)." }
		end
	end,
	function()
		if built("Workbench") == 0 then
			return { "Build a Workbench", "The Workbench unlocks better tools.", "Go to the stone plate by the Vital Beacon and open BUILD" .. key("B") .. " (12 Wood, 4 Stone)." }
		end
	end,
	function()
		if built("WoodWall") < 4 or built("WoodRoof") < 1 then
			return { "Build walls before the next night", "Parasites attack at night - a shelter keeps you safe.", string.format("BUILD%s: Walls %d/4, Roof %d/1 on the fortress plate.", key("B"), math.min(built("WoodWall"), 4), math.min(built("WoodRoof"), 1)) }
		end
	end,
	function()
		if built("Purifier") == 0 then
			return { "Build a Basic Purifier", "Purifiers slowly push back the Corruption and turn Corrupted Crystals into Pure ones.", "BUILD" .. key("B") .. " > Basic Purifier (12 Crystal, 6 Stone, 4 Fiber)." }
		end
	end,
	function()
		if inv("CorruptedCrystal") >= 3 and built("Purifier") > 0 then
			return { "Purify your Corrupted Crystals", "3 Corrupted Crystals become 1 Pure Crystal and lower the Corruption.", "Stand by the Purifier at the Vital Beacon and CRAFT 'Purify Crystals'." }
		end
	end,
	function()
		local here = player:GetAttribute("CurrentIsland") or ""
		local isl = Islands.Get(here)
		if isl and shrinesOf(isl.Id) < 3 and not gs:GetAttribute("Unlocked_" .. isl.Id) then
			return { isl.Name .. " is SEALED for now", "The campaign heals the islands in order: Forest > Highlands > Ruins > Scar.", (isl.LockedText or "Finish the previous island") .. ". You can still explore and fight here." }
		end
		if isl and shrinesOf(isl.Id) < 3 then
			if aliveNestOn(isl.Id) then
				return { "Destroy the remaining Corruption Nests", isl.Name .. " is " .. pct(isl.Id) .. "% purified. Each nest blocks a Purification Shrine.", "Attack the purple nests on this island, then activate the shrine beside each one." }
			end
			local cost = isl.ShrineCost.Crystal or 0
			if inv("Crystal") < cost then
				return { "Gather Crystals for the shrines", "Each Purification Shrine needs " .. cost .. " Crystal.", "Mine glowing crystal deposits (Crystal Scanner marks them) - you have " .. inv("Crystal") .. "." }
			end
			return { "Activate a Purification Shrine", "Each shrine heals a sector (+25%).", "Walk to a stone shrine with a purple crystal and hold E." }
		end
	end,
	function()
		if (gs:GetAttribute("PurifyShrines_Forest") or 0) < 3 then
			return { "Purify the Infected Forest (Chapter 2)", "The forest is " .. pct("Forest") .. "% purified. Its 3 shrines weaken the roots around the Spore Matriarch.", "Travel EAST, destroy the nests and activate the 3 shrines (4 Crystal each)." }
		end
	end,
	function()
		if not gs:GetAttribute("Campaign_ForestCore") then
			return { "Explore Infected Roots and defeat the Spore Matriarch", "Difficulty: HARD  |  Suggested: a team of 2+, or a careful solo  |  Reward: 1st Vital Core, Greater Purifier, forest 100%.", "Enter the HOLLOW ROOT (giant purple tree) in the heart of the Infected Forest. Bring food, dodge the purple circles, hit the glowing weak point." }
		end
	end,
	function()
		if built("GreaterPurifier") == 0 then
			return { "Build a Greater Purifier", "Unlocked by the Vital Core - much stronger against the Corruption.", "BUILD" .. key("B") .. " > Greater Purifier at the Vital Beacon." }
		end
	end,
	function()
		-- só recomenda a PRÓXIMA ilha liberada (nunca cavernas/chefes selados)
		for _, id in { "Highlands", "Ruins", "Scar" } do
			if shrinesOf(id) < 3 then
				local isl = Islands.Get(id)
				if not gs:GetAttribute("Unlocked_" .. id) then return nil end
				return { "Chapter " .. isl.Chapter .. ": heal " .. isl.Name, isl.Name .. " is " .. pct(id) .. "% purified. Rewards: " .. isl.Rewards .. ".", "Destroy its nests and activate its 3 shrines (" .. (isl.ShrineCost.Crystal or 0) .. " Crystal each). Its boss/cave is still sealed." }
			end
		end
	end,
	function()
		if (gs:GetAttribute("TeamStash_Total") or 0) == 0 and inv("Wood") >= 20 then
			return { "Share resources with your team", "The team STASH at the Vital Beacon keeps materials for everyone, even when you are offline.", "Stand by the Vital Beacon and use STASH to deposit spare Wood, Stone or Crystal." }
		end
	end,
	function()
		return { "✨ Ato I Concluído — O Gigante Respira em Paz!", "Você e sua equipe purificaram todos os santuários disponíveis e derrotaram a Spore Matriarch!", "Novos mapas, cavernas e Titãs chegarão nas próximas atualizações! Clique no botão '🏆 VITÓRIA' ou continue expandindo sua fortaleza." }
	end,
}

function M.Suggestions(max)
	local out = {}
	for _, r in RULES do
		local ok, s = pcall(r)
		if ok and s then
			table.insert(out, s)
			if #out >= (max or 3) then break end
		end
	end
	return out
end

----------------------------------------------------------------------------- UI
local function refreshWorld()
	if not ui.world or not ui.world.Visible then return end
	local total = gs:GetAttribute("WorldPurification") or 0
	ui.worldTotal.Text = string.format("WORLD PURIFIED: %d%%   |   VITAL CORES %d/4   |   CORRUPTION %d", total, gs:GetAttribute("VitalCores") or 0, math.floor(gs:GetAttribute("Corruption") or 0))
	for _, isl in Islands.List do
		local row = ui.rows[isl.Id]
		local p = pct(isl.Id)
		row.fill.Size = UDim2.fromScale(math.clamp(p / 100, 0, 1), 1)
		row.pct.Text = p .. "%  " .. Islands.StageName(p)
		local visited = player:GetAttribute("Visited_" .. isl.Id)
		local sh = shrinesOf(isl.Id)
		local unlocked = gs:GetAttribute("Unlocked_" .. isl.Id) ~= false
		local lines = {
			string.format('<font color="%s">Shrines %d/3</font>   Boss: %s   Cave: %s', hex(COL.turq), sh, isl.Boss, isl.Cave),
			(sh < 3) and ("Next: destroy the nests and activate the shrines (" .. (isl.ShrineCost.Crystal or 0) .. " Crystal each).") or ("Next: " .. isl.FinalText .. "."),
			string.format('<font color="%s">Rewards: %s</font>%s', hex(COL.gold), isl.Rewards, visited and "" or "   (not visited yet)"),
		}
		if p >= 100 then lines[2] = '<font color="#8CEBAA">Purified! The island is safe and its rewards are unlocked.</font>' end
		if not unlocked then
			lines[2] = string.format('<font color="%s">SEALED (Chapter %d): %s.</font>', hex(COL.red), isl.Chapter, isl.LockedText or "finish the previous island")
		end
		row.pct.Text = (unlocked and "" or "LOCKED  ") .. p .. "%  " .. Islands.StageName(p)
		row.info.Text = table.concat(lines, "\n")
	end
end

local function refreshNext()
	if not ui.next or not ui.next.Visible then return end
	local list = M.Suggestions(3)
	for i = 1, 3 do
		local card = ui.nextCards[i]
		local s = list[i]
		card.Visible = s ~= nil
		if s then
			card.title.Text = (i == 1 and "> " or "") .. s[1]
			card.text.Text = string.format('<font color="%s">Why:</font> %s\n<font color="%s">How:</font> %s', hex(COL.gold), s[2], hex(COL.mint), s[3])
		end
	end
end

local function toggle(name)
	local p = ui[name]
	if not p then return end
	local open = not p.Visible
	ui.world.Visible = false
	ui.next.Visible = false
	p.Visible = open
	if open then
		if name == "world" then refreshWorld() else refreshNext() end
	end
end
M.Toggle = toggle

local function buildGui()
	local pg = player:WaitForChild("PlayerGui")
	local sg = new("ScreenGui", { Name = "TMIA_Purification", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 3, Parent = pg })
	local root = new("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = sg })
	local scale = new("UIScale", { Parent = root })
	local function rescale()
		local vp = workspace.CurrentCamera.ViewportSize
		local s = math.clamp(math.min(vp.X / 1280, vp.Y / 720), IS_TOUCH and 0.72 or 0.55, 1.2)
		scale.Scale = s
		root.Size = UDim2.fromScale(1 / s, 1 / s)
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

	-- botões ao lado do painel de objetivo (esquerda), longe do joystick/pulo
	local bw, bh = IS_TOUCH and 104 or 96, IS_TOUCH and 46 or 40
	button({ Position = UDim2.fromOffset(296, 130), Size = UDim2.fromOffset(bw, bh), Text = "WORLD" .. key("M"), Parent = root }, COL.blue, function() toggle("world") end)
	button({ Position = UDim2.fromOffset(296, 130 + bh + 6), Size = UDim2.fromOffset(bw, bh), Text = "NEXT?" .. key("N"), Parent = root }, Color3.fromRGB(230, 140, 40), function() toggle("next") end)

	-- painel do mundo
	local world = panel({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(640, 120 + #Islands.List * 112), Visible = false, ZIndex = 5, Parent = root })
	label({ Position = UDim2.fromOffset(18, 10), Size = UDim2.new(1, -90, 0, 32), Text = "HEAL THE WORLD", TextColor3 = COL.gold, TextXAlignment = Enum.TextXAlignment.Left, Parent = world })
	button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 8), Size = UDim2.fromOffset(42, 42), Text = "X", Parent = world }, COL.red, function() world.Visible = false end)
	ui.worldTotal = body({ Position = UDim2.fromOffset(18, 46), Size = UDim2.new(1, -36, 0, 22), Text = "", TextColor3 = COL.turq, Parent = world })
	ui.rows = {}
	for i, isl in Islands.List do
		local row = new("Frame", { BackgroundColor3 = Color3.fromRGB(45, 38, 80), BackgroundTransparency = 0.2, Position = UDim2.fromOffset(14, 74 + (i - 1) * 112), Size = UDim2.new(1, -28, 0, 104), Parent = world }, { corner(10) })
		label({ Position = UDim2.fromOffset(12, 6), Size = UDim2.fromOffset(300, 24), Text = isl.Order .. ". " .. isl.Name, TextColor3 = isl.Color, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
		local bar = new("Frame", { BackgroundColor3 = Color3.fromRGB(70, 30, 95), Position = UDim2.fromOffset(330, 10), Size = UDim2.new(1, -470, 0, 16), Parent = row }, { corner(8) })
		local fill = new("Frame", { BackgroundColor3 = COL.turq, Size = UDim2.fromScale(0, 1), Parent = bar }, { corner(8) })
		local pctL = body({ Position = UDim2.new(1, -134, 0, 8), Size = UDim2.fromOffset(126, 20), Text = "0%", TextSize = 14, TextColor3 = COL.mint, Parent = row })
		local info = body({ Position = UDim2.fromOffset(12, 34), Size = UDim2.new(1, -24, 0, 66), Text = "", TextSize = 14, Parent = row })
		ui.rows[isl.Id] = { fill = fill, pct = pctL, info = info }
	end
	ui.world = world

	-- banner de alerta urgente (Colapso por Corrupção Crítica / Queda Total do Grupo)
	local warnBanner = panel({
		Name = "MatchUrgencyBanner",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, IS_TOUCH and 62 or 56),
		Size = UDim2.fromOffset(580, 42),
		BackgroundColor3 = Color3.fromRGB(85, 18, 28),
		BackgroundTransparency = 0.08,
		Visible = false,
		ZIndex = 16,
		Parent = root,
	})
	stroke(2.5, COL.red, 0.05).Parent = warnBanner
	local warnLbl = label({
		Size = UDim2.new(1, -20, 1, -6),
		Position = UDim2.fromOffset(10, 3),
		Text = "",
		TextColor3 = Color3.fromRGB(255, 225, 180),
		ZIndex = 17,
		Parent = warnBanner,
	})
	ui.warnBanner, ui.warnLbl = warnBanner, warnLbl

	-- botão de resumo quando a partida terminou (Vitória ou Derrota)
	ui.victoryBtn = button({ Position = UDim2.fromOffset(296, 130 + (bh + 6) * 2), Size = UDim2.fromOffset(bw, bh), Text = "🏆 FIM", Visible = false, Parent = root }, COL.gold, function()
		if ui.victory then ui.victory.Visible = not ui.victory.Visible end
	end)

	-- TELA UNIFICADA DE ENCERRAMENTO DA PARTIDA (VITÓRIA / DERROTA + RESUMO + RETORNO AO LOBBY)
	local vic = panel({ Name = "ActVictoryModal", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(740, 520), BackgroundColor3 = Color3.fromRGB(20, 16, 40), Visible = false, ZIndex = 18, Parent = root })
	local vicStroke = stroke(3, COL.gold, 0.08)
	vicStroke.Parent = vic
	local vicTitle = label({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12), Size = UDim2.new(1, -40, 0, 36), Text = "✨ O GIGANTE DESPERTA EM PAZ! ✨", TextColor3 = COL.gold, ZIndex = 19, Parent = vic })
	local vicSub = body({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 50), Size = UDim2.new(1, -48, 0, 38), Text = "Parabéns, Herói! Sua equipe purificou todos os Santuários deste mundo e recuperou o Núcleo Vital da Floresta Infectada.", TextColor3 = COL.text, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 19, Parent = vic })

	local rewardBar = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 92), Size = UDim2.new(1, -44, 0, 36), BackgroundColor3 = Color3.fromRGB(38, 32, 72), ZIndex = 19, Parent = vic }, { corner(10), stroke(1.5, COL.turq, 0.3) })
	ui.victoryRewardText = label({ Size = UDim2.fromScale(1, 1), Text = "🎁 RECOMPENSA DO ATO I: +150 DREAM SHARDS  •  +350 XP DE CLASSE", TextColor3 = COL.mint, ZIndex = 20, Parent = rewardBar })

	-- Resumo numérico da partida (6 cards)
	local statsGrid = new("Frame", { Name = "StatsGrid", BackgroundTransparency = 1, Position = UDim2.fromOffset(22, 136), Size = UDim2.new(1, -44, 0, 106), ZIndex = 19, Parent = vic })
	new("UIGridLayout", { CellSize = UDim2.new(0.333, -8, 0, 48), CellPadding = UDim2.fromOffset(10, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = statsGrid })
	local statDefs = {
		{ Key = "Time", Title = "⏱ DURAÇÃO", Col = COL.turq },
		{ Key = "Purify", Title = "🌿 PURIFICAÇÃO", Col = COL.mint },
		{ Key = "Kills", Title = "☠ ABATES", Col = COL.gold },
		{ Key = "Nests", Title = "🕳 NINHOS", Col = COL.purple },
		{ Key = "Shrines", Title = "⛩ SANTUÁRIOS", Col = COL.blue },
		{ Key = "Mvp", Title = "⭐ DESTAQUE", Col = COL.gold },
	}
	local statLabels = {}
	for idx, sd in statDefs do
		local box = new("Frame", { BackgroundColor3 = Color3.fromRGB(34, 28, 62), LayoutOrder = idx, ZIndex = 19, Parent = statsGrid }, { corner(8), stroke(1.5, sd.Col, 0.45) })
		label({ Position = UDim2.fromOffset(8, 3), Size = UDim2.new(1, -16, 0, 16), Text = sd.Title, TextColor3 = sd.Col, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 20, Parent = box })
		statLabels[sd.Key] = label({ Position = UDim2.fromOffset(8, 20), Size = UDim2.new(1, -16, 0, 24), Text = "-", TextColor3 = COL.text, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 20, Parent = box })
	end

	local bottomHeader = label({ Position = UDim2.fromOffset(24, 250), Size = UDim2.new(1, -48, 0, 24), Text = "🗺️ NOVOS MAPAS & CAPÍTULOS CHEGANDO EM BREVE:", TextColor3 = COL.turq, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 19, Parent = vic })

	local roadmap = new("Frame", { Name = "RoadmapGrid", BackgroundTransparency = 1, Position = UDim2.fromOffset(22, 278), Size = UDim2.new(1, -44, 0, 144), ZIndex = 19, Parent = vic })
	new("UIGridLayout", { CellSize = UDim2.new(0.5, -8, 0, 66), CellPadding = UDim2.fromOffset(12, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = roadmap })

	local futureMaps = {
		{ Title = "⛰️ MINAS DE CRISTAL PROFUNDO", Tag = "NOVO CHEFE • EM BREVE", Desc = "Enfrente o Colosso de Cristal pelo 2º Núcleo Vital.", Col = Color3.fromRGB(90, 205, 255) },
		{ Title = "🏛️ VEIAS DO TITÃ ANCESTRAL", Tag = "NOVA MASMORRA • EM BREVE", Desc = "Derrote o Guardião Corrompido nas Ruínas.", Col = Color3.fromRGB(255, 210, 115) },
		{ Title = "💜 O CORAÇÃO DO GIGANTE", Tag = "ATO FINAL • EM BREVE", Desc = "Destrua a origem da infecção na Cicatriz.", Col = Color3.fromRGB(200, 110, 255) },
		{ Title = "🌊 ARQUIPÉLAGO DOS TITÃS", Tag = "NOVO MUNDO • EM BREVE", Desc = "Novo Titã Oceânico com novos biomas e classes!", Col = Color3.fromRGB(95, 235, 175) },
	}
	for idx, fm in futureMaps do
		local c = new("Frame", { BackgroundColor3 = Color3.fromRGB(36, 30, 66), LayoutOrder = idx, ZIndex = 19, Parent = roadmap }, { corner(8), stroke(1.5, fm.Col, 0.35) })
		label({ Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -20, 0, 15), Text = fm.Tag, TextColor3 = fm.Col, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 20, Parent = c })
		label({ Position = UDim2.fromOffset(10, 19), Size = UDim2.new(1, -20, 0, 19), Text = fm.Title, TextColor3 = COL.text, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 20, Parent = c })
		body({ Position = UDim2.fromOffset(10, 39), Size = UDim2.new(1, -20, 0, 24), Text = fm.Desc, TextSize = 11, TextColor3 = Color3.fromRGB(210, 205, 230), ZIndex = 20, Parent = c })
	end

	local defeatTips = new("Frame", { Name = "DefeatTips", Visible = false, Position = UDim2.fromOffset(22, 278), Size = UDim2.new(1, -44, 0, 144), BackgroundColor3 = Color3.fromRGB(40, 24, 52), ZIndex = 19, Parent = vic }, { corner(10), stroke(1.5, COL.red, 0.35) })
	label({ Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 24), Text = "💡 COMO VIRAR O JOGO NA PRÓXIMA EXPEDIÇÃO:", TextColor3 = COL.gold, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 20, Parent = defeatTips })
	body({
		Position = UDim2.fromOffset(14, 38),
		Size = UDim2.new(1, -28, 1, -48),
		Text = "• Destrua Ninhos de Corrupção (-6%) e purifique Cristais no Vital Beacon (-1%) para impedir a Corrupção de chegar a 100%.\n• Construa Purificadores perto do Vital Beacon para frear o avanço da infecção durante a noite.\n• Fique próximo de aliados ou carregue Dream Shards / Passe VIP para se levantar em combate.",
		TextSize = 13,
		TextColor3 = Color3.fromRGB(235, 225, 245),
		ZIndex = 20,
		Parent = defeatTips,
	})

	local countdownLbl = label({
		Name = "CountdownLabel",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, -90),
		Size = UDim2.new(1, -48, 0, 24),
		Text = "🚀 Retornando ao Lobby em breve...",
		TextColor3 = COL.gold,
		ZIndex = 20,
		Parent = vic,
	})

	button({ Position = UDim2.new(0, 22, 1, -56), Size = UDim2.new(0.32, -10, 0, 42), Text = "VER MAPA", ZIndex = 20, Parent = vic }, Color3.fromRGB(70, 68, 105), function()
		vic.Visible = false
	end)
	button({ Position = UDim2.new(0.34, 4, 1, -56), Size = UDim2.new(0.66, -26, 0, 42), Text = "VOLTAR AO LOBBY AGORA", ZIndex = 20, Parent = vic }, Color3.fromRGB(135, 85, 225), function()
		local mr = ReplicatedStorage:FindFirstChild("MatchRuntime")
		local act = mr and mr:FindFirstChild("Action")
		if act and act:IsA("RemoteEvent") then
			act:FireServer("Return")
		end
	end)
	ui.victory = vic
	ui.vicStroke, ui.vicTitle, ui.vicSub, ui.bottomHeader = vicStroke, vicTitle, vicSub, bottomHeader
	ui.roadmap, ui.defeatTips, ui.statLabels, ui.countdownLbl = roadmap, defeatTips, statLabels, countdownLbl

	-- painel WHAT SHOULD I DO NEXT?
	local nx = panel({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(560, 84 + 3 * 104), Visible = false, ZIndex = 5, Parent = root })
	label({ Position = UDim2.fromOffset(18, 10), Size = UDim2.new(1, -90, 0, 32), Text = "WHAT SHOULD I DO NEXT?", TextColor3 = COL.gold, TextXAlignment = Enum.TextXAlignment.Left, Parent = nx })
	button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 8), Size = UDim2.fromOffset(42, 42), Text = "X", Parent = nx }, COL.red, function() nx.Visible = false end)
	ui.nextCards = {}
	for i = 1, 3 do
		local card = new("Frame", { BackgroundColor3 = i == 1 and Color3.fromRGB(60, 50, 105) or Color3.fromRGB(45, 38, 80), BackgroundTransparency = 0.15, Position = UDim2.fromOffset(14, 56 + (i - 1) * 104), Size = UDim2.new(1, -28, 0, 96), Parent = nx }, { corner(10) })
		local t = label({ Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 24), Text = "", TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
		local tx = body({ Position = UDim2.fromOffset(12, 34), Size = UDim2.new(1, -24, 0, 58), Text = "", TextSize = 14, Parent = card })
		ui.nextCards[i] = { title = t, text = tx }
		setmetatable(ui.nextCards[i], { __index = card, __newindex = function(_, k, v) card[k] = v end })
	end
	ui.next = nx
end

----------------------------------------------------------------------------- placas dos santuários
local shrineGuis = {}
local function shrineLabel(s)
	if shrineGuis[s] then return end
	local anchor = s:FindFirstChild("LabelAnchor")
	if not anchor then return end
	local bb = new("BillboardGui", { ResetOnSpawn = false, Size = UDim2.fromOffset(230, 58), StudsOffset = Vector3.new(0, 1, 0), MaxDistance = 140, AlwaysOnTop = false, LightInfluence = 0, Adornee = anchor, Parent = player:WaitForChild("PlayerGui") })
	local t = label({ Size = UDim2.new(1, 0, 0, 26), Text = "PURIFICATION SHRINE", TextColor3 = COL.purple, Parent = bb })
	local sub = label({ Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 22), Text = "", TextColor3 = COL.text, Parent = bb })
	shrineGuis[s] = { bb = bb, t = t, sub = sub }
end

local function refreshShrines()
	local snapshot = table.clone(shrineGuis)
	for s, g in snapshot do
		if not s.Parent or not g.bb.Parent then
			g.bb:Destroy()
			shrineGuis[s] = nil
			if s.Parent then shrineLabel(s) end
		else
			local isl = Islands.Get(s:GetAttribute("Island"))
			if s:GetAttribute("Active") then
				g.t.Text = "SECTOR PURIFIED"
				g.t.TextColor3 = COL.turq
				g.sub.Text = isl and (isl.Name .. " " .. pct(isl.Id) .. "%") or ""
			else
				local nestAlive = false
				for _, n in CollectionService:GetTagged("CorruptionNest") do
					if n:GetAttribute("Island") == s:GetAttribute("Island") and n:GetAttribute("Sector") == s:GetAttribute("Sector") and n:GetAttribute("Active") ~= false then nestAlive = true end
				end
				g.t.Text = "PURIFICATION SHRINE"
				g.t.TextColor3 = COL.purple
				local cost = isl and isl.ShrineCost.Crystal or 0
				g.sub.Text = nestAlive and "Destroy the nearby NEST first!" or ("Hold E - needs " .. cost .. " Crystal (" .. inv("Crystal") .. ")")
				g.sub.TextColor3 = nestAlive and COL.red or (inv("Crystal") >= cost and COL.mint or COL.gold)
			end
		end
	end
end

----------------------------------------------------------------------------- efeitos
local function sectorWave(d)
	local pos = d.Position
	if typeof(pos) ~= "Vector3" then return end
	local ring = new("Part", { Name = "PurifyWave", Shape = Enum.PartType.Cylinder, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Material = Enum.Material.Neon, Color = Color3.fromRGB(110, 230, 255), Transparency = 0.2, Size = Vector3.new(1.2, 6, 6), CFrame = CFrame.new(pos + Vector3.new(0, 1, 0)) * CFrame.Angles(0, 0, math.rad(90)), Parent = workspace })
	TweenService:Create(ring, TweenInfo.new(2.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(0.4, 120, 120), Transparency = 1 }):Play()
	local col = new("Part", { Name = "PurifyBeam", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Material = Enum.Material.Neon, Color = Color3.fromRGB(150, 240, 255), Transparency = 0.3, Size = Vector3.new(3, 80, 3), CFrame = CFrame.new(pos + Vector3.new(0, 40, 0)), Parent = workspace })
	TweenService:Create(col, TweenInfo.new(2.5), { Size = Vector3.new(0.2, 120, 0.2), Transparency = 1 }):Play()
	local pe = new("ParticleEmitter", { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(150, 240, 255), Color3.fromRGB(255, 255, 255)), LightEmission = 1, Size = NumberSequence.new(1.2, 0), Lifetime = NumberRange.new(1.5, 2.5), Speed = NumberRange.new(10, 22), SpreadAngle = Vector2.new(180, 180), Rate = 0, Parent = ring })
	pe:Emit(80)
	task.delay(2.6, function()
		ring:Destroy()
		col:Destroy()
	end)
	Settings.Play("ping", 0.8, 0.8)
	local isl = Islands.Get(d.Island)
	if UI and UI.Banner and isl then UI.Banner("SECTOR PURIFIED - " .. isl.Name, Color3.fromRGB(110, 230, 255), 3) end
end

-- tom roxo (ColorCorrection) dentro de ilhas infectadas, proporcional ao que falta purificar
local tint
local function updateTint()
	if not tint then return end
	local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local goal = 0
	if r and (player:GetAttribute("InDungeon") or "") == "" then
		local isl = Islands.At(r.Position)
		if isl then goal = 1 - pct(isl.Id) / 100 end
	end
	if Settings.Values and Settings.Values.ReduceFX then goal *= 0.5 end
	local cur = tint:GetAttribute("Amount") or 0
	cur += (goal - cur) * 0.08
	tint:SetAttribute("Amount", cur)
	tint.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(232, 208, 255), cur)
	tint.Saturation = -0.18 * cur
	tint.Contrast = 0.05 * cur
end

function M.Start(uiController)
	UI = uiController
	gs = Remotes.State()
	buildGui()
	-- Fase 3: o tom da corrupção passou para o AtmosphereController (níveis 0-4 + transição gradual); updateTint fica inativo (tint = nil)
	for _, s in CollectionService:GetTagged("PurifyShrine") do shrineLabel(s) end
	CollectionService:GetInstanceAddedSignal("PurifyShrine"):Connect(shrineLabel)
	local matchEndShown = false
	local function formatDuration(sec: number): string
		local s = math.max(0, math.floor(sec or 0))
		return string.format("%02d:%02d", math.floor(s / 60), s % 60)
	end

	local function applyMatchEnd(summary: any, openModal: boolean)
		if not ui.victory then return end
		local outcome = (type(summary) == "table" and summary.Outcome) or tostring(gs:GetAttribute("MatchOutcome") or "Victory")
		local reason = (type(summary) == "table" and summary.Reason) or tostring(gs:GetAttribute("MatchEndReason") or "Act1Complete")
		local isDefeat = outcome == "Defeat"

		if ui.victoryBtn then
			ui.victoryBtn.Text = isDefeat and "💀 FIM" or "🏆 FIM"
			ui.victoryBtn.BackgroundColor3 = isDefeat and COL.red or COL.gold
		end

		if isDefeat then
			ui.vicStroke.Color = COL.red
			ui.vicTitle.Text = reason == "CorruptionCollapse" and "☣ DERROTA — CORRUPÇÃO CRÍTICA! ☣" or "💀 DERROTA — GRUPO DERRUBADO! 💀"
			ui.vicTitle.TextColor3 = COL.red
			ui.vicSub.Text = reason == "CorruptionCollapse"
				and "A Corrupção atingiu o limite máximo e consumiu o mundo! Seu Nível, Dream Shards e Cosméticos continuam salvos."
				or "Todos os heróis da expedição caíram em combate sem conseguir se levantar. Seu Nível, Shards e Cosméticos continuam salvos!"
			local sh = (type(summary) == "table" and tonumber(summary.RewardShards)) or 0
			local xp = (type(summary) == "table" and tonumber(summary.RewardXP)) or 0
			if sh > 0 or xp > 0 then
				ui.victoryRewardText.Text = string.format("🎁 BÔNUS DE ESFORÇO: +%d DREAM SHARDS  •  +%d XP DE CLASSE", sh, xp)
			else
				ui.victoryRewardText.Text = "🛡 SEUS SHARDS, NÍVEL DE CONTA E COSMÉTICOS ESTÃO SEGUROS NO LOBBY"
			end
			ui.bottomHeader.Text = "🛡️ RESUMO TÁTICO PARA A PRÓXIMA PARTIDA:"
			ui.roadmap.Visible = false
			ui.defeatTips.Visible = true
		else
			ui.vicStroke.Color = COL.gold
			ui.vicTitle.Text = "✨ O GIGANTE DESPERTA EM PAZ! ✨"
			ui.vicTitle.TextColor3 = COL.gold
			ui.vicSub.Text = "Parabéns, Herói! Sua equipe purificou todos os Santuários deste mundo e recuperou o Núcleo Vital da Floresta Infectada."
			local sh = (type(summary) == "table" and tonumber(summary.RewardShards)) or 150
			local xp = (type(summary) == "table" and tonumber(summary.RewardXP)) or 350
			if sh > 0 then
				ui.victoryRewardText.Text = string.format("🎁 RECOMPENSA DO ATO I: +%d DREAM SHARDS  •  +%d XP DE CLASSE", sh, xp)
			else
				ui.victoryRewardText.Text = "✨ ATO I COMPLETO! SEU MUNDO ESTÁ PURIFICADO E SALVO!"
			end
			ui.bottomHeader.Text = "🗺️ NOVOS MAPAS & CAPÍTULOS CHEGANDO EM BREVE:"
			ui.roadmap.Visible = true
			ui.defeatTips.Visible = false
		end

		if type(summary) == "table" and ui.statLabels then
			ui.statLabels.Time.Text = formatDuration(tonumber(summary.DurationSec) or 0)
			ui.statLabels.Purify.Text = string.format("%d%% (%d/4)", tonumber(summary.WorldPurification) or 0, tonumber(summary.VitalCores) or 0)
			ui.statLabels.Kills.Text = tostring(tonumber(summary.Kills) or 0)
			ui.statLabels.Nests.Text = tostring(tonumber(summary.NestsDestroyed) or 0)
			ui.statLabels.Shrines.Text = string.format("%d/12", tonumber(summary.ShrinesPurified) or 0)
			local mvp = tostring(summary.MvpName or "-")
			ui.statLabels.Mvp.Text = mvp ~= "-" and string.format("%s (%d)", mvp, tonumber(summary.MvpKills) or 0) or "-"
		end

		if openModal then
			if not matchEndShown then
				matchEndShown = true
				Settings.Play(isDefeat and "thud" or "ping", isDefeat and 0.65 or 1.1, 0.9)
			end
			ui.victory.Visible = true
		end
	end

	local function decodeSummary()
		local raw = gs:GetAttribute("MatchSummary")
		if type(raw) == "string" and raw ~= "" then
			local ok, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
			if ok and type(decoded) == "table" then return decoded end
		end
		return nil
	end

	Remotes.Get("FX").OnClientEvent:Connect(function(kind, d)
		if kind == "SectorPurified" then
			sectorWave(d)
		elseif kind == "MatchEnded" and type(d) == "table" then
			applyMatchEnd(d, true)
		elseif kind == "Act1Victory" then
			applyMatchEnd(decodeSummary() or { Outcome = "Victory", Reason = "Act1Complete", RewardShards = type(d) == "table" and d.Shards or 150, RewardXP = type(d) == "table" and d.XP or 350 }, true)
		end
	end)

	gs:GetAttributeChangedSignal("MatchEnded"):Connect(function()
		if gs:GetAttribute("MatchEnded") == true then
			applyMatchEnd(decodeSummary(), not matchEndShown)
		end
	end)
	if gs:GetAttribute("MatchEnded") == true then
		applyMatchEnd(decodeSummary(), true)
	end
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.KeyCode == Enum.KeyCode.M then toggle("world")
		elseif input.KeyCode == Enum.KeyCode.N then toggle("next") end
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.2 then return end
		acc = 0
		updateTint()
	end)
	task.spawn(function()
		while true do
			task.wait(0.25)
			refreshShrines()
			refreshWorld()
			refreshNext()
			local isEnded = gs:GetAttribute("MatchEnded") == true or gs:GetAttribute("Act1Completed") == true
			if ui.victoryBtn then
				ui.victoryBtn.Visible = isEnded
			end
			if ui.warnBanner and ui.warnLbl then
				if isEnded then
					ui.warnBanner.Visible = false
				else
					local nowT = workspace:GetServerTimeNow()
					local wipeAt = tonumber(gs:GetAttribute("TeamWipeUntil")) or 0
					local colAt = tonumber(gs:GetAttribute("CorruptionCollapseAt")) or 0
					if wipeAt > 0 then
						local rem = math.max(0, math.ceil(wipeAt - nowT))
						ui.warnBanner.Visible = true
						ui.warnLbl.Text = string.format("💀 QUEDA TOTAL! Alguém precisa reviver em %ds ou será DERROTA!", rem)
					elseif colAt > 0 then
						local rem = math.max(0, math.ceil(colAt - nowT))
						ui.warnBanner.Visible = true
						ui.warnLbl.Text = string.format("☣ COLAPSO DA CORRUPÇÃO EM %ds! Purifique cristais ou destrua ninhos AGORA!", rem)
					else
						ui.warnBanner.Visible = false
					end
				end
			end
			if ui.countdownLbl then
				local endsAt = tonumber(gs:GetAttribute("MatchEndsAt")) or 0
				if endsAt > 0 then
					local rem = math.max(0, math.ceil(endsAt - workspace:GetServerTimeNow()))
					if rem > 0 then
						ui.countdownLbl.Text = string.format("🚀 Voltando ao Lobby automaticamente em %ds...", rem)
					elseif RunService:IsStudio() then
						ui.countdownLbl.Text = "🚀 Partida encerrada! (Teleporte ao Lobby requer o jogo publicado)"
					else
						ui.countdownLbl.Text = "🚀 Teleportando equipe para o Lobby..."
					end
				end
			end
		end
	end)
end

return M
