--!nonstrict
-- SurvivalController (cliente): HUD de recursos, painel de CRAFT, menu e modo de CONSTRUÇÃO (pré-visualização
-- verde/vermelha, grade, rotação, desmontar), objetivo dinâmico, efeitos de coleta e iluminação dia/noite.
-- O cliente nunca decide nada: só envia pedidos (Craft / Build / Deconstruct). Regras = BuildDefinitions.Validate.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Items = require(ReplicatedStorage.Shared.ItemDefinitions)
local Recipes = require(ReplicatedStorage.Shared.RecipeDefinitions)
local Builds = require(ReplicatedStorage.Shared.BuildDefinitions)
local Islands = require(ReplicatedStorage.Shared.IslandDefinitions)
local Settings = require(script.Parent.ClientSettings)
local FX = require(script.Parent.FXController)
local IS_TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local M = {}
local player = Players.LocalPlayer
local gs: Folder
local UI
local ui: { [string]: any } = {}
local plate: BasePart? = nil
-- StreamingEnabled: a placa pode sair/voltar do streaming (instância nova); sempre revalidar antes de usar
local function ensurePlate()
	if plate and plate.Parent then return end
	local w = workspace:FindFirstChild("World")
	local s = w and w:FindFirstChild("Survival")
	local p = s and s:FindFirstChild("FortressPlate")
	plate = (p and p:IsA("BasePart")) and p or nil
end
local fortress: Folder? = nil
local st = { mode = nil :: string?, typeId = nil :: string?, rot = 0, ghost = nil :: Model?, hl = nil :: Highlight?, valid = false, center = nil :: Vector3?, touchPt = nil :: Vector2?, hover = nil :: Model?, why = "" }

local FONT = Enum.Font.FredokaOne
local COL = {
	panel = Color3.fromRGB(28, 24, 52), text = Color3.fromRGB(255, 252, 240), dark = Color3.fromRGB(25, 15, 45),
	turq = Color3.fromRGB(70, 228, 215), mint = Color3.fromRGB(140, 235, 170), orange = Color3.fromRGB(255, 165, 60),
	red = Color3.fromRGB(240, 85, 95), purple = Color3.fromRGB(150, 110, 230), gold = Color3.fromRGB(255, 210, 90),
	green = Color3.fromRGB(60, 170, 100), wood = Color3.fromRGB(150, 100, 60),
}

----------------------------------------------------------------------------- helpers de UI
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
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.Font = props.Font or FONT
	props.TextColor3 = props.TextColor3 or COL.text
	if props.TextSize == nil then props.TextScaled = true end
	local l = new("TextLabel", props)
	stroke(2, COL.dark).Parent = l
	return l
end
local function panel(props)
	props.BackgroundColor3 = props.BackgroundColor3 or COL.panel
	props.BackgroundTransparency = props.BackgroundTransparency or 0.12
	local f = new("Frame", props)
	corner(14).Parent = f
	stroke(2, Color3.new(1, 1, 1), 0.75).Parent = f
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
	stroke(3, COL.dark).Parent = b
	new("UIPadding", { PaddingTop = UDim.new(0.16, 0), PaddingBottom = UDim.new(0.16, 0), PaddingLeft = UDim.new(0.06, 0), PaddingRight = UDim.new(0.06, 0), Parent = b })
	b.Activated:Connect(function()
		Settings.Play("click", 1, 0.5)
		onClick()
	end)
	return b
end
local function pop(gui: GuiObject)
	local sc = gui:FindFirstChildOfClass("UIScale") or new("UIScale", { Parent = gui })
	sc.Scale = 0.7
	TweenService:Create(sc, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end
local function hex(c: Color3): string
	return string.format("#%02X%02X%02X", math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255))
end
local function key(k: string): string
	return IS_TOUCH and "" or (" [" .. k .. "]")
end

local function inv(id: string): number
	return player:GetAttribute(Items.Attr(id)) or 0
end
local function built(id: string): number
	return gs:GetAttribute("Built_" .. id) or 0
end

-- "6 Wood  4 Stone" colorido (vermelho = falta)
local function costText(cost: { [string]: number }): string
	local parts = {}
	local ids = {}
	for id in cost do table.insert(ids, id) end
	table.sort(ids, function(a, b) return (Items.Get(a) and Items.Get(a).Order or 99) < (Items.Get(b) and Items.Get(b).Order or 99) end)
	for _, id in ids do
		local need, have = cost[id], inv(id)
		local item = Items.Get(id)
		local c = have >= need and COL.mint or COL.red
		table.insert(parts, string.format('<font color="%s">%d/%d %s</font>', hex(c), math.min(have, need), need, item and item.Name or id))
	end
	return table.concat(parts, "   ")
