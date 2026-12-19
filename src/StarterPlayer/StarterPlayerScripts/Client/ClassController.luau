--!nonstrict
-- ClassController (cliente): tela de seleção de classe com prévia 3D (ViewportFrame + WorldModel) dos 4 Bacons
-- e botão CLASS no HUD. PC/tela larga: 4 cartões lado a lado. Celular: carrossel (‹ ›) com um cartão grande.
-- O cliente só PEDE a classe (SelectClass); o servidor valida, salva e aplica o visual (replicado a todos).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ClassDefs = require(ReplicatedStorage.Shared.ClassDefinitions)
local Settings = require(script.Parent.ClientSettings)
local IS_TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local M = {}
local player = Players.LocalPlayer
local UI
local gui: ScreenGui
local root: Frame
local overlay: Frame?
local spinConn: RBXScriptConnection? = nil
local classBtn: TextButton
local opened = false
local premiumInfo = {} -- [classId] = { Owned, State, PurchaseEnabled, Price } (vem do servidor)

local FONT = Enum.Font.FredokaOne
local COL = { panel = Color3.fromRGB(28, 24, 52), card = Color3.fromRGB(40, 34, 74), text = Color3.fromRGB(255, 252, 240), dark = Color3.fromRGB(25, 15, 45), gold = Color3.fromRGB(255, 210, 90), soft = Color3.fromRGB(200, 195, 225) }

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
	return new("UIStroke", { Thickness = t, Color = c or COL.dark, Transparency = tr or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual })
end
local function label(props)
	props.BackgroundTransparency = 1
	props.Font = props.Font or FONT
	props.TextColor3 = props.TextColor3 or COL.text
	if props.TextSize == nil then props.TextScaled = true end
	local l = new("TextLabel", props)
	if props.Font == FONT then stroke(2, COL.dark).Parent = l end
	return l
end
local function button(props, color: Color3, onClick: () -> ())
	props.BackgroundColor3 = color
	props.Font = FONT
	props.TextColor3 = COL.text
	props.TextScaled = true
	props.AutoButtonColor = true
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

local function currentClass(): string?
	local c = player:GetAttribute("Class")
	return (type(c) == "string" and ClassDefs.Get(c)) and c or nil
end

----------------------------------------------------------------------------- prévia 3D
local spinning: { Model } = {}
local function preview(parent: GuiObject, classId: string): ViewportFrame
	-- fundo com degradê num Frame atrás (UIGradient no próprio ViewportFrame escureceria o modelo)
	local bg = new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 1), Parent = parent }, { corner(10) })
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(86, 74, 150), Color3.fromRGB(30, 24, 58)), Parent = bg })
	local vp = new("ViewportFrame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Ambient = Color3.fromRGB(205, 205, 215), LightColor = Color3.fromRGB(255, 250, 240), LightDirection = Vector3.new(-0.5, -0.8, 0.7), Parent = parent })
	local world = new("WorldModel", { Parent = vp })
	local cam = new("Camera", { FieldOfView = 30, Parent = vp })
	vp.CurrentCamera = cam
	-- rig: pés em ~-3.2, topo do cabelo em ~+2.6 (pivot = HumanoidRootPart)
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 0.5, -12.6), Vector3.new(0, -0.3, 0))
	task.spawn(function()
		local folder = ReplicatedStorage:WaitForChild("ClassPreviews", 30)
		if not folder then return end
		local src = folder:WaitForChild(classId, 15)
		if not src or not vp.Parent then return end
		local m = src:Clone()
		m:PivotTo(CFrame.Angles(0, math.rad(20), 0))
		m.Parent = world
		table.insert(spinning, m)
	end)
	return vp
end

