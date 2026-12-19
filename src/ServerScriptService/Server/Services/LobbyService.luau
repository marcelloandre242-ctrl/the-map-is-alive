--!nonstrict
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SS = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")
local Http = game:GetService("HttpService")
local TS = game:GetService("TeleportService")
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local GameConfig = require(RS.Shared.GameConfig)
local C = require(RS.Shared.MatchConfig)
local Core = require(script.Parent.QueueCore)
local Transport = require(script.Parent.MatchTransport)
local Sessions = require(script.Parent.MatchSessionService)
local Builder = require(script.Parent.LobbyBuilder)
local M = {}
local queue, transport, remote, lobby
local blocked, lastRemote, lastNotice, signatures, characterConnections = {}, {}, {}, {}, {}
local nameCache, lobbyPlayerStats, passPriceCache, dailyClaimBusy, returningUsers = {}, {}, {}, {}, {}
local appearanceTokens, avatarDescCache = {}, {}
local DAILY_COOLDOWN = 20 * 3600
local DAILY_BASE_REWARD = 35
local currentRole

local function updateLobbyPlayerDoc(pStore, uid, applyFn)
	for attempt = 1, 3 do
		local waitingForLock = false
		local okU = pcall(function()
			pStore:UpdateAsync("p_" .. tostring(uid), function(old)
				if attempt < 3 and type(old) == "table" and type(old.Lock) == "table" and old.Lock.JobId ~= game.JobId then
					local age = os.time() - (tonumber(old.Lock.Time) or 0)
					if age >= 0 and age < 6 then
						waitingForLock = true
						return nil
					end
				end
				return applyFn(old)
			end)
		end)
		if okU and waitingForLock then
			task.wait(1.2)
		else
			return okU
		end
	end
	return false
end

local function syncLobbyPasses(p)
	local out = {}
	local devUnlock = RunService:IsStudio() and GameConfig.Premium.StudioUnlock == true
	for passKey, cfg in GameConfig.Premium do
		if type(cfg) == "table" then
			local id = type(cfg.GamePassId) == "number" and cfg.GamePassId or 0
			local owned = false
			local state = "unavailable"
			if devUnlock then
				owned, state = true, "dev"
			elseif id > 0 then
				local ok, res = pcall(function() return MarketplaceService:UserOwnsGamePassAsync(p.UserId, id) end)
				if ok then
					owned = res == true
					state = owned and "owned" or "not_owned"
				else
					state = "error"
				end
			end
			p:SetAttribute("Pass_" .. passKey, owned == true)
			local pr = nil
			if id > 0 then
				if passPriceCache[id] ~= nil then
					pr = passPriceCache[id]
				else
					local okP, info = pcall(function() return MarketplaceService:GetProductInfo(id, Enum.InfoType.GamePass) end)
					if okP and info and type(info.PriceInRobux) == "number" then
						passPriceCache[id] = info.PriceInRobux
						pr = info.PriceInRobux
					end
				end
			end
			out[passKey] = {
				Owned = owned,
				State = state,
				PurchaseEnabled = id > 0 and not devUnlock,
				Price = pr,
			}
		end
	end
	if p.Parent == Players and remote then
		remote:FireClient(p, "Passes", out)
	end
end

local function extractBestLevelAndShards(data)
	if type(data) ~= "table" then return 1, 0 end
	local shards = math.max(0, math.floor(tonumber(data.Shards) or 0))
	local bestLv = 1
	if type(data.Progress) == "table" then
		if type(data.Progress.Account) == "table" then
			bestLv = math.max(bestLv, math.floor(tonumber(data.Progress.Account.L) or 1))
		end
		if type(data.Progress.Classes) == "table" then
			for _, cp in data.Progress.Classes do
				if type(cp) == "table" then
					bestLv = math.max(bestLv, math.floor(tonumber(cp.L) or 1))
				end
			end
		end
	end
	return bestLv, shards
end

local function resolvePlayerName(uid)
	if nameCache[uid] then return nameCache[uid] end
	local online = Players:GetPlayerByUserId(uid)
	if online then
		nameCache[uid] = online.DisplayName or online.Name
		return nameCache[uid]
	end
	local ok, res = pcall(function() return Players:GetNameFromUserIdAsync(uid) end)
	local name = (ok and type(res) == "string" and res ~= "") and res or ("Herói #" .. tostring(uid))
	nameCache[uid] = name
	return name
end

