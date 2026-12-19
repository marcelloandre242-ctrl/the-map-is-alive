--!nonstrict
-- InventoryService: inventário pessoal autoritativo no servidor (dentro do perfil do PlayerDataService => persiste
-- junto com o resto, mesmo lock de sessão). Quantidades replicadas como atributos Inv_<Id> no Player.
-- Operações são síncronas (sem yield entre checar e consumir) => duas requisições simultâneas nunca
-- gastam o mesmo recurso duas vezes nem deixam saldo negativo.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Items = require(ReplicatedStorage.Shared.ItemDefinitions)
local Visuals = require(ReplicatedStorage.Shared.ItemVisuals)
local Util = require(script.Parent.Parent.Util)

local Service = {}
Service.Changed = Util.Signal() -- (player, id, newCount)
Service.ToolActivated = Util.Signal() -- (player, itemId)

local Data

local function bag(player: Player): { [string]: number }?
	local d = Data and Data.Get(player)
	if not d then return nil end
	if type(d.Inventory) ~= "table" then d.Inventory = {} end
	return d.Inventory
end

local function markDirty(player: Player)
	Data.MarkDirty(player)
end

local function replicate(player: Player, id: string, n: number)
	player:SetAttribute(Items.Attr(id), n)
end

----------------------------------------------------------------------------- ferramentas (Tool na mochila)
local function makeTool(item): Tool
	local tool = Instance.new("Tool")
	tool.Name = item.Id
	tool.ToolTip = item.Name
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool:SetAttribute("ItemId", item.Id)
	tool.GripPos = Vector3.new(0, -1.4, 0)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.4, 3.6, 0.4)
	handle.Color = Color3.fromRGB(140, 96, 60)
	handle.Material = Enum.Material.Wood
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool
	-- Diretriz 9.0: modelo do Blender (ItemVisuals/Visuals3D); blocos antigos só se o modelo faltar
	if Visuals.AttachTool(tool, handle, Visuals.ForItem(item.Id)) then return tool end
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Color = item.Color
	head.Material = Enum.Material.Slate
	head.CanCollide = false
	head.Massless = true
	if item.ToolClass == "Axe" then
		head.Size = Vector3.new(0.35, 1.1, 1.5)
		head.CFrame = handle.CFrame * CFrame.new(0, 1.35, 0.6)
	else
		head.Size = Vector3.new(0.4, 0.45, 2.8)
		head.CFrame = handle.CFrame * CFrame.new(0, 1.6, 0)
	end
	head.Parent = tool
	local w = Instance.new("WeldConstraint")
	w.Part0 = handle
	w.Part1 = head
	w.Parent = head
	return tool
end

local function findTool(player: Player, id: string): Tool?
	local ch = player.Character
	local t = (ch and ch:FindFirstChild(id)) or player:FindFirstChildOfClass("Backpack") and player.Backpack:FindFirstChild(id)
	if t and t:IsA("Tool") then return t end
	return nil
end

-- garante que apenas ferramentas possuídas (ou iniciais como Weapon/DreamPick) existam; remove ferramentas sobrando de partidas anteriores
local function pruneStrayTools(player: Player)
	local b = bag(player)
	if not b then return end
	for _, container in { player:FindFirstChildOfClass("Backpack"), player:FindFirstChild("StarterGear"), player.Character } do
		if container then
			for _, t in container:GetChildren() do
				if t:IsA("Tool") and t.Name ~= "Weapon" and t.Name ~= "DreamPick" then
					local item = Items.Get(t.Name)
					if item and item.Kind == "Tool" and (b[t.Name] or 0) <= 0 then
						t:Destroy()
					end
				end
			end
		end
	end
end

-- garante que cada ferramenta possuída exista na mochila (Backpack é recriada a cada respawn)
local function syncTools(player: Player)
	local b = bag(player)
	local bp = player:FindFirstChildOfClass("Backpack")
	if not b or not bp then return end
	pruneStrayTools(player)
	for id, n in b do
		local item = Items.Get(id)
		if item and item.Kind == "Tool" and n > 0 and not findTool(player, id) then
			local tool = makeTool(item)
			tool.Activated:Connect(function()
				if Util.RateLimit(player, "ToolSwing", 4, 4) then Service.ToolActivated:Fire(player, id) end
			end)
			tool.Parent = bp
		end
	end
