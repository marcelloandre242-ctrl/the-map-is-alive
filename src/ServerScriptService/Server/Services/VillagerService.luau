--!strict
-- VillagerService (Fase 5): moradores da vila com rotina ligada ao RELÓGIO GLOBAL (Shared.WorldClock).
-- Mercadora na barraca, ferreiro na bigorna, guardas patrulhando (com tocha à noite), moradores circulando
-- entre poço/horta/varal/mercado. À noite os civis voltam para dentro de casa. Servidor move (Pathfinding
-- + MoveTo, rede do servidor); animação de andar/parado tocada no servidor (replica). Conversa por
-- ProximityPrompt com rate limit. Nada é salvo: posições derivam da hora atual.
local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local WorldClock = require(ReplicatedStorage.Shared.WorldClock)
local Util = require(script.Parent.Parent.Util)

local Service = {}

local WALK_ANIM = "rbxassetid://507777826" -- R15 walk (Roblox)
local IDLE_ANIM = "rbxassetid://507766388" -- R15 idle (Roblox)
local WORK_ANIM = "rbxassetid://103189894385426" -- Build (AnimationDefinitions)

type Role = "Merchant" | "Smith" | "Guard" | "Villager"
type Spec = {
	name: string,
	role: Role,
	home: string?, -- casa em Village.VilaNova
	skin: Color3, shirt: Color3, pants: Color3,
	hair: Color3?,
	scale: number?,
	lines: { string },
}

local rgb = Color3.fromRGB
local SPECS: { Spec } = {
	{ name = "Lia, a mercadora", role = "Merchant", home = "Casa_Mercador", skin = rgb(234, 190, 150), shirt = rgb(180, 60, 70), pants = rgb(90, 60, 50), hair = rgb(120, 60, 30),
		lines = { "Frutas frescas da Floresta! Bem, quase frescas.", "Desde que o gigante se mexeu, ninguém vem mais das Highlands.", "Purifique as ilhas e os mercadores voltam, prometo." } },
	{ name = "Bruno, o ferreiro", role = "Smith", home = "Casa_Colina", skin = rgb(160, 110, 80), shirt = rgb(70, 70, 76), pants = rgb(60, 45, 35), hair = rgb(40, 30, 26),
		lines = { "Ferro bom vem das Ruínas. Ferro ruim vem de quem não sabe forjar.", "Essa forja nunca apaga. Nem quando a terra treme.", "Traga pedra e madeira, e você constrói qualquer coisa." } },
	{ name = "Guarda Tomás", role = "Guard", skin = rgb(204, 142, 105), shirt = rgb(60, 90, 140), pants = rgb(50, 50, 60),
		lines = { "Fique dentro da vila à noite. Lá fora a corrupção acorda.", "Vi luzes roxas perto da Scar.", "Nada passa por mim. Bom, quase nada." } },
	{ name = "Guarda Ina", role = "Guard", hair = rgb(30, 24, 22), skin = rgb(120, 82, 60), shirt = rgb(60, 90, 140), pants = rgb(50, 50, 60),
		lines = { "O sino acalma o gigante. Use com sabedoria.", "Patrulho a estrada até o píier todas as noites.", "Se ouvir o tambor, corra para o abrigo." } },
	{ name = "Tia Rosa", role = "Villager", home = "Casa_Musgo", skin = rgb(240, 200, 170), shirt = rgb(120, 160, 90), pants = rgb(150, 110, 80), hair = rgb(200, 200, 205),
		lines = { "A horta cresceu mais depois que você purificou a floresta!", "Meu avô dizia que o gigante sonha com a gente.", "Água do poço é a melhor da ilha." } },
	{ name = "Pip", role = "Villager", home = "Casa_Pequena", skin = rgb(250, 210, 180), shirt = rgb(240, 180, 60), pants = rgb(70, 110, 170), scale = 0.75, hair = rgb(230, 150, 60),
		lines = { "Quando eu crescer vou ser Guardião!", "Sabia que o gigante tem cosquinha nas costas?", "Shhh! Acho que ouvi ele roncar." } },
}

