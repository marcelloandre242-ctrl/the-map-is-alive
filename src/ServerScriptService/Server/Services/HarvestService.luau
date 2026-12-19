--!nonstrict
-- HarvestService (Survival): nós de recurso (tag "ResourceNode", atributo NodeType = Tree | Rock | Fiber).
-- Cada golpe causa dano = poder (mão 1 / ferramenta certa 3) e concede essa quantidade do recurso.
-- Validado no servidor: nó existe e está ativo, distância, cooldown, rate limit. Nó esgotado some e renasce.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Items = require(ReplicatedStorage.Shared.ItemDefinitions)
local Balance = require(ReplicatedStorage.Shared.BalanceConfig)
local Util = require(script.Parent.Parent.Util)
local Analytics = require(script.Parent.Analytics)

local Service = {}
Service.Harvested = Util.Signal() -- (player, itemId, amount)

local Inventory, Prog
local TIER_NAME = { [1] = "de pedra", [2] = "de ferro", [3] = "de cristal", [4] = "ancestral", [5] = "purificada" }
local nodes: { [Model]: { kind: string, hp: number, depleted: boolean, gen: number } } = {}

local function setHidden(model: Model, hidden: boolean)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			if d:GetAttribute("BaseT") == nil then d:SetAttribute("BaseT", d.Transparency) end
			d.Transparency = hidden and 1 or d:GetAttribute("BaseT")
			if d:GetAttribute("BaseC") == nil then d:SetAttribute("BaseC", d.CanCollide) end
			d.CanCollide = (not hidden) and d:GetAttribute("BaseC") or false
		elseif d:IsA("ProximityPrompt") then
			d.Enabled = not hidden
		end
	end
	model:SetAttribute("Depleted", hidden)
end

local function swing(player: Player, tool: Tool?)
	if not tool then return end
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if hum and tool.Parent ~= ch then hum:EquipTool(tool) end
	local anim = Instance.new("StringValue")
	anim.Name = "toolanim"
	anim.Value = "Slash"
	anim.Parent = tool
	game:GetService("Debris"):AddItem(anim, 1)
end

local function restore(model: Model)
	local st = nodes[model]
	if not st then return end
	st.depleted = false
	st.hp = Config.Harvest.Nodes[st.kind].HP
	st.gen += 1
	setHidden(model, false)
	if model.PrimaryPart then Util.FX("ResRespawn", { Position = model.PrimaryPart.Position }) end
end

function Service.TryHarvest(player: Player, model: Model): boolean
	local st = nodes[model]
	if not st or st.depleted or not model.Parent then return false end
	local def = Config.Harvest.Nodes[st.kind]
	local core = model.PrimaryPart
	if not def or not core then return false end
	if not Util.WithinRange(player, core.Position, Config.Harvest.Range + 3) then return false end
	if not Util.Cooldown(player.UserId .. ":harvest", Config.Harvest.Cooldown) then return false end
	-- poder: melhor ferramenta da classe certa (equipa automaticamente) ou mão
	local power, tool, tier, toolId = Config.Harvest.HandPower, nil, 0, nil
	if def.Tool then
		local id, p = Inventory.BestTool(player, def.Tool)
		if id then
			power = p
			tool = Inventory.FindTool(player, id)
			local it = Items.Get(id)
			tier = it and it.Tier or 1
			toolId = id
		end
	end
	-- RPG: minérios exigem tier mínimo de ferramenta (BalanceConfig.NodeMinTier)
	local need = Balance.NodeMinTier[st.kind] or 0
	if tier < need then
		if Util.Cooldown(player.UserId .. ":tiermsg", 2.5) then
			local what = def.Tool == "Axe" and "um machado " or "uma picareta "
			Util.Notify(player, "Precisa de " .. what .. (TIER_NAME[need] or "") .. " ou melhor", "warn", 2.5)
		end
		return false
	end
	-- talento de coleta soma poder (mais rápido); cada ponto de dano = 1 unidade, então o total por nó não muda
	if Prog then power += math.floor(Prog.Stat(player, "HarvestPower") + 1e-6) end
	local dmg = math.min(power, st.hp)
	local got = Inventory.Add(player, def.Item, dmg)
	if got <= 0 then
		Util.Notify(player, "Your " .. def.Item .. " is full!", "warn", 2)
		return false
	end
	st.hp -= dmg
	swing(player, tool)
	Analytics.Milestone(player, "FirstResourceCollected")
	Util.FX("ResHit", { Model = model, Position = core.Position, Kind = st.kind, Item = def.Item, Amount = got, UserId = player.UserId, Hand = tool == nil and def.Tool ~= nil, Tier = tier, ToolId = toolId })
	Service.Harvested:Fire(player, def.Item, got)
	if Prog then Prog.Award(player, got * Balance.XP.HarvestPerUnit, "Harvest") end
	if st.hp <= 0 then
		st.depleted = true
		st.gen += 1
		local myGen = st.gen
		Util.FX("ResBreak", { Position = core.Position, Kind = st.kind })
		setHidden(model, true)
		task.delay(def.Respawn, function()
			if st.gen == myGen and st.depleted then restore(model) end
		end)
	end
	return true
end

local function register(model: Instance)
	if not model:IsA("Model") or nodes[model] or not model.PrimaryPart then return end
	local kind = model:GetAttribute("NodeType")
	local def = Config.Harvest.Nodes[kind]
	if not def then return end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "HarvestPrompt"
	prompt.ActionText = def.Action
	prompt.ObjectText = def.Text
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Config.Harvest.Range - 2
	prompt.RequiresLineOfSight = false
	prompt.Parent = model.PrimaryPart
	nodes[model] = { kind = kind, hp = def.HP, depleted = false, gen = 0 }
	setHidden(model, false)
	prompt.Triggered:Connect(function(player)
		Service.TryHarvest(player, model)
	end)
end

-- nó ativo mais próximo que combine com a ferramenta (ou qualquer um)
local function nearest(player: Player, toolClass: string?): Model?
	local root = Util.Root(player)
	if not root then return nil end
	local best, bestD = nil, Config.Harvest.Range
	for model, st in nodes do
		local def = Config.Harvest.Nodes[st.kind]
		if not st.depleted and model.PrimaryPart and (not toolClass or def.Tool == toolClass) then
			local d = (model.PrimaryPart.Position - root.Position).Magnitude
			if d < bestD then best, bestD = model, d end
		end
	end
	return best
end

function Service.Init(d)
	Inventory = d.InventoryService
	Prog = d.ProgressionService
end

function Service.Start()
	if Config.Mode ~= "Survival" then return end
	for _, m in CollectionService:GetTagged("ResourceNode") do register(m) end
	CollectionService:GetInstanceAddedSignal("ResourceNode"):Connect(register)
	-- clicar com machado/picareta equipados golpeia o nó certo mais próximo
	Inventory.ToolActivated:Connect(function(player, itemId)
		local item = Items.Get(itemId)
		local target = item and nearest(player, item.ToolClass)
		if target then Service.TryHarvest(player, target) end
	end)
end

return Service
