--!nonstrict
-- TeamWorldService (Diretriz 8.0): EQUIPE PERMANENTE (até 8) + MUNDO PERSISTENTE da equipe.
--  * Equipe: TeamId permanente, Líder, Membros (Leader/Officer/Member), depósito coletivo, progresso da campanha.
--    A saída do líder (do jogo OU da equipe) nunca apaga a equipe: o doc fica no DataStore e a liderança é transferida.
--  * Um servidor hospeda o mundo de UMA equipe (a do 1º jogador elegível). Quem não tem equipe entra nela (se houver vaga);
--    quem já é de outra equipe é VISITANTE (luta/explora, mas não constrói, não ativa santuários, não mexe no depósito).
--  * Persistência: só dados serializáveis (IDs, números, listas). Nada de instâncias. Reconstrução validada pelos serviços.
--  * Segurança de gravação: UpdateAsync + LOCK de sessão (SessionId + Time, renovado no autosave) + REVISÃO (Rev):
--    só grava se o lock é nosso E a revisão no store é a que carregamos. Senão desliga a gravação (nunca sobrescreve
--    dados mais novos). Saves são serializados (um por vez), com retry/backoff, autosave e BindToClose.
--  * Keys: team_<TeamId> (doc da equipe + mundo) e member_<UserId> (índice: em qual equipe o jogador está).
--  * Studio sem place publicado: store SIMULADO em memória (semente: ServerStorage.DevTeamStoreSeed, StringValue JSON;
--    espelho: ServerStorage.DevTeamStoreLive) para testar "sair e voltar" entre sessões de Play. Nunca em produção.
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Items = require(ReplicatedStorage.Shared.ItemDefinitions)
local Islands = require(ReplicatedStorage.Shared.IslandDefinitions)
local Util = require(script.Parent.Parent.Util)

local Service = {}
Service.Loaded = Util.Signal() -- (teamId) mundo restaurado ou criado

local T = Config.Team
local SESSION = HttpService:GenerateGUID(false)
local ROLE_RANK = { Leader = 3, Officer = 2, Member = 1 }

local Building, Purify, Campaign, Corruption, Crystal, Inventory, Data
local Party -- PartyService (lobby 2026-11-09): no servidor reservado do grupo, o mundo hospedado é o da equipe do LÍDER
local store = nil
local storeKind = "none" -- "datastore" | "mock" | "none"

-- estado do mundo hospedado
local team = nil -- doc da equipe (sem World) enquanto hospedado
local mode = "Loading" -- Loading | Saved | Detached | Session
local ready = false
local dirty = false
local saving = false
local saveQueued = false
local saveSoonAt = nil
local stash: { [string]: number } = {}
local objectives: { [string]: boolean } = {}
local chapter = 1
local claimBusy = false
local lastSaveOk = 0

----------------------------------------------------------------------------- store simulado (só Studio)
local function newMockStore()
	local data = {}
	local seed = ServerStorage:FindFirstChild("DevTeamStoreSeed")
	if seed and seed:IsA("StringValue") and seed.Value ~= "" then
		local ok, t = pcall(HttpService.JSONDecode, HttpService, seed.Value)
		if ok and type(t) == "table" then data = t end
	end
	local live = ServerStorage:FindFirstChild("DevTeamStoreLive")
	if not live then
		live = Instance.new("StringValue")
		live.Name = "DevTeamStoreLive"
		live.Parent = ServerStorage
	end
	local m = { failNext = 0, data = data }
	local function mirror() live.Value = HttpService:JSONEncode(data) end
	local function copy(v) return v ~= nil and HttpService:JSONDecode(HttpService:JSONEncode({ v = v })).v or nil end
	function m:GetAsync(k)
		task.wait(0.05)
		return copy(data[k])
	end
	function m:UpdateAsync(k, fn)
		task.wait(0.05)
		if m.failNext > 0 then
			m.failNext -= 1
			error("MockStore: falha de rede simulada")
		end
		local new = fn(copy(data[k]))
		if new == nil then return copy(data[k]) end -- cancelado: nada gravado
		data[k] = copy(new) -- JSON: garante que só dados serializáveis entram
		mirror()
		return copy(data[k])
	end
	mirror()
	return m
end