local Outfits = require(RS.Shared.ClassOutfits)
local COSMETIC_SLOTS = { "Guardian", "Ranger", "Engineer", "Druid", "Companion", "Aura", "Wings" }

local function applyLobbyCosmetics(p, cosm)
	cosm = type(cosm) == "table" and cosm or { Owned = {}, Equipped = {} }
	local owned = type(cosm.Owned) == "table" and cosm.Owned or {}
	local eq = type(cosm.Equipped) == "table" and cosm.Equipped or {}
	for _, slot in COSMETIC_SLOTS do
		p:SetAttribute("Cosmetic_" .. slot, type(eq[slot]) == "string" and eq[slot] or "")
	end
	p:SetAttribute("CosmeticsOwned", Http:JSONEncode(owned))
	p:SetAttribute("CosmeticsEquipped", Http:JSONEncode(eq))
	if p.Character then
		pcall(Outfits.ApplyCosmetics, p.Character)
	end
end

local function applyLobbyAppearance(p, char)
	if not (p and char) then return end
	appearanceTokens[p] = (appearanceTokens[p] or 0) + 1
	local my = appearanceTokens[p]
	local t0 = os.clock()
	while not char:IsDescendantOf(workspace) and os.clock() - t0 < 10 do
		task.wait(0.1)
	end
	if appearanceTokens[p] ~= my or p.Character ~= char or not char.Parent then return end
	local hum = char:WaitForChild("Humanoid", 10)
	if not (hum and hum:IsA("Humanoid")) or appearanceTokens[p] ~= my or p.Character ~= char or not char.Parent then return end

	local desc = nil
	local usedFallback = false
	if avatarDescCache[p.UserId] then
		desc = avatarDescCache[p.UserId]:Clone()
	elseif p.UserId > 0 then
		for attempt = 1, 2 do
			local okD, resD = pcall(function()
				return Players:GetHumanoidDescriptionFromUserIdAsync(p.UserId)
			end)
			if appearanceTokens[p] ~= my or p.Character ~= char or not char.Parent then return end
			if okD and typeof(resD) == "Instance" and resD:IsA("HumanoidDescription") then
				avatarDescCache[p.UserId] = resD:Clone()
				desc = resD
				break
			end
			if attempt < 2 then task.wait(0.5) end
		end
	end
	if not desc then
		desc = Outfits.Description(nil)
		usedFallback = true
	end

	local okApply, errApply = false, nil
	for _ = 1, 3 do
		if appearanceTokens[p] ~= my or p.Character ~= char or not char.Parent or not hum.Parent then return end
		okApply, errApply = pcall(function()
			hum:ApplyDescriptionReset(desc)
		end)
		if okApply then break end
		task.wait(1)
	end
	if not okApply then
		warn("[Lobby] ApplyDescriptionReset falhou (" .. p.Name .. "): " .. tostring(errApply))
	end
	if appearanceTokens[p] ~= my or p.Character ~= char or not char.Parent then return end
	if usedFallback then
		pcall(Outfits.Dress, char, nil)
	end
	pcall(Outfits.ApplyCosmetics, char)
end

local function syncLobbyPlayerProfile(p)
	local uid = p.UserId
	nameCache[uid] = p.DisplayName or p.Name
	lobbyPlayerStats[uid] = lobbyPlayerStats[uid] or { Level = 1, Shards = 0, Name = nameCache[uid], Cosmetics = { Owned = {}, Equipped = {} } }
	if game.PlaceId == 0 or uid <= 0 then
		p:SetAttribute("Shards", lobbyPlayerStats[uid].Shards or 0)
		applyLobbyCosmetics(p, lobbyPlayerStats[uid].Cosmetics)
		return
	end
	local suffix = RunService:IsStudio() and "_STUDIO" or ""
	local okStore, pStore = pcall(function()
		return DataStoreService:GetDataStore(GameConfig.Data.StoreName .. suffix)
	end)
	if okStore and pStore then
		local okGet, saved = pcall(function()
			return pStore:GetAsync("p_" .. tostring(uid))
		end)
		if okGet and type(saved) == "table" then
			local lv, sh = extractBestLevelAndShards(saved)
			local cosm = type(saved.Cosmetics) == "table" and saved.Cosmetics or { Owned = {}, Equipped = {} }
			lobbyPlayerStats[uid] = { Level = lv, Shards = sh, Name = nameCache[uid], Cosmetics = cosm }
			p:SetAttribute("LobbyLevel", lv)
			p:SetAttribute("Shards", sh)
			applyLobbyCosmetics(p, cosm)
			pcall(function()
				DataStoreService:GetOrderedDataStore("TMIA_Rank_Level_v1" .. suffix):SetAsync(tostring(uid), lv)
			end)
			pcall(function()
				DataStoreService:GetOrderedDataStore("TMIA_Rank_Shards_v1" .. suffix):SetAsync(tostring(uid), sh)
			end)
			return
		end
	end
	p:SetAttribute("Shards", lobbyPlayerStats[uid].Shards or 0)
	applyLobbyCosmetics(p, lobbyPlayerStats[uid].Cosmetics)
