--!strict
-- Rodustry: original file (GPL-3.0).
-- The unit blocks' buildings (src/core/world/blocks/units) against Java: each scenario of
-- data/upstream/vectors/unitblocks.json (tools/extract/VectorsPayloads.java) runs again in the port, and every
-- building's saved bytes and working fields must match at every sampled tick.

local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local payloadreplay = require("../../../../payloadreplay")
local keep = require("../../../../keep")

local scenarios: { any } =
	json.decode(fs.readFile("data/upstream/vectors/unitblocks.json"), { null = "null" }).scenarios

-- What a scenario still waits for, by the name in the error it stops at (docs/lanes/payloads.md, Needs).
local WAITING: { [string]: string } = {
	assembler = "units (M9)",
	["cargo loader"] = "units (M9)",
	factories = "units (M9)",
	reconstructors = "units (M9)",
	repair = "units (M9)",
}

local tests: { [string]: () -> () } = {}
for _, scenario in scenarios do
	local waits = WAITING[scenario.name]
	tests[if waits == nil then scenario.name else `{scenario.name} (waits for {waits})`] = function()
		if waits == nil then
			payloadreplay.run(scenario)
		else
			payloadreplay.waiting(waits, function()
				payloadreplay.run(scenario)
			end)
		end
	end
end
return keep({}, tests)