----------------------------------------------------------------------------- cartão
local function card(parent: GuiObject, def, size: UDim2, compact: boolean)
	local f = new("Frame", { BackgroundColor3 = COL.card, BackgroundTransparency = 0.05, Size = size, Parent = parent }, { corner(16), stroke(3, def.Color, 0.15) })
	local pad = 12
	-- área da prévia: em cima (cartão vertical) ou à esquerda (carrossel)
	local pvHolder, info
	if compact then
		pvHolder = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(pad, pad), Size = UDim2.new(0.42, -pad, 1, -pad * 2), Parent = f })
		info = new("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0.42, pad, 0, pad), Size = UDim2.new(0.58, -pad * 2, 1, -pad * 2), Parent = f })
	else
		pvHolder = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(pad, pad), Size = UDim2.new(1, -pad * 2, 0.46, 0), Parent = f })
		info = new("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0, pad, 0.46, pad + 4), Size = UDim2.new(1, -pad * 2, 0.54, -pad * 2 - 4), Parent = f })
	end
	preview(pvHolder, def.Id)
	new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = info })
	label({ Size = UDim2.new(1, 0, 0, compact and 40 or 32), Text = string.upper(def.Name), TextColor3 = def.Color, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1, Parent = info })
	label({ Size = UDim2.new(1, 0, 0, 20), Text = def.Role, TextColor3 = COL.gold, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 2, Parent = info })
	label({ Size = UDim2.new(1, 0, 0, compact and 44 or 52), Font = Enum.Font.GothamMedium, TextSize = compact and 15 or 14, TextScaled = false, TextWrapped = true, Text = def.Desc, TextColor3 = COL.soft, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = 3, Parent = info })
	-- habilidades: chips + aviso honesto de que chegam na próxima fase
	local chips = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, compact and 58 or 62), LayoutOrder = 4, Parent = info })
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Wraps = true, Padding = UDim.new(0, 4), Parent = chips })
	for i, ab in def.Abilities do
		local chip = new("TextLabel", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 26), BackgroundColor3 = i == 3 and Color3.fromRGB(90, 60, 30) or Color3.fromRGB(55, 48, 100), Font = Enum.Font.GothamBold, TextSize = compact and 14 or 12, TextColor3 = COL.text, Text = (i == 3 and "★ " or "") .. ab, Parent = chips }, { corner(8), new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }) })
		local _ = chip
	end
	if not ClassDefs.AbilitiesImplemented then
		label({ Size = UDim2.new(1, 0, 0, 30), Font = Enum.Font.GothamMedium, TextSize = compact and 13 or 12, TextScaled = false, Text = "Abilities unlock in a future update - the look is yours now!", TextColor3 = Color3.fromRGB(170, 165, 200), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, LayoutOrder = 5, Parent = info })
	end
	-- nível independente desta classe
	local classLevels = {}
	local rawLevels = player:GetAttribute("ClassLevels")
	if type(rawLevels) == "string" and rawLevels ~= "" then
		local okL, parsed = pcall(function() return game:GetService("HttpService"):JSONDecode(rawLevels) end)
		if okL and type(parsed) == "table" then classLevels = parsed end
	end
	local clvl = tonumber(classLevels[def.Id]) or 1
	-- selo FREE / PREMIUM + NÍVEL DA CLASSE
	local badge = new("TextLabel", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(124, 24), BackgroundColor3 = def.Premium and Color3.fromRGB(230, 170, 40) or Color3.fromRGB(60, 160, 90), Font = FONT, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), Text = (def.Premium and "★ PREMIUM" or "FREE") .. " • NV " .. clvl, ZIndex = 3, Parent = f }, { corner(8), stroke(2, COL.dark) })
	local _b = badge
	local isCurrent = currentClass() == def.Id
	local isLocked = player:GetAttribute("ClassLocked") == true
	local canTrial = def.Id == "Druid" and not isLocked and player:GetAttribute("DruidTrialUsed") ~= true
	local text, color, action
	if isLocked then
		if isCurrent then
			text, color = "CURRENT CLASS (LOCKED)", Color3.fromRGB(90, 90, 110)
		else
			text, color = "LOCKED FOR THIS MATCH", Color3.fromRGB(70, 66, 85)
		end
	elseif def.Premium then
		local pi = premiumInfo[def.Id]
		if pi and pi.Owned and pi.State ~= "dev" then
			text = (isCurrent and "CONFIRM " or "BECOME ") .. string.upper(def.Name)
			color = def.Color:Lerp(Color3.new(0, 0, 0), 0.25)
			action = function() Remotes.Get("SelectClass"):FireServer(def.Id) end
			canTrial = false
		elseif pi and pi.Owned and pi.State == "dev" then
			text = (isCurrent and "CONFIRM " or "BECOME ") .. string.upper(def.Name) .. " (STUDIO)"
			color = def.Color:Lerp(Color3.new(0, 0, 0), 0.25)
			action = function() Remotes.Get("SelectClass"):FireServer(def.Id) end
		elseif pi and pi.PurchaseEnabled then
			text = "UNLOCK " .. string.upper(def.Name) .. (pi.Price and ("  R$ " .. pi.Price) or "")
			color = Color3.fromRGB(220, 150, 30)
			action = function() Remotes.Get("PremiumBuy"):FireServer(def.Id) end
		else
			text, color = "PREMIUM - COMING SOON", Color3.fromRGB(110, 100, 90)
		end
	else
		text = (isCurrent and "CONFIRM " or "BECOME ") .. string.upper(def.Name)
		color = def.Color:Lerp(Color3.new(0, 0, 0), 0.25)
		action = function() Remotes.Get("SelectClass"):FireServer(def.Id) end
	end
	if canTrial then
		button({ Size = UDim2.new(1, 0, 0, IS_TOUCH and 38 or 32), Text = "🌿 TESTAR GRÁTIS (1 PARTIDA)", LayoutOrder = 6, Parent = info }, Color3.fromRGB(45, 185, 130), function()
			Remotes.Get("SelectClass"):FireServer(def.Id, true)
		end)
		button({ Size = UDim2.new(1, 0, 0, IS_TOUCH and 38 or 32), Text = text, LayoutOrder = 7, Parent = info }, color, function()
			if action then action() end
		end)
	else
		local btn = button({ Size = UDim2.new(1, 0, 0, IS_TOUCH and 52 or 44), Text = text, LayoutOrder = 6, Parent = info }, color, function()
			if action then action() end
		end)
		local _ = btn
	end
	return f