end

local function populateBoardRows(boardModel, entries, formatFn)
	local screen = boardModel and boardModel:FindFirstChild("BoardScreen")
	local gui = screen and screen:FindFirstChild("BoardGui")
	local container = gui and gui:FindFirstChild("Container")
	local rows = container and container:FindFirstChild("Rows")
	if not rows then return end
	for i = 1, 8 do
		local row = rows:FindFirstChild("Row" .. i)
		if row then
			local entry = entries[i]
			local nm = row:FindFirstChild("PlayerName")
			local val = row:FindFirstChild("Value")
			if entry then
				if nm then nm.Text = entry.Name end
				if val then val.Text = formatFn(entry.Value) end
			else
				if nm then nm.Text = "—" end
				if val then val.Text = "-" end
			end
		end
	end
end

local function refreshLobbyLeaderboards()
	if not lobby then return end
	local boards = lobby:FindFirstChild("Leaderboards")
	if not boards then return end
	local suffix = RunService:IsStudio() and "_STUDIO" or ""
	local function gatherTop(storeBaseName, statKey)
		local byUid = {}
		for uid, info in lobbyPlayerStats do
			byUid[uid] = { UserId = uid, Value = tonumber(info[statKey]) or 0, Name = info.Name or resolvePlayerName(uid) }
		end
		for _, p in Players:GetPlayers() do
			local uid = p.UserId
			if not byUid[uid] then
				local fallbackVal = statKey == "Level" and (tonumber(p:GetAttribute("LobbyLevel")) or 1) or (tonumber(p:GetAttribute("Shards")) or 0)
				byUid[uid] = { UserId = uid, Value = fallbackVal, Name = p.DisplayName or p.Name }
			end
		end
		if game.PlaceId ~= 0 then
			local okOds, ods = pcall(function()
				return DataStoreService:GetOrderedDataStore(storeBaseName .. suffix)
			end)
			if okOds and ods then
				local okPages, pages = pcall(function()
					return ods:GetSortedAsync(false, 8)
				end)
				if okPages and pages then
					local page = pages:GetCurrentPage()
					for _, item in page do
						local uid = tonumber(item.key)
						local v = tonumber(item.value) or 0
						if uid and uid > 0 then
							local cur = byUid[uid]
							if not cur or v > cur.Value then
								byUid[uid] = { UserId = uid, Value = v, Name = cur and cur.Name or resolvePlayerName(uid) }
							end
						end
					end
				end
			end
		end
		local list = {}
		for _, entry in byUid do
			table.insert(list, entry)
		end
		table.sort(list, function(a, b)
			if a.Value ~= b.Value then return a.Value > b.Value end
			return a.UserId < b.UserId
		end)
		return list
	end
	local topLevels = gatherTop("TMIA_Rank_Level_v1", "Level")
	local topShards = gatherTop("TMIA_Rank_Shards_v1", "Shards")
	populateBoardRows(boards:FindFirstChild("LevelBoard"), topLevels, function(v)
		return string.format("NV %d", math.max(1, math.floor(v)))
	end)
	populateBoardRows(boards:FindFirstChild("ShardsBoard"), topShards, function(v)
		return string.format("◆ %d", math.max(0, math.floor(v)))
	end)
end
local function guid() return Http:GenerateGUID(false) end
local function present(p) return p.Parent == Players end
local function notice(p, message)
	if present(p) then remote:FireClient(p, "Message", message) end
end
local function characterRoot(p)
	local char = p.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if hum and hum.Health > 0 and root and root:IsA("BasePart") then return root end
	return nil
end
local function inside(p, name)
	local root = characterRoot(p)
	local platform = lobby and lobby.Platforms:FindFirstChild(name)
	if not root or not platform then return false end
	local delta = root.Position - platform.Zone.Position
	return Vector2.new(delta.X, delta.Z).Magnitude <= C.ZoneRadius and delta.Y >= 0 and delta.Y <= C.ZoneHeight
