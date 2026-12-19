--!nonstrict
-- WorldController (cliente): navegação e leitura do mundo expandido.
-- • Faixa "REGIÃO DESCOBERTA" ao entrar numa região nova  • Rótulos de pontos de interesse (POI) à distância
-- • Painel CORRUPTION / TITAN / SHIELD  • Marcador do objetivo atual (seta + distância)
-- • Painel de lore  • Resultado do Crystal Scanner  • Pulsação dos tecidos corrompidos (só local)
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Settings = require(script.Parent.ClientSettings)
local IS_TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local M = {}
local player = Players.LocalPlayer
local gs
local UI, Survival
local ui = {}
local FONT = Enum.Font.FredokaOne
local STAGE = { [0] = { "CONTAINED", Color3.fromRGB(120, 220, 140) }, { "SPREADING", Color3.fromRGB(230, 200, 90) }, { "DANGEROUS", Color3.fromRGB(255, 140, 60) }, { "CRITICAL", Color3.fromRGB(240, 70, 110) } }
local REGION_COL = {
	["Infected Forest"] = Color3.fromRGB(130, 220, 110), ["Crystal Highlands"] = Color3.fromRGB(120, 180, 255),
	["The Corrupted Scar"] = Color3.fromRGB(200, 110, 255), ["Forgotten Ruins"] = Color3.fromRGB(230, 200, 140),
}

local function new(class: string, props, children)
	local i = Instance.new(class)
	for k, v in props do if k ~= "Parent" then i[k] = v end end
	for _, c in children or {} do c.Parent = i end
	if props.Parent then i.Parent = props.Parent end
	return i
end
local function label(props)
	props.BackgroundTransparency = 1
	props.Font = props.Font or FONT
	props.TextColor3 = props.TextColor3 or Color3.fromRGB(255, 252, 240)
	if props.TextSize == nil then props.TextScaled = true end
	local l = new("TextLabel", props)
	new("UIStroke", { Thickness = 2, Color = Color3.fromRGB(25, 15, 45), Parent = l })
	return l
end