end
local function affordable(cost: { [string]: number }): boolean
	for id, n in cost do
		if inv(id) < n then return false end
	end
	return true
end
-- Diretriz 8.0: "Missing: 3 Wood, 2 Fiber (team stash has Wood)"
local function missingText(cost: { [string]: number }): string
	local miss, inStash = {}, {}
	for id, n in cost do
		local lack = n - inv(id)
		if lack > 0 then
			local item = Items.Get(id)
			table.insert(miss, lack .. " " .. (item and item.Name or id))
			if (gs:GetAttribute("TeamStash_" .. id) or 0) >= lack then table.insert(inStash, item and item.Name or id) end
		end
	end
	if #miss == 0 then return "" end
	return "Missing: " .. table.concat(miss, ", ") .. (#inStash > 0 and (" (team stash has " .. table.concat(inStash, ", ") .. ")") or "")
end

----------------------------------------------------------------------------- painéis
local refreshCraft, refreshBuild

local function closePanels()
	if ui.craft then ui.craft.Visible = false end
	if ui.build then ui.build.Visible = false end
end

local function togglePanel(name: string)
	local p = ui[name]
	if not p then return end
	local open = not p.Visible
	closePanels()
	if open then
		M.CancelMode()
		p.Visible = true
		pop(p)
		if name == "craft" then refreshCraft() else refreshBuild() end
	end
end

local function buildGui()
	local pg = player:WaitForChild("PlayerGui")
	local sg = new("ScreenGui", { Name = "TMIA_Survival", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 2, Parent = pg })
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
	ui.root = root

	-- recursos (ao lado do painel de shards/coragem)
	-- 7 recursos em 2 linhas (4 + 3) para não invadir o painel de fase
	local res = panel({ Position = UDim2.fromOffset(210, 8), Size = UDim2.fromOffset(276, 70), Parent = root })
	-- telas estreitas (celular): a faixa de recursos colidiria com o painel de fase no topo; vai para a coluna esquerda
	local function placeRes()
		local W = root.Size.X.Scale * workspace.CurrentCamera.ViewportSize.X
		res.Position = W < 1250 and UDim2.fromOffset(10, 288) or UDim2.fromOffset(210, 8)
		res.Size = UDim2.fromOffset(276, 70)
	end
	placeRes()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(placeRes)
	new("UIGridLayout", { CellSize = UDim2.fromOffset(62, 28), CellPadding = UDim2.fromOffset(4, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = res })
	new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingTop = UDim.new(0, 5), Parent = res })
	ui.res = {}
	for _, it in Items.Resources() do
		local cell = new("Frame", { BackgroundTransparency = 1, LayoutOrder = it.Order, Parent = res })
		local crystalish = it.Id == "Crystal" or it.Id == "CorruptedCrystal" or it.Id == "PureCrystal"
		new("Frame", { BackgroundColor3 = it.Color, Position = UDim2.fromOffset(2, 7), Size = UDim2.fromOffset(14, 14), Rotation = crystalish and 45 or 0, Parent = cell }, { corner(it.Id == "Fiber" and 7 or 3), stroke(2, COL.dark) })
		ui.res[it.Id] = label({ Position = UDim2.fromOffset(20, 2), Size = UDim2.fromOffset(42, 24), TextXAlignment = Enum.TextXAlignment.Left, Text = "0", Parent = cell })
		cell:SetAttribute("Tip", it.Name .. ": " .. (it.Desc or ""))
	end

	-- botões CONSTRUIR / FABRICAR (topo direito, ao lado de OPTIONS; longe do joystick e do pulo)
	local bw, bh = IS_TOUCH and 112 or 104, IS_TOUCH and 56 or 40
	ui.buildBtn = button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -(IS_TOUCH and 146 or 126) - bw - 8, 0, 6), Size = UDim2.fromOffset(bw, bh), Text = "BUILD" .. key("B"), Parent = root }, COL.wood, function() togglePanel("build") end)
	ui.craftBtn = button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -(IS_TOUCH and 146 or 126), 0, 6), Size = UDim2.fromOffset(bw, bh), Text = "CRAFT" .. key("C"), Parent = root }, COL.green, function() togglePanel("craft") end)

	-- painel de fabricação
	local list = Recipes.List()
	local craft = panel({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(520, 70 + #list * 84), Visible = false, ZIndex = 4, Parent = root })
	label({ Position = UDim2.fromOffset(18, 10), Size = UDim2.new(1, -90, 0, 34), Text = "CRAFTING", TextColor3 = COL.gold, TextXAlignment = Enum.TextXAlignment.Left, Parent = craft })
	button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 8), Size = UDim2.fromOffset(IS_TOUCH and 56 or 42, IS_TOUCH and 56 or 42), Text = "X", Parent = craft }, COL.red, function() craft.Visible = false end)
	ui.craftRows = {}
	for i, r in list do
		local item = Items.Get(r.Result)
		local row = new("Frame", { BackgroundColor3 = Color3.fromRGB(45, 38, 80), BackgroundTransparency = 0.2, Position = UDim2.fromOffset(14, 58 + (i - 1) * 84), Size = UDim2.new(1, -28, 0, 76), Parent = craft }, { corner(10) })
		label({ Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -150, 0, 28), Text = (r.Effect == "BeaconShield" and "Beacon Shield Charge") or (item and item.Name) or r.Id, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
		local cost = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 36), Size = UDim2.new(1, -150, 0, 34), Font = Enum.Font.GothamBold, TextSize = 15, RichText = true, TextWrapped = true, TextColor3 = COL.text, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "", Parent = row })
		local btn = button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(124, IS_TOUCH and 58 or 50), Text = "CRAFT", Parent = row }, COL.green, function()
			Remotes.Get("Craft"):FireServer(r.Id)
		end)
		ui.craftRows[r.Id] = { cost = cost, btn = btn, recipe = r, item = item }
	end
	ui.craft = craft

	-- painel de construção
	local blist = Builds.List()
	local cols = 3
	local rows = math.ceil(#blist / cols)
	local build = panel({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(cols * 168 + 28, 120 + rows * 132), Visible = false, ZIndex = 4, Parent = root })
	label({ Position = UDim2.fromOffset(18, 10), Size = UDim2.new(1, -90, 0, 34), Text = "BUILD YOUR FORTRESS", TextColor3 = COL.gold, TextXAlignment = Enum.TextXAlignment.Left, Parent = build })
	button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 8), Size = UDim2.fromOffset(IS_TOUCH and 56 or 42, IS_TOUCH and 56 or 42), Text = "X", Parent = build }, COL.red, function() build.Visible = false end)
	ui.buildCards = {}
	for i, def in blist do
		local cx, cy = (i - 1) % cols, (i - 1) // cols
		local card = new("TextButton", { Text = "", AutoButtonColor = true, BackgroundColor3 = Color3.fromRGB(45, 38, 80), BackgroundTransparency = 0.15, Position = UDim2.fromOffset(14 + cx * 168, 56 + cy * 132), Size = UDim2.fromOffset(160, 124), Parent = build }, { corner(10), stroke(2, Color3.new(1, 1, 1), 0.8) })
		label({ Position = UDim2.fromOffset(8, 6), Size = UDim2.new(1, -16, 0, 26), Text = def.Name, Parent = card })
		local cost = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(8, 36), Size = UDim2.new(1, -16, 0, 52), Font = Enum.Font.GothamBold, TextSize = 14, RichText = true, TextWrapped = true, TextColor3 = COL.text, Text = "", Parent = card })
		local count = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(8, 94), Size = UDim2.new(1, -16, 0, 22), Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = COL.gold, Text = "", Parent = card })
		card.Activated:Connect(function()
			Settings.Play("click", 1, 0.5)
			M.StartPlace(def.Id)
		end)
		ui.buildCards[def.Id] = { cost = cost, count = count, def = def, card = card }
	end
	button({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.fromOffset(240, IS_TOUCH and 54 or 44), Text = "REMOVE MODE", Parent = build }, COL.red, function()
		M.StartRemove()
	end)
	ui.build = build

	-- barra do modo construção (topo central, abaixo do painel de fase; funciona com toque e mouse)
	local bar = panel({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 150), Size = UDim2.fromOffset(470, 104), Visible = false, Parent = root })
	ui.modeText = label({ Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 26), Text = "", Parent = bar })
	local bh2 = IS_TOUCH and 56 or 48
	ui.placeBtn = button({ Position = UDim2.fromOffset(12, 40), Size = UDim2.fromOffset(170, bh2), Text = "PLACE", Parent = bar }, COL.green, function() M.Confirm() end)
	ui.rotBtn = button({ Position = UDim2.fromOffset(190, 40), Size = UDim2.fromOffset(130, bh2), Text = "ROTATE" .. key("R"), Parent = bar }, COL.purple, function() M.Rotate() end)
	button({ Position = UDim2.fromOffset(328, 40), Size = UDim2.fromOffset(130, bh2), Text = "DONE" .. key("X"), Parent = bar }, COL.red, function() M.CancelMode() end)
	ui.modeBar = bar