end
local function valid(uid, mode)
	local p = Players:GetPlayerByUserId(uid)
	return p ~= nil and not blocked[uid] and inside(p, mode)
end
local function teleport(session, players, token)
	local opts = Instance.new("TeleportOptions")
	if not session.Returning then
		assert(type(session.AccessCode) == "string" and session.AccessCode ~= "", "Missing ReservedServerAccessCode")
		opts.ReservedServerAccessCode = session.AccessCode
	end
	-- Correlation only; the destination authorizes using MemoryStore, not this field.
	opts:SetTeleportData({ match = session.SessionId, mode = session.Mode, attempt = token })
	TS:TeleportAsync(session.PlaceId, players, opts)
end
local function setState(p, data)
	local signature = Http:JSONEncode(data)
	if signatures[p] == signature then return end
	signatures[p] = signature
	remote:FireClient(p, "State", data)
end
local function playerState(p)
	local tx = transport.ByUser[p.UserId]
	if tx and tx.Players[p.UserId].Status == "FAILED" then return { Role = currentRole, State = "IDLE" } end
	local name = queue and queue.Membership[p.UserId]
	local g = name and queue.Groups[name]
	if g then
		return { Role = currentRole, Mode = name, Count = #g.Members, Capacity = g.Capacity, State = g.State,
			Seconds = g.Deadline and math.max(0, math.ceil(g.Deadline - os.clock())) or 0 }
	end
	return { Role = currentRole, State = transport.ByUser[p.UserId] and "TELEPORTING" or "IDLE" }
