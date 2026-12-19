--!nonstrict
-- ResourceService: depósitos de cristal (tag CrystalDeposit) + ferramenta DREAM PICK.
-- Validação: depósito existe/ativo, distância, cooldown, fase, posse da ferramenta, crédito único por quebra.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPack = game:GetService("StarterPack")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Util = require(script.Parent.Parent.Util)
local Analytics = require(script.Parent.Analytics)

local Service = {}
Service.Mined = Util.Signal() -- (player, kind, model)

local Data, Awakening, Round, Inventory
local deposits = {}
local tutorialMined: { [number]: boolean } = {}

local OBJECT_TEXT = { Dream = "Dream Crystal", Glowing = "Glowing Crystal", Tutorial = "Glowing Crystal" }

local function buildTool()
	if StarterPack:FindFirstChild("DreamPick") then return end
	local tool = Instance.new("Tool")
	tool.Name = "DreamPick"
	tool.ToolTip = "Mine Dream Crystals"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.GripPos = Vector3.new(0, 0, -1.5)
	tool.GripForward = Vector3.new(-1, 0, 0)
	tool.GripRight = Vector3.new(0, 1, 0)
	tool.GripUp = Vector3.new(0, 0, 1)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.5, 0.5, 4.2)
	handle.Color = Color3.fromRGB(156, 108, 76)
	handle.Material = Enum.Material.Wood
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool
	local head = Instance.new("Part")
	head.Name = "PickHead"
	head.Size = Vector3.new(3.4, 0.7, 0.7)
	head.Color = Color3.fromRGB(70, 228, 215)
	head.Material = Enum.Material.Glass
	head.CanCollide = false
	head.Massless = true
	head.CFrame = handle.CFrame * CFrame.new(0, 0, 1.9) -- ponta oposta à mão
	head.Parent = tool
	local w = Instance.new("WeldConstraint")
	w.Part0 = handle
	w.Part1 = head
	w.Parent = head
	tool.Parent = StarterPack
end

local function setHidden(model: Model, hidden: boolean)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			if d:GetAttribute("BaseT") == nil then d:SetAttribute("BaseT", d.Transparency) end
			d.Transparency = hidden and 1 or d:GetAttribute("BaseT")
		elseif d:IsA("Light") then
			d.Enabled = not hidden
		elseif d:IsA("ProximityPrompt") then
			d.Enabled = not hidden
		end
	end
	model:SetAttribute("Depleted", hidden)
end

local function getTool(player: Player): Tool?
	local ch = player.Character
	local t = (ch and ch:FindFirstChild("DreamPick")) or player.Backpack:FindFirstChild("DreamPick")
	if t and t:IsA("Tool") then return t end
	return nil
end

local function swing(player: Player, tool: Tool)
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if hum and tool.Parent ~= ch then hum:EquipTool(tool) end
	local anim = Instance.new("StringValue")
	anim.Name = "toolanim"
	anim.Value = "Slash"
	anim.Parent = tool
	game:GetService("Debris"):AddItem(anim, 1)
end