end

refreshCraft = function()
	if not ui.craftRows then return end
	for _, row in ui.craftRows do
		local r = row.recipe
		local owned = r.Unique and inv(r.Result) > 0
		local txt = costText(r.Cost)
		local st = r.Station == "VitalBeacon" and "Vital Beacon" or r.Station
		local extra = {}
		if st then table.insert(extra, "Needs: " .. st .. " nearby") end
		if r.Desc then table.insert(extra, r.Desc) end
		if #extra > 0 then
			txt ..= string.format('\n<font color="%s">%s</font>', hex(COL.gold), table.concat(extra, "  •  "))
		end
		row.cost.Text = txt
		if owned then
			row.btn.Text = "OWNED"
			row.btn.BackgroundColor3 = Color3.fromRGB(90, 90, 110)
		else
			row.btn.Text = "CRAFT"
			row.btn.BackgroundColor3 = affordable(r.Cost) and COL.green or Color3.fromRGB(110, 80, 90)
		end
	end
end

refreshBuild = function()
	if not ui.buildCards then return end
	for id, c in ui.buildCards do
		c.cost.Text = costText(c.def.Cost)
		c.count.Text = string.format("%d / %d built", built(id), c.def.Max)
		c.card.BackgroundColor3 = affordable(c.def.Cost) and Color3.fromRGB(45, 70, 70) or Color3.fromRGB(45, 38, 80)
	end