local function initStore()
	if game.PlaceId == 0 then
		if RunService:IsStudio() then
			store = newMockStore()
			storeKind = "mock"
			warn("[TeamWorld] Place não publicado: store SIMULADO (Studio). Nada vai para a nuvem.")
		end
		return
	end
	local name = T.StoreName .. (RunService:IsStudio() and "_STUDIO" or "")
	local ok, res = pcall(function() return DataStoreService:GetDataStore(name) end)
	if ok then
		store = res
		storeKind = "datastore"
	else
		warn("[TeamWorld] DataStore indisponível: " .. tostring(res))
	end
end

local function tryStore(fn): (boolean, any)
	local last
	for attempt = 1, 3 do
		local ok, res = pcall(fn)
		if ok then return true, res end
		last = res
		warn("[TeamWorld] DataStore falhou (tentativa " .. attempt .. "): " .. tostring(res))
		task.wait(attempt * 1.5)
	end
	return false, last
end

----------------------------------------------------------------------------- estado replicado
local function uidKey(uid: number): string return tostring(uid) end

local function roleOf(player: Player): string
	if not team then return "Guest" end
	local m = team.Members[uidKey(player.UserId)]
	return m and m.Role or "Guest"
end

local function memberCount(): number
	local n = 0
	if team then for _ in team.Members do n += 1 end end
	return n
end

local function computeChapter(): number
	local gs = Util.State()
	local c = 1
	if (gs:GetAttribute("Built_Purifier") or 0) > 0 or (gs:GetAttribute("PurifyShrines_Forest") or 0) > 0 or Campaign.Has("ForestCore") then c = 2 end
	if Purify.Progress("Forest") >= 100 then c = 3 end
	if c >= 3 and Purify.ShrineCount("Highlands") >= 3 then c = 4 end
	if c >= 4 and Purify.ShrineCount("Ruins") >= 3 then c = 5 end
	return c
end

local function publish()
	local gs = Util.State()
	local newCh = math.max(chapter, computeChapter())
	if newCh ~= chapter then
		local old = chapter
		chapter = newCh
		dirty = true
		if ready and old < newCh then
			Util.Notify(nil, "CHAPTER " .. newCh .. " - " .. (Islands.ChapterTitles[newCh] or ""), "big", 5)
		end
	end
	gs:SetAttribute("Chapter", chapter)
	gs:SetAttribute("TeamMode", mode)
	gs:SetAttribute("TeamStore", storeKind)
	gs:SetAttribute("WorldReady", ready)
	gs:SetAttribute("TeamId", team and team.TeamId or "")
	gs:SetAttribute("TeamName", team and team.Name or "")
	gs:SetAttribute("TeamMembers", memberCount())
	gs:SetAttribute("TeamLastSave", lastSaveOk)
	local total = 0
	for _, it in Items.Resources() do
		local n = stash[it.Id] or 0
		total += n
		gs:SetAttribute("TeamStash_" .. it.Id, n)
	end
	gs:SetAttribute("TeamStash_Total", total)
	for id in objectives do gs:SetAttribute("Obj_" .. id, true) end
	-- roster (nome, papel, online) para o painel TEAM
	local roster = {}
	if team then
		for k, m in team.Members do
			local online = Players:GetPlayerByUserId(tonumber(k) or 0) ~= nil
			table.insert(roster, { u = tonumber(k), n = m.Name or k, r = m.Role, o = online })
		end
		table.sort(roster, function(a, b)
			if ROLE_RANK[a.r] ~= ROLE_RANK[b.r] then return (ROLE_RANK[a.r] or 0) > (ROLE_RANK[b.r] or 0) end
			return tostring(a.n) < tostring(b.n)
		end)
	end
	gs:SetAttribute("TeamRoster", HttpService:JSONEncode(roster))
	for _, p in Players:GetPlayers() do
		p:SetAttribute("TeamRole", roleOf(p))
		p:SetAttribute("TeamId", (team and team.Members[uidKey(p.UserId)]) and team.TeamId or (p:GetAttribute("OwnTeamId") or ""))
	end
end

function Service.IsReady(): boolean return ready end
function Service.Mode(): string return mode end
function Service.Role(player: Player): string return roleOf(player) end
function Service.TeamId(): string? return team and team.TeamId end

