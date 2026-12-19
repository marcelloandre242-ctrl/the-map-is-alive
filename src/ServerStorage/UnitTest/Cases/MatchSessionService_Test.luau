return function(t)
	local S=require(game.ServerScriptService.Server.Services.MatchSessionService)
	local e=t.expect
	local function record() return {Version=2,SessionId="session",ReservedServerId="reserved",PlaceId=123,LobbyPlaceId=456,AdmitUntil=120,UserIds={1,2,3,4}} end
	-- Only trusted roster members arriving from the lobby can enter.
	t.test("rejects outsiders and direct connections",function()
		local r=record() e.truthy(S.CanEnter(r,1,456,100,0)) e.falsy(S.CanEnter(r,5,456,100,0)) e.falsy(S.CanEnter(r,1,nil,100,0))
	end)
	-- Never exceed four, even when all users are in the ledger.
	t.test("enforces four admitted players",function() e.falsy(S.CanEnter(record(),4,456,100,4)) end)
	-- An old match cannot be reused by a later arrival.
	t.test("expired authorization is denied",function() e.falsy(S.CanEnter(record(),1,456,121,0)) end)
	-- The record must belong to this actual reserved server and place.
	t.test("rejects another server or place",function()
		e.truthy(S.ValidRecord(record(),"reserved",123,100)) e.falsy(S.ValidRecord(record(),"other",123,100)) e.falsy(S.ValidRecord(record(),"reserved",999,100))
	end)
	-- Duplicate roster entries are not valid authorization.
	t.test("rejects duplicate and oversized rosters",function()
		local r=record() r.UserIds={1,1} e.falsy(S.ValidRecord(r,"reserved",123,100))
		r.UserIds={1,2,3,4,5} e.falsy(S.ValidRecord(r,"reserved",123,100))
	end)
	-- Create reserves a real private server and stores its actual PrivateServerId + AccessCode.
	t.test("Create allocates ReserveServer and binds actual PrivateServerId",function()
		local storedKey, storedVal
		local mockLedger = {
			UpdateAsync = function(_, key, fn)
				storedKey = key
				storedVal = fn(nil)
				return storedVal
			end,
		}
		local session={
			SessionId="session-alloc-1",
			ReservedServerId="placeholder-guid",
			PlaceId=123,
			Mode="SOLO",
			UserIds={1},
			Ledger=mockLedger,
			Reserve=function(placeId)
				e.equal(placeId,123)
				return "access-code-xyz", "real-ps-id-99"
			end,
		}
		e.truthy(S.Create(session))
		e.equal(session.AccessCode,"access-code-xyz")
		e.equal(session.ReservedServerId,"real-ps-id-99")
		e.equal(storedKey,"real-ps-id-99")
		e.equal(storedVal.ReservedServerId,"real-ps-id-99")
	end)
end

