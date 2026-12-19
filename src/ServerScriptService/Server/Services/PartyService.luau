--!strict
-- New circle queues own matchmaking. Keep the former implementation below for rollback only.
if require(game.ReplicatedStorage.Shared.MatchConfig).Enabled then
	return {
		Init = function() end, Start = function() end, HostGate = function() end,
		LockRetry = function() return 0 end,
		IsPartyServer = function() return true end,
	}
end
-- PartyService (Lobby, 2026-11-09): GRUPOS FECHADOS de até 8 que viajam juntos para um SERVIDOR RESERVADO do mesmo place.
--  * Lobby = o próprio servidor público (sem start place separado). Painel GRUPO [P] no cliente (PartyController).
--  * Estado vivo em MemoryStore (HashMap Config.Party.MapName): code_<CÓDIGO> = grupo, user_<UserId> = código (voltar ao
--    grupo), ps_<PrivateServerId> = código (o servidor reservado descobre o seu grupo). NADA do grupo vai para DataStore:
--    o MUNDO do grupo é o mundo persistente da EQUIPE do líder (TeamWorldService), que continua salvando como hoje.
--  * Servidor reservado: só membros ficam (os outros voltam a um servidor público); TeamWorldService espera o líder
--    (HostGate) para hospedar a equipe DELE e tenta de novo (LockRetry) se o servidor público de origem ainda segura o lock.
--  * Teleporte: TeleportAsync + TeleportOptions.ReservedServerAccessCode, retry no pcall e em TeleportInitFailed.
--  * Studio: TeleportService não funciona -> ReserveServer/teleporte SIMULADOS (lista QA). MemoryStore com sufixo _STUDIO;
--    se o MemoryStore falhar no Studio, cai para memória local. Nunca em produção.
local Players = game:GetService("Players")
local MemoryStoreService = game:GetService("MemoryStoreService")
local TeleportService = game:GetService("TeleportService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.GameConfig) :: any
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Util = require(script.Parent.Parent.Util)

local Service = {}
local P = Config.Party
local IS_STUDIO = RunService:IsStudio()
local ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ"
local rng = Random.new()

type Member = { u: number, n: string, t: number }
type Party = {
	v: number, Code: string, Leader: number, HostLeader: number?, Members: { Member }, Banned: { [string]: boolean },
	State: string, Access: string?, Ps: string?, StartedAt: number?, At: number,
}

local TeamWorld: any = nil

----------------------------------------------------------------------------- MemoryStore (retry; memória local só no Studio)
local map: any = nil
local mock: { [string]: any }? = nil

local function copy(v: any): any
	if v == nil then return nil end
	return HttpService:JSONDecode(HttpService:JSONEncode({ v = v })).v
end

local function initMap()
	local ok, res = pcall(function()
		return MemoryStoreService:GetHashMap(P.MapName .. (IS_STUDIO and "_STUDIO" or ""))
	end)
	if ok then
		map = res
	else
		warn("[Party] MemoryStore indisponível: " .. tostring(res))
		if IS_STUDIO then mock = {} end
	end
end

local function memTry(fn: () -> any): (boolean, any)
	local last: any = nil
	for attempt = 1, 3 do
		local ok, res = pcall(fn)
		if ok then return true, res end
		last = res
		task.wait(0.4 * attempt)
	end
	warn("[Party] MemoryStore falhou: " .. tostring(last))
	if IS_STUDIO and not mock then
		mock = {}
		warn("[Party] Studio: grupos em memória local (só este servidor)")
	end
	return false, last
end

local function memGet(key: string): (boolean, any)
	local m = mock
	if m then return true, copy(m[key]) end
	if not map then return false, nil end
	return memTry(function() return map:GetAsync(key) end)
end

-- fn pode rodar mais de uma vez (retry): quem chama zera suas variáveis capturadas no início de fn. nil = cancela.
local function memUpdate(key: string, fn: (any) -> any, ttl: number): boolean
	local m = mock
	if m then
		local nv = fn(copy(m[key]))
		if nv ~= nil then m[key] = copy(nv) end
		return true
	end
	if not map then return false end
	local ok = memTry(function() return map:UpdateAsync(key, fn, ttl) end)
	return ok
end

local function memSet(key: string, v: any, ttl: number): boolean
	return memUpdate(key, function() return v end, ttl)
end

local function memRemove(key: string)
	local m = mock
	if m then
		m[key] = nil
		return
	end
	if map then memTry(function() map:RemoveAsync(key) return true end) end
end

----------------------------------------------------------------------------- estado local deste servidor
local myCode: { [number]: string } = {} -- UserId (neste servidor) -> código do grupo
local cache: { [string]: Party } = {}
local invites: { [number]: { code: string, from: string, at: number } } = {}
local departing: { [number]: boolean } = {} -- teleporte em andamento (PlayerRemoving não tira do grupo)
local joinedAt: { [number]: number } = {} -- os.time() de chegada (regra do teleporte automático)
local lastPush: { [number]: string } = {}
local lastTouch: { [string]: number } = {}
local busy: { [Player]: boolean } = {}
local tpAttempts: { [number]: number } = {}
local autoSent: { [number]: number } = {} -- UserId -> StartedAt já enviado (teleporte automático só 1x por início)
local reservedCode: string? = nil -- este servidor É o servidor reservado deste grupo
local reservedLoaded = false
local simulatedReserved = false
local qaTeleports: { any } = {}

local function isReservedInstance(): boolean
	return simulatedReserved or (game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0)
end

local function newCode(): string
	local t = table.create(P.CodeLength)
	for i = 1, P.CodeLength do
		local k = rng:NextInteger(1, #ALPHABET)
		t[i] = string.sub(ALPHABET, k, k)
	end
	return table.concat(t)
end

local function cleanCode(c: any): string?
	if type(c) ~= "string" or #c < 4 or #c > 16 then return nil end
	local s = string.upper((c:gsub("%s", "")))
	if #s ~= P.CodeLength or s:find("[^" .. ALPHABET .. "]") then return nil end
	return s
end

local function valid(r: any): boolean
	return type(r) == "table" and type(r.Code) == "string" and type(r.Members) == "table" and type(r.Leader) == "number"
end

local function memberIdx(p: Party, uid: number): number?
	for i, m in p.Members do
		if m.u == uid then return i end
	end
	return nil
end

local function isInt(n: any): boolean
	return type(n) == "number" and n == n and n == math.floor(n) and math.abs(n) < 2 ^ 52
end

----------------------------------------------------------------------------- estado para o cliente
local function stateFor(uid: number): { [string]: any }
	local code = myCode[uid]
	local p = code and cache[code]
	if not p then
		return { InParty = false, Reserved = reservedCode ~= nil }
	end
	local members = {}
	for _, m in p.Members do
		table.insert(members, { u = m.u, n = m.n, here = Players:GetPlayerByUserId(m.u) ~= nil, leader = m.u == p.Leader })
	end
	return {
		InParty = true,
		Code = p.Code,
		IsLeader = p.Leader == uid,
		Members = members,
		Max = P.MaxMembers,
		State = p.State,
		Reserved = reservedCode == p.Code,
		CanRejoin = p.State == "Started" and reservedCode ~= p.Code and p.Access ~= nil,
	}
end

local function push(uid: number, force: boolean?)
	local pl = Players:GetPlayerByUserId(uid)
	if not pl then return end
	local st = stateFor(uid)
	local json = HttpService:JSONEncode(st)
	if not force and lastPush[uid] == json then return end
	lastPush[uid] = json
	pl:SetAttribute("InParty", st.InParty == true)
	Remotes.Get("Party"):FireClient(pl, "State", st)
end

local function pushParty(code: string)
	for uid, c in myCode do
		if c == code then push(uid) end
	end
end

local function notifyParty(code: string, text: string, style: string, exceptUid: number?)
	for uid, c in myCode do
		if c == code and uid ~= exceptUid then
			local pl = Players:GetPlayerByUserId(uid)
			if pl then Util.Notify(pl, text, style, 4) end
		end
	end
end

local function publishServer()
	local gs = Util.State()
	gs:SetAttribute("PartyServer", reservedCode ~= nil)
	gs:SetAttribute("PartyCode", reservedCode or "")
end

----------------------------------------------------------------------------- teleporte (retry + TeleportInitFailed)
local function teleportTo(list: { Player }, access: string?, code: string?)
	local players = {}
	for _, pl in list do
		if pl.Parent then
			departing[pl.UserId] = true
			table.insert(players, pl)
		end
	end
	if #players == 0 then return end
	if IS_STUDIO then
		for _, pl in players do
			table.insert(qaTeleports, { u = pl.UserId, to = access or "PUBLIC", code = code or "" })
			Util.Notify(pl, "[Studio] Teleporte simulado (só funciona no jogo publicado).", "info", 4)
			-- no Studio ninguém sai de verdade: libera o jogador de novo
			task.delay(1, function() departing[pl.UserId] = nil end)
		end
		return
	end
	task.spawn(function()
		local opts = Instance.new("TeleportOptions")
		if access then opts.ReservedServerAccessCode = access end
		opts:SetTeleportData({ party = code or "" }) -- só informativo: o servidor reservado confia no MemoryStore, não nisto
		local ok, err = false, nil
		for attempt = 1, P.TeleportRetries do
			local still = {}
			for _, pl in players do
				if pl.Parent then table.insert(still, pl) end
			end
			if #still == 0 then return end
			ok, err = pcall(function() TeleportService:TeleportAsync(game.PlaceId, still, opts) end)
			if ok then break end
			warn("[Party] TeleportAsync falhou (tentativa " .. attempt .. "): " .. tostring(err))
			task.wait(2 * attempt)
		end
		if not ok then
			for _, pl in players do
				departing[pl.UserId] = nil
				if pl.Parent then Util.Notify(pl, "Falha no teleporte. Tente de novo pelo painel GRUPO.", "danger", 6) end
			end
		end
	end)
end

local function onTeleportFailed(pl: Player, result: Enum.TeleportResult, msg: string, placeId: number, opts: TeleportOptions?)
	if result == Enum.TeleportResult.IsTeleporting then return end
	local n = (tpAttempts[pl.UserId] or 0) + 1
	tpAttempts[pl.UserId] = n
	warn("[Party] TeleportInitFailed " .. pl.Name .. ": " .. tostring(result) .. " " .. tostring(msg))
	local transient = result == Enum.TeleportResult.Flooded or result == Enum.TeleportResult.Failure
	if transient and n <= P.TeleportRetries then
		task.delay(2 * n, function()
			if IS_STUDIO then
				table.insert(qaTeleports, { u = pl.UserId, to = "RETRY", code = "" }) -- TeleportAsync real encerra o Play do Studio
			elseif pl.Parent then
				local ok, err = pcall(function() TeleportService:TeleportAsync(placeId, { pl }, opts) end)
				if not ok then warn("[Party] retry de teleporte falhou: " .. tostring(err)) end
			end
		end)
		return
	end
	departing[pl.UserId] = nil
	tpAttempts[pl.UserId] = nil
	if result == Enum.TeleportResult.GameFull then
		Util.Notify(pl, "O servidor do grupo está cheio.", "danger", 6)
	else
		Util.Notify(pl, "Falha no teleporte. Tente de novo pelo painel GRUPO.", "danger", 6)
	end
end

local function sendToPublic(pl: Player)
	teleportTo({ pl }, nil, nil)
end

----------------------------------------------------------------------------- operações no grupo (atômicas no MemoryStore)
local function setUser(uid: number, code: string?)
	if code then
		memSet("user_" .. uid, code, P.Expire)
	else
		memRemove("user_" .. uid)
	end
end

local function attach(uid: number, code: string, rec: Party)
	myCode[uid] = code
	cache[code] = rec
	invites[uid] = nil
end

local function detachLocal(uid: number)
	myCode[uid] = nil
	push(uid)
end

-- adiciona (uid, nome) ao grupo; retorna (ok, motivo, registro)
local function joinRecord(uid: number, name: string, code: string): (boolean, string?, Party?)
	local why: string? = nil
	local result: Party? = nil
	local ok = memUpdate("code_" .. code, function(old)
		why, result = nil, nil
		if not valid(old) or old.State == "Closed" then
			why = "Código inválido ou grupo encerrado."
			return nil
		end
		if type(old.Banned) == "table" and old.Banned[tostring(uid)] then
			why = "Você foi removido deste grupo."
			return nil
		end
		if memberIdx(old, uid) then
			result = old -- já é membro (voltando)
			return nil
		end
		if #old.Members >= P.MaxMembers then
			why = "O grupo está cheio."
			return nil
		end
		table.insert(old.Members, { u = uid, n = string.sub(name, 1, 40), t = os.time() })
		old.At = os.time()
		result = old
		return old
	end, P.Expire)
	if not ok then return false, "Rede instável. Tente de novo.", nil end
	if why then return false, why, nil end
	return result ~= nil, nil, result
end

-- tira uid do grupo (ban = expulso). Se era o líder, o membro mais antigo assume. Grupo vazio = apagado.
local function removeRecord(code: string, uid: number, ban: boolean): Party?
	local result: Party? = nil
	local emptied = false
	local ok = memUpdate("code_" .. code, function(old)
		result, emptied = nil, false
		if not valid(old) then return nil end
		if ban then
			if type(old.Banned) ~= "table" then old.Banned = {} end
			old.Banned[tostring(uid)] = true
		end
		local i = memberIdx(old, uid)
		if i then table.remove(old.Members, i) end
		if old.Leader == uid and #old.Members > 0 then old.Leader = old.Members[1].u end
		if #old.Members == 0 then
			emptied = true
			old.State = "Closed"
		end
		old.At = os.time()
		result = old
		return old
	end, P.Expire)
	if not ok then return nil end
	if emptied and result then
		memRemove("code_" .. code)
		if result.Ps then memRemove("ps_" .. result.Ps) end
		cache[code] = nil
		return nil
	end
	if result then cache[code] = result end
	return result
end

local function create(pl: Player): (boolean, string?)
	if myCode[pl.UserId] then return false, "Você já está em um grupo." end
	if reservedCode then return false, "Vocês já estão no servidor do grupo." end
	for _ = 1, 5 do
		local code = newCode()
		local rec: Party = {
			v = 1, Code = code, Leader = pl.UserId, Members = { { u = pl.UserId, n = pl.DisplayName, t = os.time() } },
			Banned = {}, State = "Lobby", At = os.time(),
		}
		local created = false
		local ok = memUpdate("code_" .. code, function(old)
			created = false
			if old ~= nil then return nil end -- código já usado: sorteia outro
			created = true
			return rec
		end, P.Expire)
		if not ok then return false, "Rede instável. Tente de novo." end
		if created then
			attach(pl.UserId, code, rec)
			setUser(pl.UserId, code)
			lastTouch[code] = os.clock()
			push(pl.UserId)
			Util.Notify(pl, "Grupo criado! Convide amigos ou passe o código.", "good", 4)
			return true
		end
	end
	return false, "Rede instável. Tente de novo."
end

local function join(pl: Player, code: string): (boolean, string?)
	local cur = myCode[pl.UserId]
	if cur == code then return false, "Você já está neste grupo." end
	if cur then return false, "Saia do seu grupo atual primeiro." end
	if reservedCode then return false, "Vocês já estão no servidor do grupo." end
	local ok, why, rec = joinRecord(pl.UserId, pl.DisplayName, code)
	if not ok or not rec then return false, why end
	attach(pl.UserId, code, rec)
	setUser(pl.UserId, code)
	pushParty(code)
	notifyParty(code, "Entrou no grupo: " .. pl.DisplayName, "good", pl.UserId)
	Util.Notify(pl, "Você entrou no grupo!", "good", 4)
	if rec.State == "Started" and rec.Access then
		Util.Notify(pl, "Partindo para o servidor do grupo...", "info", 5)
		teleportTo({ pl }, rec.Access, code)
	end
	return true
end

local function leave(pl: Player): (boolean, string?)
	local code = myCode[pl.UserId]
	if not code then return false, "Você não está em um grupo." end
	local wasReserved = reservedCode == code
	removeRecord(code, pl.UserId, false)
	setUser(pl.UserId, nil)
	detachLocal(pl.UserId)
	pushParty(code)
	notifyParty(code, "Saiu do grupo: " .. pl.DisplayName, "info")
	Util.Notify(pl, "Você saiu do grupo.", "info", 4)
	if wasReserved then
		Util.Notify(pl, "Voltando para um servidor público...", "info", 5)
		sendToPublic(pl)
	end
	return true
end

local function kick(pl: Player, target: any): (boolean, string?)
	if not isInt(target) or target == pl.UserId then return false, "invalid" end
	local code = myCode[pl.UserId]
	local p = code and cache[code]
	if not code or not p then return false, "Você não está em um grupo." end
	if p.Leader ~= pl.UserId then return false, "Só o líder pode fazer isso." end
	if not memberIdx(p, target) then return false, "invalid" end
	local rec = removeRecord(code, target, true)
	if not rec then return false, "Rede instável. Tente de novo." end
	local tp = Players:GetPlayerByUserId(target)
	if tp and myCode[target] == code then
		setUser(target, nil)
		detachLocal(target)
		Util.Notify(tp, "Você foi removido do grupo.", "warn", 6)
		if reservedCode == code then sendToPublic(tp) end
	else
		setUser(target, nil) -- em outro servidor: o poll de lá percebe e avisa
	end
	pushParty(code)
	return true
end

local function invite(pl: Player, target: any): (boolean, string?)
	if not isInt(target) or target == pl.UserId then return false, "invalid" end
	local code = myCode[pl.UserId]
	local p = code and cache[code]
	if not code or not p then return false, "Crie um grupo primeiro." end
	local tp = Players:GetPlayerByUserId(target)
	if not tp then return false, "Esse jogador não está neste servidor." end
	if myCode[target] then return false, "Esse jogador já está em um grupo." end
	if #p.Members >= P.MaxMembers then return false, "O grupo está cheio." end
	if not Util.Cooldown(pl.UserId .. ":PartyInvite:" .. target, 8) then return false, "Convite já enviado. Aguarde." end
	invites[target] = { code = code, from = pl.DisplayName, at = os.clock() }
	Remotes.Get("Party"):FireClient(tp, "Invite", { From = pl.DisplayName, Code = code })
	Util.Notify(pl, "Convite enviado para " .. tp.DisplayName, "good", 3)
	return true
end

local function accept(pl: Player): (boolean, string?)
	local inv = invites[pl.UserId]
	invites[pl.UserId] = nil
	if not inv or os.clock() - inv.at > P.InviteTTL then return false, "O convite expirou." end
	return join(pl, inv.code)
end

local function reserve(): (boolean, string?, string?)
	if IS_STUDIO then
		local g = HttpService:GenerateGUID(false)
		return true, "STUDIO-ACCESS-" .. g, "STUDIO-PS-" .. g
	end
	local last: any = nil
	for attempt = 1, 3 do
		local ok, access, ps = pcall(function() return TeleportService:ReserveServer(game.PlaceId) end)
		if ok and type(access) == "string" then return true, access, ps end
		last = access
		task.wait(attempt)
	end
	warn("[Party] ReserveServer falhou: " .. tostring(last))
	return false, nil, nil
end

local function start(pl: Player): (boolean, string?)
	local code = myCode[pl.UserId]
	if not code then return false, "Crie um grupo primeiro." end
	if reservedCode then return false, "Vocês já estão no servidor do grupo." end
	local okG, fresh = memGet("code_" .. code)
	if not okG then return false, "Rede instável. Tente de novo." end
	if not valid(fresh) then return false, "Código inválido ou grupo encerrado." end
	cache[code] = fresh
	if fresh.Leader ~= pl.UserId then return false, "Só o líder pode fazer isso." end
	if fresh.State ~= "Lobby" then return false, "O grupo já começou. Use VOLTAR AO GRUPO." end
	-- o mundo da equipe do líder está hospedado AQUI e há membros da equipe fora do grupo? O lock ficaria preso neste
	-- servidor e o servidor do grupo abriria um mundo temporário. Recusa com explicação.
	if TeamWorld and TeamWorld.TeamId() ~= nil and TeamWorld.Role(pl) ~= "Guest" then
		for _, op in Players:GetPlayers() do
			if op ~= pl and TeamWorld.Role(op) ~= "Guest" and not memberIdx(fresh, op.UserId) then
				return false, "Há membros da sua equipe neste servidor fora do grupo. Convide-os antes de começar."
			end
		end
	end
	if not Util.Cooldown(pl.UserId .. ":PartyStart", 6) then return false, "Aguarde..." end
	local okR, access, ps = reserve()
	if not okR or not access then return false, "Não foi possível reservar o servidor. Tente de novo." end
	local why: string? = nil
	local result: Party? = nil
	local ok = memUpdate("code_" .. code, function(old)
		why, result = nil, nil
		if not valid(old) then why = "Código inválido ou grupo encerrado." return nil end
		if old.Leader ~= pl.UserId then why = "Só o líder pode fazer isso." return nil end
		if old.State ~= "Lobby" then why = "O grupo já começou. Use VOLTAR AO GRUPO." return nil end
		old.State = "Started"
		old.Access = access
		old.Ps = ps
		old.HostLeader = pl.UserId
		old.StartedAt = os.time()
		old.At = os.time()
		result = old
		return old
	end, P.Expire)
	if not ok then return false, "Rede instável. Tente de novo." end
	if why or not result then return false, why end
	if ps then memSet("ps_" .. ps, code, P.ServerExpire) end
	cache[code] = result
	local go = {}
	for uid, c in myCode do
		local mp = Players:GetPlayerByUserId(uid)
		if c == code and mp then
			table.insert(go, mp)
			autoSent[uid] = result.StartedAt or 0
		end
	end
	notifyParty(code, "Partindo para o servidor do grupo...", "good")
	pushParty(code)
	teleportTo(go, access, code) -- membros em outros servidores: o poll de lá leva (AutoTeleportWindow)
	return true
end

local function rejoin(pl: Player): (boolean, string?)
	local code = myCode[pl.UserId]
	if not code then return false, "Você não está em um grupo." end
	if reservedCode == code then return false, "Vocês já estão no servidor do grupo." end
	local okG, fresh = memGet("code_" .. code)
	if not okG then return false, "Rede instável. Tente de novo." end
	if not valid(fresh) or not memberIdx(fresh, pl.UserId) then
		detachLocal(pl.UserId)
		return false, "Código inválido ou grupo encerrado."
	end
	cache[code] = fresh
	if fresh.State ~= "Started" or not fresh.Access then return false, "O grupo ainda não começou." end
	Util.Notify(pl, "Partindo para o servidor do grupo...", "info", 5)
	teleportTo({ pl }, fresh.Access, code)
	return true
end

----------------------------------------------------------------------------- remote Party
local ACTIONS = {
	Create = true, Join = true, Invite = true, Accept = true, Decline = true, Leave = true, Kick = true, Start = true, Rejoin = true, Refresh = true,
}

function Service.Action(pl: Player, action: any, arg: any): (boolean, string?)
	if type(action) ~= "string" or not ACTIONS[action] then return false, "invalid" end
	if action == "Create" then return create(pl) end
	if action == "Join" then
		local code = cleanCode(arg)
		if not code then return false, "Código inválido ou grupo encerrado." end
		return join(pl, code)
	end
	if action == "Invite" then return invite(pl, arg) end
	if action == "Accept" then return accept(pl) end
	if action == "Decline" then
		invites[pl.UserId] = nil
		return true
	end
	if action == "Leave" then return leave(pl) end
	if action == "Kick" then return kick(pl, arg) end
	if action == "Start" then return start(pl) end
	if action == "Rejoin" then return rejoin(pl) end
	push(pl.UserId, true) -- Refresh
	return true
end

local function onRemote(pl: Player, action: any, arg: any)
	if type(action) ~= "string" or not ACTIONS[action] then return end
	if not Util.RateLimit(pl, "Party", 1.5, 4) then
		Util.Notify(pl, "Devagar...", "warn", 2)
		return
	end
	if busy[pl] then return end -- uma operação por vez por jogador (MemoryStore rende)
	busy[pl] = true
	local ok, res, why = pcall(Service.Action, pl, action, arg)
	busy[pl] = nil
	if not ok then
		warn("[Party] " .. action .. ": " .. tostring(res))
		return
	end
	if not res and why and why ~= "invalid" then Util.Notify(pl, why, "warn", 4) end
	push(pl.UserId)
end

----------------------------------------------------------------------------- servidor reservado: host do mundo e porteiro
-- Chamado pelo TeamWorldService ANTES de decidir qual equipe hospedar: quem não é o líder espera o líder chegar
-- (o mundo do grupo é o da equipe do líder). Depois de HostWait segue a regra normal (1º jogador elegível).
function Service.HostGate(pl: Player)
	if not isReservedInstance() then return end
	local t0 = os.clock()
	while not reservedLoaded and os.clock() - t0 < 10 do task.wait(0.2) end
	local code = reservedCode
	local rec = code and cache[code]
	if not rec then return end
	local host = rec.HostLeader or rec.Leader
	if pl.UserId == host then return end
	while TeamWorld and not TeamWorld.IsReady() and os.clock() - t0 < P.HostWait do task.wait(0.25) end
end

-- s fazendo retry do lock do mundo da equipe (0 = comportamento público de sempre)
function Service.LockRetry(): number
	return reservedCode ~= nil and P.LockRetry or 0
end

function Service.IsPartyServer(): boolean
	return reservedCode ~= nil
end

local function gatekeep(pl: Player)
	local code = reservedCode
	if not code then return end
	local rec = cache[code]
	if not rec then return end
	if memberIdx(rec, pl.UserId) then
		if myCode[pl.UserId] ~= code then attach(pl.UserId, code, rec) end
		return
	end
	Util.Notify(pl, "Este é um servidor privado de grupo. Voltando para um servidor público...", "warn", 6)
	task.delay(3, function()
		if pl.Parent then sendToPublic(pl) end
	end)
end

-- líder saiu do servidor do grupo (continua membro e pode voltar): o membro mais antigo ONLINE aqui assume
local function transferLeaderHere(code: string, leftUid: number)
	local okU = memUpdate("code_" .. code, function(old)
		if not valid(old) or old.Leader ~= leftUid then return nil end
		for _, m in old.Members do
			if m.u ~= leftUid and Players:GetPlayerByUserId(m.u) then
				old.Leader = m.u
				return old
			end
		end
		return nil
	end, P.Expire)
	if okU then
		local okG, rec = memGet("code_" .. code)
		if okG and valid(rec) then cache[code] = rec end
		pushParty(code)
	end
end

----------------------------------------------------------------------------- entrada / saída / poll
local function onPlayerAdded(pl: Player)
	local uid = pl.UserId
	joinedAt[uid] = os.time()
	pl:SetAttribute("InParty", false)
	local t0 = os.clock()
	while not reservedLoaded and os.clock() - t0 < 10 do task.wait(0.2) end
	if not pl.Parent then return end
	if reservedCode then
		gatekeep(pl)
	else
		-- grupo de antes (desconectou, voltou de um teleporte falho, saiu do servidor do grupo)
		local ok, code = memGet("user_" .. uid)
		local c = ok and cleanCode(code) or nil
		if c then
			local okR, rec = memGet("code_" .. c)
			if okR and valid(rec) and memberIdx(rec, uid) then
				attach(uid, c, rec)
			elseif okR then
				memRemove("user_" .. uid)
			end
		end
		-- convite de amigo da Roblox com LaunchData = código (string não confiável: validada e tratada como "entrar por código")
		local okJ, jd = pcall(function() return pl:GetJoinData() end)
		local launch = okJ and type(jd) == "table" and cleanCode((jd :: any).LaunchData) or nil
		if launch and pl.Parent then
			if myCode[uid] == nil then
				local okJ2, why = join(pl, launch)
				if not okJ2 and why then Util.Notify(pl, why, "warn", 5) end
			elseif myCode[uid] ~= launch then
				Util.Notify(pl, "Saia do seu grupo atual primeiro.", "warn", 5)
			end
		end
	end
	push(uid, true)
end

local function onPlayerRemoving(pl: Player)
	local uid = pl.UserId
	local code = myCode[uid]
	local wasDeparting = departing[uid]
	myCode[uid] = nil
	invites[uid] = nil
	joinedAt[uid] = nil
	lastPush[uid] = nil
	departing[uid] = nil
	tpAttempts[uid] = nil
	autoSent[uid] = nil
	busy[pl] = nil
	if not code or wasDeparting then return end
	local p = cache[code]
	if reservedCode == code then
		if p and p.Leader == uid then task.spawn(transferLeaderHere, code, uid) end
	elseif p and p.State == "Lobby" then
		-- saiu do jogo antes de começar = saiu do grupo
		task.spawn(function()
			removeRecord(code, uid, false)
			setUser(uid, nil)
			pushParty(code)
		end)
	end
	-- grupo já começado, jogador num servidor público: continua membro (pode VOLTAR AO GRUPO depois)
end

local function pollOnce()
	local codes: { [string]: boolean } = {}
	for _, c in myCode do codes[c] = true end
	if reservedCode then codes[reservedCode] = true end
	for code in codes do
		local ok, rec = memGet("code_" .. code)
		if ok then
			if not valid(rec) or rec.State == "Closed" then
				cache[code] = nil
				for uid, c in myCode do
					if c == code then
						detachLocal(uid)
						local pl = Players:GetPlayerByUserId(uid)
						if pl then Util.Notify(pl, "O grupo foi encerrado.", "info", 5) end
					end
				end
			else
				cache[code] = rec
				-- renova TTLs enquanto há alguém do grupo online
				if os.clock() - (lastTouch[code] or 0) >= P.Touch then
					lastTouch[code] = os.clock()
					task.spawn(function()
						memUpdate("code_" .. code, function(old) return valid(old) and old or nil end, P.Expire)
						if reservedCode == code and rec.Ps then memSet("ps_" .. rec.Ps, code, P.ServerExpire) end
						for uid, c in myCode do
							if c == code then memSet("user_" .. uid, code, P.Expire) end
						end
					end)
				end
				for uid, c in myCode do
					if c == code then
						local pl = Players:GetPlayerByUserId(uid)
						if not memberIdx(rec, uid) then
							-- expulso (ou removido) por outro servidor
							detachLocal(uid)
							if pl then
								Util.Notify(pl, "Você foi removido do grupo.", "warn", 6)
								if reservedCode == code then sendToPublic(pl) end
							end
						elseif pl and rec.State == "Started" and rec.Access and reservedCode ~= code and not departing[uid]
							and autoSent[uid] ~= rec.StartedAt
							and (joinedAt[uid] or math.huge) <= (rec.StartedAt or 0) + 1 and os.time() - (rec.StartedAt or 0) <= P.AutoTeleportWindow then
							-- estava esperando no lobby (outro servidor) quando o líder começou: vai junto (1x; depois é VOLTAR AO GRUPO)
							autoSent[uid] = rec.StartedAt or 0
							Util.Notify(pl, "Partindo para o servidor do grupo...", "good", 5)
							teleportTo({ pl }, rec.Access, code)
						end
					end
				end
				-- servidor do grupo: quem não é (mais) membro volta para o público
				if reservedCode == code then
					for _, pl in Players:GetPlayers() do
						if not memberIdx(rec, pl.UserId) and not departing[pl.UserId] then gatekeep(pl) end
					end
				end
				pushParty(code)
			end
		end
	end
end

----------------------------------------------------------------------------- QA (somente Studio, via ServerStorage.DevQA)
if IS_STUDIO then
	function Service.QA_State(uid: number): string
		return HttpService:JSONEncode(stateFor(uid))
	end
	function Service.QA_Record(code: string): string
		local _, r = memGet("code_" .. code)
		return HttpService:JSONEncode(r or "nil")
	end
	function Service.QA_Get(key: string): string
		local _, r = memGet(key)
		return HttpService:JSONEncode(r or "nil")
	end
	function Service.QA_MyCode(uid: number): string?
		return myCode[uid]
	end
	-- simula outro jogador (em outro servidor) entrando pelo código
	function Service.QA_AddFake(code: string, uid: number, name: string): (boolean, string?)
		local ok, why, rec = joinRecord(uid, name, code)
		if ok and rec then
			cache[code] = rec
			pushParty(code)
		end
		return ok, why
	end
	function Service.QA_RemoveFake(code: string, uid: number): string
		local r = removeRecord(code, uid, false)
		pushParty(code)
		return HttpService:JSONEncode(r or "nil")
	end
	function Service.QA_Teleports(): string
		return HttpService:JSONEncode(qaTeleports)
	end
	function Service.QA_Store(): string
		return mock and "mock" or (map and "memorystore" or "none")
	end
	function Service.QA_Poll()
		pollOnce()
	end
	-- este servidor passa a agir como o servidor reservado do grupo (porteiro, liderança, LockRetry)
	function Service.QA_SimulateReserved(code: string?)
		simulatedReserved = code ~= nil
		reservedCode = code
		reservedLoaded = true
		if code then
			local _, rec = memGet("code_" .. code)
			if valid(rec) then cache[code] = rec end
		end
		publishServer()
	end
	function Service.QA_LeaderLeft(code: string, uid: number)
		transferLeaderHere(code, uid)
		local _, rec = memGet("code_" .. code)
		return HttpService:JSONEncode(rec or "nil")
	end
	function Service.QA_TeleportFailed(pl: Player, resultName: string)
		onTeleportFailed(pl, (Enum.TeleportResult :: any)[resultName], "QA", game.PlaceId, nil)
		return tpAttempts[pl.UserId] or 0
	end
	function Service.QA_Cleanup(code: string)
		local _, rec = memGet("code_" .. code)
		if valid(rec) then
			for _, m in rec.Members do memRemove("user_" .. m.u) end
			if rec.Ps then memRemove("ps_" .. rec.Ps) end
		end
		memRemove("code_" .. code)
		for uid, c in myCode do
			if c == code then detachLocal(uid) end
		end
		cache[code] = nil
	end
end

function Service.Init(d: { [string]: any })
	TeamWorld = d.TeamWorldService
	initMap()
end

function Service.Start()
	if isReservedInstance() and not simulatedReserved then
		task.spawn(function()
			for attempt = 1, 5 do
				local ok, code = memGet("ps_" .. game.PrivateServerId)
				if ok then
					local c = cleanCode(code)
					if c then
						local ok2, rec = memGet("code_" .. c)
						if ok2 and valid(rec) then
							reservedCode = c
							cache[c] = rec
						end
					end
					break
				end
				task.wait(2 * attempt)
			end
			if not reservedCode then warn("[Party] servidor reservado sem grupo no MemoryStore (expirado?) - age como servidor normal") end
			reservedLoaded = true
			publishServer()
		end)
	else
		reservedLoaded = true
		publishServer()
	end
	Remotes.Get("Party").OnServerEvent:Connect(onRemote)
	TeleportService.TeleportInitFailed:Connect(onTeleportFailed)
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, pl in Players:GetPlayers() do task.spawn(onPlayerAdded, pl) end
	task.spawn(function()
		while true do
			task.wait(P.Poll)
			local ok, err = pcall(pollOnce)
			if not ok then warn("[Party] poll: " .. tostring(err)) end
		end
	end)
end

return Service