-- permissões: Build/Shrine/Stash = Member+, ManageBuild/StashWithdrawAll = Officer+, Kick/Promote = Leader
-- Sem equipe hospedada (mundo temporário / modo sessão) todos podem jogar normalmente (nada é salvo).
function Service.CanAct(player: Player, action: string): boolean
	if not team then return true end
	local rank = ROLE_RANK[roleOf(player)] or 0
	if action == "Build" or action == "Shrine" or action == "Stash" then return rank >= 1 end
	if action == "ManageBuild" then return rank >= 2 end
	if action == "ManageTeam" then return rank >= 3 end
	return false
end

function Service.MarkDirty()
	dirty = true
end

function Service.SaveSoon()
	dirty = true
	local at = os.clock() + T.SaveSoon
	if not saveSoonAt or at < saveSoonAt then saveSoonAt = at end
end

function Service.MarkObjective(id: string)
	if type(id) ~= "string" or objectives[id] then return end
	objectives[id] = true
	Service.SaveSoon()
	publish()
end

----------------------------------------------------------------------------- mundo: serializar / restaurar
local function serializeWorld()
	local obj = {}
	for id in objectives do table.insert(obj, id) end
	table.sort(obj)
	local st = {}
	for id, n in stash do
		if n > 0 then st[id] = n end
	end
	return {
		v = T.Schema,
		Build = Building.Serialize(),
		Purify = Purify.Serialize(),
		Campaign = Campaign.Serialize(),
		Corruption = Corruption.Serialize(),
		Shield = Crystal.Shield(),
		Stash = st,
		Objectives = obj,
		Chapter = chapter,
		VitalCores = Util.State():GetAttribute("VitalCores") or 0, -- informativo (o visual do gigante deriva dos núcleos)
	}
end

-- ordem importa: campanha (teto/efeitos) -> corrupção -> construções -> santuários (purga ninhos) -> resto
local function applyWorld(w): string
	if type(w) ~= "table" then return "mundo novo" end
	if w.v ~= T.Schema then warn("[TeamWorld] schema do mundo " .. tostring(w.v) .. " (esperado " .. T.Schema .. "): migrando campo a campo") end
	local report = {}
	local ok, err = pcall(function() Campaign.Load(w.Campaign) end)
	if not ok then warn("[TeamWorld] Campaign.Load: " .. tostring(err)) end
	ok, err = pcall(function() Corruption.Load(w.Corruption) end)
	if not ok then warn("[TeamWorld] Corruption.Load: " .. tostring(err)) end
	ok, err = pcall(function()
		local built, bad = Building.Load(w.Build)
		table.insert(report, ("peças %d (rejeitadas %d)"):format(built, bad))
	end)
	if not ok then warn("[TeamWorld] Building.Load: " .. tostring(err)) end
	ok, err = pcall(function() Purify.Load(w.Purify) end)
	if not ok then warn("[TeamWorld] Purify.Load: " .. tostring(err)) end
	pcall(function() Crystal.LoadShield(w.Shield) end)
	if type(w.Stash) == "table" then
		for id, n in w.Stash do
			local it = Items.Get(id)
			if it and it.Kind == "Resource" and type(n) == "number" and n == n and n > 0 then
				stash[id] = math.clamp(math.floor(n), 0, T.StashMax)
			end
		end
	end
	if type(w.Objectives) == "table" then
		for _, id in w.Objectives do
			if type(id) == "string" and #id <= 40 then objectives[id] = true end
		end
	end
	if type(w.Chapter) == "number" and w.Chapter == w.Chapter then chapter = math.clamp(math.floor(w.Chapter), 1, 5) end
	table.insert(report, "capítulo " .. chapter)
	return table.concat(report, ", ")
end

----------------------------------------------------------------------------- salvar (serializado, versionado, com lock)
local function buildDoc(release: boolean)
	local doc = {
		v = T.Schema,
		TeamId = team.TeamId,
		Name = team.Name,
		Leader = team.Leader,
		Members = team.Members,
		Blocked = team.Blocked or {},
		CreatedAt = team.CreatedAt,
		Rev = (team.Rev or 0) + 1,
		SavedAt = os.time(),
		Lock = (not release) and { Session = SESSION, Time = os.time() } or nil,
		World = serializeWorld(),
	}
	return doc
