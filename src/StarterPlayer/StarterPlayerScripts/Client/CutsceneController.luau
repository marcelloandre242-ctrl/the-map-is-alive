--!strict
-- CutsceneController (cliente): abertura cinematográfica no MUNDO real, só na 1ª entrada (perfil: IntroSeen).
-- 1 Oceano (barco ao longe) → 2 Revelação do gigante → 3 Aproximação ao píer real → 4 Fade/desembarque →
-- 5 Chefe da vila (legendas) → 6 Praça + primeiro objetivo → controle volta.
-- Câmera só deste cliente (não afeta quem já está no mundo). PULAR a qualquer momento. Restauração garantida
-- (pcall + timeout) de câmera, controles e HUD mesmo se algo falhar. Rever pelo diário (botão REVER ABERTURA).
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Quests = require(ReplicatedStorage.Shared.QuestDefinitions)

local M = {}
local player = Players.LocalPlayer
local UI: any
local playing = false
local skipFlag = false
local token = 0

local function getControls(): any?
	local ok, mod = pcall(function()
		return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 5) :: ModuleScript) :: any
	end)
	return ok and mod and mod:GetControls() or nil
end

local gui: ScreenGui
local fade: Frame
local sub: TextLabel
local skipBtn: TextButton

local function buildGui()
	gui = Instance.new("ScreenGui")
	gui.Name = "TMIA_Cutscene"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 50
	gui.Enabled = false
	for _, y in { 0, 1 } do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0, y)
		bar.Position = UDim2.fromScale(0, y)
		bar.Size = UDim2.new(1, 0, 0.09, 0)
		bar.BackgroundColor3 = Color3.new(0, 0, 0)
		bar.BorderSizePixel = 0
		bar.Parent = gui
	end
	fade = Instance.new("Frame")
	fade.Size = UDim2.fromScale(1, 1)
	fade.BackgroundColor3 = Color3.new(0, 0, 0)
	fade.BackgroundTransparency = 1
	fade.BorderSizePixel = 0
	fade.ZIndex = 5
	fade.Parent = gui
	sub = Instance.new("TextLabel")
	sub.AnchorPoint = Vector2.new(0.5, 1)
	sub.Position = UDim2.new(0.5, 0, 0.88, 0)
	sub.Size = UDim2.new(0.86, 0, 0.12, 0)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.GothamMedium
	sub.TextScaled = true
	sub.TextWrapped = true
	sub.TextColor3 = Color3.fromRGB(255, 248, 230)
	sub.TextStrokeTransparency = 0.3
	sub.Text = ""
	sub.ZIndex = 6
	sub.Parent = gui
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = 30
	c.MinTextSize = 16
	c.Parent = sub
	skipBtn = Instance.new("TextButton")
	skipBtn.AnchorPoint = Vector2.new(1, 0)
	skipBtn.Position = UDim2.new(1, -18, 0.1, 6)
	skipBtn.Size = UDim2.fromOffset(120, 46)
	skipBtn.BackgroundColor3 = Color3.fromRGB(34, 28, 22)
	skipBtn.BackgroundTransparency = 0.2
	skipBtn.TextColor3 = Color3.fromRGB(255, 214, 110)
	skipBtn.Font = Enum.Font.FredokaOne
	skipBtn.TextSize = 22
	skipBtn.Text = "PULAR ▸"
	skipBtn.ZIndex = 7
	skipBtn.Parent = gui
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 10)
	cr.Parent = skipBtn
	skipBtn.Activated:Connect(function() skipFlag = true end)
	gui.Parent = player:WaitForChild("PlayerGui")
end

-- espera interrompível pelo PULAR
local function waitS(t: number): boolean
	local cam = workspace.CurrentCamera
	local t0 = os.clock()
	while os.clock() - t0 < t do
		if skipFlag then return false end
		if cam then cam.CameraType = Enum.CameraType.Scriptable end
		RunService.RenderStepped:Wait()
	end
	return not skipFlag
end

local function setFade(to: number, t: number)
	if t <= 0 then
		fade.BackgroundTransparency = to
		return
	end
	TweenService:Create(fade, TweenInfo.new(t), { BackgroundTransparency = to }):Play()
