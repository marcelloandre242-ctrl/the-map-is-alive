return function(t)
	local Core = require(game.ServerScriptService.Server.Services.QueueCore)
	local modes = require(game.ReplicatedStorage.Shared.MatchConfig).Modes
	local e = t.expect
	local function make()
		local seq = 0
		return Core.new(modes,function() seq += 1 return "guid-" .. seq end)
	end
	local function valid() return true end
	local function fill(q,mode,n,base) for i=1,n do e.truthy(q:Join(base+i,mode)) end end
	-- A: Solo starts exactly after its five-second countdown.
	t.test("A Solo waits five seconds",function()
		local q=make() fill(q,"SOLO",1,0) e.equal(#q:Step(0,valid),0) e.equal(#q:Step(4.99,valid),0)
		local launch=q:Step(5,valid) e.equal(#launch,1) e.equal(#launch[1].Members,1)
	end)
	-- B: A duo needs exactly two players and ten seconds.
	t.test("B Duo requires both participants",function()
		local q=make() fill(q,"DUO",1,0) e.equal(#q:Step(100,valid),0)
		e.truthy(q:Join(2,"DUO")) q:Step(100,valid) local launch=q:Step(110,valid)
		e.equal(#launch,1) e.equal(#launch[1].Members,2)
	end)
	-- C: The squad and solo never share a destination.
	t.test("C Squad plus Solo have separate destinations",function()
		local q=make() fill(q,"SQUAD",4,0) fill(q,"SOLO",1,4) q:Step(0,valid)
		local a=q:Step(5,valid)[1] local b=q:Step(10,valid)[1]
		e.truthy(a.ReservedServerId ~= b.ReservedServerId) e.truthy(a.SessionId ~= b.SessionId)
	end)
	-- D/J: Simultaneous groups keep their exact roster and unique target.
	t.test("D J three concurrent teams remain independent",function()
		local q=make() fill(q,"DUO",2,0) fill(q,"TRIO",3,2) fill(q,"SQUAD",4,5)
		q:Step(0,valid) local launch=q:Step(10,valid) e.equal(#launch,3)
		local seen={} for _,g in launch do e.falsy(seen[g.ReservedServerId]) seen[g.ReservedServerId]=true e.equal(#g.Members,g.Capacity) end
		e.equal(#q:Step(11,valid),0)
	end)
	-- E: Leaving at the deadline cancels instead of launching an incomplete party.
	t.test("E exit cancels countdown even at deadline",function()
		local q=make() fill(q,"DUO",2,0) q:Step(0,valid)
		e.equal(#q:Step(10,function(uid) return uid~=2 end),0) e.equal(q.Groups.DUO.State,"WAITING")
		e.truthy(q:Join(3,"DUO")) q:Step(10,valid) e.equal(#q:Step(19,valid),0) e.equal(#q:Step(20,valid),1)
	end)
	-- F: A disconnected member immediately frees the queue slot.
	t.test("F disconnect removes membership",function()
		local q=make() fill(q,"TRIO",3,0) q:Step(0,valid) q:Leave(2)
		e.equal(#q.Groups.TRIO.Members,2) e.equal(q.Groups.TRIO.State,"WAITING") e.truthy(q:Join(2,"SOLO"))
	end)
	-- G: A fifth squad member is never admitted.
	t.test("G full squad rejects fifth player",function()
		local q=make() fill(q,"SQUAD",4,0) e.falsy(q:Join(5,"SQUAD")) e.equal(#q.Groups.SQUAD.Members,4)
	end)
	-- H: The next party gets a new identity; stale completion cannot reset it.
	t.test("H platform reuse allocates new destination",function()
		local q=make() fill(q,"SQUAD",4,0) q:Step(0,valid) local a=q:Step(10,valid)[1]
		local oldId,oldServer=a.SessionId,a.ReservedServerId e.truthy(q:Finish("SQUAD",oldId))
		fill(q,"SQUAD",4,4) q:Step(11,valid) local b=q:Step(21,valid)[1]
		e.truthy(b.ReservedServerId~=oldServer) e.falsy(q:Finish("SQUAD",oldId)) e.equal(b.State,"TELEPORTING")
	end)
	-- A user cannot occupy two modes or two slots in one mode.
	t.test("duplicate memberships are rejected",function()
		local q=make() e.truthy(q:Join(1,"DUO")) e.falsy(q:Join(1,"DUO")) e.falsy(q:Join(1,"TRIO"))
	end)
	-- Invalid character or respawn at zero cannot be launched.
	t.test("dead or replaced character fails final check",function()
		local q=make() fill(q,"SOLO",1,0) q:Step(0,valid) e.equal(#q:Step(5,function() return false end),0)
	end)
end