end

local function lockIsOurs(lock): boolean
	return lock ~= nil and lock.Session == SESSION
end

local function lockIsLive(lock): boolean
	return lock ~= nil and lock.Session ~= SESSION and (os.time() - (lock.Time or 0)) < T.LockTimeout
end

local function detach(reason: string)
	if mode ~= "Saved" then return end
	mode = "Detached"
	warn("[TeamWorld] gravação desligada: " .. reason)
	Util.Notify(nil, "This fortress is now saved by another server. Progress here will NOT be saved.", "warn", 7)
	publish()
end

local function doSave(release: boolean): boolean
	if mode ~= "Saved" or not team or not store then return false end
	local doc = buildDoc(release)
	local okSize, json = pcall(HttpService.JSONEncode, HttpService, doc)
	if not okSize then
		warn("[TeamWorld] doc não serializável: " .. tostring(json))
		return false
	end
	if #json > T.MaxDocBytes then warn("[TeamWorld] doc grande: " .. #json .. " bytes") end
	local expectedRev = team.Rev or 0
	local why = nil
	local ok, err = tryStore(function()
		why = nil
		return store:UpdateAsync("team_" .. team.TeamId, function(old)
			if old then
				if old.Lock and not lockIsOurs(old.Lock) then why = "lock de outra sessão" return nil end
				if (old.Rev or 0) ~= expectedRev then why = "revisão mais nova no store (" .. tostring(old.Rev) .. " ~= " .. expectedRev .. ")" return nil end
			elseif expectedRev ~= 0 then
				why = "doc sumiu do store"
				return nil
			end
			return doc
		end)
	end)
	if not ok then
		warn("[TeamWorld] save falhou (rede): " .. tostring(err) .. " - tento de novo no próximo ciclo")
		return false
	end
	if why then
		detach(why)
		return false
	end
	team.Rev = doc.Rev
	lastSaveOk = os.time()
	dirty = false
	if release then mode = "Detached" end
	publish()
	return true
end

-- um save por vez; pedidos durante um save viram UM save extra depois
function Service.Save(release: boolean?): boolean
	if saving then
		saveQueued = true
		while saving do task.wait(0.1) end
		if not release and not dirty then return true end
	end
	saving = true
	saveQueued = false
	local ok, res = pcall(doSave, release == true)
	saving = false
	if not ok then warn("[TeamWorld] erro no save: " .. tostring(res)) end
	return ok and res == true
end

----------------------------------------------------------------------------- índice de membros
-- retorna (leuComSucesso, teamId?) - falha de rede NUNCA vira "sem equipe"
local function readMemberIndex(uid: number): (boolean, string?)
	if not store then return false, nil end
	local ok, v = tryStore(function() return store:GetAsync("member_" .. uid) end)
	if not ok then return false, nil end
	if type(v) == "table" and type(v.TeamId) == "string" and v.TeamId ~= "" then return true, v.TeamId end
	return true, nil
end

-- só aponta para teamId se o índice estiver vazio ou já apontar para ela (nunca rouba membro de outra equipe)
local function setMemberIndex(uid: number, teamId: string?, onlyIf: string?): boolean
	if not store then return false end
	local wrote = false
	local ok = tryStore(function()
		wrote = false
		return store:UpdateAsync("member_" .. uid, function(old)
			wrote = false
			local cur = type(old) == "table" and old.TeamId or nil
			if cur == "" then cur = nil end
			if teamId then
				if cur and cur ~= teamId then return nil end
			else
				if cur ~= onlyIf then return nil end
			end
			wrote = true
			return { TeamId = teamId or "", At = os.time() }
		end)
	end)
	return ok and wrote
end

----------------------------------------------------------------------------- hospedar / entrar
local function finishLoad(w)
	local report = applyWorld(w)
	ready = true
	publish()
	Service.Loaded:Fire(team and team.TeamId)
	print("[TeamWorld] mundo pronto (" .. mode .. ", store " .. storeKind .. "): " .. report)
end

local function temporaryWorld(reason: string)
	team = nil
	mode = "Session"
	ready = true
	warn("[TeamWorld] mundo temporário: " .. reason)
	publish()
