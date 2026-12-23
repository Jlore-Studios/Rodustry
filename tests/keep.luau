--!strict
-- Rodustry: original file (GPL-3.0).
-- For a spec whose tests set the port's globals: wraps each test so that, however it ends, the fields of the modules
-- named are what they were before it, and so is what tests/globals.luau watches besides: the listeners it added to Events
-- are gone (a World's constructor adds three), and so are its entities, and a frame is as long as it was.
-- Specs share a process, so what one leaves in Core or Vars, the next one reads. The runner fails a spec that does.
--
--   return keep({ Core, Vars }, { ["a test"] = function() ... end })

local globals = require("./globals")

type Tests = { [string]: () -> () }

return function(modules: { any }, tests: Tests): Tests
	local kept: Tests = {}
	for name, test in tests do
		kept[name] = function()
			local hidden = globals.snapshot()
			local before = {}
			for i, module in modules do
				before[i] = table.clone(module)
			end
			local ok, err = pcall(test)
			local cleared, why = pcall(globals.clearGroups, hidden)
			if ok and not cleared then
				ok, err = false, why
			end
			for i, module in modules do
				for field in table.clone(module) do
					if before[i][field] == nil then
						module[field] = nil
					end
				end
				for field, value in before[i] do
					module[field] = value
				end
			end
			local restored, reason = pcall(globals.restoreHidden, hidden)
			if ok and not restored then
				ok, err = false, reason
			end
			if not ok then
				error(err, 0)
			end
		end
	end
	return kept
end