end

-- câmera em movimento suave entre dois enquadramentos; foco pode seguir um alvo móvel
local function shot(fromCF: CFrame, toCF: CFrame, dur: number, follow: (() -> Vector3)?): boolean
	local cam = workspace.CurrentCamera
	local t0 = os.clock()
	while os.clock() - t0 < dur do
		if skipFlag then return false end
		local a = math.clamp((os.clock() - t0) / dur, 0, 1)
		a = a * a * (3 - 2 * a)
		local cf = fromCF:Lerp(toCF, a)
		if follow then cf = CFrame.lookAt(cf.Position, follow()) end
		if cam then
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = cf
		end
		RunService.RenderStepped:Wait()
	end
	return true
end

local hidden: { [ScreenGui]: boolean } = {}
local hudConn: RBXScriptConnection? = nil
local function trackHide(g: Instance)
	if g:IsA("ScreenGui") and g ~= gui and g.Name ~= "ProximityPrompts" and g.Name ~= "Freecam" and g.Enabled then
		hidden[g] = true
		g.Enabled = false
	end
end
local function hideHud(on: boolean)
	if hudConn then
		hudConn:Disconnect()
		hudConn = nil
	end
	local pg = player:FindFirstChild("PlayerGui")
	if not pg then return end
	if on then
		for _, g in pg:GetChildren() do
			trackHide(g)
		end
		hudConn = pg.ChildAdded:Connect(function(g)
			task.defer(trackHide, g)
		end)
	else
		for g in hidden do if g.Parent then g.Enabled = true end end
		table.clear(hidden)
	end
end

local boat: Model? = nil
local function restore(controls: any?)
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Custom
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		cam.CameraSubject = hum
	else
		task.spawn(function()
			local ch = player.Character or player.CharacterAdded:Wait()
			local h = ch:WaitForChild("Humanoid", 5)
			if h and not playing and cam.CameraType == Enum.CameraType.Custom then
				cam.CameraSubject = h
			end
		end)
	end
	if controls then pcall(function() controls:Enable() end) end
	hideHud(false)
	if boat then boat:Destroy() boat = nil end
	if gui then
		sub.Text = ""
		fade.BackgroundTransparency = 1
		gui.Enabled = false
	end
	player:SetAttribute("InCutscene", nil)
	playing = false
end

local function waitForPier(timeout: number): (Instance?, CFrame?, CFrame?)
	local t0 = os.clock()
	while os.clock() - t0 < timeout do
		if skipFlag then return nil, nil, nil end
		local w = workspace:FindFirstChild("World")
		local lm = w and w:FindFirstChild("Landmarks")
		local pier = lm and lm:FindFirstChild("PierDeChegada")
		local arrival = pier and pier:GetAttribute("Arrival")
		local dock = pier and pier:GetAttribute("BoatDock")
		if pier and typeof(arrival) == "CFrame" and typeof(dock) == "CFrame" then
			return pier, arrival, dock
		end
		RunService.Heartbeat:Wait()
	end
	return nil, nil, nil
end