end
local function publish()
	if queue then
		for name, g in queue.Groups do
			local platform = lobby.Platforms[name]
			local secs = g.Deadline and math.max(0, math.ceil(g.Deadline - os.clock())) or 0
			platform:SetAttribute("Count", #g.Members)
			platform:SetAttribute("State", g.State)
			platform:SetAttribute("Seconds", secs)
			local board = platform.Sign.Billboard
			board.Count.Text = string.format("%d / %d", #g.Members, g.Capacity)
			board.Status.Text = g.State == "TELEPORTING" and "ABRINDO SEU MUNDO..." or (g.State == "COUNTDOWN" and ("COMEÇA EM " .. secs .. "...") or "AGUARDANDO JOGADORES")
		end
	end
	for _, p in Players:GetPlayers() do setState(p, playerState(p)) end
end
local function release(tx)
	if queue then queue:Finish(tx.Session.Mode, tx.Session.SessionId) end
	for uid, m in tx.Players do
		if queue and present(m.Player) then blocked[uid] = true end -- must leave zone before rejoining
	end
	publish()
end
local function launch(group)
	local list = {}
	for _, uid in group.Members do
		local p = Players:GetPlayerByUserId(uid)
		if not p or not inside(p, group.Mode) then
			queue:Finish(group.Mode, group.SessionId)
			return
		end
		table.insert(list, p)
	end
	local session = { SessionId = group.SessionId, ReservedServerId = group.ReservedServerId,
		Mode = group.Mode, UserIds = table.clone(group.Members), PlaceId = C.Maps[C.DefaultMap].PlaceId }
	if RunService:IsStudio() then
		for _, p in list do blocked[p.UserId] = true notice(p, "Fila validada. O teleporte real exige o jogo publicado no cliente Roblox.") end
		queue:Finish(group.Mode, group.SessionId)
		return
	end
	local ok = transport:Start(session, list, release)
	if not ok then queue:Finish(group.Mode, group.SessionId) end
end

function M.ReturnToLobby(p)
	if currentRole ~= "Gameplay" or not present(p) or p:GetAttribute("MatchAuthorized") ~= true then return false end
	if transport.ByUser[p.UserId] or returningUsers[p.UserId] then return false end
	if RunService:IsStudio() then notice(p, "O retorno por teleporte funciona no cliente Roblox publicado.") return false end
	returningUsers[p.UserId] = true
	local releaseFn = SS:FindFirstChild("ReleasePlayerData")
	if releaseFn and releaseFn:IsA("BindableFunction") then
		pcall(function() releaseFn:Invoke(p) end)
	end
	if not present(p) then
		returningUsers[p.UserId] = nil
		return false
	end
	local session = { SessionId = guid(), Mode = "LOBBY", PlaceId = C.LobbyPlaceId, Returning = true, UserIds = {p.UserId} }
	local ok = transport:Start(session, {p}, release)
	returningUsers[p.UserId] = nil
	publish()
	return ok
end

local function onRemote(p, action, arg)
	if type(action) ~= "string" then return end
	local now = os.clock()
	if now - (lastRemote[p] or -100) < 0.35 then return end
	lastRemote[p] = now
	if action == "Refresh" then
		signatures[p] = nil
		setState(p, playerState(p))
		task.spawn(syncLobbyPasses, p)
	elseif action == "BuyPass" and type(arg) == "string" then
		local cfg = GameConfig.Premium[arg]
		if type(cfg) ~= "table" then return end
		local id = type(cfg.GamePassId) == "number" and cfg.GamePassId or 0
		if RunService:IsStudio() and GameConfig.Premium.StudioUnlock == true then
			notice(p, "Passe " .. (cfg.Name or arg) .. " já está ativo para teste no Studio!")
			task.spawn(syncLobbyPasses, p)
			return
		end
		if id <= 0 then
			notice(p, "Este Game Pass estará disponível em breve quando o ID for configurado.")
			return
		end
		pcall(function() MarketplaceService:PromptGamePassPurchase(p, id) end)
	elseif action == "Cosmetic" and type(arg) == "string" then
		local def = GameConfig.Cosmetics and GameConfig.Cosmetics[arg]
		if not def then return end
		local uid = p.UserId
		local stats = lobbyPlayerStats[uid] or { Level = 1, Shards = tonumber(p:GetAttribute("Shards")) or 0, Name = p.DisplayName or p.Name, Cosmetics = { Owned = {}, Equipped = {} } }
		lobbyPlayerStats[uid] = stats
		stats.Cosmetics = type(stats.Cosmetics) == "table" and stats.Cosmetics or { Owned = {}, Equipped = {} }
		stats.Cosmetics.Owned = type(stats.Cosmetics.Owned) == "table" and stats.Cosmetics.Owned or {}
		stats.Cosmetics.Equipped = type(stats.Cosmetics.Equipped) == "table" and stats.Cosmetics.Equipped or {}
		task.spawn(function()
			local msg = nil
			local success = false
			if game.PlaceId ~= 0 and uid > 0 then
				local suffix = RunService:IsStudio() and "_STUDIO" or ""
				local okS, pStore = pcall(function() return DataStoreService:GetDataStore(GameConfig.Data.StoreName .. suffix) end)
				if okS and pStore then
					local okU = updateLobbyPlayerDoc(pStore, uid, function(old)
						local d = type(old) == "table" and old or { Version = GameConfig.Data.SchemaVersion, Shards = stats.Shards or 0 }
						d.Cosmetics = type(d.Cosmetics) == "table" and d.Cosmetics or { Owned = {}, Equipped = {} }
						d.Cosmetics.Owned = type(d.Cosmetics.Owned) == "table" and d.Cosmetics.Owned or {}
						d.Cosmetics.Equipped = type(d.Cosmetics.Equipped) == "table" and d.Cosmetics.Equipped or {}
						local curShards = math.max(0, math.floor(tonumber(d.Shards) or 0))
						if not d.Cosmetics.Owned[arg] then
							if curShards < def.Price then
								msg = string.format("Fragmentos insuficientes! Precisa de ◆ %d (você tem ◆ %d).", def.Price, curShards)
								return nil
							end
							d.Shards = curShards - def.Price
							d.Cosmetics.Owned[arg] = true
							d.Cosmetics.Equipped[def.Slot] = arg
							msg = string.format("✦ %s desbloqueado e equipado! (-◆ %d)", def.Title, def.Price)
						else
							if d.Cosmetics.Equipped[def.Slot] == arg then
								d.Cosmetics.Equipped[def.Slot] = nil
								msg = "Cosmético desequipado: " .. def.Title
							else
								d.Cosmetics.Equipped[def.Slot] = arg
								msg = "✦ Cosmético equipado: " .. def.Title .. "!"
							end
						end
						stats.Shards = d.Shards
						stats.Cosmetics = d.Cosmetics
						success = true
						return d
					end)
					if not okU and not msg then
						msg = "Não foi possível salvar agora. Tente novamente em alguns segundos."
					end
				elseif not msg then
					msg = "DataStore indisponível no momento. Tente novamente em alguns segundos."
				end
			else
				local curShards = math.max(0, math.floor(tonumber(stats.Shards) or 0))
				if not stats.Cosmetics.Owned[arg] then
					if curShards < def.Price then
						msg = string.format("Fragmentos insuficientes! Precisa de ◆ %d (você tem ◆ %d).", def.Price, curShards)
					else
						stats.Shards = curShards - def.Price
						stats.Cosmetics.Owned[arg] = true
						stats.Cosmetics.Equipped[def.Slot] = arg
						msg = string.format("✦ %s desbloqueado e equipado! (-◆ %d)", def.Title, def.Price)
						success = true
					end
				else
					if stats.Cosmetics.Equipped[def.Slot] == arg then
						stats.Cosmetics.Equipped[def.Slot] = nil
						msg = "Cosmético desequipado: " .. def.Title
					else
						stats.Cosmetics.Equipped[def.Slot] = arg
						msg = "✦ Cosmético equipado: " .. def.Title .. "!"
					end
					success = true
				end
			end
			if success then
				p:SetAttribute("Shards", stats.Shards)
				applyLobbyCosmetics(p, stats.Cosmetics)
				refreshLobbyLeaderboards()
			end
			if msg then notice(p, msg) end
		end)
	elseif action == "StudioGrantShards" and RunService:IsStudio() then
		local uid = p.UserId
		local stats = lobbyPlayerStats[uid] or { Level = 1, Shards = tonumber(p:GetAttribute("Shards")) or 0, Name = p.DisplayName or p.Name, Cosmetics = { Owned = {}, Equipped = {} } }
		lobbyPlayerStats[uid] = stats
		stats.Shards = math.max(0, math.floor(tonumber(stats.Shards) or 0)) + 2000
		if game.PlaceId ~= 0 and uid > 0 then
			local okS, pStore = pcall(function() return DataStoreService:GetDataStore(GameConfig.Data.StoreName .. "_STUDIO") end)
			if okS and pStore then
				pcall(function()
					pStore:UpdateAsync("p_" .. tostring(uid), function(old)
						local d = type(old) == "table" and old or { Version = GameConfig.Data.SchemaVersion, Shards = 0 }
						d.Shards = math.max(0, math.floor(tonumber(d.Shards) or 0)) + 2000
						stats.Shards = d.Shards
						return d
					end)
				end)
			end
		end
		p:SetAttribute("Shards", stats.Shards)
		refreshLobbyLeaderboards()
		notice(p, "+2000 Dream Shards (Teste Studio)!")
	elseif action == "Leave" and queue then
		if queue:Leave(p.UserId) then blocked[p.UserId] = true publish() end
	elseif action == "Return" then M.ReturnToLobby(p) end
end

local function startLobby()
	lobby = Builder.Build()
	-- Preserve original geometry in the file; only park it in ServerStorage in public runtime.
	local parked = Instance.new("Folder") parked.Name, parked.Parent = "GameplayRuntimeParked", SS
	for _, name in {"World", "Temporary", "Dungeons", "TMIA_Weapons_ALL"} do
		local item = workspace:FindFirstChild(name)
		if item then item.Parent = parked end
	end
	queue = Core.new(C.Modes, guid)
	local spawn = lobby.LobbySpawn
	local dailyShrine = lobby:FindFirstChild("DailyRewardShrine")
	local rewardCrystal = dailyShrine and dailyShrine:FindFirstChild("RewardCrystal")
	local dailyPrompt = rewardCrystal and rewardCrystal:FindFirstChildOfClass("ProximityPrompt")
	if dailyPrompt then
		dailyPrompt.Triggered:Connect(function(p)
			if not present(p) or dailyClaimBusy[p] then return end
			dailyClaimBusy[p] = true
			task.spawn(function()
				local uid = p.UserId
				local nowSec = os.time()
				local bonus = (p:GetAttribute("Pass_DoubleShards") == true) and (DAILY_BASE_REWARD * 2) or DAILY_BASE_REWARD
				local stats = lobbyPlayerStats[uid] or { Level = 1, Shards = 0, Name = p.DisplayName or p.Name }
				lobbyPlayerStats[uid] = stats
				if stats.LastDaily and (nowSec - stats.LastDaily) < DAILY_COOLDOWN then
					local rem = DAILY_COOLDOWN - (nowSec - stats.LastDaily)
					local h = math.floor(rem / 3600)
					local m = math.floor((rem % 3600) / 60)
					notice(p, string.format("⏳ Você já resgatou o Bônus Diário! Volte em %dh %02dm.", h, m))
					dailyClaimBusy[p] = nil
					return
				end
				if game.PlaceId ~= 0 and uid > 0 then
					local suffix = RunService:IsStudio() and "_STUDIO" or ""
					local okS, pStore = pcall(function() return DataStoreService:GetDataStore(GameConfig.Data.StoreName .. suffix) end)
					if okS and pStore then
						local cooldownRem = nil
						local updatedShards = nil
						local okU = updateLobbyPlayerDoc(pStore, uid, function(old)
							local d = type(old) == "table" and old or { Version = GameConfig.Data.SchemaVersion, Shards = 0 }
							local last = tonumber(d.LastDailyClaim) or 0
							if (nowSec - last) < DAILY_COOLDOWN then
								cooldownRem = DAILY_COOLDOWN - (nowSec - last)
								return nil
							end
							d.LastDailyClaim = nowSec
							d.Shards = math.max(0, math.floor(tonumber(d.Shards) or 0)) + bonus
							updatedShards = d.Shards
							return d
						end)
						if cooldownRem then
							stats.LastDaily = nowSec - (DAILY_COOLDOWN - cooldownRem)
							local h = math.floor(cooldownRem / 3600)
							local m = math.floor((cooldownRem % 3600) / 60)
							notice(p, string.format("⏳ Você já resgatou o Bônus Diário! Volte em %dh %02dm.", h, m))
							dailyClaimBusy[p] = nil
							return
						end
						if okU and updatedShards then
							stats.Shards = updatedShards
							stats.LastDaily = nowSec
							p:SetAttribute("Shards", updatedShards)
							pcall(function()
								DataStoreService:GetOrderedDataStore("TMIA_Rank_Shards_v1" .. suffix):SetAsync(tostring(uid), updatedShards)
							end)
							refreshLobbyLeaderboards()
							notice(p, string.format("🎁 Bônus Diário resgatado! +%d Dream Shards (Total: ◆ %d)", bonus, updatedShards))
							dailyClaimBusy[p] = nil
							return
						end
					end
					notice(p, "Não foi possível salvar seu Bônus Diário agora. Tente novamente em alguns segundos.")
					dailyClaimBusy[p] = nil
					return
				end
				-- Fallback de sessão local (apenas place não publicado / cliente local)
				stats.LastDaily = nowSec
				stats.Shards = (tonumber(stats.Shards) or 0) + bonus
				p:SetAttribute("Shards", stats.Shards)
				refreshLobbyLeaderboards()
				notice(p, string.format("🎁 Bônus Diário resgatado! +%d Dream Shards (Total: ◆ %d)", bonus, stats.Shards))
				dailyClaimBusy[p] = nil
			end)
		end)
	end
	local function add(p)
		p.RespawnLocation = spawn
		local function position(char)
			local root = char:WaitForChild("HumanoidRootPart", 10)
			if root and p.Character == char then
				char:PivotTo(spawn.CFrame + Vector3.new(0, 4, 0))
				task.spawn(applyLobbyAppearance, p, char)
				local st = lobbyPlayerStats[p.UserId]
				if st and st.Cosmetics then
					pcall(Outfits.ApplyCosmetics, char)
				end
			end
		end
		characterConnections[p] = p.CharacterAdded:Connect(function(char)
			queue:Leave(p.UserId)
			task.spawn(position, char)
		end)
		if p.Character then task.spawn(position, p.Character) end
		task.spawn(function()
			syncLobbyPasses(p)
			syncLobbyPlayerProfile(p)
			refreshLobbyLeaderboards()
		end)
	end
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(p, id, purchased)
		if not present(p) then return end
		for passKey, cfg in GameConfig.Premium do
			if type(cfg) == "table" and cfg.GamePassId == id then
				if purchased then
					p:SetAttribute("Pass_" .. passKey, true)
					notice(p, "★ " .. (cfg.Name or passKey) .. " DESBLOQUEADO! Obrigado pelo apoio!")
				end
				task.spawn(syncLobbyPasses, p)
			end
		end
	end)
	Players.PlayerAdded:Connect(add)
	for _, p in Players:GetPlayers() do add(p) end
	task.spawn(function()
		while lobby and lobby.Parent do
			refreshLobbyLeaderboards()
			task.wait(30)
		end
	end)
end

function M.Bootstrap()
	if not C.Enabled then return false end
	local folder = RS:FindFirstChild("MatchRuntime") or Instance.new("Folder")
	folder.Name, folder.Parent = "MatchRuntime", RS
	remote = Instance.new("RemoteEvent") remote.Name, remote.Parent = "Action", folder
	currentRole = RunService:IsStudio() and C.StudioRole or ((game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0) and "Gameplay" or "Lobby")
	-- A separate gameplay place never becomes an unprotected public match.
	if not RunService:IsStudio() and currentRole == "Lobby" and game.PlaceId ~= C.LobbyPlaceId then currentRole = "Denied" end
	transport = Transport.new({
		Now = os.clock, Present = present, Spawn = task.spawn, Log = warn, Notify = notice,
		Prepare = Sessions.Create, Teleport = teleport,
		Validate = function(session, players)
			if session.Returning then return #players == 1 and present(players[1]) end
			local g = queue.Groups[session.Mode]
			if g.SessionId ~= session.SessionId or #players ~= g.Capacity then return false end
			for _, p in players do if not present(p) or not inside(p, session.Mode) then return false end end
			return true
		end,
	}, C)
	remote.OnServerEvent:Connect(onRemote)
	TS.TeleportInitFailed:Connect(function(p, result, _, placeId, opts)
		if not opts then return end
		local ok, data = pcall(function() return opts:GetTeleportData() end)
		if ok and type(data) == "table" and type(data.attempt) == "string" then transport:OnFailed(p, data.match, placeId, result.Name, data.attempt) end
	end)
	Players.PlayerRemoving:Connect(function(p)
		if queue then queue:Leave(p.UserId) end
		blocked[p.UserId], lastRemote[p], lastNotice[p], signatures[p] = nil, nil, nil, nil
		appearanceTokens[p], avatarDescCache[p.UserId] = nil, nil
		if characterConnections[p] then characterConnections[p]:Disconnect() characterConnections[p] = nil end
	end)
	if currentRole == "Lobby" then startLobby()
	elseif currentRole == "Gameplay" then
		Players.CharacterAutoLoads = false
		local old = workspace:FindFirstChild("MatchLobby") if old then old:Destroy() end
		local preview = RunService:IsStudio()
		local record
		if not preview then
			local ok, result = pcall(Sessions.Claim)
			if ok then record = result else warn("[Match] authorization failed: " .. tostring(result)) end
		end
		if not record and not preview then currentRole = "Denied" else
			Sessions.StartAdmission(record, preview)
			local finished = Instance.new("BindableEvent")
			finished.Name, finished.Parent = "MatchFinished", SS
			finished.Event:Connect(function(p)
				if p then M.ReturnToLobby(p) else for _, member in Players:GetPlayers() do M.ReturnToLobby(member) end end
			end)
		end
	end
	if currentRole == "Denied" then
		Players.CharacterAutoLoads = false
		local function deny(p) p:Kick("Partida indisponível. Entre pelo lobby para iniciar uma nova sessão.") end
		Players.PlayerAdded:Connect(deny)
		for _, p in Players:GetPlayers() do deny(p) end
	end
	folder:SetAttribute("Role", currentRole)
	task.spawn(function()
		while folder.Parent do
			if queue then
				for _, p in Players:GetPlayers() do
					local at
					for _, mode in C.Modes do if inside(p, mode.Name) then at = mode.Name break end end
					if blocked[p.UserId] and not at then blocked[p.UserId] = nil end
					local existing = queue.Membership[p.UserId]
					if existing and at ~= existing then queue:Leave(p.UserId) end
					if at and not blocked[p.UserId] and not queue.Membership[p.UserId] then
						local ok = queue:Join(p.UserId, at)
						if not ok and os.clock() - (lastNotice[p] or -100) > 3 then
							lastNotice[p] = os.clock() notice(p, "Este círculo está cheio. Aguarde a próxima equipe.")
						end
					end
					local root = characterRoot(p)
					if root and (root.Position.Y < C.LobbyOrigin.Y - 15 or (root.Position - C.LobbyOrigin).Magnitude > 100) then
						p.Character:PivotTo(lobby.LobbySpawn.CFrame + Vector3.new(0, 4, 0))
						root.AssemblyLinearVelocity = Vector3.zero
					end
				end
				for _, group in queue:Step(os.clock(), valid) do launch(group) end
			end
			transport:Tick()
			publish()
			task.wait(C.PollInterval)
		end
	end)
	return currentRole ~= "Gameplay"
end

-- Read-only Studio diagnostics. Never exposed through a RemoteFunction.
function M.QAState()
	assert(RunService:IsStudio())
	return queue and queue.Groups or {}, currentRole
end
return M

