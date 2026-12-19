--!nonstrict
-- ExplorationService: baús de tesouro, tábuas de lore, enigma das runas (cofre), alavanca de atalho.
-- Tudo validado no servidor (distância via ProximityPrompt + checagem própria, cooldown por jogador).
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Lore = require(ReplicatedStorage.Shared.LoreDefinitions)
local Util = require(script.Parent.Parent.Util)
local Analytics = require(script.Parent.Analytics)

local Service = {}
local Inventory, Data

local REWARDS = {
	ForestCamp1 = { Crystal = 6, Wood = 10, Fiber = 4 },
	ForestCamp2 = { Crystal = 6, Stone = 8, Fiber = 4 },
	RuneVault = { PureCrystal = 3, Crystal = 10 },
	RootsTreasure = { PureCrystal = 4, Crystal = 8, CorruptedCrystal = 4 },
}
local CHEST_COOLDOWN = 1200 -- 20 min por jogador e por baú (sem farm)
local opened: { [number]: { [string]: number } } = {}
local loreSeen: { [number]: { [string]: boolean } } = {}
local shortcuts: { [string]: boolean } = {}

local function prompt(part: BasePart, action: string, object: string, hold: number?): ProximityPrompt
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = action
	pp.ObjectText = object
	pp.HoldDuration = hold or 0
	pp.MaxActivationDistance = 10
	pp.RequiresLineOfSight = false
	pp.Parent = part
	return pp
end

local function near(player: Player, part: BasePart, r: number): boolean
	return Util.WithinRange(player, part.Position, r)
end

function Service.OpenChest(player: Player, chest: Model): boolean
	local id = chest:GetAttribute("RewardId")
	local reward = REWARDS[id]
	if not reward or not chest.PrimaryPart or not near(player, chest.PrimaryPart, 14) then return false end
	if chest:GetAttribute("Locked") then
		Util.Notify(player, "It's sealed. Find a way to open it.", "info", 2.5)
		return false
	end
	local mine = opened[player.UserId] or {}
	opened[player.UserId] = mine
	if mine[id] and os.clock() - mine[id] < CHEST_COOLDOWN then
		Util.Notify(player, "You already looted this chest. It refills later.", "info", 2.5)
		return false
	end
	mine[id] = os.clock()
	local txt = {}
	for item, n in reward do
		if Inventory.Add(player, item, n) > 0 then table.insert(txt, "+" .. n .. " " .. item) end
	end
	Util.FX("ChestOpen", { Position = chest.PrimaryPart.Position })
	Util.Notify(player, "TREASURE!  " .. table.concat(txt, "  "), "good", 4)
	Analytics.Milestone(player, "FirstTreasureFound")
	return true
end

local function readLore(player: Player, tablet: Model)
	local id = tablet:GetAttribute("LoreId")
	local entry = Lore[id]
	if not entry then return end
	Remotes.Get("Lore"):FireClient(player, entry.Title, entry.Text)
	local seen = loreSeen[player.UserId] or {}
	loreSeen[player.UserId] = seen
	if not seen[id] then
		seen[id] = true
		player:SetAttribute("LoreFound", (player:GetAttribute("LoreFound") or 0) + 1)
		Data.AddShards(player, 5, "lore")
	end
end

-- enigma das runas (estado do servidor): ordem certa abre o cofre por 2 min
local runeProgress = {}
local function vaultModel(): Model?
	return CollectionService:GetTagged("RuneVault")[1]
end
local function setGlyph(stone: BasePart, on: boolean)
	local g = stone:FindFirstChild("Glyph")
	if g then g.Color = on and Color3.fromRGB(110, 240, 220) or Color3.fromRGB(60, 60, 70) end
