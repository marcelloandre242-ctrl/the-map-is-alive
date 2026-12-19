--!nonstrict
-- PlayerDataService: perfis persistentes com UpdateAsync + session lock, retry/backoff, autosave, BindToClose,
-- versionamento e reconciliação de padrões. Se o DataStore estiver indisponível (place não publicado /
-- API Services desligado) o perfil fica em MODO SESSÃO: nada é gravado, então dados reais nunca são sobrescritos.
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Util = require(script.Parent.Parent.Util)

local Service = {}
Service.Loaded = Util.Signal() -- (player, profile)

type Profile = { Data: { [string]: any }, Persist: boolean, Dirty: boolean, Released: boolean }
local profiles: { [Player]: Profile } = {}
local store: any = nil
local storeOk = false
local timeScale = 1 -- só alterado por testes (acelera backoff)

local function storeName(): string
	-- No Studio usa um store SEPARADO: testes nunca tocam os dados reais dos jogadores
	return Config.Data.StoreName .. (game:GetService("RunService"):IsStudio() and "_STUDIO" or "")
end

local function defaults()
	return {
		Version = Config.Data.SchemaVersion,
		Shards = 0,
		RoundsPlayed = 0,
		RoundsSurvived = 0,
		BestScore = 0,
		Discoveries = {}, -- [id] = os.time()
		Cosmetics = { Owned = {}, Equipped = {} },
		DruidTrialUsed = false,
		TutorialDone = false,
		Settings = { Shake = true, ReduceFX = false, Sfx = 0.8, Music = 0.7, Ambience = 0.8, Graphics = "Auto", Language = "Auto" },
		Inventory = {}, -- v2 (Survival): [itemId] = quantidade
		Class = "", -- v2: classe escolhida ("" = Bacon padrão)
		BossKills = {}, -- v2: [bossId] = vitórias (bônus de 1ª vitória pessoal)
		IntroSeen = false, -- 2026-11-09: abertura cinematográfica já vista
		Quests = {}, -- 2026-11-09: [questId] = { s = passo atual, c = contador, d = concluída } (QuestService)
		Progress = { v = 0 }, -- v3 (RPG): conta + classes; preenchido/saneado pelo ProgressionService (sanitize)
		CreatedAt = os.time(),
	}
end

-- preenche chaves ausentes e migra versões antigas
local function reconcile(data)
	local d = defaults()
	for k, v in d do
		if data[k] == nil then data[k] = v end
	end
	for k, v in d.Settings do
		if data.Settings[k] == nil then data.Settings[k] = v end
	end
	-- v1 -> v2: Inventory adicionado pelos padrões acima (nada removido)
	if type(data.Inventory) ~= "table" then data.Inventory = {} end
	if type(data.BossKills) ~= "table" then data.BossKills = {} end
	if type(data.Quests) ~= "table" then data.Quests = {} end
	if type(data.Cosmetics) ~= "table" then data.Cosmetics = { Owned = {}, Equipped = {} } end
	if type(data.Cosmetics.Owned) ~= "table" then data.Cosmetics.Owned = {} end
	if type(data.Cosmetics.Equipped) ~= "table" then data.Cosmetics.Equipped = {} end
	if type(data.DruidTrialUsed) ~= "boolean" then data.DruidTrialUsed = false end
	-- v2 -> v3: Progress novo (padrão acima). Conteúdo antigo (classe, inventário, missões) fica intacto.
	if type(data.Progress) ~= "table" then data.Progress = { v = 0 } end
	for id, n in data.Inventory do
		if type(id) ~= "string" or type(n) ~= "number" or n ~= n or n < 0 then
			data.Inventory[id] = nil
		else
			data.Inventory[id] = math.floor(n)
		end
	end
	data.Version = Config.Data.SchemaVersion
	if type(data.Shards) ~= "number" or data.Shards ~= data.Shards or data.Shards < 0 then data.Shards = 0 end
	data.Shards = math.floor(data.Shards)
	return data
end

local function key(player: Player)
	return "p_" .. player.UserId
end

local function deepCopy(t)
	local c = {}
	for k, v in t do
		c[k] = type(v) == "table" and deepCopy(v) or v
	end
	return c