type NPC = { spec: Spec, model: Model, hum: Humanoid, root: BasePart, walk: AnimationTrack?, idle: AnimationTrack?, work: AnimationTrack?, torch: BasePart?, goal: string, busy: boolean, lastTalk: { [Player]: number } }
local npcs: { NPC } = {}
local folder: Folder? = nil
local started = false

----------------------------------------------------------------------------- pontos da vila (lidos em runtime)
local function vila(): Instance?
	local w = workspace:FindFirstChild("World")
	local v = w and w:FindFirstChild("Village")
	return v and v:FindFirstChild("VilaNova")
end

local function partPos(model: Instance?, name: string, offset: CFrame?): Vector3?
	local p = model and model:FindFirstChild(name, true)
	if p and p:IsA("BasePart") then
		return (p.CFrame * (offset or CFrame.identity)).Position
	end
	return nil
end

local function homeInside(spec: Spec): Vector3?
	local vn = vila()
	local h = vn and spec.home and vn:FindFirstChild(spec.home)
	return h and partPos(h, "Floor", CFrame.new(0, 3, 0)) or nil
end

-- pontos de interesse úteis para passeio (presentes só se a vila nova existir)
local function wanderPoints(): { Vector3 }
	local vn = vila()
	local out = {}
	if not vn then return out end
	for _, c in vn:GetChildren() do
		if c:IsA("Model") then
			local p: Vector3? = nil
			if c.Name == "Poco" then p = partPos(c, "Ring", CFrame.new(0, 0, 0)) and (partPos(c, "Ring") :: Vector3) + Vector3.new(4.5, 0, 0)
			elseif c.Name == "Horta" then p = partPos(c, "Bed", CFrame.new(6.5, 0, 0))
			elseif c.Name == "MarketStall" then p = partPos(c, "Counter", CFrame.new(0, 0, -3.5))
			elseif c.Name == "Varal" then p = partPos(c, "PostA", CFrame.new(2, 0, 2))
			end
			if p then table.insert(out, p) end
		end
	end
	local plaza = workspace.World.Village:FindFirstChild("Plaza")
	if plaza and plaza:IsA("BasePart") then
		table.insert(out, plaza.Position + Vector3.new(-12, 0, -6))
		table.insert(out, plaza.Position + Vector3.new(10, 0, 12))
	end
	return out
end