end
local function touchRune(player: Player, stone: BasePart)
	local vault = vaultModel()
	if not vault or not near(player, stone, 12) then return end
	local order = string.split(vault:GetAttribute("Order") or "", ",")
	local sym = tostring(stone:GetAttribute("Symbol"))
	if vault:GetAttribute("Open") then return end
	local nextIdx = #runeProgress + 1
	if order[nextIdx] == sym then
		table.insert(runeProgress, stone)
		setGlyph(stone, true)
		Util.FX("RuneOk", { Position = stone.Position })
		if #runeProgress == #order then
			vault:SetAttribute("Open", true)
			local door = vault:FindFirstChild("VaultDoor")
			if door then door.Transparency = 1 door.CanCollide = false end
			Util.Notify(player, "The Rune Vault opens!", "good", 3)
			Analytics.Milestone(player, "RunePuzzleSolved")
			task.delay(120, function()
				vault:SetAttribute("Open", false)
				if door then door.Transparency = 0 door.CanCollide = true end
				for _, s in runeProgress do setGlyph(s, false) end
				table.clear(runeProgress)
			end)
		end
	else
		for _, s in runeProgress do setGlyph(s, false) end
		table.clear(runeProgress)
		Util.FX("RuneFail", { Position = stone.Position })
		Util.Notify(player, "The runes go dark. Read the mural again.", "warn", 2.5)
	end
end

local function pullLever(player: Player, lever: BasePart)
	local id = lever:GetAttribute("Shortcut")
	if shortcuts[id] or not near(player, lever, 12) then return end
	shortcuts[id] = true
	local bridge = lever.Parent
	local plank = bridge and bridge:FindFirstChild("ShortcutPlank")
	if plank then plank.Transparency = 0 plank.CanCollide = true end
	lever.Orientation = Vector3.new(0, 0, 40)
	Util.Notify(nil, "A shortcut bridge was lowered in the Ancient Ruins!", "good", 4)
	Analytics.Milestone(player, "ShortcutUnlocked")
end

function Service.Init(d)
	Inventory = d.InventoryService
	Data = d.PlayerDataService
end

function Service.Start()
	local function hookChest(m: Instance)
		if m:IsA("Model") and m.PrimaryPart and not m.PrimaryPart:FindFirstChild("ChestPrompt") then
			local pp = prompt(m.PrimaryPart, "Open", "Treasure Chest")
			pp.Name = "ChestPrompt"
			pp.Triggered:Connect(function(p) Service.OpenChest(p, m) end)
		end
	end
	for _, m in CollectionService:GetTagged("TreasureChest") do hookChest(m) end
	CollectionService:GetInstanceAddedSignal("TreasureChest"):Connect(hookChest)
	local function hookLore(m: Instance)
		if m:IsA("Model") and m.PrimaryPart and not m.PrimaryPart:FindFirstChild("LorePrompt") then
			local pp = prompt(m.PrimaryPart, "Read", "Ancient Tablet")
			pp.Name = "LorePrompt"
			pp.Triggered:Connect(function(p) readLore(p, m) end)
		end
	end
	for _, m in CollectionService:GetTagged("LoreTablet") do hookLore(m) end
	CollectionService:GetInstanceAddedSignal("LoreTablet"):Connect(hookLore)
	for _, s in CollectionService:GetTagged("RuneStone") do
		if s:IsA("BasePart") then
			local pp = prompt(s, "Touch", "Rune Stone")
			pp.Triggered:Connect(function(p) touchRune(p, s) end)
		end
	end
	for _, l in CollectionService:GetTagged("ShortcutLever") do
		if l:IsA("BasePart") then
			local pp = prompt(l, "Pull", "Old Lever", 0.8)
			pp.Triggered:Connect(function(p) pullLever(p, l) end)
		end
	end
	-- o baú do cofre só abre com o cofre aberto
	for _, m in CollectionService:GetTagged("TreasureChest") do
		if m:GetAttribute("RewardId") == "RuneVault" then
			m:SetAttribute("Locked", true)
			local v = vaultModel()
			if v then v:GetAttributeChangedSignal("Open"):Connect(function() m:SetAttribute("Locked", not v:GetAttribute("Open")) end) end
		end
	end
	-- "opened" NÃO é limpo ao sair: sair e voltar não reseta o cooldown dos baús neste servidor
	Players.PlayerRemoving:Connect(function(p)
		loreSeen[p.UserId] = nil
	end)
end

return Service
