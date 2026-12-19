--!strict
-- ProgressionController (RPG, 2026-11-09): barra de XP, efeito de subir de nível, pontos disponíveis, janela de
-- talentos (3 ramos ligados, cores da classe, antes/depois, proteção contra clique duplo), ficha de atributos e
-- comparação de equipamento. Tudo vem de atributos publicados pelo servidor; o cliente só PEDE (remote Progression).
-- Textos em pt-BR (fonte); o LocalizeController traduz para os outros idiomas.
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Trees = require(ReplicatedStorage.Shared.SkillTrees)
local StatsLib = require(ReplicatedStorage.Shared.Stats)
local ClassDefs = require(ReplicatedStorage.Shared.ClassDefinitions)
local Items = require(ReplicatedStorage.Shared.ItemDefinitions)
local Recipes = require(ReplicatedStorage.Shared.RecipeDefinitions)
local UPPER = require(ReplicatedStorage.Shared.Localization).Upper -- maiúsculas com acento (UTF-8)

local M = {}
local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local BODY = Enum.Font.GothamMedium
local IS_TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local COL = {
	panel = Color3.fromRGB(26, 24, 34), panel2 = Color3.fromRGB(38, 34, 50), edge = Color3.fromRGB(205, 170, 110),
	text = Color3.fromRGB(245, 240, 230), dim = Color3.fromRGB(160, 150, 170), gold = Color3.fromRGB(255, 214, 110),
	good = Color3.fromRGB(140, 230, 150), bad = Color3.fromRGB(240, 120, 110), locked = Color3.fromRGB(70, 66, 80),
}
local STAT_NAMES = {
	MaxHealth = "Vida máx.", DamageReduction = "Redução de dano", MeleeDamage = "Dano corpo a corpo", RangedDamage = "Dano à distância",
	AbilityDamage = "Dano de habilidade", CritChance = "Chance de crítico", Healing = "Cura", TurretDamage = "Dano da torre",
	PurifyPower = "Poder de purificação", HarvestPower = "Poder de coleta", MoveSpeed = "Velocidade", AbilityCooldown = "Recarga reduzida",
}

local function new(class: string, props: { [string]: any }, children: { Instance }?): any
	local i = Instance.new(class)
	for k, v in props do if k ~= "Parent" then (i :: any)[k] = v end end
	for _, c in children or {} do c.Parent = i end
	if props.Parent then i.Parent = props.Parent end
	return i
