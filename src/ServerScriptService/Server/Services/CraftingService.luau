--!nonstrict
-- CraftingService (Survival): o cliente pede uma receita pelo Id; o servidor confere receita, posse única,
-- estação próxima e materiais, consome e entrega o resultado na mesma execução (sem yield => sem duplicação).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Recipes = require(ReplicatedStorage.Shared.RecipeDefinitions)
local Items = require(ReplicatedStorage.Shared.ItemDefinitions)
local Util = require(script.Parent.Parent.Util)
local Analytics = require(script.Parent.Analytics)

local Service = {}
Service.Crafted = Util.Signal() -- (player, recipeId)

local Inventory, Building, Economy, Campaign

function Service.Craft(player: Player, recipeId: any): (boolean, string?)
	local r = Recipes.Get(recipeId)
	if not r then return false, "invalid" end
	if not Util.RateLimit(player, "Craft", 2, 3) then return false, "Too fast" end
	local item = (r.Result ~= "") and Items.Get(r.Result) or nil
	if r.Result ~= "" and not item then return false, "invalid" end
	if not item and not r.Effect then return false, "invalid" end
	if r.Requires and not (Campaign and Campaign.Has(r.Requires)) then return false, "Locked: recover the Forest Vital Core first" end
	-- RPG: nível de conta (atributo publicado pelo servidor a partir do perfil; o cliente não escreve atributos do Player)
	local lvl = player:GetAttribute("AccountLevel")
	if r.LevelReq and (type(lvl) ~= "number" or lvl < r.LevelReq) then return false, "Requer nível de conta " .. r.LevelReq end
	if r.Unique and item and Inventory.Owns(player, r.Result) then return false, "You already have a " .. item.Name end
	if r.Station and not Building.NearStation(player, r.Station) then
		return false, "You need to be near a " .. (r.Station == "VitalBeacon" and "Vital Beacon" or r.Station)
	end
	if r.Effect then
		local ok, why = Economy.CanApply(player, r)
		if not ok then return false, why end
	end
	if not Inventory.Spend(player, r.Cost) then return false, "Not enough materials" end
	if item then
		local got = Inventory.Add(player, r.Result, r.Amount)
		if got <= 0 then
			-- não deveria ocorrer; devolve tudo para nunca perder material
			Inventory.Refund(player, r.Cost, 1)
			return false, "No room for that item"
		end
	end
	if r.Effect then Economy.Apply(player, r) end
	if item then Util.Notify(player, "Crafted: " .. item.Name .. "!", "good", 2.5) end
	Util.FX("Crafted", { ItemId = r.Result }, player)
	Analytics.Milestone(player, "FirstItemCrafted")
	Service.Crafted:Fire(player, r.Id)
	return true
end

function Service.Init(d)
	Inventory = d.InventoryService
	Building = d.BuildingService
	Economy = d.CrystalEconomyService
	Campaign = d.CampaignService
end

function Service.Start()
	if Config.Mode ~= "Survival" then return end
	Remotes.Get("Craft").OnServerEvent:Connect(function(player, recipeId)
		local ok, why = Service.Craft(player, recipeId)
		if not ok and why and why ~= "invalid" then Util.Notify(player, why, "warn", 2.5) end
	end)
end

return Service
