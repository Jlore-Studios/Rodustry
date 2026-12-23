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

-- The error a scenario stops at when it runs whole: a conduit's recache, and past that Autotiler's buildBlending.
local WAITING: { [string]: string } = {
	["rotated output"] = "BuildingComp: not yet ported (recache, a client's)",
}

local tests: { [string]: () -> () } = {}

for _, scenario in vectors.scenarios do
	local waiting = WAITING[scenario.name]
	tests[`{scenario.name}: what needs no running building is Java's`] = function()
		replay.run(scenario, true)
	end
	if waiting ~= nil then
		tests[`{scenario.name}: the whole of it waits`] = function()
			assert.errors(function()
				replay.run(scenario)
			end, waiting)
		end
	else
		tests[`{scenario.name}: the whole of it is Java's`] = function()
			replay.run(scenario)
		end
	end
end

return tests