----------------------------------------------------------------------------- UI
local function buildGui()
	local pg = player:WaitForChild("PlayerGui")
	local sg = new("ScreenGui", { Name = "TMIA_World", ResetOnSpawn = false, DisplayOrder = 1, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = pg })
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
	-- painel da Corrupção (topo direito, abaixo dos botões)
	local p = new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, IS_TOUCH and 68 or 52), Size = UDim2.fromOffset(250, 56), BackgroundColor3 = Color3.fromRGB(28, 24, 52), BackgroundTransparency = 0.15, Parent = root }, {
		new("UICorner", { CornerRadius = UDim.new(0, 12) }), new("UIStroke", { Thickness = 2, Color = Color3.new(1, 1, 1), Transparency = 0.75 }),
	})
	ui.corrText = label({ Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -20, 0, 18), Text = "CORRUPTION", TextXAlignment = Enum.TextXAlignment.Left, Parent = p })
	local barBg = new("Frame", { Position = UDim2.fromOffset(10, 24), Size = UDim2.new(1, -20, 0, 10), BackgroundColor3 = Color3.fromRGB(15, 10, 25), BorderSizePixel = 0, Parent = p }, { new("UICorner", { CornerRadius = UDim.new(0, 5) }) })
	ui.corrFill = new("Frame", { Size = UDim2.fromScale(0.35, 1), BackgroundColor3 = Color3.fromRGB(200, 90, 255), BorderSizePixel = 0, Parent = barBg }, { new("UICorner", { CornerRadius = UDim.new(0, 5) }) })
	for _, t in Config.Corruption.Stages do
		new("Frame", { Position = UDim2.fromScale(t / 100, 0), Size = UDim2.new(0, 2, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.5, BorderSizePixel = 0, Parent = barBg })
	end
	ui.titanText = label({ Position = UDim2.fromOffset(10, 36), Size = UDim2.new(1, -20, 0, 16), Text = "", TextColor3 = Color3.fromRGB(255, 170, 200), TextXAlignment = Enum.TextXAlignment.Left, Parent = p })
	ui.corrPanel = p
	-- faixa de região
	ui.region = label({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 170), Size = UDim2.fromOffset(700, 44), Text = "", TextTransparency = 1, Parent = root })
	ui.regionSub = label({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 214), Size = UDim2.fromOffset(500, 22), Text = "", TextTransparency = 1, TextColor3 = Color3.fromRGB(220, 215, 240), Parent = root })
	-- painel de lore
	local lore = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.55), Size = UDim2.fromOffset(520, 200), BackgroundColor3 = Color3.fromRGB(40, 32, 24), BackgroundTransparency = 0.08, Visible = false, ZIndex = 6, Parent = root }, {
		new("UICorner", { CornerRadius = UDim.new(0, 14) }), new("UIStroke", { Thickness = 3, Color = Color3.fromRGB(200, 170, 110) }),
	})
	ui.loreTitle = label({ Position = UDim2.fromOffset(18, 12), Size = UDim2.new(1, -90, 0, 32), Text = "", TextColor3 = Color3.fromRGB(255, 220, 140), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 7, Parent = lore })
	ui.loreText = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 52), Size = UDim2.new(1, -36, 1, -64), Font = Enum.Font.GothamMedium, TextSize = 19, TextWrapped = true, TextColor3 = Color3.fromRGB(245, 235, 215), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 7, Text = "", Parent = lore })
	local close = new("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(IS_TOUCH and 54 or 40, IS_TOUCH and 54 or 40), Text = "X", Font = FONT, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = Color3.fromRGB(200, 80, 90), ZIndex = 7, Parent = lore }, { new("UICorner", { CornerRadius = UDim.new(0, 10) }) })
	close.Activated:Connect(function() lore.Visible = false end)
	ui.lore = lore
end

local function showRegion(name: string, first: boolean)
	local col = REGION_COL[name] or Color3.fromRGB(255, 252, 240)
	ui.region.Text = string.upper(name)
	ui.region.TextColor3 = col
	ui.regionSub.Text = first and "NEW REGION DISCOVERED" or ""
	for _, l in { ui.region, ui.regionSub } do
		l.TextTransparency = 0
		l:FindFirstChildOfClass("UIStroke").Transparency = 0
	end
	if first then Settings.Play("ping", 0.9, 0.6) end
	task.delay(first and 3.5 or 2, function()
		if ui.region.Text == string.upper(name) then
			for _, l in { ui.region, ui.regionSub } do
				TweenService:Create(l, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
				TweenService:Create(l:FindFirstChildOfClass("UIStroke"), TweenInfo.new(0.6), { Transparency = 1 }):Play()
			end
		end
	end)
end

----------------------------------------------------------------------------- POIs e marcador do objetivo
local function poiBillboard(part: BasePart)
	if part:FindFirstChild("POIGui") then return end
	local bb = new("BillboardGui", { Name = "POIGui", Size = UDim2.fromOffset(170, 30), StudsOffsetWorldSpace = Vector3.new(0, 9, 0), AlwaysOnTop = true, MaxDistance = 320, LightInfluence = 0, Parent = part })
	label({ Size = UDim2.fromScale(1, 1), Text = part:GetAttribute("POILabel") or "?", TextColor3 = part:GetAttribute("POIColor") or Color3.fromRGB(255, 240, 200), Parent = bb })
end

local waypoint: Part
local function buildWaypoint()
	waypoint = new("Part", { Name = "ObjectiveWaypoint", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1, Size = Vector3.one, Parent = workspace.CurrentCamera })
	local bb = new("BillboardGui", { Size = UDim2.fromOffset(90, 54), StudsOffsetWorldSpace = Vector3.new(0, 6, 0), AlwaysOnTop = true, LightInfluence = 0, Parent = waypoint })
	ui.wpArrow = label({ Size = UDim2.new(1, 0, 0, 30), Text = "▼", TextColor3 = Color3.fromRGB(255, 220, 90), Parent = bb })
	ui.wpDist = label({ Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 22), Text = "", TextColor3 = Color3.fromRGB(255, 240, 200), Parent = bb })
	ui.wpGui = bb
end

----------------------------------------------------------------------------- scanner
local SCAN_COL = { Crystal = Color3.fromRGB(70, 228, 215), CorruptedCrystal = Color3.fromRGB(180, 80, 255), Iron = Color3.fromRGB(230, 140, 70), Nest = Color3.fromRGB(255, 70, 160), Treasure = Color3.fromRGB(255, 215, 90) }
local function showScan(d)
	for _, f in d.Found or {} do
		local p = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, Transparency = 1, Size = Vector3.one, CFrame = CFrame.new(f.Position), Parent = workspace.CurrentCamera })
		local bb = new("BillboardGui", { Size = UDim2.fromOffset(120, 26), StudsOffsetWorldSpace = Vector3.new(0, 5, 0), AlwaysOnTop = true, LightInfluence = 0, Parent = p })
		label({ Size = UDim2.fromScale(1, 1), Text = "◆ " .. string.upper(f.Kind == "CorruptedCrystal" and "Corrupted" or f.Kind), TextColor3 = SCAN_COL[f.Kind] or Color3.new(1, 1, 1), Parent = bb })
		Debris:AddItem(p, 10)
	end
	Settings.Play("ping", 2, 0.5)