end
local function corner(r: number) return new("UICorner", { CornerRadius = UDim.new(0, r) }) end
local function stroke(c: Color3, t: number?) return new("UIStroke", { Color = c, Thickness = t or 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) end
local function text(props: { [string]: any }): TextLabel
	props.BackgroundTransparency = 1
	props.Font = props.Font or FONT
	props.TextColor3 = props.TextColor3 or COL.text
	if props.TextSize == nil then props.TextScaled = true end
	return new("TextLabel", props)
end

local function attr(name: string, d: any): any
	local v = player:GetAttribute(name)
	if v == nil then return d end
	return v
end
local function decode(s: any): { [string]: any }
	if type(s) ~= "string" or s == "" then return {} end
	local ok, v = pcall(HttpService.JSONDecode, HttpService, s)
	return (ok and type(v) == "table") and v or {}
end
local function classId(): string
	local c = player:GetAttribute("Class")
	return (type(c) == "string" and Trees.Trees[c]) and c or ""
end
local function fmtStat(key: string, v: number): string
	if key == "MaxHealth" or key == "HarvestPower" then return tostring(math.floor(v + 0.5)) end
	if key == "DamageReduction" or key == "CritChance" or key == "AbilityCooldown" then return math.floor(v * 100 + 0.5) .. "%" end
	return math.floor(v * 100 + 0.5) .. "%"
end

----------------------------------------------------------------------------- estado da UI
local gui: ScreenGui
local xpFill: Frame
local xpText: TextLabel
local lvlText: TextLabel
local accText: TextLabel
local badge: Frame
local badgeText: TextLabel
local window: Frame
local header: TextLabel
local treeArea: Frame
local detail = {} :: { [string]: any }
local sheet: Frame
local equipBox: Frame
local respecBtn: TextButton
local selected: string? = nil
local pending = false -- clique duplo: trava até o servidor responder (atributo muda) ou 1.5 s
local lastBuy = 0 -- e nunca 2 pedidos em menos de 0,5 s
local respecArm = 0
local nodeButtons: { [string]: TextButton } = {}
local builtFor = ""

local function ranks(): { [string]: number }
	local t = decode(attr("Talents", "{}"))
	local out = {}
	for k, v in t do if type(v) == "number" then out[k] = v end end
	return out
end

----------------------------------------------------------------------------- HUD: barra de XP
local function refreshBar()
	local c = classId()
	local lvl = attr("ClassLevel", 0)
	local xp, need = attr("ClassXP", 0), attr("ClassXPNext", 0)
	local def = ClassDefs.Get(c)
	local color = def and def.Color or COL.gold
	xpFill.BackgroundColor3 = color
	if c == "" then
		lvlText.Text = "NV " .. attr("AccountLevel", 1)
		xpText.Text = "Escolha uma classe para ganhar níveis e talentos."
		xp, need = attr("AccountXP", 0), attr("AccountXPNext", 1)
	elseif need <= 0 then
		lvlText.Text = "NV " .. lvl
		xpText.Text = "NÍVEL MÁXIMO"
		xp, need = 1, 1
	else
		lvlText.Text = "NV " .. lvl
		xpText.Text = xp .. " / " .. need .. " XP"
	end
	TweenService:Create(xpFill, TweenInfo.new(0.35), { Size = UDim2.fromScale(math.clamp(xp / math.max(need, 1), 0, 1), 1) }):Play()
	accText.Text = "CONTA NV " .. attr("AccountLevel", 1)
	local pts = attr("TalentPoints", 0)
	badge.Visible = pts > 0
	badgeText.Text = tostring(pts)
end

local function floatText(s: string, color: Color3)
	local f = text({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, IS_TOUCH and -128 or -104), Size = UDim2.fromOffset(160, 24), Text = s, TextColor3 = color, Parent = gui })
	TweenService:Create(f, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = f.Position - UDim2.fromOffset(0, 46), TextTransparency = 1 }):Play()
	task.delay(1.3, function() f:Destroy() end)
end

----------------------------------------------------------------------------- janela de talentos
local refreshWindow: () -> ()

local function nodeState(n: any, rk: { [string]: number }, lvl: number, pts: number): string
	local r = rk[n.Id] or 0
	if r >= n.MaxRank then return "max" end
	local ok = Trees.CanBuy(n.Id:match("^(%a+)_") or "", rk, n.Id, lvl, pts)
	if ok then return "buy" end
	if r > 0 then return "have" end
	if lvl < n.Level or (n.Requires and (rk[n.Requires] or 0) < 1) then return "locked" end
	return "open" -- liberado mas sem pontos
end

