--!nonstrict
-- UIController: HUD (fase/tempo, AWAKENING bar, shards, coragem, segredos), objetivo, notificações,
-- banner central, escolha Calm/Wake, resultados e configurações. Tudo construído em código, responsivo (UIScale).
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Config = require(ReplicatedStorage.Shared.GameConfig)
local WorldClock = require(ReplicatedStorage.Shared.WorldClock)
local Localization = require(ReplicatedStorage.Shared.Localization)
local Settings = require(script.Parent.ClientSettings)
local FX = require(script.Parent.FXController)
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local IS_TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local M = {}
local player = Players.LocalPlayer
local gs
local root, ui = nil, {}
local objectiveOverride: string? = nil

local FONT = Enum.Font.FredokaOne
local COL = {
	panel = Color3.fromRGB(28, 24, 52), stroke = Color3.fromRGB(255, 255, 255), text = Color3.fromRGB(255, 252, 240),
	turq = Color3.fromRGB(70, 228, 215), mint = Color3.fromRGB(140, 235, 170), orange = Color3.fromRGB(255, 165, 60),
	red = Color3.fromRGB(240, 85, 95), purple = Color3.fromRGB(150, 110, 230), gold = Color3.fromRGB(255, 210, 90),
}
local STYLE = { info = COL.purple, good = COL.mint, warn = COL.orange, danger = COL.red, big = COL.turq }
local PHASE_TEXT = { Exploration = "EXPLORE", Warning = "WARNING", Awakening = "AWAKENING!", Results = "RESULTS", Starting = "...", Day = "DAY", Dusk = "DUSK", Night = "NIGHT" }
local PHASE_COL = { Exploration = COL.mint, Warning = COL.orange, Awakening = COL.red, Results = COL.turq, Day = COL.gold, Dusk = COL.orange, Night = COL.purple }
-- Fase 3: relógio global (MANHÃ ☀ 08:35). Textos serão migrados para a tabela de localização na Fase 6.
local PERIOD_TEXT = { Morning = "MANHÃ ☀", Afternoon = "TARDE ☀", Night = "NOITE ☾" }
local PERIOD_COL = { Morning = Color3.fromRGB(255, 214, 120), Afternoon = Color3.fromRGB(255, 176, 70), Night = Color3.fromRGB(150, 170, 255) }
local objectiveProvider: (() -> string?)? = nil -- Survival: objetivo dinâmico (SurvivalController)

local function new(class: string, props: { [string]: any }, children: { Instance }?)
	local i = Instance.new(class)
	for k, v in props do
		if k ~= "Parent" then (i :: any)[k] = v end
	end
	if children then
		for _, c in children do c.Parent = i end
	end
	if props.Parent then i.Parent = props.Parent end
	return i
end
local function corner(r: number) return new("UICorner", { CornerRadius = UDim.new(0, r) }) end
local function stroke(t: number, c: Color3?, tr: number?)
	return new("UIStroke", { Thickness = t, Color = c or COL.panel, Transparency = tr or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual })
end
local function label(props)
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.Font = props.Font or FONT
	props.TextColor3 = props.TextColor3 or COL.text
	props.TextScaled = true
	local l = new("TextLabel", props)
	stroke(2.5, Color3.fromRGB(25, 15, 45)).Parent = l
	return l
end
local function panel(props)
	props.BackgroundColor3 = props.BackgroundColor3 or COL.panel
	props.BackgroundTransparency = props.BackgroundTransparency or 0.15
	local f = new("Frame", props)
	corner(14).Parent = f
	stroke(2, Color3.fromRGB(255, 255, 255), 0.75).Parent = f
	return f
