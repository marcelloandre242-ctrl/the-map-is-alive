--!nonstrict
-- CrystalEconomyService: o que os cristais FAZEM. Crystal = energia comum; Corrupted Crystal = perigoso (purificar);
-- Pure Crystal = raro. Núcleos Vitais NÃO são itens (são campanha). Nenhum consumo passivo/offline.
-- Efeitos de receitas sem item: BeaconShield (escudo do Vital Beacon), PurifyCrystal (baixa a Corrupção).
-- Crystal Scanner: ao usar, revela cristais/ninhos/baús por perto (só para quem usou).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Util = require(script.Parent.Parent.Util)

local Service = {}
local Corruption, Inventory
local shield = 0

local function publish()
	Util.State():SetAttribute("BeaconShield", shield)
end

function Service.Shield(): number return shield end

-- Diretriz 8.0: escudo do Vital Beacon persistido pelo TeamWorldService
function Service.LoadShield(n: any)
	if type(n) ~= "number" or n ~= n then return end
	shield = math.clamp(math.floor(n), 0, Config.Beacon.MaxShield)
	publish()
end

function Service.AddShield(n: number)
	shield = math.clamp(shield + n, 0, Config.Beacon.MaxShield)
	publish()
end

-- pré-condição checada ANTES de gastar materiais
function Service.CanApply(player: Player, recipe): (boolean, string?)
	if recipe.Effect == "BeaconShield" then
		if shield >= Config.Beacon.MaxShield then return false, "The Beacon shield is already full" end
		return true
	end
	if recipe.Effect == "PurifyCrystal" then return true end
	return false, "invalid"
end

function Service.Apply(player: Player, recipe)
	if recipe.Effect == "BeaconShield" then
		Service.AddShield(Config.Beacon.ChargePerCrystalCharge)
		Util.Notify(player, "Vital Beacon shield charged: " .. shield .. "/" .. Config.Beacon.MaxShield, "good", 3)
		for _, b in CollectionService:GetTagged("VitalBeacon") do
			if b.PrimaryPart then Util.FX("BeaconCharge", { Position = b.PrimaryPart.Position }) end
		end
	elseif recipe.Effect == "PurifyCrystal" then
		Corruption.Add(Config.Corruption.CrystalPurified, "PurifyCrystal")
		Util.FX("Purify", {}, player)
	end
end

-- Scanner: lista posições de interesse num raio (o cliente destaca por alguns segundos)
local function scan(player: Player)
	local root = Util.Root(player)
	if not root or not Util.Cooldown(player.UserId .. ":scan", 6) then return end
	local found = {}
	local function add(inst, kind)
		local p = inst:IsA("Model") and (inst.PrimaryPart and inst.PrimaryPart.Position) or (inst:IsA("BasePart") and inst.Position)
		if p and (p - root.Position).Magnitude <= 160 and #found < 30 then table.insert(found, { Position = p, Kind = kind }) end
	end
	for _, m in CollectionService:GetTagged("CrystalDeposit") do if not m:GetAttribute("Depleted") then add(m, "Crystal") end end
	for _, m in CollectionService:GetTagged("ResourceNode") do
		local k = m:GetAttribute("NodeType")
		if (k == "CorruptedCrystal" or k == "Iron") and not m:GetAttribute("Depleted") then add(m, k) end
	end
	for _, m in CollectionService:GetTagged("CorruptionNest") do if m:GetAttribute("Active") ~= false then add(m, "Nest") end end
	for _, m in CollectionService:GetTagged("TreasureChest") do add(m, "Treasure") end
	Util.FX("Scan", { Origin = root.Position, Found = found }, player)
	Util.Notify(player, "Scanner: " .. #found .. " signals nearby", "info", 2.5)
end

function Service.Init(d)
	Corruption = d.CorruptionService
	Inventory = d.InventoryService
end

function Service.Start()
	publish()
	Inventory.ToolActivated:Connect(function(player, itemId)
		if itemId == "CrystalScanner" then scan(player) end
	end)
end

return Service
