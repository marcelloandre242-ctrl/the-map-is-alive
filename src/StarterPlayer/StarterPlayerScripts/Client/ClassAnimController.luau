--!strict
-- ClassAnimController (cliente): animações das classes com Animator/AnimationTracks.
-- • Postura (Idle) por classe quando o personagem está parado (prioridade Movement; para ao andar/pular).
-- • Ataque/Habilidade quando o SERVIDOR confirma (FX "ClassAnim" com UserId) — a animação nunca causa dano:
--   o dano já foi validado no servidor antes do aviso. Prioridades Action (ataque) e Action2 (habilidade).
-- • Reação ao dano (FX "PlayerHit", só o jogador atingido) sem interromper um ataque em curso.
-- Tracks em cache por Animator; personagens longe (>140 studs) não recebem postura (economia em celular).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Anims = require(ReplicatedStorage.Shared.AnimationDefinitions)

local M = {}
local player = Players.LocalPlayer

local animObjs: { [string]: Animation } = {}
local function animFor(id: string): Animation
	local a = animObjs[id]
	if not a then
		a = Instance.new("Animation")
		a.AnimationId = id
		animObjs[id] = a
	end
	return a
end

type CharState = { animator: Animator, tracks: { [string]: AnimationTrack }, idle: AnimationTrack?, idleClass: string?, busyUntil: number }
local states: { [Model]: CharState } = {}

local function stateOf(char: Model?): CharState?
	if not char then return nil end
	local st = states[char]
	if st and st.animator.Parent then return st end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if not animator then return nil end
	st = { animator = animator, tracks = {}, idle = nil, idleClass = nil, busyUntil = 0 }
	states[char] = st
	char.AncestryChanged:Connect(function(_, parent)
		if not parent then states[char] = nil end
	end)
	return st
end

local function track(st: CharState, clip: Anims.Clip, priority: Enum.AnimationPriority, looped: boolean): AnimationTrack?
	local t = st.tracks[clip.Id]
	if not t then
		local ok, res = pcall(function() return st.animator:LoadAnimation(animFor(clip.Id)) end)
		if not ok then return nil end
		t = res
		st.tracks[clip.Id] = t
	end
	t.Priority = priority
	t.Looped = looped
	return t
end

local function playOnce(st: CharState, clip: Anims.Clip, priority: Enum.AnimationPriority)
	local t = track(st, clip, priority, false)
	if not t then return end
	t:Play(0.06, 1, 1)
	-- acelera o clipe para a duração alvo (o comprimento só é conhecido depois de carregar)
	local len = t.Length
	if len <= 0 then
		task.delay(0.05, function()
			if t.IsPlaying and t.Length > 0 and clip.Length > 0 then t:AdjustSpeed(t.Length / clip.Length) end
		end)
	elseif clip.Length > 0 then
		t:AdjustSpeed(len / clip.Length)
	end
	st.busyUntil = os.clock() + math.max(0.2, clip.Length)
end

local function classOf(p: Player): string?
	local c = p:GetAttribute("Class")
	return (type(c) == "string" and c ~= "") and c or nil
end

local function onClassAnim(d)
	if type(d) ~= "table" or type(d.UserId) ~= "number" then return end
	local p = Players:GetPlayerByUserId(d.UserId)
	-- defesa/construção (o próprio jogador já tocou localmente a esquiva e o bloqueio, sem esperar a rede)
	if d.Kind == "Dodge" or d.Kind == "BlockStart" or d.Kind == "BlockEnd" or d.Kind == "Build" then
		local st0 = p and stateOf(p.Character)
		if not st0 then return end
		local mine = p == player
		if d.Kind == "Dodge" and not mine then
			playOnce(st0, Anims.Dodge, Enum.AnimationPriority.Action2)
		elseif d.Kind == "BlockStart" and not mine then
			local t = track(st0, Anims.Block, Enum.AnimationPriority.Action, true)
			if t then t:Play(0.1) end
		elseif d.Kind == "BlockEnd" then
			local t = st0.tracks[Anims.Block.Id]
			if t and t.IsPlaying then t:Stop(0.15) end
		elseif d.Kind == "Build" then
			playOnce(st0, Anims.Build, Enum.AnimationPriority.Action)
		end
		return
	end
	local cls = (type(d.Class) == "string" and d.Class) or (p and classOf(p))
	local set = cls and Anims.Classes[cls]
	local clip = set and set[d.Kind == "Ability" and "Ability" or "Attack"]
	local st = p and stateOf(p.Character)
	if not (st and clip) then return end
	if st.idle and st.idle.IsPlaying then st.idle:Stop(0.1) end
	playOnce(st, clip, d.Kind == "Ability" and Enum.AnimationPriority.Action2 or Enum.AnimationPriority.Action)
end

local function onHit()
	local st = stateOf(player.Character)
	if not st then return end
	if player:GetAttribute("Blocking") == true then
		playOnce(st, Anims.BlockHit, Enum.AnimationPriority.Action2) -- golpe aparado no escudo
		return
	end
	if os.clock() < st.busyUntil then return end
	playOnce(st, Anims.Hit, Enum.AnimationPriority.Action)
end

----------------------------------------------------------------------------- entrada de defesa (F / botão X / botão na tela)
local Config = require(ReplicatedStorage.Shared.GameConfig)
local UserInputService = game:GetService("UserInputService")
local blockingLocal = false
local localDodgeReady = 0

local function isGuardian(): boolean
	return player:GetAttribute("Class") == "Guardian"
end

