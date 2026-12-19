--!nonstrict
-- TeamController (Diretriz 8.0, cliente): painel TEAM [T] = equipe permanente + depósito coletivo (STASH).
-- Só lê atributos replicados (GameState.Team*, Player.TeamRole) e envia PEDIDOS (Team/Stash); o servidor valida tudo.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Items = require(ReplicatedStorage.Shared.ItemDefinitions)
local Settings = require(script.Parent.ClientSettings)
local IS_TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local M = {}
local player = Players.LocalPlayer
local gs
local ui = {}
local FONT = Enum.Font.FredokaOne
local COL = {
	panel = Color3.fromRGB(28, 24, 52), row = Color3.fromRGB(45, 38, 80), text = Color3.fromRGB(255, 252, 240), dark = Color3.fromRGB(25, 15, 45),
	turq = Color3.fromRGB(70, 228, 215), mint = Color3.fromRGB(140, 235, 170), gold = Color3.fromRGB(255, 210, 90),
	red = Color3.fromRGB(240, 85, 95), green = Color3.fromRGB(80, 190, 110), blue = Color3.fromRGB(90, 170, 255), gray = Color3.fromRGB(110, 105, 130),
}
local MODE_TEXT = {
	Saved = { "SAVED - your team's world persists", Color3.fromRGB(140, 235, 170) },
	Detached = { "NOT SAVING - world opened elsewhere", Color3.fromRGB(255, 160, 80) },
	Session = { "TEMPORARY WORLD - nothing is saved", Color3.fromRGB(240, 85, 95) },
	MatchSession = { "MATCH SQUAD - Shared Stash & Co-op Base", Color3.fromRGB(140, 235, 170) },
	Loading = { "LOADING TEAM WORLD...", Color3.fromRGB(255, 210, 90) },
}

local function new(class, props, children)
	local i = Instance.new(class)
	for k, v in props do if k ~= "Parent" then i[k] = v end end
	if children then for _, c in children do c.Parent = i end end
	if props.Parent then i.Parent = props.Parent end
	return i
end
local function corner(r) return new("UICorner", { CornerRadius = UDim.new(0, r) }) end
local function stroke(t, c, tr) return new("UIStroke", { Thickness = t, Color = c or COL.dark, Transparency = tr or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }) end
local function label(props)
	props.BackgroundTransparency = 1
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
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	props.TextSize = props.TextSize or 14
	props.RichText = true
	return new("TextLabel", props)
end
local function button(props, color, onClick)
	props.BackgroundColor3 = color
	props.Font = FONT
	props.TextColor3 = COL.text
	props.TextScaled = true
	local b = new("TextButton", props)
	corner(10).Parent = b
	stroke(2, COL.dark).Parent = b
	new("UIPadding", { PaddingTop = UDim.new(0.16, 0), PaddingBottom = UDim.new(0.16, 0), PaddingLeft = UDim.new(0.05, 0), PaddingRight = UDim.new(0.05, 0), Parent = b })
	b.Activated:Connect(function()
		Settings.Play("click", 1, 0.5)
		onClick()
	end)
	return b
end
local function key(k) return IS_TOUCH and "" or (" [" .. k .. "]") end

local function nearBeacon(): boolean
	local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local b = CollectionService:GetTagged("VitalBeacon")[1]
	return r ~= nil and b ~= nil and b.PrimaryPart ~= nil and (b.PrimaryPart.Position - r.Position).Magnitude <= 22
end

