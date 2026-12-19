--!strict
-- Pure, non-yielding state machine. Only the server supplies users, zones and time.
export type Group = { Mode: string, Capacity: number, Duration: number, Members: {number}, State: string, Deadline: number?, SessionId: string?, ReservedServerId: string? }
local Core = {}
Core.__index = Core

function Core.new(modes: {any}, guid: () -> string)
	local self = setmetatable({ Groups = {}, Membership = {}, Guid = guid }, Core)
	for _, m in modes do
		self.Groups[m.Name] = { Mode = m.Name, Capacity = m.Capacity, Duration = m.Countdown, Members = {}, State = "WAITING" }
	end
	return self
end

function Core:Join(uid: number, mode: string): (boolean, string?)
	local g = self.Groups[mode]
	if self.Membership[uid] then return false, "ALREADY_JOINED" end
	if not g or g.State == "TELEPORTING" or #g.Members >= g.Capacity then return false, "FULL" end
	table.insert(g.Members, uid)
	self.Membership[uid] = mode
	return true
end

function Core:Leave(uid: number): boolean
	local mode = self.Membership[uid]
	local g = mode and self.Groups[mode]
	if not g or g.State == "TELEPORTING" then return false end
	self.Membership[uid] = nil
	local i = table.find(g.Members, uid)
	if i then table.remove(g.Members, i) end
	g.State, g.Deadline = "WAITING", nil
	return true
end

function Core:Step(now: number, valid: (number, string) -> boolean): {Group}
	local launch = {}
	for mode, g in self.Groups do
		if g.State == "TELEPORTING" then continue end
		for i = #g.Members, 1, -1 do
			if not valid(g.Members[i], mode) then self:Leave(g.Members[i]) end
		end
		if #g.Members == g.Capacity then
			if g.State ~= "COUNTDOWN" then
				g.State, g.Deadline = "COUNTDOWN", now + g.Duration
			elseif now >= g.Deadline then
				g.State = "TELEPORTING"
				g.SessionId, g.ReservedServerId = self.Guid(), self.Guid()
				table.insert(launch, g)
			end
		end
	end
	return launch
end

function Core:Finish(mode: string, sessionId: string): boolean
	local g = self.Groups[mode]
	if not g or g.State ~= "TELEPORTING" or g.SessionId ~= sessionId then return false end
	for _, uid in g.Members do self.Membership[uid] = nil end
	g.Members = {}
	g.State, g.Deadline, g.SessionId, g.ReservedServerId = "WAITING", nil, nil, nil
	return true
end

return Core

