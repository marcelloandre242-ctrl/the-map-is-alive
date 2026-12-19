--!nonstrict
-- Authorization is server-owned, indexed by actual PrivateServerId. Never trust TeleportData.
local Players = game:GetService("Players")
local MemoryStore = game:GetService("MemoryStoreService")
local RunService = game:GetService("RunService")
local TS = game:GetService("TeleportService")
local Config = require(game.ReplicatedStorage.Shared.MatchConfig)
local M = {}
local map

local function ledger()
	if not map then map = MemoryStore:GetHashMap(Config.SessionMap) end
	return map
end

function M.Create(session)
	if session.Returning then return true end
	assert(#session.UserIds >= 1 and #session.UserIds <= Config.MaxPlayers, "Invalid roster")
	if not session.AccessCode then
		local reserve = session.Reserve or function(placeId) return TS:ReserveServer(placeId) end
		local accessCode, privateServerId = reserve(session.PlaceId)
		assert(type(accessCode) == "string" and accessCode ~= "" and type(privateServerId) == "string" and privateServerId ~= "", "ReserveServer failed")
		session.AccessCode, session.ReservedServerId = accessCode, privateServerId
	end
	local record = {
		Version = 2, SessionId = session.SessionId, ReservedServerId = session.ReservedServerId,
		PlaceId = session.PlaceId, LobbyPlaceId = Config.LobbyPlaceId, Mode = session.Mode,
		UserIds = table.clone(session.UserIds), CreatedAt = os.time(), AdmitUntil = os.time() + Config.AdmissionWindow,
		State = "TELEPORTING", JobId = "",
	}
	local store = session.Ledger or ledger()
	local saved = store:UpdateAsync(session.ReservedServerId, function(old)
		if old then return nil end -- never overwrite another session, even on a GUID collision
		return record
	end, Config.RecordTTL)
	return saved ~= nil and saved.SessionId == session.SessionId
end

function M.Claim()
	local id = game.PrivateServerId
	if id == "" or game.PrivateServerOwnerId ~= 0 then return nil end
	local record = ledger():UpdateAsync(id, function(old)
		if not M.ValidRecord(old, id, game.PlaceId, os.time()) then return nil end
		if old.JobId ~= "" and old.JobId ~= game.JobId then return nil end
		old.JobId, old.State = game.JobId, "IN_GAME"
		return old
	end, Config.RecordTTL)
	if record and record.JobId == game.JobId and M.ValidRecord(record, id, game.PlaceId, os.time()) then return record end
	return nil
end

function M.ValidRecord(r, id, placeId, now)
	if type(r) ~= "table" or r.Version ~= 2 or r.ReservedServerId ~= id or r.PlaceId ~= placeId
		or type(r.SessionId) ~= "string" or type(r.AdmitUntil) ~= "number" or now > r.AdmitUntil
		or type(r.UserIds) ~= "table" or #r.UserIds < 1 or #r.UserIds > Config.MaxPlayers then return false end
	local seen = {}
	for _, uid in r.UserIds do
		if type(uid) ~= "number" or uid % 1 ~= 0 or seen[uid] then return false end
		seen[uid] = true
	end
	return true
end

function M.CanEnter(r, uid, source, now, admitted)
	return r ~= nil and source == r.LobbyPlaceId and now <= r.AdmitUntil
		and table.find(r.UserIds, uid) ~= nil and admitted < Config.MaxPlayers
end

function M.StartAdmission(record, studioPreview)
	Players.CharacterAutoLoads = false
	local admitted, spent = {}, {}
	local function loadCharacter(p)
		if p.Parent == Players and admitted[p] then
			local ok, err = pcall(function() p:LoadCharacterAsync() end)
			if not ok then warn("[Match] character: " .. tostring(err)) end
		end
	end
	local function add(p)
		if admitted[p] then return end
		local count = 0
		for _ in admitted do count += 1 end
		local join = p:GetJoinData()
		local allowed = studioPreview and count < Config.MaxPlayers
			or (not spent[p.UserId] and M.CanEnter(record, p.UserId, join.SourcePlaceId, os.time(), count))
		if not allowed then
			p:SetAttribute("MatchAuthorized", false)
			p:Kick("Esta partida é privada ou expirou. Entre novamente pelo lobby.")
			return
		end
		admitted[p], spent[p.UserId] = true, true
		p:SetAttribute("MatchAuthorized", true)
		p:SetAttribute("InParty", true)
		local slot = record and table.find(record.UserIds, p.UserId) or count + 1
		p.CharacterAdded:Connect(function(character)
			local root = character:WaitForChild("HumanoidRootPart", 10)
			local hum = character:WaitForChild("Humanoid", 10)
			if not admitted[p] or p.Character ~= character then return end
			local spawn = workspace:FindFirstChild("World") and workspace.World:FindFirstChild("Village") and workspace.World.Village:FindFirstChild("VillageSpawn")
			if root and spawn then
				character:PivotTo(spawn.CFrame * CFrame.new(((slot - 1) % 2) * 6 - 3, 5, math.floor((slot - 1) / 2) * 6 - 3))
			end
			if hum then hum.Died:Once(function() task.delay(Players.RespawnTime, loadCharacter, p) end) end
		end)
		task.spawn(loadCharacter, p)
	end
	Players.PlayerAdded:Connect(add)
	Players.PlayerRemoving:Connect(function(p) admitted[p] = nil end)
	for _, p in Players:GetPlayers() do add(p) end
end

return M

