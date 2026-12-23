--!strict
-- Rodustry: original file (GPL-3.0).
-- The payload blocks' buildings (src/core/world/blocks/payloads) against Java: each scenario of
-- data/upstream/vectors/payloadblocks.json (tools/extract/VectorsPayloads.java) runs again in the port, and every
-- building's saved bytes and working fields must match at every sampled tick.

local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local payloadreplay = require("../../../../payloadreplay")
local keep = require("../../../../keep")

local scenarios: { any } =
	json.decode(fs.readFile("data/upstream/vectors/payloadblocks.json"), { null = "null" }).scenarios

local tests: { [string]: () -> () } = {}
for _, scenario in scenarios do
	tests[scenario.name] = function()
		payloadreplay.run(scenario)
	end
end
return keep({}, tests)
