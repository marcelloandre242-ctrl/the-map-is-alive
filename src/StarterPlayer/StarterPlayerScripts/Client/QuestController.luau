--!strict
-- QuestController (cliente): diário de missões (J / botão MISSÕES), objetivo atual no HUD, caixa de diálogo dos NPCs.
-- Estado vem do servidor (atributo "Quests" JSON); o cliente só mostra.
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local UPPER = require(ReplicatedStorage.Shared.Localization).Upper -- maiúsculas com acento (UTF-8)
local Quests = require(ReplicatedStorage.Shared.QuestDefinitions)

local M = {}
local player = Players.LocalPlayer
local UI: any
local FONT = Enum.Font.FredokaOne
local BODY = Enum.Font.GothamMedium
local IS_TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local COL = { panel = Color3.fromRGB(34, 28, 22), edge = Color3.fromRGB(205, 170, 110), text = Color3.fromRGB(250, 240, 220), dim = Color3.fromRGB(190, 175, 150), gold = Color3.fromRGB(255, 214, 110), done = Color3.fromRGB(140, 230, 150), main = Color3.fromRGB(255, 190, 90) }

local function new(class: string, props: { [string]: any }, children: { Instance }?): any
	local i = Instance.new(class)
	for k, v in props do if k ~= "Parent" then (i :: any)[k] = v end end
	for _, c in children or {} do c.Parent = i end
	if props.Parent then i.Parent = props.Parent end
	return i
end
local function corner(r: number) return new("UICorner", { CornerRadius = UDim.new(0, r) }) end

local gui: ScreenGui
local journal: Frame
local list: ScrollingFrame
local dialog: Frame
local dlgName: TextLabel
local dlgText: TextLabel
local dlgLines: { string } = {}
local dlgIdx = 0
local dlgToken = 0

type Entry = { id: string, s: number, c: number, d: boolean }
local function read(): { Entry }
	local raw = player:GetAttribute("Quests")
	if type(raw) ~= "string" then return {} end
	local ok, v = pcall(function() return HttpService:JSONDecode(raw) end)
	return (ok and type(v) == "table") and v or {}
end

local function stepLine(step, i: number, e: Entry): (string, Color3)
	local done = e.d or i < e.s
	local txt = (done and "✔  " or (i == e.s and "▶  " or "•  ")) .. step.text
	if i == e.s and not e.d and step.n then txt ..= string.format("  (%d/%d)", math.min(e.c, step.n), step.n) end
	return txt, done and COL.done or (i == e.s and COL.text or COL.dim)
end

local function rewardText(q): string
	local parts = {}
	if q.Reward and q.Reward.Shards then table.insert(parts, q.Reward.Shards .. " fragmentos") end
	for item, n in (q.Reward and q.Reward.Items or {}) do table.insert(parts, n .. " " .. item) end
	return #parts > 0 and ("Recompensa: " .. table.concat(parts, ", ")) or ""
end

local function refresh()
	local entries = read()
	-- objetivo atual no HUD: passo da principal ativa
	local hud: string? = nil
	for _, e in entries do
		local q = Quests.Get(e.id)
		if q and q.Type == "Principal" and not e.d then
			local step = q.Steps[e.s]
			if step then
				hud = q.Name .. ": " .. step.text .. (step.n and string.format(" (%d/%d)", math.min(e.c, step.n), step.n) or "")
			end
			break
		end
	end
	if UI and UI.SetObjectiveOverride then UI.SetObjectiveOverride(hud) end
	if not list then return end
	for _, c in list:GetChildren() do if c:IsA("Frame") then c:Destroy() end end
	table.sort(entries, function(a, b)
		local qa, qb = Quests.Get(a.id), Quests.Get(b.id)
		if a.d ~= b.d then return not a.d end
		return (qa and qa.Order or 99) < (qb and qb.Order or 99)
	end)
	for i, e in entries do
		local q = Quests.Get(e.id)
		if q then
			local card = new("Frame", { Name = q.Id, LayoutOrder = i, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Color3.fromRGB(52, 42, 32), BackgroundTransparency = e.d and 0.45 or 0.1, Parent = list }, {
				corner(10), new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }),
				new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
			})
			local head = q.Type .. "  •  " .. q.Region .. (e.d and "  •  CONCLUÍDA" or "")
			new("TextLabel", { LayoutOrder = 1, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), Font = BODY, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = q.Type == "Principal" and COL.main or COL.dim, Text = UPPER(head), Parent = card })
			new("TextLabel", { LayoutOrder = 2, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), Font = FONT, TextSize = 24, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = e.d and COL.done or COL.gold, Text = q.Name, Parent = card })
			if not e.d then
				new("TextLabel", { LayoutOrder = 3, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Font = BODY, TextSize = 16, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = COL.text, Text = q.Desc, Parent = card })
				for si, step in q.Steps do
					local t, c = stepLine(step, si, e)
					new("TextLabel", { LayoutOrder = 3 + si, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), Font = BODY, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = c, Text = t, Parent = card })
				end
				new("TextLabel", { LayoutOrder = 50, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 20), Font = BODY, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = COL.gold, Text = rewardText(q), Parent = card })
			end
		end
	end