end

----------------------------------------------------------------------------- modo construção
local function clearGhost()
	if st.ghost then st.ghost:Destroy() end
	st.ghost = nil
	if st.hl then st.hl:Destroy() end
	st.hl = nil
	st.hover = nil
end

local function makeHighlight(adornee: Instance): Highlight
	local h = Instance.new("Highlight")
	h.Adornee = adornee
	h.FillTransparency = 0.45
	h.OutlineTransparency = 0.1
	h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	h.Parent = workspace.CurrentCamera
	return h
end

function M.CancelMode()
	st.mode = nil
	st.typeId = nil
	clearGhost()
	if ui.modeBar then ui.modeBar.Visible = false end
end

function M.StartPlace(typeId: string)
	ensurePlate()
	if not plate or not fortress then
		UI.Notify("The fortress area is not available.", "warn", 2)
		return
	end
	closePanels()
	clearGhost()
	st.mode = "place"
	st.typeId = typeId
	local g = Builds.Make(typeId)
	for _, d in g:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
			if d.Transparency < 1 then d.Transparency = 0.35 end
		elseif d:IsA("Light") or d:IsA("Fire") then
			d.Enabled = false
		end
	end
	g.Parent = workspace.CurrentCamera
	st.ghost = g
	st.hl = makeHighlight(g)
	ui.modeBar.Visible = true
	ui.placeBtn.Text = "PLACE"
	ui.rotBtn.Visible = true
end

function M.StartRemove()
	closePanels()
	clearGhost()
	st.mode = "remove"
	st.hl = makeHighlight(workspace.CurrentCamera)
	st.hl.Adornee = nil
	st.hl.FillColor = COL.red
	st.hl.OutlineColor = COL.red
	ui.modeBar.Visible = true
	ui.placeBtn.Text = "REMOVE"
	ui.rotBtn.Visible = false
end

function M.Rotate()
	if st.mode == "place" then
		st.rot = (st.rot + 1) % 4
		Settings.Play("click", 1.3, 0.4)
	end
end

function M.Confirm()
	if st.mode == "place" then
		if st.valid and st.center then
			Remotes.Get("Build"):FireServer(st.typeId, st.center, st.rot)
		else
			UI.Notify(st.why ~= "" and st.why or "Can't build there", "warn", 1.5)
		end
	elseif st.mode == "remove" then
		if st.hover and st.hover.Parent then
			Remotes.Get("Deconstruct"):FireServer(st.hover)
		end
	end
end

