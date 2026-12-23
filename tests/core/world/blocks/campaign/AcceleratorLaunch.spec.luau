--!strict
-- Rodustry: original file (GPL-3.0).
-- An accelerator's launch (src/core/world/blocks/campaign/Accelerator.luau) against Java, from its settings to the sector
-- it lands in: data/upstream/vectors/acceleratorlaunch.json (tools/extract/VectorsPayloads.java's Scenario.launch), run
-- again by tests/acceleratorlaunch.luau.
local Core = require("../../../../../src/core/arc/Core")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local keep = require("../../../../keep")
local payloadreplay = require("../../../../payloadreplay")

local tests: { [string]: () -> () } = {}
for _, scenario in json.decode(fs.readFile("data/upstream/vectors/acceleratorlaunch.json"), { null = "null" }).scenarios do
	tests[scenario.name] = function()
		payloadreplay.run(scenario)
	end
end
return keep({ Core }, tests)
