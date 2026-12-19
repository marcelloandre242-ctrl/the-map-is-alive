--!nonstrict
-- ClassService: escolha de classe validada no servidor e salva no perfil (Data.Class).
-- Regras: 1 escolha por partida (sessão); depois de confirmada na partida atual, a classe fica travada até o fim da sessão.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ClassDefs = require(ReplicatedStorage.Shared.ClassDefinitions)
local Util = require(script.Parent.Parent.Util)
local Analytics = require(script.Parent.Analytics)

local Service = {}
Service.Changed = Util.Signal() -- (player, classId, previous)

local Data, Appearance, Premium
local lockedInMatch: { [Player]: boolean } = {}

function Service.Get(player: Player): string?
	local id = player:GetAttribute("Class")
	return (type(id) == "string" and ClassDefs.Get(id)) and id or nil
end

function Service.Select(player: Player, id: any, useTrial: any): (boolean, string?)
	local def = ClassDefs.Get(id)
	if not def then return false, "invalid" end
	if not Util.RateLimit(player, "SelectClass", 0.5, 2) then return false, "Too fast" end
	local profile = Data.Get(player)
	if not profile then return false, "Your profile is still loading" end
	if not Util.Root(player) then return false, "Wait until you respawn" end
	local current = Service.Get(player)
	if lockedInMatch[player] then
		return false, "Não é possível trocar de classe durante a partida."
	end
	local isTrialMatch = false
	-- classe premium: posse verificada no servidor (Game Pass) ou 1 teste grátis por conta
	if Premium.IsPremium(def.Id) then
		local has, state = Premium.Check(player, def.Id, true)
		if useTrial == true and def.Id == "Druid" and not profile.DruidTrialUsed then
			if Data.UseDruidTrial(player) then
				has = true
				isTrialMatch = true
			end
		end
		if not has then
			if useTrial == true and def.Id == "Druid" and profile.DruidTrialUsed then
				return false, "Você já usou seu teste grátis do Druida! Desbloqueie o Game Pass para jogar sempre com ele."
			end
			if state == "error" then return false, "Couldn't verify the Druid unlock right now. Try again in a moment." end
			return false, def.Name .. " is a PREMIUM class" .. (state == "unavailable" and " (unlock coming soon)" or " - unlock it in the class menu")
		end
	end
	lockedInMatch[player] = true
	player:SetAttribute("ClassLocked", true)
	if not isTrialMatch then
		profile.Class = def.Id
		Data.MarkDirty(player)
	end
	player:SetAttribute("Class", def.Id)
	Appearance.Apply(player)
	if isTrialMatch then
		Util.Notify(player, "🌿 TESTE GRÁTIS ATIVADO! Você está jogando de DRUIDA nesta partida!", "good", 5)
	else
		Util.Notify(player, "You are now a " .. string.upper(def.Name) .. "!", "good", 3)
	end
	Analytics.Milestone(player, "ClassSelected")
	Analytics.Event(player, "ClassSelected_" .. def.Id, 1)
	Service.Changed:Fire(player, def.Id, current)
	return true
end

function Service.Init(d)
	Data = d.PlayerDataService
	Appearance = d.ClassAppearanceService
	Premium = d.PremiumService
end

-- aplica a classe salva no perfil (ao carregar). Perfis de teste que escolheram o Druida quando era gratuito:
-- sem a posse, jogam de Bacon até escolher outra classe ou desbloquear. O perfil (classe, inventário) NÃO é apagado.
function Service.ApplyProfileClass(player: Player)
	local prof = Data.Get(player)
	if not prof then return end
	local id = prof.Class
	if type(id) ~= "string" or not ClassDefs.Get(id) then id = "" end
	if id ~= "" and Premium.IsPremium(id) then
		local has, state = Premium.Check(player, id)
		if not has then
			id = ""
			Util.Notify(player, state == "error" and "Couldn't verify your Druid unlock - try selecting it again soon." or "The Druid is now a premium class. Pick another class or unlock it in the class menu.", "info", 6)
		end
	end
	player:SetAttribute("Class", id)
	Appearance.Apply(player)
end

function Service.Start()
	Data.Loaded:Connect(function(player) Service.ApplyProfileClass(player) end)
	Remotes.Get("SelectClass").OnServerEvent:Connect(function(player, id, useTrial)
		if id == "__StudioUnlock" then
			if game:GetService("RunService"):IsStudio() then
				lockedInMatch[player] = nil
				player:SetAttribute("ClassLocked", false)
				Util.Notify(player, "Troca de classe liberada (Studio)!", "info", 2.5)
			end
			return
		end
		local ok, why = Service.Select(player, id, useTrial)
		if not ok and why and why ~= "invalid" then Util.Notify(player, why, "warn", 3) end
	end)
	Players.PlayerAdded:Connect(function(p)
		if p:GetAttribute("Class") == nil then p:SetAttribute("Class", "") end
		if p:GetAttribute("ClassLocked") == nil then p:SetAttribute("ClassLocked", false) end
	end)
	Players.PlayerRemoving:Connect(function(p)
		lockedInMatch[p] = nil
	end)
	-- comprou durante a sessão: o Druida fica disponível imediatamente (seleção continua manual)
	Premium.Unlocked:Connect(function(player, classId)
		local prof = Data.Get(player)
		if prof and prof.Class == classId and Service.Get(player) == nil and not lockedInMatch[player] then
			player:SetAttribute("Class", classId)
			Appearance.Apply(player)
		end
	end)
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("Class") == nil then p:SetAttribute("Class", "") end
		if p:GetAttribute("ClassLocked") == nil then p:SetAttribute("ClassLocked", false) end
	end
end

return Service
