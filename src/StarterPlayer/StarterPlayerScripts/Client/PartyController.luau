--!strict
if require(game.ReplicatedStorage.Shared.MatchConfig).Enabled then
	return { Start = function() end, Toggle = function() end }
end
-- PartyController (Lobby 2026-11-09, cliente): painel GRUPO [P]. Criar grupo, entrar por código, convidar (amigos da Roblox
-- com LaunchData = código, ou jogadores deste servidor), remover (líder), COMEÇAR (líder) e VOLTAR AO GRUPO.
-- Só mostra o estado que o servidor manda (Party "State") e envia PEDIDOS; o servidor valida tudo.
-- Textos sem RichText (o LocalizeController traduz); nomes e código com atributo NoLoc.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local SocialService = game:GetService("SocialService")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Settings = require(script.Parent.ClientSettings) :: any
local IS_TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local M = {}
local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local COL = {
	panel = Color3.fromRGB(28, 24, 52), row = Color3.fromRGB(45, 38, 80), text = Color3.fromRGB(255, 252, 240), dark = Color3.fromRGB(25, 15, 45),
	turq = Color3.fromRGB(70, 228, 215), mint = Color3.fromRGB(140, 235, 170), gold = Color3.fromRGB(255, 210, 90), soft = Color3.fromRGB(200, 195, 225),
	red = Color3.fromRGB(240, 85, 95), green = Color3.fromRGB(80, 190, 110), blue = Color3.fromRGB(90, 170, 255), gray = Color3.fromRGB(110, 105, 130),
	orange = Color3.fromRGB(230, 140, 40), purple = Color3.fromRGB(150, 100, 230),
}

type State = { InParty: boolean, Code: string?, IsLeader: boolean?, Members: { any }?, Max: number?, State: string?, Reserved: boolean?, CanRejoin: boolean? }
local state: State = { InParty = false }
local ui: { [string]: any } = {}
local remote: RemoteEvent

local function new(class: string, props: { [string]: any }, children: { Instance }?): any
	local i = Instance.new(class) :: any
	for k, v in props do
		if k ~= "Parent" then i[k] = v end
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
local function label(props: { [string]: any }): TextLabel
	props.BackgroundTransparency = 1
	props.Font = props.Font or FONT
	props.TextColor3 = props.TextColor3 or COL.text
	if props.TextSize == nil then props.TextScaled = true end
	local l = new("TextLabel", props)
	stroke(2, COL.dark).Parent = l
	return l
end
local function body(props: { [string]: any }): TextLabel
	props.BackgroundTransparency = 1
	props.Font = Enum.Font.GothamBold
	props.TextColor3 = props.TextColor3 or COL.text
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	props.TextSize = props.TextSize or 14
	props.TextWrapped = true
	return new("TextLabel", props)
end
local function button(props: { [string]: any }, color: Color3, onClick: () -> ()): TextButton
	props.BackgroundColor3 = color
	props.Font = FONT
	props.TextColor3 = COL.text
	props.TextScaled = true
	local b = new("TextButton", props)
	corner(10).Parent = b
	stroke(2, COL.dark).Parent = b
	new("UIPadding", { PaddingTop = UDim.new(0.16, 0), PaddingBottom = UDim.new(0.16, 0), PaddingLeft = UDim.new(0.05, 0), PaddingRight = UDim.new(0.05, 0), Parent = b })
	b.Activated:Connect(function()
		pcall(Settings.Play, "click", 1, 0.5)
		onClick()
	end)
	return b
end
local function key(k: string): string return IS_TOUCH and "" or (" [" .. k .. "]") end

-- botão com confirmação em 2 toques (evita sair/remover sem querer)
local function confirmButton(props: { [string]: any }, color: Color3, onConfirm: () -> ()): TextButton
	local base = props.Text
	local armedAt = 0
	local b: TextButton
	b = button(props, color, function()
		if os.clock() - armedAt > 3 then
			armedAt = os.clock()
			b.Text = "CERTEZA?"
			task.delay(3, function()
				if b.Text == "CERTEZA?" or os.clock() - armedAt >= 3 then b.Text = base end
			end)
			return
		end
		armedAt = 0
		b.Text = base
		onConfirm()
	end)
	return b
end

local function send(action: string, arg: any?)
	remote:FireServer(action, arg)
end