local function buildTree(c: string)
	for _, ch in treeArea:GetChildren() do ch:Destroy() end
	nodeButtons = {}
	builtFor = c
	local tree = Trees.Trees[c]
	if not tree then
		text({ Size = UDim2.fromScale(1, 0.2), Position = UDim2.fromScale(0, 0.4), Text = "Escolha uma classe para ganhar níveis e talentos.", Parent = treeArea })
		return
	end
	for b, br in tree.Branches do
		local col = new("Frame", { BackgroundColor3 = COL.panel2, BackgroundTransparency = 0.2, Position = UDim2.new((b - 1) / 3, 4, 0, 0), Size = UDim2.new(1 / 3, -8, 1, 0), Parent = treeArea }, { corner(10), stroke(br.Color, 1.5) })
		text({ Position = UDim2.new(0, 6, 0, 4), Size = UDim2.new(1, -12, 0, 26), Text = UPPER(br.Name), TextColor3 = br.Color, Parent = col })
		text({ Font = BODY, Position = UDim2.new(0, 6, 0, 30), Size = UDim2.new(1, -12, 0, 16), Text = br.Desc, TextColor3 = COL.dim, Parent = col })
		local slots = {}
		for _, n in tree.Nodes do
			if n.Branch == b then slots[n.Tier] = n end
		end
		for t = 1, 5 do
			local n = slots[t]
			if not n then continue end
			local y = 0.13 + (t - 1) * 0.175
			if t > 1 then
				-- ligação com o nó anterior
				new("Frame", { Name = "Link_" .. n.Id, AnchorPoint = Vector2.new(0.5, 1), BackgroundColor3 = COL.locked, BorderSizePixel = 0, Position = UDim2.fromScale(0.5, y), Size = UDim2.new(0, 4, 0.175 - 0.125, 0), Parent = col })
			end
			local btn = new("TextButton", {
				Name = n.Id, AutoButtonColor = true, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, y), Size = UDim2.fromScale(0.86, 0.125),
				BackgroundColor3 = COL.locked, Text = "", Parent = col,
			}, { corner(8), stroke(COL.locked, 2) })
			text({ Name = "N", Position = UDim2.new(0, 6, 0, 2), Size = UDim2.new(1, -12, 0.58, -2), Text = n.Name, Parent = btn })
			text({ Name = "R", Font = BODY, Position = UDim2.new(0, 6, 0.58, 0), Size = UDim2.new(1, -12, 0.38, -2), Text = "", TextColor3 = COL.dim, Parent = btn })
			btn.Activated:Connect(function()
				selected = n.Id
				refreshWindow()
			end)
			nodeButtons[n.Id] = btn
		end
	end
end

local function effectLines(n: any, rank: number): { string }
	local lines = {}
	for key, v in n.Effects do
		table.insert(lines, StatsLib.Describe(key, v * rank))
	end
	table.sort(lines)
	return lines
end

-- uma linha = um TextLabel (o tradutor trabalha por rótulo)
local lineOrder = 0
local function addLine(parent: Instance, s: string, color: Color3?, font: Enum.Font?, h: number?)
	lineOrder += 1
	text({ Font = font or BODY, LayoutOrder = lineOrder, Size = UDim2.new(1, 0, 0, h or 17), Text = s, TextColor3 = color or COL.text, TextXAlignment = Enum.TextXAlignment.Left, Parent = parent })
end
local function clearLines(parent: Instance)
	for _, ch in parent:GetChildren() do
		if ch:IsA("TextLabel") or (ch:IsA("Frame") and ch.Name == "Row") then ch:Destroy() end
	end
end