local function aimRay(): Ray
	local cam = workspace.CurrentCamera
	if IS_TOUCH then
		if st.touchPt then return cam:ScreenPointToRay(st.touchPt.X, st.touchPt.Y) end
		return cam:ViewportPointToRay(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
	end
	local m = UserInputService:GetMouseLocation()
	return cam:ViewportPointToRay(m.X, m.Y)
end

local function castBuild(): RaycastResult?
	local ray = aimRay()
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { plate, fortress }
	return workspace:Raycast(ray.Origin, ray.Direction * 250, rp)
end

local WALL_H = Builds.Builds.WoodWall.Size.Y

local function updatePlace()
	local def = Builds.Get(st.typeId)
	local ghost = st.ghost
	ensurePlate()
	if not def or not ghost or not plate or not fortress then return end
	local size = Builds.RotatedSize(def.Size, st.rot)
	local hit = castBuild()
	if not hit then
		ghost:PivotTo(CFrame.new(0, -500, 0))
		st.valid, st.center, st.why = false, nil, "Aim at the fortress plate"
		ui.modeText.Text = def.Name .. "  -  aim at the stone plate"
		return
	end
	local n = hit.Normal
	local piece = Builds.PieceOf(hit.Instance, fortress)
	local center
	if n.Y > 0.7 then
		local baseY = hit.Position.Y
		-- telhado: mirando o chão/placa, sobe para o topo das paredes
		if st.typeId == "WoodRoof" and (not piece or piece:GetAttribute("TypeId") == "WoodFloor") then baseY += WALL_H end
		center = Vector3.new(hit.Position.X, baseY + size.Y / 2, hit.Position.Z)
	else
		local flat = Vector3.new(n.X, 0, n.Z)
		flat = flat.Magnitude > 0 and flat.Unit or Vector3.xAxis
		local half = math.abs(flat.X) > 0.5 and size.X / 2 or size.Z / 2
		local bottom = hit.Position.Y - size.Y / 2
		if piece and piece.PrimaryPart then bottom = piece.PrimaryPart.Position.Y - piece.PrimaryPart.Size.Y / 2 end
		center = Vector3.new(hit.Position.X, bottom + size.Y / 2, hit.Position.Z) + flat * half
	end
	center = Builds.Snap(center, plate, Config.Build.Grid)
	local ex = { ghost, workspace.CurrentCamera }
	if player.Character then table.insert(ex, player.Character) end
	local fx = workspace:FindFirstChild("ClientFX")
	if fx then table.insert(ex, fx) end
	for _, p in Players:GetPlayers() do
		if p.Character then table.insert(ex, p.Character) end
	end
	local ok, why, cf = Builds.Validate(st.typeId, center, st.rot, plate, fortress, Config.Build.MaxHeight, ex)
	cf = cf or CFrame.new(center)
	if ok and not affordable(def.Cost) then ok, why = false, missingText(def.Cost) end
	local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if ok and r and (r.Position - center).Magnitude > Config.Build.Range then ok, why = false, "Too far away" end
	if ok and built(st.typeId) >= def.Max then ok, why = false, "Limit reached" end
	ghost:PivotTo(cf)
	st.valid, st.center, st.why = ok, center, why or ""
	st.hl.FillColor = ok and Color3.fromRGB(80, 255, 120) or Color3.fromRGB(255, 70, 70)
	st.hl.OutlineColor = st.hl.FillColor
	ui.modeText.Text = def.Name .. "  -  " .. (ok and (IS_TOUCH and "tap PLACE" or "click to place") or (why or "can't build here"))
end

local function updateRemove()
	local hit = fortress and castBuild()
	local piece = hit and Builds.PieceOf(hit.Instance, fortress)
	st.hover = piece
	st.hl.Adornee = piece
	if piece then
		local def = Builds.Get(piece:GetAttribute("TypeId"))
		local mine = piece:GetAttribute("Owner") == player.UserId
		ui.modeText.Text = (def and def.Name or "Piece") .. (mine and ("  -  " .. (IS_TOUCH and "tap REMOVE" or "click to remove")) or "  -  built by someone else")
	else
		ui.modeText.Text = "REMOVE: aim at one of your pieces"
	end
end

----------------------------------------------------------------------------- objetivo (cadeia de progressão)
local CS = game:GetService("CollectionService")
local objTarget: Vector3? = nil
local returnedToBeacon = false
local function beaconPos(): Vector3?
	local b = CS:GetTagged("VitalBeacon")[1]
	return b and b.PrimaryPart and b.PrimaryPart.Position or nil
end
local function nearestTagged(tag: string, filter): Vector3?
	local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not r then return nil end
	local best, bd = nil, math.huge
	for _, m in CS:GetTagged(tag) do
		local p = m:IsA("Model") and m.PrimaryPart and m.PrimaryPart.Position or (m:IsA("BasePart") and m.Position)
		if p and (not filter or filter(m)) then
			local d = (p - r.Position).Magnitude
			if d < bd then best, bd = p, d end
		end
	end
	return best
end
local function riftPos(): Vector3?
	for _, e in CS:GetTagged("DungeonEntrance") do
		if e:GetAttribute("DungeonId") == "InfectedRoots" and e.PrimaryPart then return e.PrimaryPart.Position end
	end
	return nil
end

-- cadeia de progressão (Diretiva 6.0): texto + alvo do marcador no mundo
local function objective(): string?
	objTarget = nil
	local ph = gs:GetAttribute("Phase")
	local inDungeon = (player:GetAttribute("InDungeon") or "") ~= ""
	if inDungeon then
		if gs:GetAttribute("Campaign_ForestCore") and (gs:GetAttribute("BossName") or "") == "" then
			return "Victory! Take the ROOT PORTAL at the end of the cave back to your fortress."
		end
		return "INFECTED ROOTS: clear the rooms, purify the 3 valves and defeat the SPORE MATRIARCH. Weak point = double damage!"
	end
	if ph == "Night" then
		return "NIGHT! The giant is restless and parasites roam. Stay by your shelter and campfire."
	elseif ph == "Dusk" then
		objTarget = beaconPos()
		return "The sun is setting! Head back to your shelter by the glowing Vital Beacon."
	end
	local class = player:GetAttribute("Class")
	if class == nil or class == "" then
		return "Choose your class with the CLASS button (left side)."
	end
	if inv("StoneAxe") == 0 then
		return string.format("Gather Wood %d/6, Stone %d/4, Fiber %d/3 from trees, rocks and bushes. Then CRAFT a Stone Axe%s.", math.min(inv("Wood"), 6), math.min(inv("Stone"), 4), math.min(inv("Fiber"), 3), key("C"))
	end
	if built("Workbench") == 0 then
		objTarget = beaconPos()
		return "Go to the glowing VITAL BEACON south of the village and BUILD a Workbench" .. key("B") .. " (12 Wood, 4 Stone)."
	end
	if inv("StonePickaxe") == 0 then
		return "Craft a Stone Pickaxe next to the Workbench" .. key("C") .. "."
	end
	if built("WoodFloor") < 2 or built("WoodWall") < 4 or built("WoodRoof") < 1 then
		objTarget = beaconPos()
		return string.format("Build a small shelter on the stone plate: Floors %d/2, Walls %d/4, Roof %d/1.", math.min(built("WoodFloor"), 2), math.min(built("WoodWall"), 4), math.min(built("WoodRoof"), 1))
	end
	local shield = gs:GetAttribute("BeaconShield") or 0
	if shield <= 0 and inv("Crystal") < 8 then
		objTarget = nearestTagged("CrystalDeposit", function(m) return not m:GetAttribute("Depleted") end)
		return string.format("Find CRYSTALS (glowing deposits): %d/8. Crystal is the energy of the fortress.", inv("Crystal"))
	end
	if shield <= 0 then
		objTarget = beaconPos()
		return "Use crystals: stand by the Vital Beacon and CRAFT a Beacon Shield Charge (8 Crystal)" .. key("C") .. "."
	end
	if built("Purifier") == 0 then
		objTarget = beaconPos()
		return "Build a BASIC PURIFIER" .. key("B") .. " (12 Crystal, 6 Stone, 4 Fiber). It slowly lowers the Corruption."
	end
	-- Diretriz 8.0: CAPÍTULO 2 = INFECTED FOREST (leste). Marcos da EQUIPE (Obj_*) persistem com o mundo.
	if not (player:GetAttribute("VisitedForest") or gs:GetAttribute("Obj_ForestVisited") or (gs:GetAttribute("Purify_Forest") or 0) > 0) then
		objTarget = Vector3.new(400, 16, 0)
		return "CHAPTER 2: travel EAST to the INFECTED FOREST - the first island the Corruption took."
	end
	if not ((player:GetAttribute("NestsDestroyed") or 0) > 0 or gs:GetAttribute("Obj_FirstNest") or (gs:GetAttribute("PurifyShrines_Forest") or 0) > 0) then
		objTarget = nearestTagged("CorruptionNest", function(m) return m:GetAttribute("Active") ~= false and m:GetAttribute("Island") == "Forest" end)
		return "Destroy a CORRUPTION NEST in the forest (attack it with your weapon). Each nest feeds the Corruption."
	end
	local forestShrines = gs:GetAttribute("PurifyShrines_Forest") or 0
	if forestShrines < 3 then
		objTarget = nearestTagged("PurifyShrine", function(m) return m:GetAttribute("Island") == "Forest" and not m:GetAttribute("Active") end)
		return string.format("PURIFY THE FOREST (%d%%): activate the PURIFICATION SHRINES %d/3. Destroy the nest beside each shrine, then hold E with 4 Crystal.", gs:GetAttribute("Purify_Forest") or 0, forestShrines)
	end
	if not gs:GetAttribute("Campaign_ForestCore") then
		objTarget = riftPos()
		if not (player:GetAttribute("DungeonVisited") or gs:GetAttribute("Obj_RootsFound")) then
			return "Find the HOLLOW ROOT (giant purple tree) in the heart of the forest and enter INFECTED ROOTS."
		end
		return "Return to INFECTED ROOTS and defeat the SPORE MATRIARCH to recover the first Vital Core."
	end
	local bp = beaconPos()
	local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if bp and r and (bp - r.Position).Magnitude < 30 then returnedToBeacon = true end
	if not returnedToBeacon then
		objTarget = bp
		return "The Forest Vital Core is free! Return to the VITAL BEACON - the giant feels stronger."
	end
	if built("GreaterPurifier") == 0 then
		objTarget = bp
		return "Improve the fortress: build a GREATER PURIFIER (unlocked by the Vital Core)."
	end
	-- próximas ilhas NA ORDEM da campanha (Highlands -> Ruins -> Scar); só recomenda o que está liberado e existe
	for _, id in { "Highlands", "Ruins", "Scar" } do
		local n = gs:GetAttribute("PurifyShrines_" .. id) or 0
		if n < 3 then
			local isl = Islands.Get(id)
			if not gs:GetAttribute("Unlocked_" .. id) then
				return (isl and isl.LockedText or "Finish the previous island") .. "."
			end
			objTarget = nearestTagged("PurifyShrine", function(m) return m:GetAttribute("Island") == id and not m:GetAttribute("Active") end)
			return string.format("CHAPTER %d: HEAL %s (%d%%) - destroy its nests and activate the Purification Shrines %d/3 (%d Crystal each).", isl.Chapter, isl.Name, gs:GetAttribute("Purify_" .. id) or 0, n, isl.ShrineCost.Crystal or 0)
		end
	end
	return "Every reachable sector is purified! The Scar's origin and the giant's heart are sealed - the final chapter arrives in a future update."
end

-- Diretiva 7.0: capítulo atual (título do painel de objetivo)
local function chapter(): string
	if (player:GetAttribute("InDungeon") or "") ~= "" then return "INFECTED ROOTS - SPORE MATRIARCH" end
	-- Diretriz 8.0: o capítulo é da EQUIPE, calculado e salvo pelo servidor (GameState.Chapter)
	local ch = gs:GetAttribute("Chapter") or 1
	return "CHAPTER " .. ch .. " - " .. (Islands.ChapterTitles[ch] or "")
end
M.Chapter = chapter

function M.Target(): Vector3?
	return objTarget
end

----------------------------------------------------------------------------- efeitos
local handHintShown = false
local function floatText(pos: Vector3, text: string, color: Color3)
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.Transparency = 1
	holder.Size = Vector3.one
	holder.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0))
	holder.Parent = workspace.CurrentCamera
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(160, 40)
	bb.AlwaysOnTop = true
	bb.Parent = holder
	local l = label({ Size = UDim2.fromScale(1, 1), Text = text, TextColor3 = color, Parent = bb })
	TweenService:Create(holder, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = holder.CFrame + Vector3.new(0, 4, 0) }):Play()
	TweenService:Create(l, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1 }):Play()
	task.delay(1.05, function() holder:Destroy() end)