end

----------------------------------------------------------------------------- start
function M.Start(uiController, survival)
	if Config.Mode ~= "Survival" then return end
	UI, Survival = uiController, survival
	gs = Remotes.State()
	buildGui()
	buildWaypoint()
	for _, p in CollectionService:GetTagged("POI") do if p:IsA("BasePart") then poiBillboard(p) end end
	CollectionService:GetInstanceAddedSignal("POI"):Connect(function(p) if p:IsA("BasePart") then poiBillboard(p) end end)
	-- regiões
	local seen = {}
	local lastRegion = player:GetAttribute("Region")
	player:GetAttributeChangedSignal("Region"):Connect(function()
		local r = player:GetAttribute("Region")
		if type(r) ~= "string" or r == lastRegion then return end
		lastRegion = r
		if REGION_COL[r] then
			showRegion(r, not seen[r])
			seen[r] = true
		end
	end)
	Remotes.Get("Lore").OnClientEvent:Connect(function(title, text)
		if type(title) ~= "string" or type(text) ~= "string" then return end
		ui.loreTitle.Text = title
		ui.loreText.Text = text
		ui.lore.Visible = true
		Settings.Play("ping", 0.8, 0.5)
	end)
	Remotes.Get("FX").OnClientEvent:Connect(function(kind, data)
		if kind == "Scan" and type(data) == "table" then pcall(showScan, data) end
	end)
	-- pulsação local dos tecidos (só perto da câmera)
	local pulses = {}
	local function addPulse(p)
		if p:IsA("BasePart") then pulses[p] = p.Size end
	end
	for _, p in CollectionService:GetTagged("Pulse") do addPulse(p) end
	CollectionService:GetInstanceAddedSignal("Pulse"):Connect(addPulse)
	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		local cam = workspace.CurrentCamera.CFrame.Position
		local t = os.clock()
		for p, base in pulses do
			if p.Parent and (p.Position - cam).Magnitude < 160 and p.Transparency < 1 then
				local k = 1 + math.sin(t * 2.4 + p.Position.X) * 0.08
				p.Size = base * k
			end
		end
		acc += dt
		if acc < 0.2 then return end
		acc = 0
		-- painel da Corrupção
		local c = gs:GetAttribute("Corruption") or 0
		local st = STAGE[gs:GetAttribute("CorruptionStage") or 0] or STAGE[0]
		ui.corrText.Text = string.format("CORRUPTION %d%%  •  %s", math.floor(c + 0.5), st[1])
		ui.corrText.TextColor3 = st[2]
		ui.corrFill.Size = UDim2.fromScale(math.clamp(c / 100, 0.02, 1), 1)
		ui.corrFill.BackgroundColor3 = st[2]:Lerp(Color3.fromRGB(200, 90, 255), 0.4)
		ui.titanText.Text = string.format("TITAN ♥ %d%%   CORES %d/4   SHIELD %d", gs:GetAttribute("TitanHealth") or 40, gs:GetAttribute("VitalCores") or 0, gs:GetAttribute("BeaconShield") or 0)
		-- marcador do objetivo
		-- 2026-11-09: o objetivo da missão principal (servidor) tem prioridade sobre a sugestão de sobrevivência
		local qt = player:GetAttribute("QuestTarget")
		local target = (typeof(qt) == "Vector3" and qt) or (Survival and Survival.Target and Survival.Target())
		local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if target and r and (target - r.Position).Magnitude > 14 then
			ui.wpGui.Enabled = true
			waypoint.CFrame = CFrame.new(target)
			ui.wpDist.Text = string.format("%dm", math.floor((target - r.Position).Magnitude / 3.57))
		else
			ui.wpGui.Enabled = false
		end
	end)
end

return M
