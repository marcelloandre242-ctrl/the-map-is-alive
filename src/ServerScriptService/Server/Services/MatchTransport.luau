--!nonstrict
-- Injected adapter makes retries/timeouts testable without real teleports.
local Transport = {}
Transport.__index = Transport

function Transport.new(adapter, config)
	return setmetatable({ A = adapter, C = config, Active = {}, ByUser = {} }, Transport)
end

function Transport:Start(session, players, callback)
	for _, p in players do if self.ByUser[p.UserId] then return false end end
	local tx = { Session = session, Players = {}, Batch = 0, Deadline = self.A.Now() + self.C.TeleportTimeout, Done = false, Callback = callback }
	for _, p in players do
		local member = { Player = p, Attempts = 0, Status = "PREPARING" }
		tx.Players[p.UserId] = member
		self.ByUser[p.UserId] = tx
	end
	self.Active[session.SessionId] = tx
	self.A.Spawn(function()
		local ok, why = pcall(self.A.Prepare, session)
		if tx.Done then return end
		if not ok or why ~= true or not self.A.Validate(session, players) then
			self:Abort(tx, "Não foi possível preparar a partida. Saia do círculo e tente novamente.")
			return
		end
		self:Send(tx, players)
	end)
	return true
end

function Transport:Send(tx, players)
	if tx.Done or self.A.Now() >= tx.Deadline then return end
	local list = {}
	tx.Batch += 1
	local token = tx.Session.SessionId .. ":" .. tx.Batch
	for _, p in players do
		local m = tx.Players[p.UserId]
		if m and self.A.Present(p) and m.Status ~= "FAILED" and m.Status ~= "LEFT" and m.Attempts < self.C.MaxAttempts and not m.InCall then
			m.Attempts += 1
			m.Status, m.InCall, m.RetryAt = "PENDING", true, nil
			m.Token = token
			table.insert(list, p)
		end
	end
	if #list == 0 then return end
	local ok, err = pcall(self.A.Teleport, tx.Session, list, token)
	if tx.Done then return end
	for _, p in list do
		local m = tx.Players[p.UserId]
		m.InCall = false
		if not ok and m.Status == "PENDING" then self:Failure(tx, m, true) end
	end
	if not ok then self.A.Log(tostring(err)) end
end

function Transport:Failure(tx, m, transient)
	if tx.Done or m.Status == "LEFT" or m.Status == "FAILED" then return end
	if transient and m.Attempts < self.C.MaxAttempts then
		m.Status, m.RetryAt = "RETRY", self.A.Now() + 2 * m.Attempts
		self.A.Notify(m.Player, "Conexão instável. Tentando novamente para a mesma partida...")
	else
		m.Status = "FAILED"
		self.A.Notify(m.Player, "Não foi possível conectar. Você foi liberado para tentar novamente.")
	end
end

function Transport:OnFailed(player, sessionId, destination, result, token)
	local tx = self.ByUser[player.UserId]
	if not tx or tx.Done or tx.Session.SessionId ~= sessionId or tx.Session.PlaceId ~= destination then return end
	local m = tx.Players[player.UserId]
	if token ~= nil and token ~= m.Token then return end
	if m.Status ~= "PENDING" then return end -- deduplicates failure events
	if result == "IsTeleporting" then return end -- wait for departure, never duplicate accepted calls
	self:Failure(tx, m, result == "Failure" or result == "Flooded")
end

function Transport:Complete(tx)
	if tx.Done then return end
	tx.Done = true
	self.Active[tx.Session.SessionId] = nil
	for uid in tx.Players do if self.ByUser[uid] == tx then self.ByUser[uid] = nil end end
	tx.Callback(tx)
end

function Transport:Abort(tx, message)
	for _, m in tx.Players do
		if self.A.Present(m.Player) and m.Status ~= "LEFT" then
			m.Status = "FAILED"
			self.A.Notify(m.Player, message)
		end
	end
	self:Complete(tx)
end

function Transport:Tick()
	local now = self.A.Now()
	for _, tx in self.Active do
		local allDone = true
		for _, m in tx.Players do
			if not self.A.Present(m.Player) then m.Status = "LEFT" end
			if m.Status ~= "LEFT" and m.Status ~= "FAILED" then
				allDone = false
				if m.Status == "RETRY" and not m.InCall and now >= m.RetryAt then
					m.Status = "SENDING" -- lock before task.spawn/yield
					self.A.Spawn(function() self:Send(tx, {m.Player}) end)
				end
			end
		end
		if allDone then self:Complete(tx)
		elseif now >= tx.Deadline then self:Abort(tx, "A conexão demorou demais. Tente entrar novamente no círculo.") end
	end
end

return Transport