local RES = {}
local function refresh()
	if not ui.panel or not ui.panel.Visible then return end
	local mode = gs:GetAttribute("TeamMode") or "Loading"
	local storeKind = gs:GetAttribute("TeamStore") or ""
	local isMatchSquad = (mode == "Session" and storeKind == "session")
	local isPt = (player:GetAttribute("Locale") or "pt-BR") == "pt-BR"
	local mt = isMatchSquad
		and { isPt and "ESQUADRÃO DA PARTIDA — Baú & Base Compartilhados" or "MATCH SQUAD - Shared Stash & Co-op Base", Color3.fromRGB(140, 235, 170) }
		or (MODE_TEXT[mode] or MODE_TEXT.Loading)
	local name = gs:GetAttribute("TeamName") or ""
	local role = player:GetAttribute("TeamRole") or "Guest"
	local maxMembers = isMatchSquad and 4 or 8
	ui.title.Text = (name ~= "" and name or "SQUAD") .. string.format("  (%d/%d)", gs:GetAttribute("TeamMembers") or 0, maxMembers)
	local last = gs:GetAttribute("TeamLastSave") or 0
	local ago = last > 0 and math.max(0, os.time() - last) or nil
	ui.status.Text = mt[1] .. (ago and string.format("   (last save %ds ago)", ago) or "") .. "   |   " .. (isPt and "Você: " or "You: ") .. role
	ui.status.TextColor3 = mt[2]
	if ui.desc then
		ui.desc.Text = isMatchSquad
			and (isPt
				and "Tudo que for construído, purificado e guardado no Baú Coletivo vale para todo o esquadrão nesta partida. Seu Nível, Classe, Talentos e Fragmentos Oníricos ficam salvos para sempre!"
				or "Everything built, purified, and stored in the Stash is shared with your squad during this match. Your Level, Class progress, and Dream Shards are saved permanently!")
			or "The fortress, the stash and every purified sector belong to the TEAM. Leaving the game never deletes them - come back and the world is as you left it."
	end
	-- roster
	local ok, roster = pcall(HttpService.JSONDecode, HttpService, gs:GetAttribute("TeamRoster") or "[]")
	if not ok then roster = {} end
	local leader = role == "Leader"
	for i = 1, 8 do
		local row = ui.members[i]
		local m = roster[i]
		row.frame.Visible = m ~= nil
		if m then
			row.uid = m.u
			row.name.Text = string.format('%s  <font color="#%s">%s</font>%s', tostring(m.n), m.r == "Leader" and "FFD25A" or (m.r == "Officer" and "5AAAFF" or "C8C8DC"), m.r, m.o and "  - online" or "")
			local canManage = leader and m.u ~= player.UserId
			row.promote.Visible = canManage and m.r ~= "Leader"
			row.promote.Text = m.r == "Officer" and "DEMOTE" or "PROMOTE"
			row.kick.Visible = canManage and not isMatchSquad
			row.lead.Visible = canManage
			row.role = m.r
		end
	end
	ui.leave.Visible = role ~= "Guest" and mode == "Saved" and not isMatchSquad
	-- layout compacto: o depósito fica logo abaixo dos membros visíveis
	local rows = math.max(1, #roster)
	local sy = 110 + rows * 34 + 6
	ui.stash.Position = UDim2.fromOffset(0, sy)
	ui.panel.Size = UDim2.fromOffset(600, sy + ui.stashH + 10)
	-- depósito
	local near = nearBeacon()
	local member = role ~= "Guest" or name == ""
	ui.stashHint.Text = (not member) and "Only team members can use the stash." or (near and "Deposit or take materials (10 per click)." or "Stand next to the VITAL BEACON to use the stash.")
	for _, r in RES do
		local mine = player:GetAttribute(Items.Attr(r.id)) or 0
		local st = gs:GetAttribute("TeamStash_" .. r.id) or 0
		r.count.Text = string.format("You %d   |   Stash %d", mine, st)
		r.dep.Visible = near and member
		r.wd.Visible = near and member
		r.dep.BackgroundColor3 = mine > 0 and COL.green or COL.gray
		r.wd.BackgroundColor3 = st > 0 and COL.blue or COL.gray
	end
end

local function build()
	local pg = player:WaitForChild("PlayerGui")
	local sg = new("ScreenGui", { Name = "TMIA_Team", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 3, Parent = pg })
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
	button({ Position = UDim2.fromOffset(296, 130 + 2 * (bh + 6)), Size = UDim2.fromOffset(bw, bh), Text = "TEAM" .. key("T"), Parent = root }, COL.green, function() M.Toggle() end)

	local resList = Items.Resources()
	local h = 150 + 34 + 40 + #resList * 36
	local p = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(600, h), BackgroundColor3 = COL.panel, Visible = false, ZIndex = 5, Parent = root }, { corner(14), stroke(2, Color3.new(1, 1, 1), 0.75) })
	ui.panel = p
	ui.title = label({ Position = UDim2.fromOffset(18, 10), Size = UDim2.new(1, -90, 0, 30), Text = "TEAM", TextColor3 = COL.gold, TextXAlignment = Enum.TextXAlignment.Left, Parent = p })
	button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 8), Size = UDim2.fromOffset(42, 42), Text = "X", Parent = p }, COL.red, function() p.Visible = false end)
	ui.status = body({ Position = UDim2.fromOffset(18, 46), Size = UDim2.new(1, -36, 0, 20), Text = "", Parent = p })
	ui.desc = body({ Position = UDim2.fromOffset(18, 70), Size = UDim2.new(1, -36, 0, 34), TextWrapped = true, TextColor3 = Color3.fromRGB(200, 195, 225), TextSize = 13,
		Text = "The fortress, the stash and every purified sector belong to the TEAM. Leaving the game never deletes them - come back and the world is as you left it.", Parent = p })
	ui.members = {}
	for i = 1, 8 do
		local f = new("Frame", { BackgroundColor3 = COL.row, BackgroundTransparency = 0.2, Position = UDim2.fromOffset(14, 110 + (i - 1) * 34), Size = UDim2.new(1, -28, 0, 30), Visible = false, Parent = p }, { corner(8) })
		local row = { frame = f }
		row.name = body({ Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -290, 1, 0), Text = "", Parent = f })
		row.promote = button({ Position = UDim2.new(1, -278, 0, 3), Size = UDim2.fromOffset(88, 24), Text = "PROMOTE", Parent = f }, COL.blue, function()
			if row.uid then Remotes.Get("Team"):FireServer(row.role == "Officer" and "Demote" or "Promote", row.uid) end
		end)
		row.lead = button({ Position = UDim2.new(1, -184, 0, 3), Size = UDim2.fromOffset(96, 24), Text = "MAKE LEADER", Parent = f }, Color3.fromRGB(200, 150, 40), function()
			if row.uid then Remotes.Get("Team"):FireServer("MakeLeader", row.uid) end
		end)
		-- confirmação em 2 cliques (evita remover alguém sem querer)
		local armedAt = 0
		row.kick = button({ Position = UDim2.new(1, -82, 0, 3), Size = UDim2.fromOffset(72, 24), Text = "REMOVE", Parent = f }, COL.red, function()
			if not row.uid then return end
			if os.clock() - armedAt > 3 then
				armedAt = os.clock()
				row.kick.Text = "SURE?"
				task.delay(3, function() row.kick.Text = "REMOVE" end)
				return
			end
			armedAt = 0
			row.kick.Text = "REMOVE"
			Remotes.Get("Team"):FireServer("Kick", row.uid)
		end)
		ui.members[i] = row
	end
	local y = 0
	ui.stashH = 48 + #resList * 36
	local st = new("Frame", { Name = "Stash", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 110 + 40), Size = UDim2.new(1, 0, 0, ui.stashH), Parent = p })
	ui.stash = st
	label({ Position = UDim2.fromOffset(18, y), Size = UDim2.fromOffset(240, 26), Text = "TEAM STASH", TextColor3 = COL.turq, TextXAlignment = Enum.TextXAlignment.Left, Parent = st })
	ui.leave = button({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, y), Size = UDim2.fromOffset(120, 28), Text = "LEAVE TEAM", Parent = st }, COL.red, function()
		Remotes.Get("Team"):FireServer("Leave")
	end)
	ui.stashHint = body({ Position = UDim2.fromOffset(18, y + 28), Size = UDim2.new(1, -36, 0, 16), Text = "", TextSize = 13, TextColor3 = Color3.fromRGB(200, 195, 225), Parent = st })
	for i, it in resList do
		local f = new("Frame", { BackgroundColor3 = COL.row, BackgroundTransparency = 0.25, Position = UDim2.fromOffset(14, y + 48 + (i - 1) * 36), Size = UDim2.new(1, -28, 0, 32), Parent = st }, { corner(8) })
		body({ Position = UDim2.fromOffset(10, 0), Size = UDim2.fromOffset(170, 32), Text = it.Name, Parent = f })
		local r = { id = it.Id }
		r.count = body({ Position = UDim2.fromOffset(180, 0), Size = UDim2.fromOffset(200, 32), Text = "", TextColor3 = COL.mint, Parent = f })
		r.dep = button({ Position = UDim2.new(1, -190, 0, 4), Size = UDim2.fromOffset(88, 24), Text = "PUT 10", Parent = f }, COL.green, function()
			local have = player:GetAttribute(Items.Attr(it.Id)) or 0
			if have > 0 then Remotes.Get("Stash"):FireServer("Deposit", it.Id, math.min(10, have)) end
		end)
		r.wd = button({ Position = UDim2.new(1, -96, 0, 4), Size = UDim2.fromOffset(88, 24), Text = "TAKE 10", Parent = f }, COL.blue, function()
			local st = gs:GetAttribute("TeamStash_" .. it.Id) or 0
			if st > 0 then Remotes.Get("Stash"):FireServer("Withdraw", it.Id, math.min(10, st)) end
		end)
		table.insert(RES, r)
	end
end

function M.Toggle()
	if not ui.panel then return end
	ui.panel.Visible = not ui.panel.Visible
	if ui.panel.Visible then
		-- fecha os painéis WORLD/NEXT? para não empilhar
		local pg = player:FindFirstChild("PlayerGui")
		local pur = pg and pg:FindFirstChild("TMIA_Purification")
		if pur then
			for _, f in pur.Root:GetChildren() do
				if f:IsA("Frame") then f.Visible = false end
			end
		end
		refresh()
	end
end

function M.Start()
	gs = Remotes.State()
	build()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.KeyCode == Enum.KeyCode.T then M.Toggle() end
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			pcall(refresh)
		end
	end)
end

return M