end

----------------------------------------------------------------------------- tela
local StarterGui = game:GetService("StarterGui")
local function setBackpack(on: boolean)
	pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, on) end)
end

function M.Close()
	if overlay then setBackpack(true) end
	if overlay then overlay:Destroy() end
	overlay = nil
	if spinConn then spinConn:Disconnect() end
	spinConn = nil
	spinning = {}
end

function M.Open()
	M.Close()
	opened = true
	-- tamanho virtual (unidades da UI já compensadas pelo UIScale)
	local W, H = root.Size.X.Scale * workspace.CurrentCamera.ViewportSize.X, root.Size.Y.Scale * workspace.CurrentCamera.ViewportSize.Y
	local wide = W >= 1100 and H >= 620
	setBackpack(false)
	local ov = new("Frame", { Name = "ClassSelect", BackgroundColor3 = Color3.fromRGB(10, 6, 24), BackgroundTransparency = 0.3, Size = UDim2.fromScale(1, 1), ZIndex = 10, Parent = root })
	overlay = ov
	label({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 14), Size = UDim2.fromOffset(620, 44), Text = "CHOOSE YOUR CLASS", TextColor3 = COL.gold, Parent = ov })
	local sub = (player:GetAttribute("ClassLocked") == true)
		and "Sua classe já foi escolhida e não pode ser trocada durante a partida."
		or "Escolha sua classe para esta partida (não pode trocar depois)."
	label({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 60), Size = UDim2.fromOffset(700, 20), Font = Enum.Font.GothamBold, TextSize = 15, TextScaled = false, Text = sub, TextColor3 = COL.soft, Parent = ov })
	if RunService:IsStudio() and player:GetAttribute("ClassLocked") == true then
		button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -68, 0, 12), Size = UDim2.fromOffset(180, 38), Text = "🔓 TROCAR (STUDIO)", Parent = ov }, Color3.fromRGB(70, 155, 220), function()
			local conn: RBXScriptConnection? = nil
			conn = player:GetAttributeChangedSignal("ClassLocked"):Connect(function()
				if conn then conn:Disconnect() end
				if overlay and overlay.Parent then M.Open() end
			end)
			Remotes.Get("SelectClass"):FireServer("__StudioUnlock")
		end)
	end
	button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.fromOffset(IS_TOUCH and 60 or 46, IS_TOUCH and 60 or 46), Text = "X", Parent = ov }, Color3.fromRGB(240, 85, 95), function() M.Close() end)
	local list = ClassDefs.List()
	if wide then
		local row = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 92), Size = UDim2.new(1, -40, 1, -110), Parent = ov })
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 14), Parent = row })
		local cw = math.min(280, (W - 40 - 14 * 3) / 4)
		local ch = math.min(520, H - 120)
		for _, def in list do card(row, def, UDim2.fromOffset(cw, ch), false) end
	else
		-- carrossel (celular / telas baixas)
		local idx = 1
		for i, def in list do
			if def.Id == currentClass() then idx = i end
		end
		local holder = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 88), Size = UDim2.new(1, -170, 1, -128), Parent = ov })
		local dots = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.fromOffset(120, 16), Parent = ov })
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8), Parent = dots })
		local function show()
			for _, c in holder:GetChildren() do c:Destroy() end
			spinning = {}
			card(holder, list[idx], UDim2.fromScale(1, 1), true)
			for _, d in dots:GetChildren() do
				if d:IsA("Frame") then d:Destroy() end
			end
			for i, def in list do
				new("Frame", { Size = UDim2.fromOffset(14, 14), BackgroundColor3 = i == idx and def.Color or Color3.fromRGB(90, 85, 120), Parent = dots }, { corner(7) })
			end
		end
		local aw = IS_TOUCH and 64 or 52
		button({ AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.55, 0), Size = UDim2.fromOffset(aw, aw * 1.4), Text = "‹", Parent = ov }, Color3.fromRGB(70, 60, 120), function()
			idx = (idx - 2) % #list + 1
			show()
		end)
		button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.55, 0), Size = UDim2.fromOffset(aw, aw * 1.4), Text = "›", Parent = ov }, Color3.fromRGB(70, 60, 120), function()
			idx = idx % #list + 1
			show()
		end)
		show()
	end
	-- prévias girando devagar (só enquanto a tela está aberta)
	local t = 0
	spinConn = RunService.RenderStepped:Connect(function(dt)
		t += dt
		for _, m in spinning do
			if m.Parent then m:PivotTo(CFrame.Angles(0, math.rad(20) + math.sin(t * 0.6) * 0.6, 0)) end
		end
	end)
	local sc = new("UIScale", { Scale = 0.92, Parent = ov })
	TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