local function refreshSheet(c: string, rk: { [string]: number }, lvl: number, preview: { [string]: number }?)
	clearLines(sheet)
	local now = StatsLib.Compute(c ~= "" and c or nil, math.max(lvl, 1), rk)
	local after = preview and StatsLib.Compute(c ~= "" and c or nil, math.max(lvl, 1), preview) or nil
	for i, key in StatsLib.SheetOrder do
		local v = now[key]
		local s = fmtStat(key, v)
		local color = COL.text
		if after and math.abs(after[key] - v) > 1e-6 then
			s ..= "  →  " .. fmtStat(key, after[key])
			color = COL.good
		end
		local row = new("Frame", { Name = "Row", BackgroundTransparency = 1, LayoutOrder = i, Size = UDim2.new(1, 0, 0, 17), Parent = sheet })
		text({ Font = BODY, Size = UDim2.fromScale(0.6, 1), Text = STAT_NAMES[key], TextColor3 = COL.dim, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
		text({ Font = BODY, Position = UDim2.fromScale(0.6, 0), Size = UDim2.fromScale(0.4, 1), Text = s, TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Right, Parent = row })
	end
end

-- comparação de equipamento: melhor machado/picareta que possui x próximo tier (poder e requisito)
local function refreshEquip()
	clearLines(equipBox)
	for _, cls in { "Axe", "Pickaxe" } do
		local best, bp = nil, 0
		local list = {}
		for _, it in Items.Items do
			if it.ToolClass == cls then
				table.insert(list, it)
				if (player:GetAttribute(Items.Attr(it.Id)) or 0) > 0 and (it.Power or 0) > bp then best, bp = it, it.Power or 0 end
			end
		end
		table.sort(list, function(a, b) return (a.Power or 0) < (b.Power or 0) end)
		local nextIt = nil
		for _, it in list do
			if (it.Power or 0) > bp then nextIt = it break end
		end
		addLine(equipBox, (cls == "Axe" and "Machado: " or "Picareta: ") .. (best and best.Name or "nenhum"), COL.text, FONT)
		if nextIt then
			local r = Recipes.Get(nextIt.Id)
			local gain = bp > 0 and math.floor(((nextIt.Power or 0) / bp - 1) * 100 + 0.5) or 100
			addLine(equipBox, "Próximo: " .. nextIt.Name, COL.good)
			addLine(equipBox, "poder " .. bp .. " → " .. tostring(nextIt.Power) .. " (+" .. gain .. "%)", COL.good)
			if r and r.LevelReq then addLine(equipBox, "Requer nível de conta " .. r.LevelReq, COL.dim) end
		else
			addLine(equipBox, "poder " .. bp, COL.dim)
		end
	end
end

refreshWindow = function()
	if not window or not window.Visible then return end
	local c = classId()
	if c ~= builtFor then
		selected = nil
		buildTree(c)
	end
	local rk = ranks()
	local lvl = attr("ClassLevel", 0)
	local pts = attr("TalentPoints", 0)
	local def = ClassDefs.Get(c)
	header.Text = "TALENTOS" .. (def and ("  •  " .. def.Name .. "  •  NV " .. lvl .. "  •  " .. pts .. " PONTOS") or "")
	local tree = Trees.Trees[c]
	if tree then
		for _, n in tree.Nodes do
			local btn = nodeButtons[n.Id]
			if btn then
				local st = nodeState(n, rk, lvl, pts)
				local br = tree.Branches[n.Branch]
				local r = rk[n.Id] or 0
				local fill = (r > 0) and br.Color:Lerp(COL.panel, 0.35) or COL.locked
				if st == "buy" and r == 0 then fill = br.Color:Lerp(COL.panel, 0.7) end
				btn.BackgroundColor3 = fill
				local s = btn:FindFirstChildOfClass("UIStroke")
				if s then
					s.Color = (n.Id == selected and Color3.new(1, 1, 1)) or (st == "buy" and COL.gold) or (r > 0 and br.Color) or COL.locked
					s.Thickness = (n.Id == selected) and 3 or 2
				end
				local rl = btn:FindFirstChild("R") :: TextLabel?
				if rl then
					rl.Text = (st == "locked" and lvl < n.Level) and ("Requer nível " .. n.Level) or ("rank " .. r .. "/" .. n.MaxRank)
				end
				local link = btn.Parent and btn.Parent:FindFirstChild("Link_" .. n.Id) :: Frame?
				if link then link.BackgroundColor3 = (r > 0) and br.Color or COL.locked end
			end
		end
	end
	-- detalhe do nó selecionado
	local n = selected and Trees.Get(selected) or nil
	local preview: { [string]: number }? = nil
	if n and tree then
		local r = rk[n.Id] or 0
		local br = tree.Branches[n.Branch]
		detail.name.Text = n.Name
		detail.name.TextColor3 = br.Color
		detail.rank.Text = UPPER(br.Name) .. "  •  rank " .. r .. "/" .. n.MaxRank
		clearLines(detail.body)
		if r > 0 and next(n.Effects) then
			addLine(detail.body, "Atual", COL.gold, FONT)
			for _, l in effectLines(n, r) do addLine(detail.body, l) end
		end
		if r < n.MaxRank and next(n.Effects) then
			addLine(detail.body, "Próximo rank", COL.gold, FONT)
			for _, l in effectLines(n, r + 1) do addLine(detail.body, l, COL.good) end
		end
		if n.FlagText then
			lineOrder += 1
			new("TextLabel", { BackgroundTransparency = 1, Font = BODY, TextSize = 14, TextWrapped = true, LayoutOrder = lineOrder, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), Text = n.FlagText, TextColor3 = COL.gold, TextXAlignment = Enum.TextXAlignment.Left, Parent = detail.body })
		end
		if lvl < n.Level then addLine(detail.body, "Requer nível " .. n.Level, COL.bad) end
		if n.Requires and (rk[n.Requires] or 0) < 1 then
			local pn = Trees.Get(n.Requires)
			addLine(detail.body, "Requer: " .. (pn and pn.Name or ""), COL.bad)
		end
		local st = nodeState(n, rk, lvl, pts)
		if st == "max" then
			detail.buy.Text = "RANK MÁXIMO"
		elseif st == "buy" then
			detail.buy.Text = "APRENDER (" .. n.Cost .. (n.Cost == 1 and " ponto)" or " pontos)")
			preview = table.clone(rk)
			preview[n.Id] = r + 1
		else
			detail.buy.Text = "BLOQUEADO"
		end
		detail.buy.BackgroundColor3 = (st == "buy" and not pending) and Color3.fromRGB(60, 160, 90) or COL.locked
		detail.buy.Visible = true
	else
		detail.name.Text = ""
		detail.rank.Text = ""
		clearLines(detail.body)
		addLine(detail.body, "Selecione um talento.", COL.dim)
		detail.buy.Visible = false
	end
	refreshSheet(c, rk, lvl, preview)
	refreshEquip()
	local cost = attr("RespecCost", 0)
	respecBtn.Visible = c ~= "" and next(rk) ~= nil
	respecBtn.Text = (os.clock() < respecArm) and "Clique de novo para confirmar" or (cost > 0 and ("REDISTRIBUIR (" .. cost .. " fragmentos)") or "REDISTRIBUIR (GRÁTIS)")
end

local function toggle(force: boolean?)
	local want = if force ~= nil then force else not window.Visible
	window.Visible = want
	if want then refreshWindow() end
end
M.Toggle = toggle

local function buildGui()
	gui = new("ScreenGui", { Name = "TMIA_Progress", ResetOnSpawn = false, DisplayOrder = 7, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") })
	-- barra de XP (centro inferior, acima da hotbar)
	local bar = new("Frame", { Name = "XPBar", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, IS_TOUCH and -96 or -74), Size = UDim2.fromOffset(IS_TOUCH and 300 or 380, 26), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.15, Parent = gui }, { corner(8), stroke(COL.edge, 1.5) })
	lvlText = text({ Position = UDim2.fromOffset(6, 2), Size = UDim2.new(0, 58, 1, -4), Text = "NV 1", TextColor3 = COL.gold, Parent = bar })
	local track = new("Frame", { BackgroundColor3 = Color3.fromRGB(12, 10, 18), Position = UDim2.fromOffset(66, 6), Size = UDim2.new(1, -150, 1, -12), Parent = bar }, { corner(5) })
	xpFill = new("Frame", { BackgroundColor3 = COL.gold, Size = UDim2.fromScale(0, 1), Parent = track }, { corner(5) })
	xpText = text({ Font = BODY, Position = UDim2.fromOffset(4, 0), Size = UDim2.new(1, -8, 1, 0), Text = "", ZIndex = 3, Parent = track })
	accText = text({ Font = BODY, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 4), Size = UDim2.new(0, 76, 1, -8), Text = "", TextColor3 = COL.dim, Parent = bar })
	-- botão de talentos (acima do botão MISSÕES)
	local btn = new("TextButton", { Name = "TalentsButton", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, IS_TOUCH and -226 or -166), Size = UDim2.fromOffset(IS_TOUCH and 120 or 130, IS_TOUCH and 48 or 40), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.1, Font = FONT, TextSize = 20, TextColor3 = COL.gold, Text = IS_TOUCH and "TALENTOS" or "TALENTOS (K)", Parent = gui }, { corner(10), stroke(COL.edge, 2) })
	badge = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -4, 0, 4), Size = UDim2.fromOffset(24, 24), BackgroundColor3 = Color3.fromRGB(230, 70, 70), Visible = false, Parent = btn }, { corner(12) })
	badgeText = text({ Size = UDim2.fromScale(1, 1), Text = "0", Parent = badge })
	btn.Activated:Connect(function() toggle() end)
	-- janela
	window = new("Frame", { Name = "Talents", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.94, 0.86), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.03, Visible = false, Parent = gui }, {
		corner(16), stroke(COL.edge, 3), new("UISizeConstraint", { MaxSize = Vector2.new(1000, 660) }),
	})
	header = text({ Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -90, 0, 34), Text = "TALENTOS", TextColor3 = COL.gold, TextXAlignment = Enum.TextXAlignment.Left, Parent = window })
	local close = new("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 8), Size = UDim2.fromOffset(IS_TOUCH and 52 or 40, IS_TOUCH and 52 or 40), BackgroundColor3 = Color3.fromRGB(150, 60, 60), Font = FONT, TextSize = 22, TextColor3 = COL.text, Text = "X", Parent = window }, { corner(10) })
	close.Activated:Connect(function() toggle(false) end)
	treeArea = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 50), Size = UDim2.new(0.62, -14, 1, -60), Parent = window })
	local side = new("Frame", { BackgroundColor3 = COL.panel2, BackgroundTransparency = 0.1, Position = UDim2.new(0.62, 0, 0, 50), Size = UDim2.new(0.38, -10, 1, -60), Parent = window }, { corner(10) })
	detail.name = text({ Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 0, 28), Text = "", TextXAlignment = Enum.TextXAlignment.Left, Parent = side })
	detail.rank = text({ Font = BODY, Position = UDim2.fromOffset(10, 34), Size = UDim2.new(1, -20, 0, 16), Text = "", TextColor3 = COL.dim, TextXAlignment = Enum.TextXAlignment.Left, Parent = side })
	detail.body = new("Frame", { BackgroundTransparency = 1, ClipsDescendants = true, Position = UDim2.fromOffset(10, 54), Size = UDim2.new(1, -20, 0.36, -54), Parent = side }, { new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 1) }) })
	detail.buy = new("TextButton", { AutoButtonColor = true, Position = UDim2.new(0, 10, 0.36, 2), Size = UDim2.new(1, -20, 0, IS_TOUCH and 46 or 36), BackgroundColor3 = COL.locked, Font = FONT, TextSize = 18, TextColor3 = COL.text, Text = "APRENDER", Visible = false, Parent = side }, { corner(8) })
	text({ Position = UDim2.new(0, 10, 0.36, IS_TOUCH and 52 or 42), Size = UDim2.new(1, -20, 0, 18), Text = "ATRIBUTOS", TextColor3 = COL.gold, TextXAlignment = Enum.TextXAlignment.Left, Parent = side })
	sheet = new("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0, 10, 0.36, IS_TOUCH and 72 or 62), Size = UDim2.new(1, -20, 0.34, 0), Parent = side }, { new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }) })
	text({ Position = UDim2.new(0, 10, 0.72, 4), Size = UDim2.new(1, -20, 0, 18), Text = "EQUIPAMENTO", TextColor3 = COL.gold, TextXAlignment = Enum.TextXAlignment.Left, Parent = side })
	equipBox = new("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0, 10, 0.72, 24), Size = UDim2.new(1, -20, 0.18, -24), Parent = side }, { new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }) })
	respecBtn = new("TextButton", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -8), Size = UDim2.new(1, -20, 0, IS_TOUCH and 42 or 32), BackgroundColor3 = Color3.fromRGB(120, 80, 150), Font = FONT, TextSize = 16, TextColor3 = COL.text, Text = "REDISTRIBUIR", Parent = side }, { corner(8) })

	detail.buy.Activated:Connect(function()
		local id = selected
		if pending or not id or os.clock() - lastBuy < 0.5 then return end
		local n = Trees.Get(id)
		local rk = ranks()
		if not n or nodeState(n, rk, attr("ClassLevel", 0), attr("TalentPoints", 0)) ~= "buy" then return end
		pending = true
		lastBuy = os.clock()
		refreshWindow()
		Remotes.Get("Progression"):FireServer("Buy", id, rk[id] or 0)
		task.delay(1.5, function()
			if pending then pending = false refreshWindow() end
		end)
	end)
	respecBtn.Activated:Connect(function()
		if os.clock() < respecArm then
			respecArm = 0
			Remotes.Get("Progression"):FireServer("Respec")
		else
			respecArm = os.clock() + 3
			task.delay(3.05, refreshWindow)
		end
		refreshWindow()
	end)
