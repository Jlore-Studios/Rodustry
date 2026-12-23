--!strict
-- Rodustry: original file (GPL-3.0).
-- The unit blocks told what to do, against Java: worlds of data/upstream/vectors/unitorders.json
-- (tools/extract/VectorsPayloads.java, unitOrders) with factories and reconstructors on power and items of their own,
-- commands, bans and scaled costs, an assembler with things in its way, and where assemblers and modules may go.

local assert = require("../../../../assert")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local payloadreplay = require("../../../../payloadreplay")

local scenarios: { any } =
	json.decode(fs.readFile("data/upstream/vectors/unitorders.json"), { null = "null" }).scenarios

local tests: { [string]: () -> () } = {}
for _, scenario in scenarios do
	tests[scenario.name] = function()
		assert.truthy(payloadreplay.run(scenario) >= 0, scenario.name)
	end
end
return tests