end

-- tenta pegar o lock do doc da equipe; retorna (doc|nil, motivo)
local function claimTeam(teamId: string, uid: number)
	local why = nil
	local ok, doc = tryStore(function()
		why = nil
		return store:UpdateAsync("team_" .. teamId, function(old)
			if not old then why = "missing" return nil end
			if not (type(old.Members) == "table" and old.Members[uidKey(uid)]) then why = "notmember" return nil end
			if lockIsLive(old.Lock) then why = "locked" return nil end
			old.Lock = { Session = SESSION, Time = os.time() }
			return old
		end)
	end)
	if not ok then return nil, "network" end
	if why then return nil, why end
	return doc, nil
end

local function createTeam(player: Player): boolean
	local id = string.sub(HttpService:GenerateGUID(false):gsub("-", ""), 1, 12)
	team = {
		TeamId = id,
		Name = player.DisplayName .. "'s Team",
		Leader = player.UserId,
		Members = { [uidKey(player.UserId)] = { Role = "Leader", JoinedAt = os.time(), Name = player.Name } },
		Blocked = {},
		CreatedAt = os.time(),
		Rev = 0,
	}
	mode = "Saved"
	if not setMemberIndex(player.UserId, id) then
		return false
	end
	if not doSave(false) then return false end
	Util.Notify(player, "New team created: " .. team.Name .. ". Your fortress and progress are saved for the whole team.", "good", 6)
	return true
end

local function joinHostTeam(player: Player): boolean
	if memberCount() >= T.MaxMembers then return false end
	if team.Blocked and team.Blocked[uidKey(player.UserId)] then return false end -- saiu/foi removido: só visita
	if not setMemberIndex(player.UserId, team.TeamId) then return false end
	team.Members[uidKey(player.UserId)] = { Role = "Member", JoinedAt = os.time(), Name = player.Name }
	Service.SaveSoon()
	Util.Notify(nil, player.DisplayName .. " joined " .. team.Name .. "!", "good", 4)
	return true
end