end

----------------------------------------------------------------------------- efeitos
local function levelUpFX(d: any)
	local pos = d.Position
	local FX = script.Parent:FindFirstChild("FXController")
	if FX and typeof(pos) == "Vector3" then
		local ok, fx = pcall(require, FX)
		if ok and fx then
			local def = ClassDefs.Get(d.Class)
			local color = def and def.Color or COL.gold
			pcall(fx.Ring, pos - Vector3.new(0, 2.5, 0), color, 16, 0.8)
			pcall(fx.Burst, pos, COL.gold, 18, 26)
		end
	end
	if d.UserId ~= player.UserId then return end
	local UIc = script.Parent:FindFirstChild("UIController")
	local ok, ui = pcall(require, UIc :: any)
	if ok and ui and ui.Banner then
		if d.Level then
			ui.Banner("NÍVEL " .. d.Level .. "!", COL.gold, 2.6)
		elseif d.Account then
			ui.Banner("NÍVEL DE CONTA " .. d.Account .. "!", COL.gold, 2.6)
		end
	end
	local flash = new("Frame", { BackgroundColor3 = COL.gold, BackgroundTransparency = 0.55, Size = UDim2.fromScale(1, 1), Parent = gui })
	TweenService:Create(flash, TweenInfo.new(0.8), { BackgroundTransparency = 1 }):Play()
	task.delay(0.85, function() flash:Destroy() end)
end

function M.Start()
	buildGui()
	local function onChange()
		pending = false
		refreshBar()
		refreshWindow()
	end
	for _, a in { "ClassLevel", "ClassXP", "ClassXPNext", "AccountLevel", "AccountXP", "TalentPoints", "Talents", "Class", "RespecCost" } do
		player:GetAttributeChangedSignal(a):Connect(onChange)
	end
	player.AttributeChanged:Connect(function(a: string)
		if string.sub(a, 1, 4) == "Inv_" and window.Visible then refreshEquip() end
	end)
	refreshBar()
	Remotes.Get("FX").OnClientEvent:Connect(function(kind: string, d: any)
		if type(d) ~= "table" then return end
		if kind == "XPGain" and type(d.Amount) == "number" then
			floatText("+" .. d.Amount .. " XP", COL.gold)
		elseif kind == "LevelUp" then
			levelUpFX(d)
		elseif kind == "TalentBought" then
			floatText("★", COL.good)
		end
	end)
	UserInputService.InputBegan:Connect(function(input, gp)
		if gp then return end
		if input.KeyCode == Enum.KeyCode.K then toggle() end
	end)
end

return M