----------------------------------------------------------------------------- render
local function statusText(): (string, Color3)
	if not state.InParty then
		if state.Reserved then return "Vocês estão no servidor privado do grupo.", COL.mint end
		return "Você não está em um grupo.", COL.soft
	end
	if state.Reserved then return "Vocês estão no servidor privado do grupo.", COL.mint end
	if state.State == "Started" then return "O grupo já está jogando. Use VOLTAR AO GRUPO.", COL.gold end
	if state.IsLeader then return "Quando todos estiverem prontos, aperte COMEÇAR.", COL.gold end
	return "Aguardando o líder começar...", COL.soft
end

local function refresh()
	if not ui.panel then return end
	local st, col = statusText()
	ui.status.Text = st
	ui.status.TextColor3 = col
	ui.title.Text = state.Reserved and "GRUPO - SERVIDOR PRIVADO" or "GRUPO"
	ui.vNone.Visible = not state.InParty
	ui.vParty.Visible = state.InParty
	if not state.InParty then return end
	ui.code.Text = state.Code or ""
	local members = state.Members or {}
	ui.count.Text = string.format("MEMBROS %d/%d", #members, state.Max or 8)
	for i = 1, 8 do
		local row = ui.rows[i]
		local m = members[i]
		row.frame.Visible = m ~= nil
		if m then
			row.uid = m.u
			row.name.Text = tostring(m.n)
			row.tag.Text = m.leader and "LÍDER" or (m.here and "AQUI" or "")
			row.tag.TextColor3 = m.leader and COL.gold or COL.mint
			row.kick.Visible = state.IsLeader == true and m.u ~= player.UserId
		end
	end
	local lobby = state.State == "Lobby" and not state.Reserved
	ui.start.Visible = lobby and state.IsLeader == true
	ui.rejoin.Visible = state.CanRejoin == true
	ui.friends.Visible = #members < (state.Max or 8)
	-- jogadores deste servidor sem grupo (convite direto); no servidor do grupo não há ninguém de fora
	local list = {}
	if not state.Reserved and #members < (state.Max or 8) then
		for _, p in Players:GetPlayers() do
			if p ~= player and not p:GetAttribute("InParty") then table.insert(list, p) end
		end
	end
	ui.hereLabel.Visible = #list > 0
	for i = 1, #ui.invRows do
		local r = ui.invRows[i]
		local p = list[i]
		r.frame.Visible = p ~= nil
		if p then
			r.uid = p.UserId
			r.name.Text = p.DisplayName
		end
	end
end

----------------------------------------------------------------------------- convite de amigos (Roblox)
local function inviteFriends()
	local code = state.Code
	if not code then return end
	local okC, can = pcall(function() return SocialService:CanSendGameInviteAsync(player) end)
	if not okC or not can then
		ui.status.Text = "Convites da Roblox não estão disponíveis agora. Passe o código."
		ui.status.TextColor3 = COL.orange
		return
	end
	local ok, err = pcall(function()
		local opts = Instance.new("ExperienceInviteOptions")
		opts.PromptMessage = "THE MAP IS ALIVE!"
		opts.LaunchData = code
		SocialService:PromptGameInvite(player, opts)
	end)
	if not ok then warn("[Party] convite: " .. tostring(err)) end
end

----------------------------------------------------------------------------- construção
local function build()
	local pg = player:WaitForChild("PlayerGui")
	local sg = new("ScreenGui", { Name = "TMIA_Party", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 4, Parent = pg })
	local root = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = sg })
	local scale = new("UIScale", { Parent = root })
	local function rescale()
		local vp = workspace.CurrentCamera.ViewportSize
		local s = math.clamp(math.min(vp.X / 1280, vp.Y / 720), IS_TOUCH and 0.72 or 0.55, 1.2)
		scale.Scale = s
		root.Size = UDim2.fromScale(1 / s, 1 / s)
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	local bw, bh = IS_TOUCH and 104 or 96, IS_TOUCH and 46 or 40
	ui.hud = button({ Position = UDim2.fromOffset(296, 130 + 3 * (bh + 6)), Size = UDim2.fromOffset(bw, bh), Text = "GRUPO" .. key("P"), Parent = root }, COL.purple, function() M.Toggle() end)

	-- painel em 2 colunas (cabe deitado no celular: 640x380 * 0.72)
	local p = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(640, 384), BackgroundColor3 = COL.panel, Visible = false, ZIndex = 5, Parent = root }, { corner(14), stroke(2, Color3.new(1, 1, 1), 0.75) })
	ui.panel = p
	ui.title = label({ Position = UDim2.fromOffset(18, 10), Size = UDim2.new(1, -90, 0, 30), Text = "GRUPO", TextColor3 = COL.gold, TextXAlignment = Enum.TextXAlignment.Left, Parent = p })
	button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 8), Size = UDim2.fromOffset(44, 44), Text = "X", Parent = p }, COL.red, function() p.Visible = false end)
	ui.status = body({ Position = UDim2.fromOffset(18, 44), Size = UDim2.new(1, -36, 0, 22), Text = "", Parent = p })

	-- sem grupo
	local vn = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = p })
	ui.vNone = vn
	body({ Position = UDim2.fromOffset(18, 72), Size = UDim2.new(1, -36, 0, 40), TextColor3 = COL.soft, TextSize = 13,
		Text = "Jogue com amigos em um servidor só de vocês (até 8). O mundo carregado é o da equipe do líder.", Parent = vn })
	button({ Position = UDim2.fromOffset(18, 122), Size = UDim2.fromOffset(260, 50), Text = "CRIAR GRUPO", Parent = vn }, COL.green, function() send("Create") end)
	label({ Position = UDim2.fromOffset(18, 190), Size = UDim2.fromOffset(360, 24), Text = "OU ENTRE COM UM CÓDIGO", TextColor3 = COL.turq, TextXAlignment = Enum.TextXAlignment.Left, Parent = vn })
	local box = new("TextBox", { Position = UDim2.fromOffset(18, 222), Size = UDim2.fromOffset(220, 50), BackgroundColor3 = COL.row, TextColor3 = COL.text, PlaceholderText = "CÓDIGO",
		PlaceholderColor3 = COL.gray, Font = FONT, TextScaled = true, Text = "", ClearTextOnFocus = false, Parent = vn }, { corner(10), stroke(2, COL.dark) })
	box:SetAttribute("NoLoc", true)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		local t = string.upper(box.Text):gsub("[^A-Z]", "")
		t = string.sub(t, 1, 6)
		if t ~= box.Text then box.Text = t end
	end)
	local function joinCode()
		if #box.Text == 6 then send("Join", box.Text) end
	end
	box.FocusLost:Connect(function(enter) if enter then joinCode() end end)
	button({ Position = UDim2.fromOffset(248, 222), Size = UDim2.fromOffset(130, 50), Text = "ENTRAR", Parent = vn }, COL.blue, joinCode)

	-- com grupo: esquerda = código + membros, direita = ações + convidar daqui
	local vp = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = p })
	ui.vParty = vp
	label({ Position = UDim2.fromOffset(16, 72), Size = UDim2.fromOffset(170, 20), Text = "CÓDIGO DO GRUPO", TextColor3 = COL.turq, TextXAlignment = Enum.TextXAlignment.Left, Parent = vp })
	ui.code = label({ Position = UDim2.fromOffset(16, 94), Size = UDim2.fromOffset(170, 38), Text = "", TextColor3 = COL.gold, TextXAlignment = Enum.TextXAlignment.Left, Parent = vp })
	ui.code:SetAttribute("NoLoc", true)
	ui.count = label({ Position = UDim2.fromOffset(196, 104), Size = UDim2.fromOffset(140, 22), Text = "", TextColor3 = COL.mint, TextXAlignment = Enum.TextXAlignment.Right, Parent = vp })
	ui.rows = {}
	for i = 1, 8 do
		local f = new("Frame", { BackgroundColor3 = COL.row, BackgroundTransparency = 0.2, Position = UDim2.fromOffset(14, 138 + (i - 1) * 30), Size = UDim2.fromOffset(326, 27), Visible = false, Parent = vp }, { corner(8) })
		local row: { [string]: any } = { frame = f }
		row.name = body({ Position = UDim2.fromOffset(10, 0), Size = UDim2.fromOffset(160, 27), Text = "", TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Parent = f })
		row.name:SetAttribute("NoLoc", true)
		row.tag = body({ Position = UDim2.fromOffset(172, 0), Size = UDim2.fromOffset(70, 27), Text = "", TextSize = 12, Parent = f })
		row.kick = confirmButton({ Position = UDim2.new(1, -84, 0, 2), Size = UDim2.fromOffset(80, 23), Text = "REMOVER", Parent = f }, COL.red, function()
			if row.uid then send("Kick", row.uid) end
		end)
		ui.rows[i] = row
	end
	local rx = 356
	ui.start = button({ Position = UDim2.fromOffset(rx, 72), Size = UDim2.fromOffset(270, 46), Text = "COMEÇAR", Parent = vp }, COL.green, function() send("Start") end)
	ui.rejoin = button({ Position = UDim2.fromOffset(rx, 72), Size = UDim2.fromOffset(270, 46), Text = "VOLTAR AO GRUPO", Parent = vp }, COL.orange, function() send("Rejoin") end)
	ui.friends = button({ Position = UDim2.fromOffset(rx, 124), Size = UDim2.fromOffset(270, 40), Text = "CONVIDAR AMIGOS", Parent = vp }, COL.blue, inviteFriends)
	confirmButton({ Position = UDim2.fromOffset(rx, 170), Size = UDim2.fromOffset(270, 36), Text = "SAIR DO GRUPO", Parent = vp }, COL.red, function() send("Leave") end)
	ui.hereLabel = label({ Position = UDim2.fromOffset(rx, 214), Size = UDim2.fromOffset(270, 20), Text = "NESTE SERVIDOR", TextColor3 = COL.turq, TextXAlignment = Enum.TextXAlignment.Left, Parent = vp })
	ui.invRows = {}
	for i = 1, 4 do
		local f = new("Frame", { BackgroundColor3 = COL.row, BackgroundTransparency = 0.2, Position = UDim2.fromOffset(rx, 238 + (i - 1) * 34), Size = UDim2.fromOffset(270, 30), Visible = false, Parent = vp }, { corner(8) })
		local r: { [string]: any } = { frame = f }
		r.name = body({ Position = UDim2.fromOffset(8, 0), Size = UDim2.fromOffset(150, 30), Text = "", TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Parent = f })
		r.name:SetAttribute("NoLoc", true)
		button({ Position = UDim2.new(1, -104, 0, 3), Size = UDim2.fromOffset(100, 24), Text = "CONVIDAR", Parent = f }, COL.purple, function()
			if r.uid then send("Invite", r.uid) end
		end)
		ui.invRows[i] = r
	end

	-- convite recebido (canto superior central)
	local inv = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 90), Size = UDim2.fromOffset(380, 132), BackgroundColor3 = COL.panel, Visible = false, ZIndex = 8, Parent = root }, { corner(14), stroke(2, COL.purple, 0) })
	ui.invite = inv
	label({ Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 26), Text = "CONVITE DE GRUPO", TextColor3 = COL.gold, ZIndex = 8, Parent = inv })
	ui.invFrom = body({ Position = UDim2.fromOffset(14, 38), Size = UDim2.new(1, -28, 0, 20), Text = "", TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = COL.turq, ZIndex = 8, Parent = inv })
	ui.invFrom:SetAttribute("NoLoc", true)
	body({ Position = UDim2.fromOffset(14, 58), Size = UDim2.new(1, -28, 0, 18), Text = "convidou você para o grupo", TextSize = 13, TextColor3 = COL.soft, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 8, Parent = inv })
	button({ Position = UDim2.fromOffset(14, 82), Size = UDim2.new(0.5, -20, 0, 40), Text = "ACEITAR", ZIndex = 8, Parent = inv }, COL.green, function()
		inv.Visible = false
		send("Accept")
	end)
	button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 82), Size = UDim2.new(0.5, -20, 0, 40), Text = "RECUSAR", ZIndex = 8, Parent = inv }, COL.red, function()
		inv.Visible = false
		send("Decline")
	end)
end

function M.Toggle()
	if not ui.panel then return end
	ui.panel.Visible = not ui.panel.Visible
	if ui.panel.Visible then
		send("Refresh")
		refresh()
	end
end

function M.State(): State
	return state
end

function M.Start()
	remote = Remotes.Get("Party")
	build()
	local inviteSeq = 0
	remote.OnClientEvent:Connect(function(kind: any, data: any)
		if kind == "State" and type(data) == "table" then
			state = data :: State
			refresh()
		elseif kind == "Invite" and type(data) == "table" and type(data.From) == "string" then
			inviteSeq += 1
			local my = inviteSeq
			ui.invFrom.Text = data.From
			ui.invite.Visible = true
			pcall(Settings.Play, "click", 1, 0.5)
			task.delay(55, function()
				if inviteSeq == my then ui.invite.Visible = false end
			end)
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.KeyCode == Enum.KeyCode.P then M.Toggle() end
	end)
	-- lista "neste servidor" muda com quem entra/sai
	task.spawn(function()
		while true do
			task.wait(1)
			if ui.panel and ui.panel.Visible then pcall(refresh) end
		end
	end)
end

return M
