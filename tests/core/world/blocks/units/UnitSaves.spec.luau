--!strict
-- Rodustry: original file (GPL-3.0).
-- What the unit blocks' buildings (src/core/world/blocks/units) save, against Java: every state that a building
-- of data/upstream/vectors/unitblocks.json (tools/extract/VectorsPayloads.java) saved, read into a new building and
-- written again, must give Java's bytes.

local assert = require("../../../../assert")
local keep = require("../../../../keep")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local payloadreplay = require("../../../../payloadreplay")

local scenarios: { any } =
	json.decode(fs.readFile("data/upstream/vectors/unitblocks.json"), { null = "null" }).scenarios

local tests: { [string]: () -> () } = {}
for _, scenario in scenarios do
	local function saves()
		assert.truthy(
			payloadreplay.saves(scenario, { ["unit-cargo-loader"] = true, ["tank-assembler"] = true }) > 0,
			"it saved something"
		)
	end
	-- A payload's unit is read by its class id, which gen.EntityMapping (entities' lane) names.
	local waits = scenario.name == "factories" or scenario.name == "reconstructors"
	tests[if waits then `{scenario.name} (waits for EntityMapping)` else scenario.name] = if waits
		then function()
			payloadreplay.waiting("EntityMapping", saves)
		end
		else saves
end
return keep({}, tests)
