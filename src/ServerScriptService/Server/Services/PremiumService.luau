--!nonstrict
-- PremiumService: direito à classe premium (Druida) via Game Pass oficial. Verificação SEMPRE no servidor
-- (MarketplaceService:UserOwnsGamePassAsync). Nenhum RemoteEvent concede a classe.
-- GamePassId = 0 em GameConfig.Premium => compra desativada (o dono cria o passe no Creator Hub).
-- Modo de teste: Config.Premium.StudioUnlock só vale quando RunService:IsStudio() (nunca em servidor público).
-- Falha de verificação: não concede, não grava nada, tenta de novo depois (dados legítimos não são apagados).
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Util = require(script.Parent.Parent.Util)
local Analytics = require(script.Parent.Analytics)

local Service = {}
Service.Unlocked = Util.Signal() -- (player, classId)

local cache: { [Player]: { [string]: { owned: boolean, at: number } } } = {}
local priceCache: { [number]: number? } = {}

local function passId(classId: string): number
	local c = Config.Premium[classId]
	return (type(c) == "table" and type(c.GamePassId) == "number") and c.GamePassId or 0
end

function Service.IsPremium(classId: string?): boolean
	return type(classId) == "string" and type(Config.Premium[classId]) == "table"
end

local devOverride: boolean? = nil -- só alterável no Studio (testes do caminho "sem passe")
function Service.DevUnlock(): boolean
	if not RunService:IsStudio() then return false end
	if devOverride ~= nil then return devOverride end
	return Config.Premium.StudioUnlock == true
end

if RunService:IsStudio() then
	function Service.TestSetDevUnlock(v: boolean?)
		devOverride = v
		cache = {}
	end
end

-- retorna (tem acesso, estado) ; estado: "free" | "dev" | "owned" | "not_owned" | "unavailable" | "error"
function Service.Check(player: Player, classId: string, fresh: boolean?): (boolean, string)
	if not Service.IsPremium(classId) then return true, "free" end
	if Service.DevUnlock() then return true, "dev" end
	local id = passId(classId)
	if id <= 0 then return false, "unavailable" end
	local pc = cache[player]
	local c = pc and pc[classId]
	if c and (c.owned or (not fresh and os.clock() - c.at < 60)) then
		return c.owned, c.owned and "owned" or "not_owned"
	end
	local ok, res = pcall(function() return MarketplaceService:UserOwnsGamePassAsync(player.UserId, id) end)
	if not ok then
		warn("[Premium] verificação falhou: " .. tostring(res))
		return false, "error"
	end
	cache[player] = pc or {}
	cache[player][classId] = { owned = res == true, at = os.clock() }
	return res == true, res and "owned" or "not_owned"
end

local function price(id: number): number?
	if id <= 0 then return nil end
	if priceCache[id] ~= nil then return priceCache[id] end
	local ok, info = pcall(function() return MarketplaceService:GetProductInfo(id, Enum.InfoType.GamePass) end)
	if ok and info and type(info.PriceInRobux) == "number" then
		priceCache[id] = info.PriceInRobux
		return info.PriceInRobux
	end
	return nil
end

function Service.Info(player: Player)
	local out = {}
	for passKey, c in Config.Premium do
		if type(c) == "table" then
			local has, state = Service.Check(player, passKey)
			local id = passId(passKey)
			player:SetAttribute("Pass_" .. passKey, has == true)
			out[passKey] = {
				Premium = true, Owned = has, State = state,
				PurchaseEnabled = id > 0 and not Service.DevUnlock(),
				Price = price(id), Name = c.Name, Desc = c.Desc or "", Order = c.Order or 99,
			}
		end
	end
	return out
end

local function push(player: Player)
	Remotes.Get("Premium"):FireClient(player, Service.Info(player))
end

function Service.Init() end

function Service.Start()
	Remotes.Get("Premium").OnServerEvent:Connect(function(player)
		if Util.RateLimit(player, "PremiumInfo", 0.5, 2) then push(player) end
	end)
	Remotes.Get("PremiumBuy").OnServerEvent:Connect(function(player, classId)
		if not Util.RateLimit(player, "PremiumBuy", 0.3, 1) or not Service.IsPremium(classId) then return end
		local id = passId(classId)
		if id <= 0 or Service.DevUnlock() then
			Util.Notify(player, "The premium unlock isn't available yet.", "info", 3)
			return
		end
		local has = Service.Check(player, classId, true)
		if has then push(player) return end
		Analytics.Event(player, "PremiumPromptShown_" .. classId, 1)
		MarketplaceService:PromptGamePassPurchase(player, id)
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, id, purchased)
		for classId in Config.Premium do
			if type(Config.Premium[classId]) == "table" and passId(classId) == id then
				if purchased then
					-- confirma com a API (não confia só no evento)
					local has = Service.Check(player, classId, true)
					if not has then
						cache[player] = cache[player] or {}
						cache[player][classId] = { owned = true, at = os.clock() } -- a API pode atrasar; o evento é oficial
					end
					Util.Notify(player, string.upper(classId) .. " UNLOCKED!  Thank you!", "big", 4)
					Analytics.Event(player, "PremiumPurchased_" .. classId, 1)
					Service.Unlocked:Fire(player, classId)
				else
					Util.Notify(player, "Purchase cancelled - no Robux spent.", "info", 3)
				end
				push(player)
			end
		end
	end)
	Players.PlayerAdded:Connect(function(p)
		for passKey, c in Config.Premium do
			if type(c) == "table" then
				local has = Service.Check(p, passKey)
				p:SetAttribute("Pass_" .. passKey, has == true)
			end
		end
		task.delay(3, function() if p.Parent then push(p) end end)
	end)
	for _, p in Players:GetPlayers() do
		for passKey, c in Config.Premium do
			if type(c) == "table" then
				local has = Service.Check(p, passKey)
				p:SetAttribute("Pass_" .. passKey, has == true)
			end
		end
	end
	Players.PlayerRemoving:Connect(function(p) cache[p] = nil end)
end

return Service
