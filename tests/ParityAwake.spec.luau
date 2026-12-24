--!strict
-- Rodustry: original file (GPL-3.0).
-- The parity scenarios with no building at rest (Idle.on = false), as a place may run its world: the port agrees with Java
-- then too. tests/Parity.spec.luau runs them as they are by default. The whole maps and the campaign's journeys, which
-- take longer than all the others together, are left to `lune run tools/parity check awake`.
local fs = require("@lune/fs")
local process = require("@lune/process")
local assert = require("./assert")

return {
	["the port agrees with Java's digests with no building at rest"] = function()
		local args = { "run", "tools/parity", "check", "awake" }
		for _, file in fs.readDir("parity/scenarios") do
			local name = string.match(file, "^(.+)%.json$")
			if name ~= nil and not string.match(name, "^map%-") and not string.match(name, "^campaign%-") then
				table.insert(args, name)
			end
		end
		assert.truthy(#args > 100, "the scenarios are there")
		local run = process.exec("lune", args)
		assert.truthy(run.ok, `parity check awake:\n{run.stdout}{run.stderr}`)
	end,
}