end

local function initStore()
	if game.PlaceId == 0 then
		warn("[Data] Place não publicado: MODO SESSÃO (nada é salvo).")
		return
	end
	local name = storeName()
	local ok, res = pcall(function()
		return DataStoreService:GetDataStore(name)
	end)
	if ok then print("[Data] DataStore: " .. name) end
	if ok then
		store = res
		storeOk = true
	else
		warn("[Data] DataStore indisponível: " .. tostring(res))
	end
end

local COSMETIC_SLOTS = { "Guardian", "Ranger", "Engineer", "Druid", "Companion", "Aura", "Wings" }
-- ID único desta instância de servidor/partida: ao iniciar uma partida nova, limpa recursos e equipamentos obtidos em partidas passadas
local MATCH_INSTANCE_ID = (game.JobId ~= "" and game.JobId) or HttpService:GenerateGUID(false)

local function replicate(player: Player, p: Profile)
	player:SetAttribute("Shards", p.Data.Shards)
	player:SetAttribute("DataPersist", p.Persist)
	player:SetAttribute("DruidTrialUsed", p.Data.DruidTrialUsed == true)
	player:SetAttribute("IntroSeen", p.Data.IntroSeen == true)
	local n = 0
	for _ in p.Data.Discoveries do n += 1 end
	player:SetAttribute("SecretsFound", n)
	local cosm = p.Data.Cosmetics or { Owned = {}, Equipped = {} }
	local owned = cosm.Owned or {}
	local eq = cosm.Equipped or {}
	for _, slot in COSMETIC_SLOTS do
		player:SetAttribute("Cosmetic_" .. slot, type(eq[slot]) == "string" and eq[slot] or "")
	end
	player:SetAttribute("CosmeticsOwned", HttpService:JSONEncode(owned))
	player:SetAttribute("CosmeticsEquipped", HttpService:JSONEncode(eq))
end

local function sendProfile(player: Player, p: Profile)
	local list = {}
	for id in p.Data.Discoveries do table.insert(list, id) end
	Remotes.Get("Profile"):FireClient(player, {
		Discoveries = list,
		Settings = p.Data.Settings,
		TutorialDone = p.Data.TutorialDone,
		Persist = p.Persist,
		RoundsPlayed = p.Data.RoundsPlayed,
		BestScore = p.Data.BestScore,
	})
end

-- Carrega com session lock. Retorna (data, persist)
local function loadData(player: Player)
	if not storeOk or not store then
		return reconcile(defaults()), false
	end
	local tries = 0
	while tries < Config.Data.LoadRetries and player.Parent do
		tries += 1
		local lockedByOther = false
		local ok, result = pcall(function()
			return store:UpdateAsync(key(player), function(old)
				local data = old or defaults()
				local lock = data.Lock
				if lock and lock.JobId ~= game.JobId and (os.time() - (lock.Time or 0)) < Config.Data.LockTimeout then
					lockedByOther = true
					return nil -- não grava
				end
				data.Lock = { JobId = game.JobId, Time = os.time() }
				return data
			end)
		end)
		if ok and result and not lockedByOther then
			return reconcile(result), true
		end
		if not ok then warn("[Data] Falha ao carregar " .. player.Name .. ": " .. tostring(result)) end
		task.wait(math.min(2 ^ tries, 12) * timeScale)
	end
	return nil, false
end

local function saveData(player: Player, p: Profile, release: boolean): boolean
	if not p.Persist or not store then return true end
	local payload = deepCopy(p.Data) -- cópia profunda: o perfil pode mudar enquanto o UpdateAsync espera
	for attempt = 1, 3 do
		local lockLost = false
		local ok, err = pcall(function()
			store:UpdateAsync(key(player), function(old)
				if old and old.Lock and old.Lock.JobId ~= game.JobId then
					lockLost = true
					return nil -- outro servidor assumiu: não sobrescrever
				end
				payload.Lock = (not release) and { JobId = game.JobId, Time = os.time() } or nil
				return payload
			end)
		end)
		if ok and lockLost then
			-- outra sessão tem o perfil: paramos de gravar aqui para nunca sobrescrever dados mais novos
			p.Persist = false
			warn("[Data] Lock perdido para " .. player.Name .. "; gravação desativada nesta sessão.")
			if typeof(player) == "Instance" and player.Parent then
				player:SetAttribute("DataPersist", false)
				Util.Notify(player, "Your save is open in another server. Progress here won't be saved.", "warn", 6)
			end
			return false
		end
		if ok then
			p.Dirty = false
			return true
		end
		warn("[Data] Falha ao salvar " .. player.Name .. " (tentativa " .. attempt .. "): " .. tostring(err))
		task.wait(attempt * 2 * timeScale)
	end
	return false
