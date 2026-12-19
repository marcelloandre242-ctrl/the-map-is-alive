-- Server-only test runner. Cases use injected clocks/network adapters.
local expect = {}
function expect.equal(a,b) assert(a == b, string.format("expected %s, got %s",tostring(b),tostring(a))) end
function expect.truthy(v) assert(v, "expected truthy") end
function expect.falsy(v) assert(not v, "expected falsy") end
function expect.throws(fn) assert(not pcall(fn), "expected error") end
return function(filter, timeout)
	timeout = timeout or 5
	local totals = {run = 0, passed = 0, failed = 0, errors = {}}
	for _, module in script.Parent.Cases:GetChildren() do
		if not module:IsA("ModuleScript") or (filter and not module.Name:find(filter,1,true)) then continue end
		local t = {expect = expect}
		function t.test(name, fn)
			totals.run += 1
			local done, ok, err = false, false, nil
			local thread = task.spawn(function() ok,err = pcall(fn) done = true end)
			local deadline = os.clock() + timeout
			while not done and os.clock() < deadline do task.wait() end
			if not done then task.cancel(thread) ok,err = false,"TIMEOUT" end
			if ok then totals.passed += 1 print("[PASS] " .. module.Name .. " > " .. name)
			else totals.failed += 1 table.insert(totals.errors,name .. ": " .. tostring(err)) warn("[FAIL] " .. module.Name .. " > " .. name .. ": " .. tostring(err)) end
		end
		local ok,err = pcall(function() require(module)(t) end)
		if not ok then totals.failed += 1 table.insert(totals.errors,tostring(err)) end
	end
	print(string.format("[SUMMARY] %d run, %d passed, %d failed",totals.run,totals.passed,totals.failed))
	return totals
end