local function dodge()
	if os.clock() < localDodgeReady then return end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local st = stateOf(char)
	if not (root and hum and st) or hum.Health <= 0 or hum.FloorMaterial == Enum.Material.Air then return end
	localDodgeReady = os.clock() + Config.Defense.DodgeCooldown
	Remotes.Get("Defend"):FireServer("Dodge")
	-- deslocamento local (o cliente é dono físico do próprio corpo); a invulnerabilidade é do servidor
	local dir = hum.MoveDirection.Magnitude > 0.1 and hum.MoveDirection.Unit or (root.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
	root.AssemblyLinearVelocity = dir * Config.Defense.DodgeSpeed + Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
	if st.idle and st.idle.IsPlaying then st.idle:Stop(0.05) end
	playOnce(st, Anims.Dodge, Enum.AnimationPriority.Action2)
end

local function blockStart()
	if blockingLocal then return end
	local st = stateOf(player.Character)
	if not st then return end
	blockingLocal = true
	Remotes.Get("Defend"):FireServer("BlockStart")
	local t = track(st, Anims.Block, Enum.AnimationPriority.Action, true)
	if t then t:Play(0.1) end
	-- solta sozinho no limite do servidor
	task.delay(Config.Defense.BlockMax + 0.05, function()
		if blockingLocal then
			blockingLocal = false
			if t and t.IsPlaying then t:Stop(0.15) end
		end
	end)
end

local function blockEnd()
	if not blockingLocal then return end
	blockingLocal = false
	Remotes.Get("Defend"):FireServer("BlockEnd")
	local st = stateOf(player.Character)
	local t = st and st.tracks[Anims.Block.Id]
	if t and t.IsPlaying then t:Stop(0.15) end
end

local function defendDown()
	if isGuardian() then blockStart() else dodge() end
end
local function defendUp()
	if isGuardian() then blockEnd() end
end

local function buildButton()
	if not UserInputService.TouchEnabled then return end
	local sg = Instance.new("ScreenGui")
	sg.Name = "TMIA_Defense"
	sg.ResetOnSpawn = false
	sg.DisplayOrder = 3
	local b = Instance.new("TextButton")
	b.Name = "Defend"
	b.AnchorPoint = Vector2.new(1, 1)
	b.Position = UDim2.new(1, -24, 1, -200)
	b.Size = UDim2.fromOffset(78, 78)
	b.BackgroundColor3 = Color3.fromRGB(40, 34, 70)
	b.BackgroundTransparency = 0.15
	b.TextColor3 = Color3.fromRGB(255, 250, 235)
	b.Font = Enum.Font.FredokaOne
	b.TextScaled = true
	local function label() b.Text = isGuardian() and "ESCUDO" or "ESQUIVA" end
	label()
	player:GetAttributeChangedSignal("Class"):Connect(label)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = b
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	pad.Parent = b
	b.MouseButton1Down:Connect(defendDown)
	b.MouseButton1Up:Connect(defendUp)
	b.Parent = sg
	sg.Parent = player:WaitForChild("PlayerGui")
end

-- postura parada por classe (todos os personagens perto da câmera)
local function updateIdles()
	local cam = workspace.CurrentCamera.CFrame.Position
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local st = stateOf(char)
		if root and hum and st then
			local cls = classOf(p)
			local set = cls and Anims.Classes[cls]
			local near = (root.Position - cam).Magnitude < 140
			local still = root.AssemblyLinearVelocity.Magnitude < 1.5 and hum.FloorMaterial ~= Enum.Material.Air and hum.Health > 0
			-- ferramenta de coleta na mão (machado/picareta/scanner): sem postura de classe, para a pose padrão de
			-- segurar ferramenta manter o cabo em pé (a postura de guarda cruzava a ferramenta no rosto)
			local held = char:FindFirstChildOfClass("Tool")
			local gathering = held ~= nil and held.Name ~= "Weapon"
			local want = near and still and set ~= nil and os.clock() > st.busyUntil and not gathering
			if st.idle and (st.idleClass ~= cls or not want) then
				if st.idle.IsPlaying then st.idle:Stop(0.25) end
				if st.idleClass ~= cls then st.idle = nil end
			end
			if want and set and set.Idle then
				if not st.idle then
					st.idle = track(st, set.Idle, Enum.AnimationPriority.Movement, true)
					st.idleClass = cls
				end
				if st.idle and not st.idle.IsPlaying then st.idle:Play(0.35, 1, 1) end
			end
		end
	end
end

local started = false
function M.Start()
	if started then return end
	started = true
	-- pré-carrega para a 1ª animação não atrasar
	task.spawn(function()
		local list = {}
		for _, set in Anims.Classes do for _, clip in set do table.insert(list, animFor(clip.Id)) end end
		for _, clip in { Anims.Hit, Anims.Dodge, Anims.Block, Anims.BlockHit, Anims.Build } do table.insert(list, animFor(clip.Id)) end
		pcall(function() ContentProvider:PreloadAsync(list) end)
	end)
	Remotes.Get("FX").OnClientEvent:Connect(function(kind, d)
		if kind == "ClassAnim" then onClassAnim(d)
		elseif kind == "PlayerHit" then onHit() end
	end)
	UserInputService.InputBegan:Connect(function(input, gp)
		if gp then return end
		if input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonX then defendDown() end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonX then defendUp() end
	end)
	player.CharacterAdded:Connect(function() blockingLocal = false end)
	task.spawn(buildButton)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.25 then return end
		acc = 0
		local ok, err = pcall(updateIdles)
		if not ok then warn("[ClassAnim] " .. tostring(err)) end
	end)
end

return M