end

local function onPlayerAdded(player: Player)
	if require(ReplicatedStorage.Shared.MatchConfig).Enabled then
		local deadline = os.clock() + 15
		while player:GetAttribute("MatchAuthorized") == nil and player.Parent and os.clock() < deadline do task.wait(0.1) end
		if player:GetAttribute("MatchAuthorized") ~= true then return end
	end
	local data, persist = loadData(player)
	if not player.Parent then
		-- saiu durante o carregamento: libera o lock que acabamos de pegar
		if data and persist then
			saveData(player, { Data = data, Persist = true, Dirty = false, Released = true }, true)
		end
		return
	end
	if not data then
		-- não conseguimos o lock / DataStore falhou: perfil temporário que NUNCA grava
		data = reconcile(defaults())
		persist = false
		Util.Notify(player, "Could not load your save. Progress this session won't be saved.", "warn", 6)
	end
	local dirtyOnJoin = false
	if require(ReplicatedStorage.Shared.MatchConfig).Enabled and data.LastMatchInstance ~= MATCH_INSTANCE_ID then
		data.LastMatchInstance = MATCH_INSTANCE_ID
		data.Inventory = deepCopy(Config.Inventory.StarterItems or {})
		dirtyOnJoin = true
	end
	local p: Profile = { Data = data, Persist = persist, Dirty = dirtyOnJoin, Released = false }
	profiles[player] = p
	replicate(player, p)
	sendProfile(player, p)
	Service.Loaded:Fire(player, p)
end

local function syncOrderedRankings(userId: number, data: { [string]: any })
	if game.PlaceId == 0 or userId <= 0 or type(data) ~= "table" then return end
	task.spawn(function()
		local suffix = game:GetService("RunService"):IsStudio() and "_STUDIO" or ""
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
		pcall(function()
			DataStoreService:GetOrderedDataStore("TMIA_Rank_Level_v1" .. suffix):SetAsync(tostring(userId), bestLv)
		end)
		pcall(function()
			DataStoreService:GetOrderedDataStore("TMIA_Rank_Shards_v1" .. suffix):SetAsync(tostring(userId), shards)
		end)
	end)
end

local function onPlayerRemoving(player: Player)
	local p = profiles[player]
	if not p then return end
	if not p.Released then
		p.Released = true
		if saveData(player, p, true) then
			syncOrderedRankings(player.UserId, p.Data)
		end
	end
	profiles[player] = nil
end

-- API ---------------------------------------------------------------------
function Service.Get(player: Player)
	local p = profiles[player]
	return p and p.Data or nil
end

function Service.IsLoaded(player: Player): boolean
	return profiles[player] ~= nil
end

function Service.WaitForProfile(player: Player, timeout: number?)
	local t0 = os.clock()
	while not profiles[player] and player.Parent and os.clock() - t0 < (timeout or 30) do
		task.wait(0.2)
	end
	return profiles[player] and profiles[player].Data or nil
end

function Service.AddShards(player: Player, amount: number, reason: string): boolean
	local p = profiles[player]
	if not p then return false end
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount > Config.Rewards.MaxShardGrant then return false end
	amount = math.floor(amount)
	if player:GetAttribute("Pass_DoubleShards") == true then
		amount *= 2
	end
	p.Data.Shards += amount
	p.Dirty = true
	player:SetAttribute("Shards", p.Data.Shards)
	return true
end

function Service.MarkDirty(player: Player)
	local p = profiles[player]
	if p then p.Dirty = true end
end