local function sequence(): boolean
	local pier, arrival, dock = waitForPier(12)
	if not pier or not arrival or not dock then
		if not skipFlag then
			warn("[Cutscene] PierDeChegada ou atributos Arrival/BoatDock não replicaram a tempo")
		end
		return false
	end
	local out = (Vector3.new(arrival.Position.X, 0, arrival.Position.Z - 20)).Unit
	local tangent = Vector3.new(-out.Z, 0, out.X)
	local sea = -40
	-- barco local (clone do atracado)
	local src = (pier:FindFirstChild("Boat") or pier:WaitForChild("Boat", 2)) :: Model?
	if src then
		boat = src:Clone()
		for _, p in (boat :: Model):GetDescendants() do if p:IsA("BasePart") then p.CanCollide = false p.CanQuery = false end end
		;(boat :: Model).Parent = workspace.CurrentCamera
	end
	local far = Vector3.new(0, sea + 1.2, 0) + Vector3.new(arrival.Position.X, 0, arrival.Position.Z) + out * 520
	local near = dock.Position + out * 60
	local boatPos = far
	local function placeBoat(p: Vector3)
		boatPos = p
		if boat then (boat :: Model):PivotTo(CFrame.lookAt(Vector3.new(p.X, sea + 1.2, p.Z), Vector3.new(p.X, sea + 1.2, p.Z) - out) ) end
	end
	placeBoat(far)
	local function boatFocus() return boatPos + Vector3.new(0, 4, 0) end
	-- 1) OCEANO
	setFade(0, 0)
	setFade(1, 1.6)
	sub.Text = ""
	local moving = true
	local tBoat0 = os.clock()
	task.spawn(function()
		while moving do
			local a = math.clamp((os.clock() - tBoat0) / 15, 0, 1)
			placeBoat(far:Lerp(near, a))
			RunService.RenderStepped:Wait()
		end
	end)
	local c1a = CFrame.lookAt(far + out * 40 + tangent * 35 + Vector3.new(0, 4, 0), far)
	local c1b = CFrame.lookAt(far + out * 20 + tangent * 26 + Vector3.new(0, 7, 0), far)
	if not shot(c1a, c1b, 5, boatFocus) then moving = false return true end
	-- 2) REVELAÇÃO: recua e sobe até o gigante inteiro caber no quadro
	local body = Vector3.new(0, 20, 20)
	local c2b = CFrame.lookAt(body + out * 1250 + tangent * 260 + Vector3.new(0, 330, 0), body)
	if not shot(CFrame.lookAt(boatPos + out * 30 + tangent * 30 + Vector3.new(0, 10, 0), body), c2b, 7) then moving = false return true end
	sub.Text = "As costas do Guardião — um arquipélago vivo sobre um gigante ancestral."
	if not waitS(2.5) then moving = false return true end
	sub.Text = ""
	-- 3) APROXIMAÇÃO: acompanha o barco até o píer real
	local c3a = CFrame.lookAt(near + out * 140 + tangent * 70 + Vector3.new(0, 40, 0), dock.Position)
	local c3b = CFrame.lookAt(dock.Position + out * 55 + tangent * 40 + Vector3.new(0, 18, 0), dock.Position)
	if not shot(c3a, c3b, 5, boatFocus) then moving = false return true end
	moving = false
	placeBoat(dock.Position)
	-- 4) DESEMBARQUE: fade
	setFade(0, 0.8)
	if not waitS(1.0) then return true end
	-- 5) CHEFE DA VILA
	local npc = nil
	for _, m in game:GetService("CollectionService"):GetTagged("GuideNPC") do npc = m break end
	local spawn = workspace.World:FindFirstChild("Village") and workspace.World.Village:FindFirstChild("VillageSpawn")
	local cPos = npc and (npc :: Model):GetPivot().Position or Vector3.new(14, 19, 112)
	local plaza = spawn and (spawn :: BasePart).Position or Vector3.new(0, 13, 122)
	-- câmera sempre DE FRENTE para o chefe (ele gira para encarar quem chega perto): usa para onde o rosto aponta
	local head = npc and (npc :: Model):FindFirstChild("Head") :: BasePart?
	local look = npc and (npc :: Model):GetPivot().LookVector or Vector3.new(0, 0, 1)
	local dir = Vector3.new(look.X, 0, look.Z)
	dir = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(0, 0, 1)
	local faceAt = head and head.Position or (cPos + Vector3.new(0, 2.5, 0))
	local camChief = CFrame.lookAt(faceAt + dir * 9 + Vector3.new(0, 0.8, 0), faceAt - Vector3.new(0, 0.6, 0))
	workspace.CurrentCamera.CFrame = camChief
	setFade(1, 0.9)
	local lines = Quests.ChiefLines.Intro
	for i = 1, math.min(5, #lines) do
		sub.Text = "Velho Musgo: " .. lines[i]
		if not shot(camChief, camChief * CFrame.new(0, 0, -0.8), 3.3) then return true end
		camChief = camChief * CFrame.new(0, 0, -0.8)
	end
	sub.Text = "Velho Musgo: Venham. Há muito que precisam descobrir."
	if not waitS(2.6) then return true end
	-- 6) PRAÇA + primeiro objetivo
	sub.Text = ""
	local c6 = CFrame.lookAt(plaza + Vector3.new(26, 22, 26), plaza)
	if not shot(camChief, c6, 3) then return true end
	if UI and UI.Banner then UI.Banner("OBJETIVO: CONVERSE COM O CHEFE DA VILA", Color3.fromRGB(255, 214, 110), 4) end
	waitS(1.2)
	return true
