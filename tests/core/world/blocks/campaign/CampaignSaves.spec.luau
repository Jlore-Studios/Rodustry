--!strict
-- Rodustry: original file (GPL-3.0).
-- What the campaign blocks' buildings (src/core/world/blocks/campaign) save, against Java: every state that a building
-- of data/upstream/vectors/campaignblocks.json (tools/extract/VectorsPayloads.java) saved, read into a new building and
-- written again, must give Java's bytes.

local assert = require("../../../../assert")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local worldreplay = require("../../../../worldreplay")

local scenarios: { any } =
	json.decode(fs.readFile("data/upstream/vectors/campaignblocks.json"), { null = "null" }).scenarios

local tests: { [string]: () -> () } = {}
for _, scenario in scenarios do
	tests[scenario.name] = function()
		assert.truthy(worldreplay.saves(scenario) > 0, "it saved something")
	end
end
return tests