local function guardRoute(i: number): { Vector3 }
	local plaza = workspace.World.Village:FindFirstChild("Plaza")
	local c = (plaza and plaza:IsA("BasePart")) and plaza.Position or Vector3.new(0, 13, 90)
	local r = 40
	local pts = {}
	for k = 0, 5 do
		local a = (k / 6 + (i - 1) * 0.5) * math.pi * 2
		table.insert(pts, c + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
	end
	return pts
end

----------------------------------------------------------------------------- movimento
local function setAnim(n: NPC, walking: boolean)
	if n.walk and n.idle then
		if walking and not n.walk.IsPlaying then n.walk:Play(0.2) n.idle:Stop(0.2)
		elseif not walking and not n.idle.IsPlaying then n.idle:Play(0.2) n.walk:Stop(0.2) end
	end
end

local function moveStep(n: NPC, target: Vector3, timeout: number): boolean
	n.hum:MoveTo(target)
	local t0 = os.clock()
	while n.model.Parent and os.clock() - t0 < timeout do
		local flat = Vector3.new(target.X - n.root.Position.X, 0, target.Z - n.root.Position.Z)
		if flat.Magnitude < 2.5 then return true end
		task.wait(0.25)
		if os.clock() - t0 > 1 and n.root.AssemblyLinearVelocity.Magnitude < 0.5 then
			n.hum.Jump = true
			n.hum:MoveTo(target)
		end
	end
	return false
end

local function walkTo(n: NPC, target: Vector3)
	setAnim(n, true)
	local path = PathfindingService:CreatePath({ AgentRadius = 1.6, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 6 })
	local ok = pcall(function() path:ComputeAsync(n.root.Position, target) end)
	local arrived = false
	if ok and path.Status == Enum.PathStatus.Success then
		arrived = true
		for _, wp in path:GetWaypoints() do
			if not n.model.Parent then return end
			if wp.Action == Enum.PathWaypointAction.Jump then n.hum.Jump = true end
			if not moveStep(n, wp.Position, 4) then arrived = false break end
		end
	else
		arrived = moveStep(n, target, 12)
	end
	if not arrived and n.model.Parent then
		-- preso: reposiciona discretamente no destino (evita NPC empacado para sempre)
		n.model:PivotTo(CFrame.new(target + Vector3.new(0, 3, 0)) * n.root.CFrame.Rotation)
	end
	setAnim(n, false)
end

local function face(n: NPC, at: Vector3)
	local p = n.root.Position
	local look = Vector3.new(at.X, p.Y, at.Z)
	if (look - p).Magnitude > 0.1 then n.root.CFrame = CFrame.lookAt(p, look) end
end

----------------------------------------------------------------------------- criação
local function weldTo(part: BasePart, to: BasePart, offset: CFrame)
	part.CFrame = to.CFrame * offset
	part.Anchored = false
	part.CanCollide = false
	part.Massless = true
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = to, part
	w.Parent = part
end

local function prop(model: Model, name: string, size: Vector3, color: Color3, mat: Enum.Material, to: string, offset: CFrame): BasePart?
	local base = model:FindFirstChild(to)
	if not (base and base:IsA("BasePart")) then return nil end
	local p = Instance.new("Part")
	p.Name = name
	p.Size, p.Color, p.Material = size, color, mat
	p.CanQuery, p.CanTouch = false, false
	weldTo(p, base, offset)
	p.Parent = model
	return p
end

local function dress(n: NPC)
	local m, role = n.model, n.spec.role
	-- cabelo (topo + nuca) e cinto: cada morador com silhueta própria
	local hc = n.spec.hair
	if hc and role ~= "Guard" then
		prop(m, "Hair", Vector3.new(1.32, 0.45, 1.32), hc, Enum.Material.SmoothPlastic, "Head", CFrame.new(0, 0.5, 0.05))
		prop(m, "HairBack", Vector3.new(1.25, 0.9, 0.35), hc, Enum.Material.SmoothPlastic, "Head", CFrame.new(0, 0.05, 0.55))
	elseif hc then
		prop(m, "HairBack", Vector3.new(1.2, 0.6, 0.3), hc, Enum.Material.SmoothPlastic, "Head", CFrame.new(0, 0, 0.55))
	end
	prop(m, "Belt", Vector3.new(2.05, 0.25, 1.1), n.spec.pants:Lerp(Color3.new(0, 0, 0), 0.4), Enum.Material.Leather, "LowerTorso", CFrame.new(0, 0.25, 0))
	if role == "Guard" then
		prop(m, "Helmet", Vector3.new(1.3, 0.5, 1.3), rgb(120, 124, 136), Enum.Material.Metal, "Head", CFrame.new(0, 0.62, 0))
		prop(m, "Spear", Vector3.new(0.25, 7, 0.25), rgb(110, 80, 50), Enum.Material.Wood, "RightHand", CFrame.new(0, 1.2, 0))
		local torch = prop(m, "Torch", Vector3.new(0.5, 0.6, 0.5), rgb(255, 170, 70), Enum.Material.Neon, "LeftHand", CFrame.new(0, 0.6, -0.3))
		if torch then
			local l = Instance.new("PointLight")
			l.Color, l.Range, l.Brightness, l.Shadows = rgb(255, 170, 80), 16, 1.6, false
			l.Parent = torch
			n.torch = torch
		end
	elseif role == "Smith" then
		prop(m, "Apron", Vector3.new(1.7, 1.9, 0.2), rgb(110, 75, 45), Enum.Material.Leather, "UpperTorso", CFrame.new(0, -0.3, -0.55))
		prop(m, "Hammer", Vector3.new(0.3, 1.6, 0.3), rgb(90, 70, 50), Enum.Material.Wood, "RightHand", CFrame.new(0, 0.4, -0.2))
	elseif role == "Merchant" then
		prop(m, "Scarf", Vector3.new(1.3, 0.5, 1.3), rgb(240, 200, 80), Enum.Material.Fabric, "Head", CFrame.new(0, 0.55, 0))
	elseif n.spec.name == "Tia Rosa" then
		prop(m, "StrawHat", Vector3.new(2.4, 0.25, 2.4), rgb(230, 200, 120), Enum.Material.Fabric, "Head", CFrame.new(0, 0.7, 0))
		prop(m, "Basket", Vector3.new(1, 0.7, 0.8), rgb(170, 120, 70), Enum.Material.Wood, "LeftHand", CFrame.new(0, -0.5, 0))
	end
end

local function spawnNPC(spec: Spec, at: Vector3): NPC?
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = spec.skin
	desc.LeftArmColor, desc.RightArmColor = spec.skin, spec.skin
	desc.TorsoColor = spec.shirt
	desc.LeftLegColor, desc.RightLegColor = spec.pants, spec.pants
	local s = spec.scale or 1
	desc.HeightScale, desc.WidthScale, desc.DepthScale, desc.HeadScale = s, s, s, math.min(1, s * 1.15)
	local okM, model = pcall(function() return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15) end)
	if not okM or not model then
		warn("[Villager] falha ao criar " .. spec.name .. ": " .. tostring(model))
		return nil
	end
	local m = model :: Model
	m.Name = spec.name
	local hum = m:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = m:FindFirstChild("HumanoidRootPart") :: BasePart
	if not hum or not root then m:Destroy() return nil end
	local anim = m:FindFirstChild("Animate")
	if anim then anim:Destroy() end
	hum.DisplayName = spec.name
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	hum.NameDisplayDistance = 45
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.MaxHealth, hum.Health = 1e6, 1e6
	hum.BreakJointsOnDeath = false
	hum.WalkSpeed = spec.role == "Guard" and 9 or 7
	m:PivotTo(CFrame.new(at + Vector3.new(0, 4, 0)))
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- StreamingEnabled: morador chega inteiro
	m:SetAttribute("Villager", true)
	m:SetAttribute("Role", spec.role)
	m.Parent = folder
	pcall(function() root:SetNetworkOwner(nil) end)
	local n: NPC = { spec = spec, model = m, hum = hum, root = root, goal = "", busy = false, lastTalk = {} }
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = hum
	local function load(id: string, prio: Enum.AnimationPriority, loop: boolean): AnimationTrack?
		local a = Instance.new("Animation")
		a.AnimationId = id
		local ok, tr = pcall(function() return (animator :: Animator):LoadAnimation(a) end)
		if ok and tr then tr.Priority = prio tr.Looped = loop return tr end
		return nil
	end
	n.walk = load(WALK_ANIM, Enum.AnimationPriority.Movement, true)
	n.idle = load(IDLE_ANIM, Enum.AnimationPriority.Idle, true)
	if spec.role == "Smith" then n.work = load(WORK_ANIM, Enum.AnimationPriority.Action, false) end
	dress(n)
	-- conversa
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = "Conversar"
	pp.ObjectText = spec.name
	pp.MaxActivationDistance = 10
	pp.RequiresLineOfSight = false
	pp.Parent = root
	pp.Triggered:Connect(function(player: Player)
		if not Util.RateLimit(player, "VillagerTalk", 1, 2) then return end
		local last = n.lastTalk[player] or 0
		if os.clock() - last < 2 then return end
		n.lastTalk[player] = os.clock()
		local pr = Util.Root(player)
		if pr then face(n, pr.Position) end
		local line = spec.lines[math.random(1, #spec.lines)]
		Util.Notify(player, spec.name .. ": " .. line, "good", 4)
	end)
	table.insert(npcs, n)
	return n
end

----------------------------------------------------------------------------- vida social: balão de fala e atenção ao jogador
local function nearestPlayer(pos: Vector3, range: number): BasePart?
	local best, bd = nil, range
	for _, p in Players:GetPlayers() do
		local r = Util.Root(p)
		if r then
			local d = (r.Position - pos).Magnitude
			if d < bd then best, bd = r, d end
		end
	end
	return best
end

local function bubble(head: BasePart?, text: string, secs: number)
	if not head then return end
	local old = head:FindFirstChild("SpeechBubble")
	if old then old:Destroy() end
	local bb = Instance.new("BillboardGui")
	bb.Name = "SpeechBubble"
	bb.Size = UDim2.fromOffset(240, 60)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
	bb.MaxDistance = 45
	bb.AlwaysOnTop = false
	local f = Instance.new("TextLabel")
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = Color3.fromRGB(255, 252, 240)
	f.BackgroundTransparency = 0.08
	f.TextColor3 = Color3.fromRGB(40, 30, 30)
	f.Font = Enum.Font.GothamMedium
	f.TextScaled = true
	f.TextWrapped = true
	f.Text = text
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 12)
	c.Parent = f
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8), UDim.new(0, 4), UDim.new(0, 4)
	pad.Parent = f
	f.Parent = bb
	bb.Parent = head
	task.delay(secs, function() if bb.Parent then bb:Destroy() end end)