end

local function buildGui()
	gui = new("ScreenGui", { Name = "TMIA_Quests", ResetOnSpawn = false, DisplayOrder = 6, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") })
	-- botão do diário
	local btn = new("TextButton", { Name = "JournalButton", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, IS_TOUCH and -170 or -120), Size = UDim2.fromOffset(IS_TOUCH and 120 or 110, IS_TOUCH and 48 or 40), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.1, Font = FONT, TextSize = 20, TextColor3 = COL.gold, Text = "MISSÕES" .. (IS_TOUCH and "" or " (J)"), Parent = gui }, { corner(10), new("UIStroke", { Color = COL.edge, Thickness = 2 }) })
	-- diário
	journal = new("Frame", { Name = "Journal", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.new(0.9, 0, 0.78, 0), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.04, Visible = false, Parent = gui }, {
		corner(16), new("UIStroke", { Color = COL.edge, Thickness = 3 }), new("UISizeConstraint", { MaxSize = Vector2.new(620, 720) }),
	})
	new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 10), Size = UDim2.new(1, -90, 0, 40), Font = FONT, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = COL.gold, Text = "DIÁRIO DE MISSÕES", Parent = journal })
	local close = new("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(44, 44), BackgroundColor3 = Color3.fromRGB(190, 80, 80), Font = FONT, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), Text = "X", Parent = journal }, { corner(10) })
	list = new("ScrollingFrame", { Position = UDim2.fromOffset(12, 60), Size = UDim2.new(1, -24, 1, -72), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 8, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = journal }, {
		new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local function toggle() journal.Visible = not journal.Visible if journal.Visible then refresh() end end
	btn.Activated:Connect(toggle)
	close.Activated:Connect(function() journal.Visible = false end)
	UserInputService.InputBegan:Connect(function(input, gp)
		if gp then return end
		if input.KeyCode == Enum.KeyCode.J or input.KeyCode == Enum.KeyCode.ButtonSelect then toggle() end
		if dialog.Visible and (input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA) then
			M.NextLine()
		end
	end)
	-- caixa de diálogo
	dialog = new("TextButton", { Name = "Dialogue", AutoButtonColor = false, Text = "", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, IS_TOUCH and -150 or -40), Size = UDim2.new(0.92, 0, 0, 130), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.06, Visible = false, Parent = gui }, {
		corner(14), new("UIStroke", { Color = COL.edge, Thickness = 3 }), new("UISizeConstraint", { MaxSize = Vector2.new(780, 160) }),
	})
	dlgName = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 8), Size = UDim2.new(1, -36, 0, 26), Font = FONT, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = COL.gold, Text = "", Parent = dialog })
	dlgText = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 38), Size = UDim2.new(1, -36, 1, -64), Font = BODY, TextSize = 20, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = COL.text, Text = "", Parent = dialog })
	new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -6), Size = UDim2.fromOffset(240, 18), Font = BODY, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = COL.dim, Text = IS_TOUCH and "toque para continuar" or "clique ou ESPAÇO para continuar", Parent = dialog })
	;(dialog :: any).Activated:Connect(function() M.NextLine() end)
end

function M.NextLine()
	dlgIdx += 1
	if dlgIdx > #dlgLines then
		dialog.Visible = false
		return
	end
	dlgText.Text = dlgLines[dlgIdx]
	dlgToken += 1
	local my = dlgToken
	task.delay(7, function() if dlgToken == my and dialog.Visible then M.NextLine() end end) -- avança sozinho
end

function M.ShowDialogue(speaker: string, lines: { string })
	dlgName.Text = speaker
	dlgLines = lines
	dlgIdx = 0
	dialog.Visible = true
	M.NextLine()
end

local started = false
function M.Start(uiController)
	if started then return end
	started = true
	UI = uiController
	buildGui()
	player:GetAttributeChangedSignal("Quests"):Connect(refresh)
	refresh()
	Remotes.Get("FX").OnClientEvent:Connect(function(kind, d)
		if type(d) ~= "table" then return end
		if kind == "Dialogue" and type(d.Lines) == "table" then
			local lines = {}
			for _, l in d.Lines do if type(l) == "string" then table.insert(lines, l) end end
			if #lines > 0 then M.ShowDialogue(type(d.Speaker) == "string" and d.Speaker or "", lines) end
		elseif kind == "QuestDone" then
			local q = type(d.Id) == "string" and Quests.Get(d.Id) or nil
			if q and UI and UI.Banner then UI.Banner("MISSÃO CONCLUÍDA: " .. UPPER(q.Name), COL.gold, 4) end
		end
	end)
end

return M