local function refreshButton()
	local id = currentClass()
	local def = id and ClassDefs.Get(id)
	classBtn.Text = def and ("CLASS: " .. string.upper(def.Name)) or "CHOOSE CLASS"
	classBtn.BackgroundColor3 = def and def.Color:Lerp(Color3.new(0, 0, 0), 0.3) or Color3.fromRGB(200, 120, 40)
end

function M.Start(uiController)
	if Config.Mode ~= "Survival" then return end
	UI = uiController
	local pg = player:WaitForChild("PlayerGui")
	gui = new("ScreenGui", { Name = "TMIA_Class", ResetOnSpawn = false, DisplayOrder = 5, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = pg })
	root = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })
	local scale = new("UIScale", { Parent = root })
	local function rescale()
		local vp = workspace.CurrentCamera.ViewportSize
		local s = math.clamp(math.min(vp.X / 1280, vp.Y / 720), IS_TOUCH and 0.72 or 0.55, 1.2)
		scale.Scale = s
		root.Size = UDim2.fromScale(1 / s, 1 / s)
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	-- botão no HUD (esquerda, abaixo do objetivo; some enquanto o "Skip tutorial" estiver visível)
	classBtn = button({ Position = UDim2.fromOffset(10, 230), Size = UDim2.fromOffset(IS_TOUCH and 200 or 180, IS_TOUCH and 50 or 40), Text = "CHOOSE CLASS", Parent = root }, Color3.fromRGB(200, 120, 40), function()
		if overlay then M.Close() else M.Open() end
	end)
	local shopOverlay: Frame? = nil
	local function openShop()
		if shopOverlay then shopOverlay:Destroy() shopOverlay = nil return end
		if overlay then M.Close() end
		local ov = new("Frame", { Name = "PassesShop", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(680, 420), BackgroundColor3 = COL.panel, ZIndex = 12, Parent = root }, { corner(16), stroke(3, COL.gold, 0.1) })
		shopOverlay = ov
		label({ Position = UDim2.fromOffset(20, 12), Size = UDim2.new(1, -90, 0, 34), Text = "★ GAME PASSES & VIP", TextColor3 = COL.gold, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12, Parent = ov })
		button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.fromOffset(42, 42), Text = "X", ZIndex = 12, Parent = ov }, Color3.fromRGB(240, 85, 95), function()
			if shopOverlay then shopOverlay:Destroy() shopOverlay = nil end
		end)
		local listFrame = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 56), Size = UDim2.new(1, -36, 1, -72), ZIndex = 12, Parent = ov })
		new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = listFrame })
		local passes = {
			{ Id = "Druid", Title = "CLASSE DRUIDA", Desc = "Desbloqueia o Druida: cura em área, raízes que prendem inimigos e +poder de purificação.", Color = Color3.fromRGB(60, 215, 190) },
			{ Id = "VIP", Title = "PASSE VIP & +50% XP", Desc = "+50% de XP, 1 Renascimento Heroico GRÁTIS por partida, Respec grátis ilimitado e tag [VIP].", Color = Color3.fromRGB(255, 200, 70) },
			{ Id = "DoubleShards", Title = "2x DREAM SHARDS", Desc = "Receba o dobro de Dream Shards ao sobreviver à noite, derrotar chefes, missões e baús.", Color = Color3.fromRGB(160, 110, 245) },
			{ Id = "MasterHarvester", Title = "MESTRE COLETOR (+2 PODER)", Desc = "+2 de Poder de Coleta em todas as classes (quebra árvores, rochas, ferro e cristais mais rápido).", Color = Color3.fromRGB(110, 205, 95) },
		}
		for idx, pdef in passes do
			local row = new("Frame", { BackgroundColor3 = COL.card, Size = UDim2.new(1, 0, 0, 78), LayoutOrder = idx, ZIndex = 12, Parent = listFrame }, { corner(12), stroke(2, pdef.Color, 0.25) })
			label({ Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -210, 0, 24), Text = pdef.Title, TextColor3 = pdef.Color, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12, Parent = row })
			label({ Position = UDim2.fromOffset(14, 34), Size = UDim2.new(1, -210, 0, 38), Font = Enum.Font.GothamMedium, TextSize = 13, TextScaled = false, TextWrapped = true, Text = pdef.Desc, TextColor3 = COL.soft, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 12, Parent = row })
			local pi = premiumInfo[pdef.Id]
			local owned = (pi and pi.Owned) or player:GetAttribute("Pass_" .. pdef.Id) == true
			local bText, bCol, bAct
			if owned then
				bText = (pi and pi.State == "dev") and "ATIVO (STUDIO)" or "ADQUIRIDO ✓"
				bCol = Color3.fromRGB(70, 155, 95)
			elseif pi and pi.PurchaseEnabled then
				bText = "COMPRAR" .. (pi.Price and (" R$ " .. pi.Price) or "")
				bCol = Color3.fromRGB(220, 150, 30)
				bAct = function() Remotes.Get("PremiumBuy"):FireServer(pdef.Id) end
			else
				bText = "EM BREVE"
				bCol = Color3.fromRGB(95, 90, 110)
				bAct = function() Remotes.Get("PremiumBuy"):FireServer(pdef.Id) end
			end
			button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(175, 46), Text = bText, ZIndex = 12, Parent = row }, bCol, function()
				if bAct then bAct() end
			end)
		end
	end
	local shopBtn = button({ Position = UDim2.fromOffset(10, IS_TOUCH and 286 or 276), Size = UDim2.fromOffset(IS_TOUCH and 200 or 180, IS_TOUCH and 46 or 38), Text = "★ PASSES / VIP", Parent = root }, Color3.fromRGB(220, 160, 35), openShop)
	local cosmeticOverlay: Frame? = nil
	local refreshCosmeticUI: (() -> ())? = nil
	local function openCosmetics()
		if cosmeticOverlay then cosmeticOverlay:Destroy() cosmeticOverlay = nil refreshCosmeticUI = nil return end
		if overlay then M.Close() end
		if shopOverlay then shopOverlay:Destroy() shopOverlay = nil end
		local ov = new("Frame", { Name = "CosmeticsShop", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(740, 460), BackgroundColor3 = COL.panel, ZIndex = 12, Parent = root }, { corner(16), stroke(3, Color3.fromRGB(165, 110, 245), 0.1) })
		cosmeticOverlay = ov
		label({ Position = UDim2.fromOffset(20, 12), Size = UDim2.new(1, -430, 0, 32), Text = "✦ LOJA DE COSMÉTICOS", TextColor3 = Color3.fromRGB(205, 165, 255), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12, Parent = ov })
		local shardsLbl = label({ Position = UDim2.fromOffset(20, 44), Size = UDim2.new(1, -430, 0, 20), Font = Enum.Font.GothamBold, TextSize = 14, TextScaled = false, Text = "", TextColor3 = COL.gold, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12, Parent = ov })
		if RunService:IsStudio() then
			button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -244, 0, 12), Size = UDim2.fromOffset(156, 38), Text = "+2000 ◆ (STUDIO)", ZIndex = 12, Parent = ov }, Color3.fromRGB(58, 175, 125), function()
				Remotes.Get("Cosmetics"):FireServer("StudioGrantShards")
			end)
		end
		button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -62, 0, 12), Size = UDim2.fromOffset(175, 38), Text = "★ PASSES / 2x SHARDS", ZIndex = 12, Parent = ov }, Color3.fromRGB(215, 148, 30), function()
			if cosmeticOverlay then cosmeticOverlay:Destroy() cosmeticOverlay = nil refreshCosmeticUI = nil end
			openShop()
		end)
		button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.fromOffset(42, 42), Text = "X", ZIndex = 12, Parent = ov }, Color3.fromRGB(240, 85, 95), function()
			if cosmeticOverlay then cosmeticOverlay:Destroy() cosmeticOverlay = nil refreshCosmeticUI = nil end
		end)
		local grid = new("ScrollingFrame", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(18, 72),
			Size = UDim2.new(1, -30, 1, -86),
			CanvasSize = UDim2.fromOffset(0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ScrollBarThickness = 6,
			ScrollBarImageColor3 = Color3.fromRGB(185, 145, 255),
			ZIndex = 12,
			Parent = ov,
		})
		new("UIPadding", { PaddingRight = UDim.new(0, 10), Parent = grid })
		new("UIGridLayout", { CellSize = UDim2.new(0.5, -8, 0, 114), CellPadding = UDim2.fromOffset(12, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
		local cards = {}
		local order = Config.CosmeticsOrder or { "AngelicWings", "SolarHaloAura", "FrostPetalAura", "AbyssalWings", "AncestralMantle", "CrystalWisp", "SolarBlade", "StarlightBow", "PureTurret", "MotherStaff" }
		for idx, cid in order do
			local it = Config.Cosmetics and Config.Cosmetics[cid]
			if it then
				local cardFrame = new("Frame", { BackgroundColor3 = COL.card, LayoutOrder = idx, ZIndex = 12, Parent = grid }, { corner(12), stroke(2, it.Color, 0.3) })
				label({ Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -130, 0, 16), Font = Enum.Font.GothamBold, TextSize = 11, TextScaled = false, Text = it.Category, TextColor3 = it.Color, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12, Parent = cardFrame })
				local tag = new("TextLabel", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 6), Size = UDim2.fromOffset(112, 20), BackgroundColor3 = Color3.fromRGB(70, 55, 115), Font = FONT, TextScaled = true, TextColor3 = COL.gold, Text = "◆ " .. tostring(it.Price), ZIndex = 13, Parent = cardFrame }, { corner(6), stroke(1.5, COL.dark) })
				label({ Position = UDim2.fromOffset(12, 25), Size = UDim2.new(1, -24, 0, 22), Text = it.Title, TextColor3 = COL.text, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12, Parent = cardFrame })
				label({ Position = UDim2.fromOffset(12, 48), Size = UDim2.new(1, -24, 0, 32), Font = Enum.Font.GothamMedium, TextSize = 12, TextScaled = false, TextWrapped = true, Text = it.Desc, TextColor3 = COL.soft, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 12, Parent = cardFrame })
				local actBtn = button({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -6), Size = UDim2.new(1, -20, 0, 26), Text = "COMPRAR • ◆ " .. tostring(it.Price), ZIndex = 12, Parent = cardFrame }, Color3.fromRGB(130, 82, 210), function()
					Remotes.Get("Cosmetics"):FireServer(it.Id)
				end)
				cards[it.Id] = { def = it, tag = tag, btn = actBtn }
			end
		end
		refreshCosmeticUI = function()
			if not cosmeticOverlay or not cosmeticOverlay.Parent then return end
			local shards = tonumber(player:GetAttribute("Shards")) or 0
			shardsLbl.Text = string.format("Seus Dream Shards: ◆ %d  •  Compre e equipe visuais permanentes!", shards)
			local owned, equipped = {}, {}
			local rawO = player:GetAttribute("CosmeticsOwned")
			local rawE = player:GetAttribute("CosmeticsEquipped")
			if type(rawO) == "string" and rawO ~= "" then
				local ok, t = pcall(function() return game:GetService("HttpService"):JSONDecode(rawO) end)
				if ok and type(t) == "table" then owned = t end
			end
			if type(rawE) == "string" and rawE ~= "" then
				local ok, t = pcall(function() return game:GetService("HttpService"):JSONDecode(rawE) end)
				if ok and type(t) == "table" then equipped = t end
			end
			for id, c in cards do
				local isOwned = owned[id] == true
				local isEq = equipped[c.def.Slot] == id
				if isEq then
					c.tag.Text = "✓ EQUIPADO"
					c.tag.BackgroundColor3 = Color3.fromRGB(55, 155, 90)
					c.btn.Text = "✓ EQUIPADO (CLIQUE P/ TIRAR)"
					c.btn.BackgroundColor3 = Color3.fromRGB(60, 160, 95)
				elseif isOwned then
					c.tag.Text = "ADQUIRIDO"
					c.tag.BackgroundColor3 = Color3.fromRGB(60, 115, 185)
					c.btn.Text = "EQUIPAR AGORA"
					c.btn.BackgroundColor3 = Color3.fromRGB(70, 135, 215)
				else
					c.tag.Text = "◆ " .. tostring(c.def.Price)
					c.tag.BackgroundColor3 = Color3.fromRGB(70, 55, 115)
					c.btn.Text = "COMPRAR POR ◆ " .. tostring(c.def.Price)
					c.btn.BackgroundColor3 = shards >= c.def.Price and Color3.fromRGB(145, 85, 225) or Color3.fromRGB(85, 80, 105)
				end
			end
		end
		refreshCosmeticUI()
	end
	player:GetAttributeChangedSignal("Shards"):Connect(function() if refreshCosmeticUI then refreshCosmeticUI() end end)
	player:GetAttributeChangedSignal("CosmeticsOwned"):Connect(function() if refreshCosmeticUI then refreshCosmeticUI() end end)
	player:GetAttributeChangedSignal("CosmeticsEquipped"):Connect(function() if refreshCosmeticUI then refreshCosmeticUI() end end)
	local cosmeticBtn = button({ Position = UDim2.fromOffset(10, IS_TOUCH and 338 or 320), Size = UDim2.fromOffset(IS_TOUCH and 200 or 180, IS_TOUCH and 46 or 38), Text = "✦ COSMÉTICOS", Parent = root }, Color3.fromRGB(150, 95, 230), openCosmetics)

	-- Modal de Renascimento Heroico (8 segundos quando o jogador cai em combate)
	local reviveOverlay: Frame? = nil
	local function updateReviveModal()
		if player:GetAttribute("Downed") ~= true or player:GetAttribute("HeldDown") == true then
			if reviveOverlay then reviveOverlay:Destroy() reviveOverlay = nil end
			return
		end
		if not reviveOverlay then
			local rov = new("Frame", {
				Name = "HeroicReviveModal",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(500, 290),
				BackgroundColor3 = Color3.fromRGB(32, 20, 48),
				ZIndex = 25,
				Parent = root,
			}, { corner(16), stroke(3, Color3.fromRGB(255, 195, 70), 0.1) })
			reviveOverlay = rov
			label({
				Position = UDim2.fromOffset(20, 14),
				Size = UDim2.new(1, -40, 0, 34),
				Text = "⚡ VOCÊ CAIU EM COMBATE!",
				TextColor3 = Color3.fromRGB(255, 110, 110),
				ZIndex = 26,
				Parent = rov,
			})
			local timerLbl = label({
				Name = "TimerLabel",
				Position = UDim2.fromOffset(20, 50),
				Size = UDim2.new(1, -40, 0, 24),
				Text = "Tempo para levantar: 8s",
				TextColor3 = COL.gold,
				ZIndex = 26,
				Parent = rov,
			})
			label({
				Position = UDim2.fromOffset(24, 78),
				Size = UDim2.new(1, -48, 0, 38),
				Font = Enum.Font.GothamMedium,
				TextSize = 14,
				TextScaled = false,
				TextWrapped = true,
				Text = "Levante-se no mesmo lugar com 100% de Vida, 5s de Escudo Invulnerável e atordoe os inimigos ao redor!",
				TextColor3 = COL.soft,
				ZIndex = 26,
				Parent = rov,
			})
			local mainBtn = button({
				Name = "MainReviveBtn",
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 126),
				Size = UDim2.new(1, -40, 0, 50),
				Text = "⚡ LEVANTAR AGORA",
				ZIndex = 26,
				Parent = rov,
			}, Color3.fromRGB(55, 175, 105), function()
				Remotes.Get("Revive"):FireServer("Revive")
			end)
			local vipBtn = button({
				Name = "VipUpsellBtn",
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 184),
				Size = UDim2.new(1, -40, 0, 42),
				Text = "★ DESBLOQUEAR PASSE VIP (1 REVIVE GRÁTIS POR PARTIDA)",
				ZIndex = 26,
				Parent = rov,
			}, Color3.fromRGB(220, 155, 35), function()
				Remotes.Get("PremiumBuy"):FireServer("VIP")
			end)
			button({
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -12),
				Size = UDim2.fromOffset(240, 32),
				Text = "Voltar para a Vila (Desistir)",
				ZIndex = 26,
				Parent = rov,
			}, Color3.fromRGB(90, 75, 105), function()
				Remotes.Get("Revive"):FireServer("GiveUp")
			end)
			task.spawn(function()
				while reviveOverlay == rov and rov.Parent and player:GetAttribute("Downed") == true do
					local untilT = tonumber(player:GetAttribute("DownedUntil")) or 0
					local rem = math.max(0, math.ceil(untilT - workspace:GetServerTimeNow()))
					timerLbl.Text = string.format("⏳ Tempo para levantar: %ds", rem)
					local vipFree = player:GetAttribute("VipReviveAvailable") == true
					local shards = tonumber(player:GetAttribute("Shards")) or 0
					if vipFree then
						mainBtn.Text = "★ LEVANTAR AGORA — GRÁTIS (BÔNUS VIP 1/1)"
						mainBtn.BackgroundColor3 = Color3.fromRGB(50, 185, 110)
					else
						mainBtn.Text = string.format("⚡ LEVANTAR AGORA • ◆ 45 Shards (Você tem ◆ %d)", shards)
						mainBtn.BackgroundColor3 = shards >= 45 and Color3.fromRGB(135, 85, 225) or Color3.fromRGB(95, 85, 115)
					end
					vipBtn.Visible = player:GetAttribute("Pass_VIP") ~= true
					task.wait(0.2)
				end
			end)
		end
	end
	player:GetAttributeChangedSignal("Downed"):Connect(updateReviveModal)
	player:GetAttributeChangedSignal("HeldDown"):Connect(updateReviveModal)
	player:GetAttributeChangedSignal("VipReviveAvailable"):Connect(updateReviveModal)
	updateReviveModal()
	refreshButton()
	Remotes.Get("Premium").OnClientEvent:Connect(function(info)
		if type(info) ~= "table" then return end
		premiumInfo = info
		if overlay then M.Open() end -- redesenha com o estado novo (desbloqueado / preço)
		if shopOverlay then shopOverlay:Destroy() shopOverlay = nil openShop() end
	end)
	Remotes.Get("Premium"):FireServer()
	player:GetAttributeChangedSignal("ClassLocked"):Connect(function()
		refreshButton()
		if overlay and player:GetAttribute("ClassLocked") == true and currentClass() then
			M.Close()
		end
	end)
	player:GetAttributeChangedSignal("Class"):Connect(function()
		refreshButton()
		if overlay and currentClass() then
			M.Close()
			local def = ClassDefs.Get(currentClass())
			if def and UI then UI.Banner(string.upper(def.Name) .. "!", def.Color, 2.5) end
		end
	end)
	task.spawn(function()
		while gui.Parent do
			local hud = pg:FindFirstChild("TMIA_HUD")
			local skipVisible = false
			if hud then
				for _, d in hud:GetDescendants() do
					if d:IsA("TextButton") and d.Text == "SKIP TUTORIAL" then skipVisible = d.Visible end
				end
			end
			classBtn.Visible = not skipVisible
			shopBtn.Visible = not skipVisible
			cosmeticBtn.Visible = not skipVisible
			task.wait(0.5)
		end
	end)
	-- abre sozinho quando o tutorial termina (ou após 90 s) se ainda não há classe
	Remotes.Get("Tutorial").OnClientEvent:Connect(function(step)
		if (step == "Free" or step == "Welcome") and not currentClass() and not opened and player:GetAttribute("InCutscene") ~= true then
			task.delay(1.5, function()
				if not currentClass() and not overlay and player:GetAttribute("InCutscene") ~= true then M.Open() end
			end)
		end
	end)
	task.delay(90, function()
		if not currentClass() and not opened and player:GetAttribute("InCutscene") ~= true then M.Open() end
	end)
end

return M
