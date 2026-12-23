--!strict
-- Rodustry: original file (GPL-3.0).
-- An accelerator's launch (src/core/world/blocks/campaign/Accelerator.luau) against Java, from its settings to the sector
-- it lands in: data/upstream/vectors/acceleratorlaunch.json (tools/extract/VectorsPayloads.java's Scenario.launch), run
-- again by tests/acceleratorlaunch.luau.
local Core = require("../../../../../src/core/arc/Core")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local keep = require("../../../../keep")
local Lightning = require("../../../../../src/core/entities/Lightning")
local payloadreplay = require("../../../../payloadreplay")

local tests: { [string]: () -> () } = {}
for i, scenario in json.decode(fs.readFile("data/upstream/vectors/acceleratorlaunch.json"), { null = "null" }).scenarios do
	tests[scenario.name] = function()
		if i == 1 then
			-- The seeds go on from one launch to the next, as they did in Java, but not from another spec's lightning.
			Lightning.lastSeed = 0
		end
		payloadreplay.run(scenario)
	end
end
return keep({ Core }, tests)