local function onPlayerAdded(player: Player)
	-- Match worlds are session-based co-op squads: all admitted players share the match fortress & stash.
	if require(ReplicatedStorage.Shared.MatchConfig).Enabled then
		if not ready or not team then
			team = {
				TeamId = "match_" .. string.sub(SESSION, 1, 8),
				Name = player.DisplayName .. "'s Squad",
				Leader = player.UserId,
				Members = { [uidKey(player.UserId)] = { Role = "Leader", JoinedAt = os.time(), Name = player.Name } },
				Blocked = {},
				CreatedAt = os.time(),
				Rev = 0,
			}
			mode = "Session"
			ready = true
			publish()
			Service.Loaded:Fire(team.TeamId)
		else
			if not team.Members[uidKey(player.UserId)] and memberCount() < T.MaxMembers then
				team.Members[uidKey(player.UserId)] = { Role = "Member", JoinedAt = os.time(), Name = player.Name }
			end
			publish()
		end
		return
	end
	-- servidor de grupo: quem não é o líder espera o líder hospedar a equipe dele (até Config.Party.HostWait)
	if Party and not ready then
		local okG, errG = pcall(Party.HostGate, player)
		if not okG then warn("[TeamWorld] HostGate: " .. tostring(errG)) end
	end
	while claimBusy do task.wait(0.1) end
	if not player.Parent then return end
	claimBusy = true
	local ok, err = pcall(function()
		if not store then
			if not ready then temporaryWorld("sem DataStore (publique e ative API Services)") end
			return
		end
		local readOk, own = readMemberIndex(player.UserId)
		player:SetAttribute("OwnTeamId", own or "")
		if not readOk then
			-- não sabemos a equipe dele: nunca criar equipe nova nem entrar em outra por engano
			if not ready then temporaryWorld("falha de rede ao ler o índice de membros") end
			Util.Notify(player, "Could not read your team save (network). You are visiting - nothing of yours is changed.", "warn", 8)
			return
		end
		if not ready then
			-- servidor ainda sem mundo: hospeda a equipe deste jogador (ou cria uma)
			if own then
				local doc, why = claimTeam(own, player.UserId)
				-- servidor de grupo: o servidor público de onde o grupo saiu pode ainda estar gravando/liberando o lock
				local retryFor = Party and Party.LockRetry() or 0
				if why == "locked" and retryFor > 0 then
					Util.Notify(player, "Abrindo o mundo da equipe...", "info", 6)
					local t0 = os.clock()
					while why == "locked" and os.clock() - t0 < retryFor and player.Parent do
						task.wait(5)
						doc, why = claimTeam(own, player.UserId)
					end
				end
				if doc then
					team = { TeamId = doc.TeamId, Name = doc.Name, Leader = doc.Leader, Members = doc.Members, Blocked = type(doc.Blocked) == "table" and doc.Blocked or {}, CreatedAt = doc.CreatedAt, Rev = doc.Rev or 0 }
					mode = "Saved"
					finishLoad(doc.World)
					Util.Notify(player, "Welcome back to " .. team.Name .. "! Your fortress was restored.", "good", 5)
					return
				elseif why == "locked" then
					temporaryWorld("equipe " .. own .. " aberta em outro servidor")
					Util.Notify(player, "Your team's world is open in another server - join your teammates there. This world is temporary.", "warn", 8)
					return
				elseif why == "network" then
					temporaryWorld("falha de rede ao abrir a equipe")
					Util.Notify(player, "Could not load your team's world (network). This world is temporary and will NOT be saved.", "danger", 8)
					return
				end
				-- missing / notmember (expulso): limpa o índice e cria uma equipe nova
				setMemberIndex(player.UserId, nil, own)
				player:SetAttribute("OwnTeamId", "")
			end
			if createTeam(player) then
				finishLoad(nil)
			else
				temporaryWorld("não foi possível criar a equipe")
				Util.Notify(player, "Could not create your team save (network). This world is temporary.", "danger", 8)
			end
			return
		end
		-- servidor já hospeda um mundo
		if not team then return end -- mundo temporário: todos jogam, nada salva
		if team.Members[uidKey(player.UserId)] then
			if mode == "Detached" then
				-- tenta reassumir: só se ninguém gravou depois de nós
				local why = nil
				local okR = tryStore(function()
					return store:UpdateAsync("team_" .. team.TeamId, function(old)
						if not old or (old.Rev or 0) ~= (team.Rev or 0) then why = "rev" return nil end
						if lockIsLive(old.Lock) then why = "locked" return nil end
						old.Lock = { Session = SESSION, Time = os.time() }
						return old
					end)
				end)
				if okR and not why then
					mode = "Saved"
					Util.Notify(player, "Welcome back! Saving is active again.", "good", 4)
				else
					Util.Notify(player, "Your team's world changed in another server. Rejoin to load it - progress here won't be saved.", "warn", 8)
				end
			end
		elseif own and own ~= team.TeamId then
			Util.Notify(player, "You are VISITING " .. team.Name .. ". Your own team's fortress stays safe.", "info", 6)
		elseif mode == "Saved" and not joinHostTeam(player) then
			Util.Notify(player, "You are visiting " .. team.Name .. " (team is full).", "info", 5)
		end
	end)
	claimBusy = false
	if not ok then warn("[TeamWorld] entrada de " .. player.Name .. ": " .. tostring(err)) end
	publish()
end

local function onlineMembers(): number
	if not team then return 0 end
	local n = 0
	for _, p in Players:GetPlayers() do
		if team.Members[uidKey(p.UserId)] then n += 1 end
	end
	return n
end

local function transferLeadership(exceptUid: number?)
	local best, bestRank, bestAt = nil, -1, math.huge
	for k, m in team.Members do
		if tonumber(k) ~= exceptUid then
			local r = ROLE_RANK[m.Role] or 0
			if r > bestRank or (r == bestRank and (m.JoinedAt or 0) < bestAt) then best, bestRank, bestAt = k, r, m.JoinedAt or 0 end
		end
	end
	if best then
		team.Members[best].Role = "Leader"
		team.Leader = tonumber(best)
	end
	return best
end