end

function M.Play(preControls: any?)
	if playing then return end
	playing = true
	skipFlag = false
	token += 1
	local my = token
	local controls = preControls
	if controls then
		pcall(function() controls:Disable() end)
	else
		task.spawn(function()
			local c = getControls()
			if c then
				controls = c
				if playing and token == my then
					pcall(function() c:Disable() end)
				end
			end
		end)
	end
	player:SetAttribute("InCutscene", true) -- música de cutscene (MusicController)
	hideHud(true)
	skipBtn.Visible = true
	gui.Enabled = true
	workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
	-- segurança: nunca prende o jogador
	task.delay(65, function() if playing and token == my then restore(controls or getControls()) end end)
	local ok, result = pcall(sequence)
	if not ok then warn("[Cutscene] " .. tostring(result)) end
	restore(controls or getControls())
	if (ok and result == true) or skipFlag then
		Remotes.Get("Intro"):FireServer("Done")
	end
end

local started = false
function M.Start(uiController)
	if started then return end
	started = true
	UI = uiController
	buildGui()
	UserInputService.InputBegan:Connect(function(input)
		if playing and input.KeyCode == Enum.KeyCode.ButtonB then skipFlag = true end
	end)
	-- botão REVER ABERTURA no diário de missões
	task.spawn(function()
		local qg = player:WaitForChild("PlayerGui"):WaitForChild("TMIA_Quests", 20)
		local j = qg and qg:WaitForChild("Journal", 5)
		if not j then return end
		local b = Instance.new("TextButton")
		b.Name = "ReplayIntro"
		b.AnchorPoint = Vector2.new(1, 0)
		b.Position = UDim2.new(1, -64, 0, 14)
		b.Size = UDim2.fromOffset(170, 38)
		b.BackgroundColor3 = Color3.fromRGB(70, 56, 40)
		b.TextColor3 = Color3.fromRGB(255, 230, 170)
		b.Font = Enum.Font.FredokaOne
		b.TextSize = 18
		b.Text = "REVER ABERTURA"
		b.Parent = j
		local cr = Instance.new("UICorner") cr.CornerRadius = UDim.new(0, 8) cr.Parent = b
		b.Activated:Connect(function()
			(j :: GuiObject).Visible = false
			task.spawn(M.Play)
		end)
	end)
	-- QA (só Studio): tocar a abertura pelo atributo local QAPlayIntro, sem clicar na tela
	if game:GetService("RunService"):IsStudio() then
		player:GetAttributeChangedSignal("QAPlayIntro"):Connect(function()
			if player:GetAttribute("QAPlayIntro") then task.spawn(M.Play) end
		end)
	end
	-- 1ª entrada: inicia imediatamente ao entrar no jogo sem piscar a vila/HUD antes da abertura
	task.spawn(function()
		local seen = player:GetAttribute("IntroSeen")
		if seen == true then return end
		local controls: any? = nil
		local curtainDone = false
		task.spawn(function()
			local c = getControls()
			if c then
				controls = c
				if not curtainDone and player:GetAttribute("IntroSeen") ~= true then
					pcall(function() c:Disable() end)
				end
			end
		end)
		player:SetAttribute("InCutscene", true)
		hideHud(true)
		sub.Text = ""
		fade.BackgroundTransparency = 0
		skipBtn.Visible = false
		gui.Enabled = true
		workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
		if seen == nil then
			local t0 = os.clock()
			local conn = player:GetAttributeChangedSignal("IntroSeen"):Connect(function()
				seen = player:GetAttribute("IntroSeen")
			end)
			while seen == nil and os.clock() - t0 < 10 do
				workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
				RunService.RenderStepped:Wait()
				seen = player:GetAttribute("IntroSeen")
			end
			conn:Disconnect()
		end
		curtainDone = true
		if seen == true then
			restore(controls or getControls())
			return
		end
		M.Play(controls)
	end)
end

return M