end

local lastBubble: { [Model]: number } = {}
-- se um jogador chega perto: para, vira para ele e (às vezes) comenta algo. Devolve true se interagiu.
local function socialPause(n: NPC): boolean
	local pr = nearestPlayer(n.root.Position, 9)
	if not pr then return false end
	n.hum:MoveTo(n.root.Position)
	setAnim(n, false)
	local p = n.root.Position
	n.root.CFrame = CFrame.lookAt(p, Vector3.new(pr.Position.X, p.Y, pr.Position.Z))
	local now = os.clock()
	if now - (lastBubble[n.model] or 0) > 25 then
		lastBubble[n.model] = now
		bubble(n.model:FindFirstChild("Head") :: BasePart?, n.spec.lines[math.random(1, #n.spec.lines)], 5)
	end
	task.wait(2.5)
	return true
end

-- chefe: idle animado e cabeça acompanhando quem chega perto
local function elderLife()
	local TweenService = game:GetService("TweenService")
	local npc = game:GetService("CollectionService"):GetTagged("GuideNPC")[1]
	local hum = npc and npc:FindFirstChildOfClass("Humanoid")
	local head = npc and npc:FindFirstChild("Head")
	local neck = head and head:FindFirstChild("Neck")
	if not (hum and head and head:IsA("BasePart")) then return end
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = hum
	local a = Instance.new("Animation")
	a.AnimationId = IDLE_ANIM
	local ok, tr = pcall(function() return (animator :: Animator):LoadAnimation(a) end)
	if ok and tr then tr.Looped = true tr:Play() tr:AdjustSpeed(0.7) end
	local rootPart = npc.PrimaryPart
	if not rootPart then return end
	-- rig novo (AnimationConstraint) não tem Motor6D no pescoço: gira o corpo (raiz ancorada), com limite e suavidade
	local motor = (neck and neck:IsA("Motor6D")) and neck or nil
	local base = motor and motor.C0 or rootPart.CFrame
	local lastYaw = 0
	while npc.Parent do
		task.wait(0.4)
		local pr = nearestPlayer(head.Position, 18)
		local yaw = 0
		if pr then
			local rel = base:PointToObjectSpace(pr.Position)
			if motor then rel = rootPart.CFrame:PointToObjectSpace(pr.Position) end
			yaw = math.clamp(math.atan2(-rel.X, -rel.Z), motor and -1.0 or -1.4, motor and 1.0 or 1.4)
		end
		if math.abs(yaw - lastYaw) > 0.05 then
			lastYaw = yaw
			if motor then
				TweenService:Create(motor, TweenInfo.new(0.4, Enum.EasingStyle.Sine), { C0 = base * CFrame.Angles(0, yaw, 0) }):Play()
			else
				TweenService:Create(rootPart, TweenInfo.new(0.6, Enum.EasingStyle.Sine), { CFrame = base * CFrame.Angles(0, yaw, 0) }):Play()
			end
		end
	end
end

----------------------------------------------------------------------------- rotinas
local function hour(): number
	return WorldClock.Hour(Util.State())
end

local function isNight(h: number): boolean
	return h >= 19.5 or h < 6
end

----------------------------------------------------------------------------- reação ao gigante e ao anoitecer
local PANIC_CIV = "O gigante está se mexendo! Para dentro!"
local PANIC_GUARD = "Todos para os abrigos!"
local DUSK_LINE = "Está escurecendo... hora de ir para casa."
local panicUntil = 0

local function giantHead(): Vector3?
	local w = workspace:FindFirstChild("World")
	local c = w and w:FindFirstChild("Creature")
	local h = c and c:FindFirstChild("Head")
	return h and (h :: any):GetPivot().Position or nil
end

-- um passo da reação: civis correm para casa, guardas encaram o gigante e gritam o aviso
local function panicStep(n: NPC)
	if n.spec.role == "Guard" then
		n.hum:MoveTo(n.root.Position)
		setAnim(n, false)
		local g = giantHead()
		if g then face(n, g) end
		task.wait(2)
		return
	end
	local home = homeInside(n.spec)
	if home and n.goal ~= "home" then
		n.goal = "home"
		local ws = n.hum.WalkSpeed
		n.hum.WalkSpeed = 15
		walkTo(n, home)
		n.hum.WalkSpeed = ws
	end
	task.wait(2)
end

local function shoutAll(kind: string)
	for _, n in npcs do
		local head = n.model:FindFirstChild("Head") :: BasePart?
		if kind == "panic" then
			n.goal = ""
			bubble(head, n.spec.role == "Guard" and PANIC_GUARD or PANIC_CIV, 4)
		elseif kind == "dusk" and n.spec.role ~= "Guard" then
			bubble(head, DUSK_LINE, 4)
		end
	end
end

local function brain(n: NPC, index: number)
	local rng = Random.new(index * 97)
	local route = guardRoute(index)
	local step = 1
	while n.model.Parent do
		local ok, err = pcall(function()
			local h = hour()
			local night = isNight(h)
			if n.torch then n.torch.Transparency = night and 0 or 1 local l = n.torch:FindFirstChildOfClass("PointLight") if l then l.Enabled = night end end
			local role = n.spec.role
			if os.clock() < panicUntil then
				panicStep(n)
			elseif not night and socialPause(n) then
				n.goal = "" -- volta ao posto/rotina depois da conversa
			elseif role == "Guard" then
				walkTo(n, route[step])
				step = step % #route + 1
				task.wait(rng:NextNumber(2, 5))
			elseif night or (role ~= "Villager" and h >= 18) then
				local home = homeInside(n.spec)
				if home and n.goal ~= "home" then
					n.goal = "home"
					walkTo(n, home)
				end
				task.wait(5)
			elseif role == "Merchant" then
				local vn = vila()
				local stall = vn and vn:FindFirstChild("MarketStall")
				local spot = stall and partPos(stall, "Counter", CFrame.new(0, 0, 2.6))
				if spot and n.goal ~= "work" then
					n.goal = "work"
					walkTo(n, spot)
					face(n, (partPos(stall, "Counter") :: Vector3))
					local c = partPos(stall, "Counter", CFrame.new(0, 0, -6))
					if c then face(n, c) end
				end
				task.wait(5)
			elseif role == "Smith" then
				local vn = vila()
				local f = vn and vn:FindFirstChild("Ferraria")
				local spot = f and partPos(f, "AnvilBase", CFrame.new(0, 0, 2.2))
				if spot and n.goal ~= "work" then
					n.goal = "work"
					walkTo(n, spot)
					local a = partPos(f, "Anvil")
					if a then face(n, a) end
				end
				if n.work then n.work:Play(0.1) end
				local anvil = f and f:FindFirstChild("Anvil")
				if anvil and anvil:IsA("BasePart") then
					-- faíscas: emissor fixo na bigorna, ligado por um instante (Enabled replica; sem tráfego extra)
					local e = anvil:FindFirstChild("Sparks") :: ParticleEmitter?
					if not e then
						local pe = Instance.new("ParticleEmitter")
						pe.Name = "Sparks"
						pe.Enabled = false
						pe.LightEmission = 1
						pe.Color = ColorSequence.new(rgb(255, 200, 90), rgb(255, 90, 30))
						pe.Size = NumberSequence.new(0.18, 0)
						pe.Lifetime = NumberRange.new(0.3, 0.6)
						pe.Speed = NumberRange.new(8, 14)
						pe.SpreadAngle = Vector2.new(60, 60)
						pe.Acceleration = Vector3.new(0, -30, 0)
						pe.Rate = 60
						pe.EmissionDirection = Enum.NormalId.Top
						pe.Parent = anvil
						e = pe
					end
					local em = e :: ParticleEmitter
					task.delay(0.35, function() em.Enabled = true task.wait(0.15) em.Enabled = false end)
				end
				task.wait(rng:NextNumber(2.5, 4))
			else -- morador
				local pts = wanderPoints()
				if #pts > 0 then
					n.goal = "wander"
					walkTo(n, pts[rng:NextInteger(1, #pts)])
				end
				task.wait(rng:NextNumber(4, 9))
			end
		end)
		if not ok then
			warn("[Villager] " .. n.spec.name .. ": " .. tostring(err))
			task.wait(3)
		end
	end
end

function Service.Init(_deps: any) end

function Service.Start()
	if started or Config.Mode ~= "Survival" then return end
	started = true
	task.spawn(function()
		local w = workspace:WaitForChild("World", 30)
		local v = w and w:WaitForChild("Village", 30)
		if not v or not v:FindFirstChild("VilaNova") then
			warn("[Villager] Village.VilaNova ausente; moradores desativados")
			return
		end
		local f = Instance.new("Folder")
		f.Name = "Villagers"
		f.Parent = workspace
		folder = f
		local plaza = v:FindFirstChild("Plaza")
		local c = (plaza and plaza:IsA("BasePart")) and plaza.Position or Vector3.new(0, 13, 90)
		for i, spec in SPECS do
			local at = c + Vector3.new(math.cos(i) * 18, 2, math.sin(i) * 18)
			local n = spawnNPC(spec, at)
			if n then
				task.spawn(brain, n, i)
			end
			task.wait(0.2)
		end
		Players.PlayerRemoving:Connect(function(p)
			for _, n in npcs do n.lastTalk[p] = nil end
		end)
		-- gigante agitado (evento do LivingWorldDirector) e anoitecer
		local gs = Util.State()
		gs:GetAttributeChangedSignal("ActiveEvent"):Connect(function()
			local ev = gs:GetAttribute("ActiveEvent")
			if type(ev) == "string" and ev ~= "" then
				panicUntil = os.clock() + 20
				shoutAll("panic")
			end
		end)
		gs:GetAttributeChangedSignal("Phase"):Connect(function()
			if gs:GetAttribute("Phase") == "Dusk" then shoutAll("dusk") end
		end)
		task.spawn(function()
			local ok, err = pcall(elderLife)
			if not ok then warn("[Villager] chefe: " .. tostring(err)) end
		end)
	end)
end

-- QA: dispara a reação ao gigante sem esperar um evento real
function Service.QAPanic()
	panicUntil = os.clock() + 20
	shoutAll("panic")
end

-- QA: estado resumido dos moradores
function Service.QASummary(): string
	local out = { string.format("hora %.1f", hour()) }
	for _, n in npcs do
		local p = n.root.Position
		table.insert(out, string.format("%s [%s] goal=%s pos=(%.0f,%.0f,%.0f)", n.spec.name, n.spec.role, n.goal, p.X, p.Y, p.Z))
	end
	return table.concat(out, "\n")
end

return Service