local function onPlayerRemoving(player: Player)
	if not team then return end
	if storeKind == "session" then
		local me = team.Members[uidKey(player.UserId)]
		if me then
			if me.Role == "Leader" and transferLeadership(player.UserId) then
				me.Role = "Member"
			end
			task.defer(publish)
		end
		return
	end
	if mode ~= "Saved" then return end
	if not team.Members[uidKey(player.UserId)] then return end
	task.defer(function()
		if onlineMembers() == 0 then
			-- último membro saiu: grava e LIBERA o lock (a equipe pode abrir o mundo em outro servidor)
			Service.Save(true)
		else
			Service.SaveSoon()
		end
		publish()
	end)
end

----------------------------------------------------------------------------- ações da equipe (remote Team)

function Service.TeamAction(player: Player, action: any, target: any): (boolean, string?)
	if type(action) ~= "string" then return false, "invalid" end
	if not team or (mode ~= "Saved" and storeKind ~= "session") then return false, "Team changes need an active team save" end
	if storeKind == "session" and (action == "Leave" or action == "Kick") then
		return false, "Squad members stay together for this match"
	end
	if not Util.RateLimit(player, "TeamAction", 1, 3) then return false, "Too fast" end
	local me = team.Members[uidKey(player.UserId)]
	if not me then return false, "You are not in this team" end
	if action == "Leave" then
		team.Members[uidKey(player.UserId)] = nil
		team.Blocked = team.Blocked or {}
		team.Blocked[uidKey(player.UserId)] = true
		if me.Role == "Leader" then transferLeadership(player.UserId) end
		setMemberIndex(player.UserId, nil, team.TeamId)
		player:SetAttribute("OwnTeamId", "")
		Service.SaveSoon()
		publish()
		Util.Notify(player, "You left the team. You are now a visitor in this world.", "info", 5)
		return true
	end
	if type(target) ~= "number" or target ~= math.floor(target) then return false, "invalid" end
	local tk = uidKey(target)
	local tm = team.Members[tk]
	if not tm or target == player.UserId then return false, "invalid" end
	if me.Role ~= "Leader" then return false, "Only the team leader can do that" end
	if action == "Kick" then
		team.Members[tk] = nil
		team.Blocked = team.Blocked or {}
		team.Blocked[tk] = true
		setMemberIndex(target, nil, team.TeamId)
		local tp = Players:GetPlayerByUserId(target)
		if tp then
			tp:SetAttribute("OwnTeamId", "")
			Util.Notify(tp, "You were removed from " .. team.Name .. ". You are now a visitor.", "warn", 6)
		end
	elseif action == "Promote" then
		if tm.Role ~= "Member" then return false, "Already an officer" end
		tm.Role = "Officer"
	elseif action == "Demote" then
		if tm.Role ~= "Officer" then return false, "Not an officer" end
		tm.Role = "Member"
	elseif action == "MakeLeader" then
		me.Role = "Officer"
		tm.Role = "Leader"
		team.Leader = target
	else
		return false, "invalid"
	end
	Service.SaveSoon()
	publish()
	return true
end

----------------------------------------------------------------------------- depósito coletivo (remote Stash)
function Service.StashCount(id: string): number return stash[id] or 0 end

function Service.StashAction(player: Player, action: any, id: any, n: any): (boolean, string?)
	if type(action) ~= "string" or type(id) ~= "string" or type(n) ~= "number" then return false, "invalid" end
	local it = Items.Get(id)
	if not it or it.Kind ~= "Resource" or n ~= n or n ~= math.floor(n) or n < 1 or n > T.StashStep then return false, "invalid" end
	if not Util.RateLimit(player, "Stash", 4, 6) then return false, "Too fast" end
	if not ready then return false, "The team world is still loading..." end
	if not Service.CanAct(player, "Stash") then return false, "Only team members can use the team stash" end
	if not Building.NearStation(player, "VitalBeacon") then return false, "Stand next to the Vital Beacon" end
	if action == "Deposit" then
		local room = T.StashMax - (stash[id] or 0)
		n = math.min(n, room)
		if n <= 0 then return false, "The stash is full of " .. it.Name end
		if not Inventory.Spend(player, { [id] = n }) then return false, "You don't have " .. n .. " " .. it.Name end
		stash[id] = (stash[id] or 0) + n
	elseif action == "Withdraw" then
		n = math.min(n, stash[id] or 0)
		if n <= 0 then return false, "No " .. it.Name .. " in the stash" end
		-- síncrono (sem yield entre checar e mover) => sem duplicação por requisições simultâneas
		local got = Inventory.Add(player, id, n)
		if got <= 0 then return false, "Your bag is full of " .. it.Name end
		stash[id] -= got
	else
		return false, "invalid"
	end
	-- os dois saves acontecem logo em seguida (janela de crash entre eles documentada)
	if Data then Data.MarkDirty(player) end
	Service.SaveSoon()
	publish()
	return true