function Service.Increment(player: Player, field: string, amount: number)
	local p = profiles[player]
	if not p or type(p.Data[field]) ~= "number" then return end
	p.Data[field] += amount
	p.Dirty = true
end

function Service.SetBest(player: Player, score: number)
	local p = profiles[player]
	if p and score > p.Data.BestScore then
		p.Data.BestScore = score
		p.Dirty = true
	end
end

function Service.HasDiscovery(player: Player, id: string): boolean
	local p = profiles[player]
	return p ~= nil and p.Data.Discoveries[id] ~= nil
end

function Service.AddDiscovery(player: Player, id: string): boolean
	local p = profiles[player]
	if not p or p.Data.Discoveries[id] then return false end
	p.Data.Discoveries[id] = os.time()
	p.Dirty = true
	replicate(player, p)
	return true
end

function Service.SetTutorialDone(player: Player)
	local p = profiles[player]
	if p and not p.Data.TutorialDone then
		p.Data.TutorialDone = true
		p.Dirty = true
	end
end

function Service.UseDruidTrial(player: Player): boolean
	local p = profiles[player]
	if not p or p.Data.DruidTrialUsed == true then return false end
	p.Data.DruidTrialUsed = true
	p.Dirty = true
	player:SetAttribute("DruidTrialUsed", true)
	player:SetAttribute("DruidTrialActive", true)
	return true
end

function Service.BuyOrEquipCosmetic(player: Player, cosmeticId: any): (boolean, string?)
	if type(cosmeticId) ~= "string" then return false, "invalid" end
	local def = Config.Cosmetics and Config.Cosmetics[cosmeticId]
	if not def then return false, "invalid" end
	local p = profiles[player]
	if not p then return false, "Seu perfil ainda está carregando." end
	local cosm = p.Data.Cosmetics
	if type(cosm) ~= "table" then
		cosm = { Owned = {}, Equipped = {} }
		p.Data.Cosmetics = cosm
	end
	cosm.Owned = type(cosm.Owned) == "table" and cosm.Owned or {}
	cosm.Equipped = type(cosm.Equipped) == "table" and cosm.Equipped or {}
	if not cosm.Owned[cosmeticId] then
		local shards = math.floor(tonumber(p.Data.Shards) or 0)
		if shards < def.Price then
			return false, string.format("Fragmentos insuficientes! Precisa de ◆ %d (você tem ◆ %d).", def.Price, shards)
		end
		p.Data.Shards = shards - def.Price
		cosm.Owned[cosmeticId] = true
		cosm.Equipped[def.Slot] = cosmeticId
		p.Dirty = true
		replicate(player, p)
		return true, string.format("✦ %s desbloqueado e equipado! (-◆ %d)", def.Title, def.Price)
	else
		if cosm.Equipped[def.Slot] == cosmeticId then
			cosm.Equipped[def.Slot] = nil
			p.Dirty = true
			replicate(player, p)
			return true, string.format("Cosmético desequipado: %s", def.Title)
		else
			cosm.Equipped[def.Slot] = cosmeticId
			p.Dirty = true
			replicate(player, p)
			return true, string.format("✦ Cosmético equipado: %s!", def.Title)
		end
	end
end

-- Ganchos de teste (somente Studio): permitem injetar um DataStore falso e testar as regras sem dados reais
if game:GetService("RunService"):IsStudio() then
	Service._Test = {
		setStore = function(s) store = s storeOk = s ~= nil end,
		setTimeScale = function(k) timeScale = k end,
		loadData = loadData,
		saveData = saveData,
		reconcile = reconcile,
		defaults = defaults,
		storeName = storeName,
	}
end

-- Salva imediatamente todos os perfis pendentes (usado no encerramento da partida antes do teleporte)
function Service.FlushAll(release: boolean?)
	local rel = release == true
	local pending = 0
	for pl, p in profiles do
		if not p.Released and p.Persist and (rel or p.Dirty) then
			if rel then p.Released = true end
			pending += 1
			task.spawn(function()
				if saveData(pl, p, rel) then
					syncOrderedRankings(pl.UserId, p.Data)
				end
				pending -= 1
			end)
		end
	end
	local t0 = os.clock()
	while pending > 0 and os.clock() - t0 < 8 do
		task.wait(0.1)
	end