end
local function button(props, color: Color3, onClick: () -> ())
	props.BackgroundColor3 = color
	props.Font = FONT
	props.TextColor3 = COL.text
	props.TextScaled = true
	props.AutoButtonColor = true
	local b = new("TextButton", props)
	corner(12).Parent = b
	stroke(3, Color3.fromRGB(25, 15, 45)).Parent = b
	new("UIPadding", { PaddingTop = UDim.new(0.18, 0), PaddingBottom = UDim.new(0.18, 0), PaddingLeft = UDim.new(0.06, 0), PaddingRight = UDim.new(0.06, 0), Parent = b })
	b.Activated:Connect(function()
		Settings.Play("click", 1, 0.5)
		onClick()
	end)
	return b
end
local function pop(gui: GuiObject)
	local sc = gui:FindFirstChildOfClass("UIScale") or new("UIScale", { Parent = gui })
	sc.Scale = 0.6
	TweenService:Create(sc, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

----------------------------------------------------------------------------- BUILD
local function build()
	local pg = player:WaitForChild("PlayerGui")
	local sg = new("ScreenGui", { Name = "TMIA_HUD", ResetOnSpawn = false, IgnoreGuiInset = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = pg })
	root = new("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = sg })
	local scale = new("UIScale", { Parent = root })
	local function rescale()
		local vp = workspace.CurrentCamera.ViewportSize
		-- toque: piso maior para manter textos/botões legíveis e tocáveis em celulares
		local s = math.clamp(math.min(vp.X / 1280, vp.Y / 720), IS_TOUCH and 0.72 or 0.55, 1.2)
		scale.Scale = s
		root.Size = UDim2.fromScale(1 / s, 1 / s)
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

	-- topo: fase + tempo + barra de despertar
	-- HUD superior COMPACTO (um único painel 300x56): fase • humor • tempo / barra de despertar
	local top = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 4), Size = UDim2.fromOffset(300, 56), Parent = root })
	local phasePill = panel({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromOffset(300, 56), BackgroundTransparency = 0.25, Parent = top })
	ui.phaseDot = new("Frame", { BackgroundColor3 = COL.mint, Position = UDim2.new(0, 10, 0, 9), Size = UDim2.fromOffset(12, 12), Parent = phasePill }, { corner(6) })
	ui.phase = label({ Position = UDim2.new(0, 26, 0, 4), Size = UDim2.new(0, 176, 0, 22), TextXAlignment = Enum.TextXAlignment.Left, Text = "...", Parent = phasePill })
	ui.timer = label({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 4), Size = UDim2.new(0, 84, 0, 22), TextXAlignment = Enum.TextXAlignment.Right, Text = "0:00", TextColor3 = COL.gold, Parent = phasePill })
	local barBg = new("Frame", { BackgroundColor3 = Color3.fromRGB(12, 8, 26), BackgroundTransparency = 0.2, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 30), Size = UDim2.new(1, -16, 0, 20), Parent = phasePill }, { corner(8) })
	local fillHolder = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 1, -4), ClipsDescendants = true, Parent = barBg }, { corner(7) })
	ui.fill = new("Frame", { BackgroundColor3 = COL.mint, Size = UDim2.fromScale(0.12, 1), Parent = fillHolder }, { corner(9) })
	new("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(210, 210, 210)), Rotation = 90, Parent = ui.fill })
	for _, t in Config.Awakening.Thresholds do
		new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.6, BorderSizePixel = 0, Position = UDim2.fromScale(t / 100, 0), Size = UDim2.new(0, 2, 1, 0), Parent = fillHolder })
	end
	ui.awakeText = label({ Position = UDim2.fromOffset(8, 2), Size = UDim2.new(1, -16, 1, -4), Text = "AWAKENING 12%", ZIndex = 3, Parent = barBg })
	ui.mood = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 24, 0, 6), Size = UDim2.fromOffset(88, 18), BackgroundColor3 = COL.mint, BackgroundTransparency = 0.2, Parent = phasePill }, { corner(9) })
	ui.moodText = label({ Position = UDim2.fromOffset(6, 2), Size = UDim2.new(1, -12, 1, -4), Text = "PLAYFUL", Parent = ui.mood })
	-- alerta pessoal (perigo / seguro) logo abaixo do painel, sem cobrir o centro da tela
	ui.personal = panel({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 108), Size = UDim2.fromOffset(330, 34), BackgroundColor3 = COL.red, BackgroundTransparency = 0.1, Visible = false, Parent = root })
	ui.personalText = label({ Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -20, 1, -8), Text = "", Parent = ui.personal })

	-- esquerda superior: shards, coragem, segredos
	local stats = panel({ Position = UDim2.fromOffset(10, 8), Size = UDim2.fromOffset(190, 112), Parent = root })
	new("UIListLayout", { Padding = UDim.new(0, 2), Parent = stats })
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingTop = UDim.new(0, 6), PaddingRight = UDim.new(0, 8), Parent = stats })
	ui.shards = label({ Size = UDim2.new(1, 0, 0, 32), TextXAlignment = Enum.TextXAlignment.Left, Text = "◆ 0", TextColor3 = COL.turq, Parent = stats })
	ui.courage = label({ Size = UDim2.new(1, 0, 0, 30), TextXAlignment = Enum.TextXAlignment.Left, Text = "♥♥♥", TextColor3 = COL.red, Parent = stats })
	ui.secrets = label({ Size = UDim2.new(1, 0, 0, 24), TextXAlignment = Enum.TextXAlignment.Left, Text = "SECRETS 0/6", TextColor3 = COL.gold, Parent = stats })

	-- objetivo
	local obj = panel({ Position = UDim2.fromOffset(10, 130), Size = UDim2.fromOffset(280, 92), Parent = root })
	ui.objHeader = label({ Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 20), Text = "OBJECTIVE", TextColor3 = COL.gold, TextXAlignment = Enum.TextXAlignment.Left, Parent = obj })
	ui.objective = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 28), Size = UDim2.new(1, -24, 1, -34), Font = Enum.Font.GothamBold, TextColor3 = COL.text, TextWrapped = true, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "", Parent = obj })
	new("UITextSizeConstraint", { MaxTextSize = 20, Parent = ui.objective })
	ui.objPanel = obj
	ui.skip = button({ Position = UDim2.new(0, 10, 0, 228), Size = UDim2.fromOffset(IS_TOUCH and 180 or 150, IS_TOUCH and 52 or 34), Text = "SKIP TUTORIAL", Visible = false, Parent = root }, COL.purple, function()
		Remotes.Get("TutorialSkip"):FireServer()
		ui.skip.Visible = false
	end)

	-- notificações (direita)
	-- notificações abaixo do painel de Corrupção (canto superior direito)
	ui.toasts = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, IS_TOUCH and 132 or 112), Size = UDim2.fromOffset(300, 300), Parent = root })
	new("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder, Parent = ui.toasts })

	-- banner central
	ui.ribbon = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.fromOffset(900, 96), BackgroundColor3 = Color3.fromRGB(20, 14, 40), BackgroundTransparency = 1, BorderSizePixel = 0, Parent = root })
	ui.ribbonGrad = new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.35), NumberSequenceKeypoint.new(0.8, 0.35), NumberSequenceKeypoint.new(1, 1) }), Parent = ui.ribbon })
	ui.banner = label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.fromOffset(780, 66), Text = "", TextTransparency = 1, ZIndex = 2, Parent = root })
	ui.banner:FindFirstChildOfClass("UIStroke").Thickness = 5
	ui.eventBar = panel({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 66), Size = UDim2.fromOffset(360, 40), BackgroundColor3 = COL.red, BackgroundTransparency = 0.1, Visible = false, Parent = root })
	ui.eventText = label({ Position = UDim2.fromOffset(10, 5), Size = UDim2.new(1, -20, 1, -10), Text = "", Parent = ui.eventBar })

	-- escolha
	local choice = panel({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -110), Size = UDim2.fromOffset(560, 150), Visible = false, Parent = root })
	label({ Position = UDim2.fromOffset(16, 10), Size = UDim2.new(1, -32, 0, 36), Text = "IT'S LOOKING AT YOU... WHAT WILL YOU DO?", TextColor3 = COL.gold, Parent = choice })
	local function choose(c: string)
		choice.Visible = false
		Remotes.Get("Choice"):FireServer(c)
	end
	button({ Position = UDim2.new(0, 16, 0, 58), Size = UDim2.new(0.5, -24, 0, 76), Text = "CALM THE CREATURE", Parent = choice }, Color3.fromRGB(40, 170, 160), function() choose("Calm") end)
	button({ Position = UDim2.new(0.5, 8, 0, 58), Size = UDim2.new(0.5, -24, 0, 76), Text = "WAKE IT UP!", Parent = choice }, Color3.fromRGB(230, 120, 40), function() choose("Wake") end)
	ui.choice = choice

	-- resultados
	local res = panel({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(460, 400), Visible = false, Parent = root })
	ui.resTitle = label({ Position = UDim2.fromOffset(20, 14), Size = UDim2.new(1, -40, 0, 56), Text = "YOU SURVIVED!", Parent = res })
	ui.resBody = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(28, 80), Size = UDim2.new(1, -56, 0, 250), Font = Enum.Font.GothamBold, TextColor3 = COL.text, TextSize = 21, RichText = true, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "", Parent = res })
	ui.resNext = label({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.new(1, -40, 0, 34), Text = "", TextColor3 = COL.gold, Parent = res })
	-- alvo de toque >= 44px reais mesmo com UIScale reduzido
	button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(IS_TOUCH and 60 or 44, IS_TOUCH and 60 or 44), Text = "X", Parent = res }, COL.red, function() res.Visible = false end)
	ui.results = res

	-- configurações
	local setPanel = panel({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, IS_TOUCH and 70 or 52), Size = UDim2.fromOffset(300, 390), Visible = false, ZIndex = 5, Parent = root })
	label({ Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 30), Text = "SETTINGS", TextColor3 = COL.gold, Parent = setPanel })
	local rows = {}
	local function refreshSettings()
		local v = Settings.Values
		rows.shake.Text = "CAMERA SHAKE: " .. (v.Shake and "ON" or "OFF")
		rows.fx.Text = "REDUCE EFFECTS: " .. (v.ReduceFX and "ON" or "OFF")
		rows.sfx.Text = "SOUND: " .. math.floor(v.Sfx * 100 + 0.5) .. "%"
		rows.music.Text = "MUSIC: " .. math.floor((v.Music or 0) * 100 + 0.5) .. "%"
		rows.amb.Text = "AMBIENCE: " .. math.floor((v.Ambience or 0) * 100 + 0.5) .. "%"
		rows.gfx.Text = "GRAPHICS: " .. string.upper(v.Graphics or "Auto")
		local lg = v.Language or "Auto"
		rows.lang.Text = "LANGUAGE: " .. (lg == "Auto" and "AUTO" or Localization.Name(lg))
	end
	-- Fase 6: música, ambiência, qualidade gráfica e idioma (salvos no perfil via remote Settings)
	local function cycleVol(key: string)
		local v = (Settings.Values :: any)[key] or 0
		Settings.Set(key, v >= 0.95 and 0 or math.min(1, v + 0.25))
	end
	rows.music = button({ Position = UDim2.fromOffset(14, 190), Size = UDim2.new(1, -28, 0, 40), Text = "", Parent = setPanel }, COL.purple, function() cycleVol("Music") end)
	rows.amb = button({ Position = UDim2.fromOffset(14, 238), Size = UDim2.new(1, -28, 0, 40), Text = "", Parent = setPanel }, COL.purple, function() cycleVol("Ambience") end)
	rows.gfx = button({ Position = UDim2.fromOffset(14, 286), Size = UDim2.new(1, -28, 0, 40), Text = "", Parent = setPanel }, COL.purple, function()
		local order = { "Auto", "Low", "Medium", "High" }
		local cur = table.find(order, Settings.Values.Graphics or "Auto") or 1
		Settings.Set("Graphics", order[cur % #order + 1])
	end)
	rows.lang = button({ Position = UDim2.fromOffset(14, 334), Size = UDim2.new(1, -28, 0, 40), Text = "", Parent = setPanel }, Color3.fromRGB(40, 150, 140), function()
		local order = { "Auto" }
		for _, l in Localization.Languages do table.insert(order, l.code) end
		local cur = table.find(order, (Settings.Values :: any).Language or "Auto") or 1
		Settings.Set("Language", order[cur % #order + 1])
	end)
	rows.shake = button({ Position = UDim2.fromOffset(14, 46), Size = UDim2.new(1, -28, 0, 40), Text = "", Parent = setPanel }, COL.purple, function()
		Settings.Set("Shake", not Settings.Values.Shake)
	end)
	rows.fx = button({ Position = UDim2.fromOffset(14, 94), Size = UDim2.new(1, -28, 0, 40), Text = "", Parent = setPanel }, COL.purple, function()
		Settings.Set("ReduceFX", not Settings.Values.ReduceFX)
	end)
	rows.sfx = button({ Position = UDim2.fromOffset(14, 142), Size = UDim2.new(1, -28, 0, 40), Text = "", Parent = setPanel }, COL.purple, function()
		local v = Settings.Values.Sfx
		Settings.Set("Sfx", v >= 0.95 and 0 or math.min(1, v + 0.25))
	end)
	Settings.OnChanged(refreshSettings)
	refreshSettings()
	-- canto superior direito: no celular o canto inferior direito é do botão de pulo
	button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 6), Size = UDim2.fromOffset(IS_TOUCH and 130 or 110, IS_TOUCH and 56 or 40), Text = "OPTIONS", Parent = root }, Color3.fromRGB(70, 60, 120), function()
		setPanel.Visible = not setPanel.Visible
	end)
end

----------------------------------------------------------------------------- API
function M.Notify(text: string, style: string?, duration: number?)
	style = style or "info"
	if style == "big" then
		M.Banner(text, COL.turq, duration or 3)
		return
	end
	local list = ui.toasts:GetChildren()
	local count = 0
	for _, c in list do
		if c:IsA("Frame") then
			count += 1
			if c:GetAttribute("Text") == text then c:Destroy() end
		end
	end
	if count >= 4 then
		local oldest, ot = nil, math.huge
		for _, c in ui.toasts:GetChildren() do
			if c:IsA("Frame") and c.LayoutOrder < ot then oldest, ot = c, c.LayoutOrder end
		end
		if oldest then oldest:Destroy() end
	end
	local t = panel({ Size = UDim2.fromOffset(330, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = STYLE[style] or COL.purple, BackgroundTransparency = 0.1, LayoutOrder = math.floor(os.clock() * 100), Parent = ui.toasts })
	t:SetAttribute("Text", text)
	new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = t })
	local l = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Font = Enum.Font.GothamBold, TextSize = 18, TextWrapped = true, TextColor3 = COL.text, Text = text, TextXAlignment = Enum.TextXAlignment.Left, Parent = t })
	stroke(1.5, Color3.fromRGB(25, 15, 45)).Parent = l
	pop(t)
	if style == "danger" or style == "good" then Settings.Play("ping", style == "danger" and 0.7 or 1.4, 0.35) end
	task.delay(duration or 3, function()
		if t.Parent then
			TweenService:Create(t, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
			TweenService:Create(l, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
			task.wait(0.32)
			t:Destroy()
		end
	end)
end

local bannerToken = 0
function M.Banner(text: string, color: Color3?, duration: number?)
	bannerToken += 1
	local my = bannerToken
	local b = ui.banner
	b.Text = text
	b.TextColor3 = color or COL.text
	b.TextTransparency = 0
	b:FindFirstChildOfClass("UIStroke").Transparency = 0
	ui.ribbon.BackgroundTransparency = 0
	ui.ribbon.Size = UDim2.fromOffset(200, 96)
	TweenService:Create(ui.ribbon, TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(900, 96) }):Play()
	pop(b)
	task.delay(duration or 3, function()
		if bannerToken == my then
			TweenService:Create(ui.ribbon, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
			TweenService:Create(b, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
			TweenService:Create(b:FindFirstChildOfClass("UIStroke"), TweenInfo.new(0.4), { Transparency = 1 }):Play()
		end
	end)
end

-- Diretiva 7.0: título do capítulo no topo do painel de objetivo
local chapterProvider: (() -> string?)? = nil
function M.SetChapterProvider(fn: () -> string?)
	chapterProvider = fn
end

function M.SetObjectiveProvider(fn: () -> string?)
	objectiveProvider = fn
end

function M.Root()
	return root
end

function M.SetObjectiveOverride(text: string?)
	objectiveOverride = text
end

function M.ShowSkip(v: boolean)
	ui.skip.Visible = v
end

function M.ShowChoice()
	ui.choice.Visible = true
	pop(ui.choice)
end

function M.HideChoice()
	ui.choice.Visible = false
end

local function phaseObjective(ph: string): string
	if ph == "Exploration" then
		return "Mine Dream Crystals with your pick. Ring the BELL to calm the giant... or bang the DRUM to wake it!"
	elseif ph == "Warning" then
		return "The giant is waking up! Learn where the SHELTERS are."
	elseif ph == "Awakening" then
		return "SURVIVE! When it inhales, hide in a SHELTER."
	elseif ph == "Results" then
		return "Round over! A new round starts soon."
	end
	return "Explore the island."
end

local function showResults(r)
	ui.resTitle.Text = (not r.Participated and "ROUND OVER!") or (r.Survived and "YOU SURVIVED!" or "BLOWN AWAY!")
	ui.resTitle.TextColor3 = r.Survived and COL.mint or (r.Participated and COL.red or COL.gold)
	local lines = {
		string.format("Score: <font color=\"#FFD25A\">%d</font>   (best %d)", r.Score, r.Best or r.Score),
		string.format("Round reward: <font color=\"#46E4D7\">+%d Dream Shards</font>", r.Reward),
		string.format("Crystals mined: %d", r.Crystals),
		string.format("Sneezes dodged: %d   |   Hits taken: %d", r.SneezesSurvived, r.Hits),
		string.format("Secrets found this round: %d", r.Discoveries),
		string.format("Peak awakening: %d%%  (reward x%.1f)", r.Peak, r.Multiplier),
		string.format("Survivors: %d / %d", r.Survivors, r.Total),
	}
	if r.CalmBonus then table.insert(lines, "<font color=\"#8CEBAA\">Calm team bonus!</font>") end
	ui.resBody.Text = table.concat(lines, "\n")
	ui.results.Visible = true
	ui.results.Position = UDim2.fromScale(0.5, 1.4)
	TweenService:Create(ui.results, TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.fromScale(0.5, 0.54) }):Play()
	M.Banner(r.Survived and "YOU SURVIVED!" or (r.Participated and "BLOWN AWAY!" or "ROUND OVER!"), r.Survived and COL.mint or COL.red, 2.5)
end

function M.Start()
	gs = Remotes.State()
	build()
	Remotes.Get("Notify").OnClientEvent:Connect(function(text, style, duration)
		if type(text) == "string" then M.Notify(text, style, duration) end
	end)
	Remotes.Get("ChoiceOffer").OnClientEvent:Connect(M.ShowChoice)
	Remotes.Get("Results").OnClientEvent:Connect(function(r)
		if type(r) == "table" then showResults(r) end
	end)
	Remotes.Get("Discovery").OnClientEvent:Connect(function(_, name)
		M.Banner("SECRET FOUND: " .. string.upper(tostring(name)), COL.gold, 3)
	end)
	Remotes.Get("Profile").OnClientEvent:Connect(function(p)
		if type(p) == "table" and type(p.Settings) == "table" then Settings.Apply(p.Settings) end
		if type(p) == "table" and p.Persist == false then
			M.Notify("Test mode: progress is not saved in this session.", "info", 5)
		end
	end)

	-- feedback de recompensa: "+N" voando do contador de shards
	local lastShards = player:GetAttribute("Shards") or 0
	player:GetAttributeChangedSignal("Shards"):Connect(function()
		local now = player:GetAttribute("Shards") or 0
		local diff = now - lastShards
		lastShards = now
		if diff <= 0 then return end
		local f = label({ Position = UDim2.fromOffset(120, 14), Size = UDim2.fromOffset(110, 30), Text = "+" .. diff .. " ◆", TextColor3 = COL.turq, Parent = root })
		TweenService:Create(f, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(150, -20), TextTransparency = 1 }):Play()
		TweenService:Create(f:FindFirstChildOfClass("UIStroke"), TweenInfo.new(1.1), { Transparency = 1 }):Play()
		pop(ui.shards)
		task.delay(1.2, function() f:Destroy() end)
	end)

	local shownAwake = 12
	local lastPhase = nil
	RunService.RenderStepped:Connect(function(dt)
		-- fase / tempo
		local ph = gs:GetAttribute("Phase") or "Starting"
		local ends = gs:GetAttribute("PhaseEndsAt") or 0
		local left = math.max(0, ends - workspace:GetServerTimeNow())
		if (ph == "Day" or ph == "Dusk" or ph == "Night") and gs:GetAttribute("ClockEpoch") then
			-- relógio global contínuo: período + hora; à direita o dia do mundo
			local hour = WorldClock.Hour(gs)
			local per = WorldClock.Period(hour)
			ui.phase.Text = PERIOD_TEXT[per] .. "  " .. WorldClock.Format(hour)
			ui.phase.TextColor3 = PERIOD_COL[per]
			ui.timer.Text = "DIA " .. tostring(gs:GetAttribute("Day") or 1)
			ui.phaseDot.BackgroundColor3 = ph == "Dusk" and COL.orange or PERIOD_COL[per]
		else
			ui.phase.Text = PHASE_TEXT[ph] or ph
			ui.phase.TextColor3 = COL.text
			ui.timer.Text = string.format("%d:%02d", left // 60, math.floor(left % 60))
			ui.phaseDot.BackgroundColor3 = PHASE_COL[ph] or COL.mint
		end
		if ph ~= lastPhase then
			lastPhase = ph
			if ph ~= "Results" then ui.results.Visible = false end
		end
		if ph == "Results" and ui.results.Visible then
			ui.resNext.Text = string.format("Next round in %d...", math.ceil(left))
		end
		-- barra
		local lvl = gs:GetAttribute("Awakening") or 0
		shownAwake += (lvl - shownAwake) * math.min(1, dt * 6)
		ui.fill.Size = UDim2.fromScale(math.clamp(shownAwake / 100, 0.02, 1), 1)
		local c = shownAwake < 35 and COL.mint:Lerp(COL.gold, shownAwake / 35) or (shownAwake < 70 and COL.gold:Lerp(COL.orange, (shownAwake - 35) / 35) or COL.orange:Lerp(COL.red, (shownAwake - 70) / 30))
		ui.fill.BackgroundColor3 = c
		local mood = lvl < 25 and "ASLEEP" or (lvl < 50 and "DROWSY" or (lvl < 75 and "STIRRING" or "WAKING!"))
		ui.awakeText.Text = string.format("AWAKENING %d%%  •  %s", math.floor(shownAwake + 0.5), mood)
		-- jogador
		ui.shards.Text = "◆ " .. tostring(player:GetAttribute("Shards") or 0)
		local cour = player:GetAttribute("Courage") or 3
		ui.courage.Text = cour > 0 and string.rep("♥", cour) .. string.rep("♡", math.max(0, Config.Survival.Courage - cour)) or "BLOWN AWAY"
		ui.secrets.Text = string.format("SECRETS %d/%d", player:GetAttribute("SecretsFound") or 0, #Config.Secrets)
		ui.objective.Text = objectiveOverride or (objectiveProvider and objectiveProvider()) or phaseObjective(ph)
		if ui.objHeader then ui.objHeader.Text = (chapterProvider and chapterProvider()) or "OBJECTIVE" end
		-- evento ativo
		local ev = gs:GetAttribute("ActiveEvent") or ""
		local evp = gs:GetAttribute("EventPhase") or ""
		local pers = gs:GetAttribute("Personality") or "PLAYFUL"
		ui.moodText.Text = pers
		ui.mood.BackgroundColor3 = pers == "GRUMPY" and COL.red or (pers == "SLEEPY" and COL.purple or COL.mint)
		-- alerta pessoal: dentro de um círculo vermelho? fora de abrigo durante a inspiração?
		local ch = player.Character
		local myRoot = ch and ch:FindFirstChild("HumanoidRootPart")
		local ptext, pcol = nil, COL.red
		if myRoot then
			local it = FX.Itch
			if it and os.clock() < it.untilT then
				for _, s in it.spots do
					if Vector3.new(myRoot.Position.X - s.X, 0, myRoot.Position.Z - s.Z).Magnitude <= it.radius then
						ptext = "YOU'RE IN A RED CIRCLE - MOVE!"
						break
					end
				end
			elseif ev == "GiantSneeze" and (evp == "Inhale" or evp == "Itch") then
				local safe = false
				for _, z in CollectionService:GetTagged("Shelter") do
					if z:IsA("BasePart") then
						local p = z.CFrame:PointToObjectSpace(myRoot.Position)
						if math.abs(p.X) <= z.Size.X / 2 and math.abs(p.Y) <= z.Size.Y / 2 + 2 and math.abs(p.Z) <= z.Size.Z / 2 then
							safe = true
							break
						end
					end
				end
				if safe then
					ptext, pcol = "YOU'RE SAFE HERE - STAY!", Color3.fromRGB(40, 170, 120)
				else
					ptext = "NOT SAFE! GET UNDER A SHELTER!"
				end
			end
		end
		ui.personal.Visible = ptext ~= nil
		if ptext then
			ui.personalText.Text = ptext
			ui.personal.BackgroundColor3 = pcol
			ui.personal.BackgroundTransparency = 0.1 + math.abs(math.sin(os.clock() * 6)) * 0.25
		end
		if ev ~= "" and evp == "ItchWarn" then
			local eLeft = math.max(0, (gs:GetAttribute("EventEndsAt") or 0) - workspace:GetServerTimeNow())
			ui.eventBar.Visible = true
			ui.eventText.Text = string.format("ITCHY BACK! LEAVE THE RED CIRCLES  %.1f", eLeft)
		elseif ev ~= "" and evp == "Itch" then
			ui.eventBar.Visible = true
			ui.eventText.Text = "*sniff sniff*  SOMETHING TICKLES ITS NOSE..."
		elseif ev ~= "" and evp == "Inhale" then
			local eLeft = math.max(0, (gs:GetAttribute("EventEndsAt") or 0) - workspace:GetServerTimeNow())
			ui.eventBar.Visible = true
			ui.eventText.Text = string.format("GIANT SNEEZE IN %.1f  -  TAKE COVER!", eLeft)
		elseif ev ~= "" and evp == "Sneeze" then
			ui.eventBar.Visible = true
			ui.eventText.Text = "ACHOOOO!!!"
		else
			ui.eventBar.Visible = false
		end
	end)
end

return M