end

----------------------------------------------------------------------------- API
function Service.Count(player: Player, id: string): number
	local b = bag(player)
	return b and (b[id] or 0) or 0
end

function Service.Owns(player: Player, id: string): boolean
	return Service.Count(player, id) > 0
end

function Service.HasAll(player: Player, cost: { [string]: number }): boolean
	local b = bag(player)
	if not b then return false end
	for id, n in cost do
		if (b[id] or 0) < n then return false end
	end
	return true
end

-- concede até n unidades (respeita MaxStack). Retorna quanto entrou.
function Service.Add(player: Player, id: string, n: number): number
	local b = bag(player)
	local item = Items.Get(id)
	if not b or not item then return 0 end
	if type(n) ~= "number" or n ~= n or n <= 0 or n > Config.Inventory.MaxGrant then return 0 end
	n = math.floor(n)
	local cur = b[id] or 0
	local cap = item.Kind == "Tool" and 1 or Config.Inventory.MaxStack
	local add = math.max(0, math.min(n, cap - cur))
	if add <= 0 then return 0 end
	b[id] = cur + add
	markDirty(player)
	replicate(player, id, b[id])
	if item.Kind == "Tool" then syncTools(player) end
	Service.Changed:Fire(player, id, b[id])
	return add
end

-- consome um custo inteiro ou nada (atômico dentro deste servidor)
function Service.Spend(player: Player, cost: { [string]: number }): boolean
	if not Service.HasAll(player, cost) then return false end
	local b = bag(player)
	for id, n in cost do
		b[id] -= n
		replicate(player, id, b[id])
	end
	markDirty(player)
	for id in cost do Service.Changed:Fire(player, id, b[id]) end
	return true
end

-- devolve recursos (reembolso). Respeita MaxStack; sem trava de MaxGrant (custos são conhecidos pelo servidor)
function Service.Refund(player: Player, cost: { [string]: number }, rate: number)
	local b = bag(player)
	if not b then return end
	for id, n in cost do
		local back = math.floor(n * rate)
		if back > 0 and Items.Get(id) then
			b[id] = math.min(Config.Inventory.MaxStack, (b[id] or 0) + back)
			replicate(player, id, b[id])
			Service.Changed:Fire(player, id, b[id])
		end
	end
	markDirty(player)
end

function Service.FindTool(player: Player, id: string): Tool?
	return findTool(player, id)
end

-- melhor ferramenta possuída de uma classe ("Axe", "Pickaxe")
function Service.BestTool(player: Player, toolClass: string): (string?, number)
	local b = bag(player)
	local bestId, bestPower = nil, 0
	if not b then return nil, 0 end
	for id, n in b do
		local item = Items.Get(id)
		if n > 0 and item and item.ToolClass == toolClass and (item.Power or 0) > bestPower then
			bestId, bestPower = id, item.Power or 0
		end
	end
	return bestId, bestPower
end

local function onLoaded(player: Player)
	local b = bag(player)
	if not b then return end
	for _, item in Items.Items do
		replicate(player, item.Id, b[item.Id] or 0)
	end
	syncTools(player)
end

function Service.Init(d)
	Data = d.PlayerDataService
end

function Service.Start()
	Data.Loaded:Connect(onLoaded)
	local function hook(p: Player)
		p.CharacterAdded:Connect(function()
			task.defer(function()
				p:WaitForChild("Backpack", 5)
				syncTools(p)
			end)
		end)
	end
	Players.PlayerAdded:Connect(hook)
	for _, p in Players:GetPlayers() do hook(p) end
	-- Studio: DevCommands "give" {Id, N} para QA (BindableEvent no ServerStorage, inacessível ao cliente)
	if RunService:IsStudio() then
		task.spawn(function()
			local be = ServerStorage:WaitForChild("DevCommands", 10)
			if not be then return end
			be.Event:Connect(function(cmd, arg)
				if cmd == "give" and type(arg) == "table" and type(arg.Id) == "string" and type(arg.N) == "number" then
					for _, p in Players:GetPlayers() do
						local left = math.floor(arg.N)
						while left > 0 do
							local step = math.min(left, Config.Inventory.MaxGrant)
							if Service.Add(p, arg.Id, step) <= 0 then break end
							left -= step
						end
					end
				end
			end)
		end)
	end
end

return Service
