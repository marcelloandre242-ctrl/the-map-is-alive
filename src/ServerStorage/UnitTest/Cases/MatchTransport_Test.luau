return function(t)
	local T = require(game.ServerScriptService.Server.Services.MatchTransport)
	local e=t.expect
	local function setup()
		local now,calls,messages,done=0,{},{},0
		local a={Now=function() return now end,Present=function(p) return p.Here end,Spawn=function(fn) fn() end,
			Prepare=function() return true end,Validate=function() return true end,Log=function() end,
			Notify=function(_,message) table.insert(messages,message) end,
			Teleport=function(s,list) table.insert(calls,{Destination=s.ReservedServerId,Players=table.clone(list)}) end}
		local tr=T.new(a,{TeleportTimeout=45,MaxAttempts=3})
		local session={SessionId="session-A",ReservedServerId="reserved-A",PlaceId=123,Mode="DUO"}
		local p1,p2={UserId=1,Here=true},{UserId=2,Here=true}
		return {tr=tr,a=a,session=session,p1=p1,p2=p2,calls=calls,messages=messages,
			start=function() return tr:Start(session,{p1,p2},function() done+=1 end) end,
			time=function(n) now=n tr:Tick() end,done=function() return done end}
	end
	-- I: A partially successful group retries only the failed member to its original destination.
	t.test("I partial failure retries original destination",function()
		local x=setup() x.start() x.p1.Here=false
		x.tr:OnFailed(x.p2,"session-A",123,"Failure") x.time(2)
		e.equal(#x.calls,2) e.equal(#x.calls[2].Players,1) e.equal(x.calls[2].Players[1].UserId,2)
		e.equal(x.calls[1].Destination,x.calls[2].Destination)
	end)
	-- Retry budget bounds repeated transient failures.
	t.test("transient retries stop at three attempts",function()
		local x=setup() x.start() x.p1.Here=false
		x.tr:OnFailed(x.p2,"session-A",123,"Flooded") x.time(2)
		x.tr:OnFailed(x.p2,"session-A",123,"Failure") x.time(6)
		x.tr:OnFailed(x.p2,"session-A",123,"Failure") x.time(7)
		e.equal(#x.calls,3) e.equal(x.done(),1) e.falsy(x.tr.ByUser[2])
	end)
	-- Accepted but stalled teleports must time out, not be duplicated.
	t.test("stalled accepted call frees platform after timeout",function()
		local x=setup() x.start() x.time(44) e.equal(#x.calls,1) e.equal(x.done(),0)
		x.time(45) e.equal(x.done(),1) e.equal(#x.calls,1)
	end)
	-- Duplicated failure events schedule only one retry.
	t.test("duplicate failures schedule one retry",function()
		local x=setup() x.start() x.tr:OnFailed(x.p2,"session-A",123,"Failure") x.tr:OnFailed(x.p2,"session-A",123,"Failure")
		x.time(2) e.equal(#x.calls,2)
	end)
	-- A stale callback from an older match cannot affect the current match.
	t.test("late failure from previous attempt is ignored",function()
		local x=setup() x.start()
		x.tr:OnFailed(x.p2,"session-A",123,"Failure","session-A:1") x.time(2)
		x.tr:OnFailed(x.p2,"session-A",123,"Failure","session-A:1") x.time(8)
		e.equal(#x.calls,2)
	end)
	-- A stale callback from an older match cannot affect the current match.
	t.test("stale sessions and wrong place are ignored",function()
		local x=setup() x.start() x.tr:OnFailed(x.p2,"old-session",123,"Failure") x.tr:OnFailed(x.p2,"session-A",456,"Failure")
		x.time(5) e.equal(#x.calls,1)
	end)
	-- One user cannot begin concurrent teleport operations.
	t.test("duplicate launches are rejected",function()
		local x=setup() e.truthy(x.start()) e.falsy(x.start()) e.equal(#x.calls,1)
	end)
	-- Authorization storage failure is fail closed.
	t.test("ledger failure sends nobody",function()
		local x=setup() x.a.Prepare=function() error("network") end x.start()
		e.equal(#x.calls,0) e.equal(x.done(),1)
	end)
	-- Leaving while session storage yields must prevent the first teleport.
	t.test("final presence check rejects incomplete group",function()
		local x=setup() x.a.Validate=function() return false end x.start()
		e.equal(#x.calls,0) e.equal(x.done(),1)
	end)
	-- Immediate API exceptions get bounded same-server retries.
	t.test("pcall failures use same reserved destination",function()
		local x=setup() local original=x.a.Teleport local n=0
		x.a.Teleport=function(s,list) n+=1 original(s,list) if n==1 then error("temporary") end end
		x.start() x.time(2) e.equal(#x.calls,3)
		for _,call in x.calls do e.equal(call.Destination,"reserved-A") end
	end)
	-- A non-transient failure releases a member without public-server fallback.
	t.test("permanent errors never fallback to public",function()
		local x=setup() x.start() x.p1.Here=false x.tr:OnFailed(x.p2,"session-A",123,"Unauthorized") x.time(1)
		e.equal(#x.calls,1) e.equal(x.done(),1)
	end)
end

