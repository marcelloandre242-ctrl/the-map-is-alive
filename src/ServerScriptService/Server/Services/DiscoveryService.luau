--!strict
-- DiscoveryService: catálogo ISLAND SECRETS. Somente o servidor concede (zonas, prompts e eventos validados).
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Util = require(script.Parent.Parent.Util)
local Analytics = require(script.Parent.Analytics)

local Service = {}
local Data, Round, Creature

function Service.Unlock(player: Player, id: string): boolean
	local s = Config.SecretById(id)
	if not s or not Data.IsLoaded(player) or Data.HasDiscovery(player, id) then return false end
	if not Data.AddDiscovery(player, id) then return false end
	Data.AddShards(player, Config.Rewards.Discovery, "discovery")
	-- RPG: XP de descoberta (uma vez por segredo: HasDiscovery acima impede repetir)
	local okP, Prog = pcall(require, script.Parent.ProgressionService)
	if okP and Prog and Prog.Award then
		Prog.Award(player, require(game:GetService("ReplicatedStorage").Shared.BalanceConfig).XP.Discovery, "Discovery")
	end
	Round.Track(player, "Discoveries", 1)
	Remotes.Get("Discovery"):FireClient(player, id, s.Name)
	Util.Notify(player, "NEW SECRET DISCOVERED!  " .. string.upper(s.Name), "good", 4)
	Analytics.Event(player, "DiscoveryUnlocked")
	Analytics.Event(player, "Discovery_" .. id)
	return true
end

function Service.Init(deps)
	Data = deps.PlayerDataService
	Round = deps.RoundService
	Creature = deps.CreatureService
end

function Service.Start()
	task.spawn(function()
		while true do
			task.wait(0.5)
			local zones = CollectionService:GetTagged("SecretZone")
			local regions = CollectionService:GetTagged("Region")
			for _, player in Players:GetPlayers() do
				local root = Util.Root(player)
				if root then
					local pos = root.Position
					local regionName = "Island"
					for _, r in regions do
						if r:IsA("BasePart") and Util.InZone(r, pos) then
							regionName = r:GetAttribute("Region") or regionName
							break
						end
					end
					if player:GetAttribute("Region") ~= regionName then player:SetAttribute("Region", regionName) end
					if regionName == "The Corrupted Scar" and not player:GetAttribute("VisitedScar") then player:SetAttribute("VisitedScar", true) end
					if regionName == "Infected Forest" and not player:GetAttribute("VisitedForest") then player:SetAttribute("VisitedForest", true) end
					for _, z in zones do
						if z:IsA("BasePart") and Util.InZone(z, pos) then
							local id = z:GetAttribute("SecretId")
							if id == "GiantsBreath" then
								if Creature.IsSleepingPose() and not Data.HasDiscovery(player, id) then
									Creature.React("Snore", 3)
									Util.FX("Snore", {})
									Service.Unlock(player, id)
								end
							elseif typeof(id) == "string" then
								Service.Unlock(player, id)
							end
						end
					end
				end
			end
		end
	end)
end

return Service
