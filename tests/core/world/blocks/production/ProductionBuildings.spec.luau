--!strict
-- Rodustry: original file (GPL-3.0).
-- The production, heat and legacy buildings against Java: tools/extract/VectorsProduction.java's scenarios, replayed by
-- tests/productionreplay.luau, whole. Each one's static operations are replayed on their own too (where a block may
-- stand, a wall's yield, the save bytes read). WAITING says why a scenario can't run yet; one that gets further than it
-- says fails here, so the list can only shrink.

local assert = require("../../../../assert")
local json = require("../../../../../tools/json")
local replay = require("../../../../productionreplay")
local fs = require("@lune/fs")

local vectors: any = json.decode(fs.readFile("data/upstream/vectors/productionworld.json"))

-- The error a scenario stops at, for the liquids lane's conduits.
local WAITING: { [string]: string } = {
	["rotated output"] = "Block: not yet ported (ConduitBuild)",
}

local tests: { [string]: () -> () } = {}

for _, scenario in vectors.scenarios do
	local waiting = WAITING[scenario.name]
	if waiting ~= nil then
		for _, static in { true, false } do
			tests[`{scenario.name}: {if static then "what needs no running building" else "the whole of it"} waits`] = function()
				assert.errors(function()
					replay.run(scenario, static)
				end, waiting)
			end
		end
	else
		tests[`{scenario.name}: what needs no running building is Java's`] = function()
			replay.run(scenario, true)
		end
		tests[`{scenario.name}: the whole of it is Java's`] = function()
			replay.run(scenario)
		end
	end
end

return tests