end

local function shakeModel(m: Model?)
	if not m or not m.Parent or m:GetAttribute("Shaking") then return end
	m:SetAttribute("Shaking", true) -- só local (atributo no cliente não replica)
	local base = m:GetPivot()
	task.spawn(function()
		for i = 1, 4 do
			local a = (i % 2 == 0 and 1 or -1) * math.rad(3.5 / i)
			m:PivotTo(base * CFrame.Angles(a, 0, a * 0.6))
			task.wait(0.04)
		end
		m:PivotTo(base)
		m:SetAttribute("Shaking", nil)
	end)
end

local KIND_COL = { Tree = Color3.fromRGB(150, 210, 90), Rock = Color3.fromRGB(190, 190, 200), Fiber = Color3.fromRGB(170, 230, 110) }
local HANDLERS = {}
HANDLERS.ResHit = function(d)
	shakeModel(d.Model)
	FX.Burst(d.Position + Vector3.new(0, 2, 0), KIND_COL[d.Kind] or COL.text, 4, 6)
	Settings.Play(d.Kind == "Rock" and "thud" or "click", d.Kind == "Rock" and 1.8 or 0.7, 0.35, d.Position)
	if d.UserId == player.UserId then
		local item = Items.Get(d.Item)
		floatText(d.Position, "+" .. tostring(d.Amount) .. " " .. (item and item.Name or d.Item), item and item.Color or COL.text)
		if d.Hand and not handHintShown then
			handHintShown = true
			UI.Notify("Bare hands are slow! Craft a Stone Axe / Pickaxe to gather 3x faster.", "info", 4)
		end
	end