function Service.TryMine(player: Player, model: Model): boolean
	local st = deposits[model]
	if not st or st.depleted then return false end
	if Util.State():GetAttribute("Phase") == "Results" then return false end
	local core = model.PrimaryPart
	if not core or not Util.WithinRange(player, core.Position, Config.Mining.Range + 2) then return false end
	if st.kind == "Tutorial" and tutorialMined[player.UserId] then return false end
	if not Util.Cooldown(player.UserId .. ":mine", Config.Mining.Cooldown) then return false end
	local tool = getTool(player)
	if not tool then return false end
	swing(player, tool)
	Analytics.Funnel(player, "FirstInteraction")
	Round.Track(player, "Actions", 1)

	if st.kind == "Tutorial" then
		tutorialMined[player.UserId] = true
		player:SetAttribute("TutorialCrystalDone", true)
		-- shards do cristal do tutorial só para quem ainda não concluiu o tutorial (evita farm reentrando)
		local prof = Data.Get(player)
		if prof and not prof.TutorialDone then
			Data.AddShards(player, Config.Mining.Shards.Tutorial, "tutorial")
			if Config.Mode == "Survival" and Inventory then Inventory.Add(player, "Crystal", Config.Harvest.CrystalPerBreak.Tutorial) end
		end
		Awakening.Add(Config.Awakening.Sources.Tutorial, player, "Tutorial")
		Round.Track(player, "Crystals", 1)
		Util.FX("CrystalBreak", { Position = core.Position, Kind = "Tutorial" })
		Util.FX("GroundPulse", { Position = core.Position, Big = true })
		Service.Mined:Fire(player, "Tutorial", model)
		return true
	end

	st.hits += 1
	st.contributors[player] = true
	Util.FX("CrystalHit", { Position = core.Position, Kind = st.kind, Progress = st.hits / Config.Mining.Hits[st.kind] })
	if st.hits < Config.Mining.Hits[st.kind] then return true end

	-- quebrou: crédito único para cada colaborador desta "geração" do depósito
	st.depleted = true
	st.gen += 1
	local myGen = st.gen
	for p in st.contributors do
		if p.Parent then
			Data.AddShards(p, Config.Mining.Shards[st.kind], "crystal")
			if Config.Mode == "Survival" and Inventory then
				Inventory.Add(p, "Crystal", Config.Harvest.CrystalPerBreak[st.kind] or 1)
			end
			Round.Track(p, "Crystals", 1)
		end
	end
	Awakening.Add(Config.Awakening.Sources[st.kind] or 1, player, st.kind)
	Util.FX("CrystalBreak", { Position = core.Position, Kind = st.kind })
	Util.FX("GroundPulse", { Position = core.Position, Big = st.kind == "Glowing" })
	setHidden(model, true)
	Service.Mined:Fire(player, st.kind, model)
	task.delay(Config.Mining.Respawn[st.kind] or 30, function()
		if st.gen == myGen and st.depleted then
			Service.Restore(model)
		end
	end)
	return true
end

function Service.Restore(model: Model)
	local st = deposits[model]
	if not st then return end
	st.depleted = false
	st.hits = 0
	st.contributors = {}
	st.gen += 1
	setHidden(model, false)
	if model.PrimaryPart then Util.FX("CrystalRespawn", { Position = model.PrimaryPart.Position }) end
end

function Service.ResetAll()
	for model, st in deposits do
		if st.depleted then Service.Restore(model) end
	end
end

local function register(model: Instance)
	if not model:IsA("Model") or deposits[model] or not model.PrimaryPart then return end
	local kind = model:GetAttribute("Kind") or "Dream"
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MinePrompt"
	prompt.ActionText = "Mine"
	prompt.ObjectText = OBJECT_TEXT[kind] or "Crystal"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Config.Mining.Range - 2
	prompt.RequiresLineOfSight = false
	prompt.Parent = model.PrimaryPart
	deposits[model] = { kind = kind, hits = 0, contributors = {}, depleted = false, gen = 0 }
	prompt.Triggered:Connect(function(player)
		Service.TryMine(player, model)
	end)
end

local function nearestDeposit(player: Player): Model?
	local root = Util.Root(player)
	if not root then return nil end
	local best, bestD = nil, Config.Mining.Range
	for model, st in deposits do
		if not st.depleted and model.PrimaryPart and not (st.kind == "Tutorial" and tutorialMined[player.UserId]) then
			local d = (model.PrimaryPart.Position - root.Position).Magnitude
			if d < bestD then
				best, bestD = model, d
			end
		end
	end
	return best
end

local function hookTool(player: Player)
	local tool = nil
	local t0 = os.clock()
	while not tool and player.Parent and os.clock() - t0 < 10 do
		tool = getTool(player)
		if not tool then task.wait(0.2) end
	end
	if not tool or tool:GetAttribute("Hooked") then return end
	tool:SetAttribute("Hooked", true)
	tool.Activated:Connect(function()
		if not Util.RateLimit(player, "ToolSwing", 4, 4) then return end
		local target = nearestDeposit(player)
		if target then
			Service.TryMine(player, target)
		else
			swing(player, tool)
		end
	end)
end

function Service.Init(deps)
	Data = deps.PlayerDataService
	Awakening = deps.AwakeningService
	Round = deps.RoundService
	Inventory = deps.InventoryService
	buildTool()
end

function Service.Start()
	for _, m in CollectionService:GetTagged("CrystalDeposit") do register(m) end
	CollectionService:GetInstanceAddedSignal("CrystalDeposit"):Connect(register)
	local function onPlayer(p: Player)
		p.CharacterAdded:Connect(function()
			task.defer(hookTool, p)
		end)
		if p.Character then task.defer(hookTool, p) end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do onPlayer(p) end
	Players.PlayerRemoving:Connect(function(p)
		tutorialMined[p.UserId] = nil
		for _, st in deposits do st.contributors[p] = nil end
	end)
end

return Service