end

function Service.ReleasePlayer(player: Player): boolean
	local p = profiles[player]
	if not p or p.Released then return true end
	p.Released = true
	if not p.Persist then return true end
	local ok = saveData(player, p, true)
	if ok then
		syncOrderedRankings(player.UserId, p.Data)
	end
	return ok
end

function Service.Init()
	initStore()
	-- configurações vindas do cliente: validadas campo a campo
	Remotes.Get("Settings").OnServerEvent:Connect(function(player, s)
		if not Util.RateLimit(player, "Settings", 0.5, 3) then return end
		local p = profiles[player]
		if not p or type(s) ~= "table" then return end
		if type(s.Shake) == "boolean" then p.Data.Settings.Shake = s.Shake end
		if type(s.ReduceFX) == "boolean" then p.Data.Settings.ReduceFX = s.ReduceFX end
		if type(s.Sfx) == "number" and s.Sfx == s.Sfx then p.Data.Settings.Sfx = math.clamp(s.Sfx, 0, 1) end
		if type(s.Music) == "number" and s.Music == s.Music then p.Data.Settings.Music = math.clamp(s.Music, 0, 1) end
		if type(s.Ambience) == "number" and s.Ambience == s.Ambience then p.Data.Settings.Ambience = math.clamp(s.Ambience, 0, 1) end
		if s.Graphics == "Auto" or s.Graphics == "Low" or s.Graphics == "Medium" or s.Graphics == "High" then p.Data.Settings.Graphics = s.Graphics end
		local LANGS = { Auto = true, ["pt-BR"] = true, en = true, es = true, fr = true, de = true, ja = true, ko = true, ["zh-CN"] = true }
		if type(s.Language) == "string" and LANGS[s.Language] then p.Data.Settings.Language = s.Language end
		p.Dirty = true
	end)
	Remotes.Get("Cosmetics").OnServerEvent:Connect(function(player, cosmeticId)
		if cosmeticId == "StudioGrantShards" then
			if not game:GetService("RunService"):IsStudio() then return end
			if not Util.RateLimit(player, "CosmeticsStudio", 0.2, 5) then return end
			local p = profiles[player]
			if not p then return end
			p.Data.Shards = math.floor(tonumber(p.Data.Shards) or 0) + 2000
			p.Dirty = true
			replicate(player, p)
			Util.Notify(player, "+2000 Dream Shards (Teste Studio)!", "good", 3)
			return
		end
		if not Util.RateLimit(player, "Cosmetics", 0.35, 3) then return end
		local ok, msg = Service.BuyOrEquipCosmetic(player, cosmeticId)
		if msg and msg ~= "invalid" then
			Util.Notify(player, msg, ok and "good" or "warn", 4)
		end
	end)
end

function Service.Start()
	if require(ReplicatedStorage.Shared.MatchConfig).Enabled then
		local SS = game:GetService("ServerStorage")
		local old = SS:FindFirstChild("ReleasePlayerData")
		if old then old:Destroy() end
		local bf = Instance.new("BindableFunction")
		bf.Name = "ReleasePlayerData"
		bf.OnInvoke = function(player: Player)
			if typeof(player) == "Instance" and player:IsA("Player") then
				return Service.ReleasePlayer(player)
			end
			return false
		end
		bf.Parent = SS
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, pl in Players:GetPlayers() do
		task.spawn(onPlayerAdded, pl)
	end
	task.spawn(function()
		while true do
			task.wait(Config.Data.AutosaveInterval)
			-- salva todos (mesmo sem mudanças) para renovar o session lock
			for pl, p in profiles do
				if not p.Released then
					task.spawn(function()
						if saveData(pl, p, false) then
							syncOrderedRankings(pl.UserId, p.Data)
						end
					end)
				end
			end
		end
	end)
	game:BindToClose(function()
		local pending = 0
		for pl, p in profiles do
			if not p.Released then
				p.Released = true
				pending += 1
				task.spawn(function()
					saveData(pl, p, true)
					pending -= 1
				end)
			end
		end
		local t0 = os.clock()
		while pending > 0 and os.clock() - t0 < 25 do task.wait(0.2) end
	end)
end

return Service