end
HANDLERS.ResBreak = function(d)
	FX.Burst(d.Position + Vector3.new(0, 2, 0), KIND_COL[d.Kind] or COL.text, 10, 12)
	FX.Ring(d.Position, KIND_COL[d.Kind] or COL.text, 14, 0.5, 0.4)
	Settings.Play("thud", 1.1, 0.45, d.Position)
end
HANDLERS.ResRespawn = function(d)
	FX.Ring(d.Position, COL.mint, 10, 0.6, 0.5)
end
HANDLERS.BuildPlace = function(d)
	FX.Burst(d.Position, Color3.fromRGB(220, 180, 120), 8, 8)
	Settings.Play("thud", 1.6, 0.5, d.Position)
end
HANDLERS.BuildRemove = function(d)
	FX.Burst(d.Position, Color3.fromRGB(200, 200, 200), 8, 8)
	Settings.Play("whoosh", 1.4, 0.4, d.Position)
end
HANDLERS.Crafted = function()
	Settings.Play("ping", 1.3, 0.6)
	refreshCraft()
end

----------------------------------------------------------------------------- dia / noite (iluminação local)
-- Fase 3: iluminação agora é do AtmosphereController (relógio global contínuo + corrupção local).

----------------------------------------------------------------------------- start
function M.Start(uiController)
	if Config.Mode ~= "Survival" then return end
	UI = uiController
	gs = Remotes.State()
	buildGui()
	UI.SetObjectiveProvider(objective)
	if UI.SetChapterProvider then UI.SetChapterProvider(chapter) end
	task.spawn(function()
		local surv = workspace:WaitForChild("World"):WaitForChild("Survival", 20)
		if surv then
			plate = surv:WaitForChild("FortressPlate", 10)
			fortress = surv:WaitForChild("Fortress", 10)
		end
	end)
	Remotes.Get("FX").OnClientEvent:Connect(function(kind, data)
		local h = HANDLERS[kind]
		if h and type(data) == "table" then
			local ok, err = pcall(h, data)
			if not ok then warn("[SurvivalFX] " .. tostring(kind) .. ": " .. tostring(err)) end
		end
	end)
	-- recursos e painéis atualizam por evento (atributos), não por frame
	local function onInv()
		for id, l in ui.res do
			l.Text = tostring(inv(id))
		end
		if ui.craft.Visible then refreshCraft() end
		if ui.build.Visible then refreshBuild() end
	end
	player.AttributeChanged:Connect(function(name)
		if string.sub(name, 1, 4) == "Inv_" then onInv() end
	end)
	gs.AttributeChanged:Connect(function(name)
		if string.sub(name, 1, 6) == "Built_" and ui.build.Visible then refreshBuild() end
	end)
	onInv()

	UserInputService.InputBegan:Connect(function(input, gp)
		if gp then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			if st.mode then M.Confirm() end
		elseif input.KeyCode == Enum.KeyCode.R then
			M.Rotate()
		elseif input.KeyCode == Enum.KeyCode.X then
			M.CancelMode()
			closePanels()
		elseif input.KeyCode == Enum.KeyCode.B then
			togglePanel("build")
		elseif input.KeyCode == Enum.KeyCode.C then
			togglePanel("craft")
		end
	end)
	-- toque: tocar no mundo define o ponto de mira da pré-visualização
	UserInputService.TouchTapInWorld:Connect(function(pos, gp)
		if not gp and st.mode then st.touchPt = pos end
	end)
	player.CharacterRemoving:Connect(function() M.CancelMode() end)

	RunService.RenderStepped:Connect(function()
		if st.mode == "place" then
			updatePlace()
		elseif st.mode == "remove" then
			updateRemove()
		end
	end)
end

return M