end

----------------------------------------------------------------------------- QA (somente Studio)
if RunService:IsStudio() then
	Service._Test = {
		store = function() return store end,
		session = function() return SESSION end,
		team = function() return team end,
		serialize = serializeWorld,
		setChapter = function(c) chapter = c end,
	}
	-- chamadas via ServerStorage.DevQA (só Studio + store simulado)
	function Service.QA_FailNext(n: number)
		if storeKind == "mock" then store.failNext = n end
	end
	-- simula OUTRO servidor gravando o mesmo doc (revisão mais nova + lock dele)
	function Service.QA_ForeignWrite()
		if storeKind ~= "mock" or not team then return false end
		store:UpdateAsync("team_" .. team.TeamId, function(old)
			old.Rev = (old.Rev or 0) + 1
			old.Lock = { Session = "OTHER-SERVER", Time = os.time() }
			return old
		end)
		return true
	end
	function Service.QA_Status()
		return mode, team and team.Rev or -1, dirty, lastSaveOk
	end
end

function Service.Init(d)
	Building = d.BuildingService
	Purify = d.IslandPurificationService
	Campaign = d.CampaignService
	Corruption = d.CorruptionService
	Crystal = d.CrystalEconomyService
	Inventory = d.InventoryService
	Data = d.PlayerDataService
	Party = d.PartyService
	if require(ReplicatedStorage.Shared.MatchConfig).Enabled then
		storeKind = "session"
	else
		initStore()
	end
end

function Service.Start()
	if Config.Mode ~= "Survival" then
		ready = true
		return
	end
	publish()
	Remotes.Get("Team").OnServerEvent:Connect(function(player, action, target)
		local ok, why = Service.TeamAction(player, action, target)
		if not ok and why and why ~= "invalid" then Util.Notify(player, why, "warn", 3) end
	end)
	Remotes.Get("Stash").OnServerEvent:Connect(function(player, action, id, n)
		local ok, why = Service.StashAction(player, action, id, n)
		if not ok and why and why ~= "invalid" then Util.Notify(player, why, "warn", 2.5) end
	end)
	-- eventos que mudam o mundo => salvar logo
	Building.Placed:Connect(function() Service.SaveSoon() end)
	Building.Removed:Connect(function() Service.SaveSoon() end)
	Purify.SectorPurified:Connect(function() Service.SaveSoon() publish() end)
	Campaign.Completed:Connect(function(flag)
		Service.SaveSoon()
		publish()
		-- próximo objetivo depois do núcleo (uma vez, após o anúncio grande)
		if flag == "ForestCore" then
			task.delay(6, function()
				Util.Notify(nil, "NEXT: return to the Vital Beacon, build a GREATER PURIFIER, then heal the CRYSTAL HIGHLANDS (Chapter 3).", "info", 7)
			end)
		end
	end)
	Corruption.NestDestroyed:Connect(function() Service.MarkObjective("FirstNest") end)
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, p in Players:GetPlayers() do task.spawn(onPlayerAdded, p) end
	-- laço: autosave (renova lock), save rápido, objetivos de visita, capítulo
	task.spawn(function()
		local lastAuto = os.clock()
		while true do
			task.wait(1)
			if ready and team then
				for _, p in Players:GetPlayers() do
					if p:GetAttribute("VisitedForest") and team.Members[uidKey(p.UserId)] then Service.MarkObjective("ForestVisited") end
				end
			end
			if ready then publish() end
			if mode == "Saved" then
				local now = os.clock()
				if (saveSoonAt and now >= saveSoonAt) or now - lastAuto >= T.Autosave then
					saveSoonAt = nil
					lastAuto = now
					task.spawn(Service.Save, false)
				end
			end
		end
	end)
	game:BindToClose(function()
		if mode == "Saved" then Service.Save(true) end
	end)
end

return Service
