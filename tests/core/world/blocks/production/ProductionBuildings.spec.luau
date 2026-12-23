--!strict
-- Rodustry: original file (GPL-3.0).
-- The production, heat and legacy buildings against Java: tools/extract/VectorsProduction.java's scenarios, replayed by
-- tests/productionreplay.luau. Building's behavior is the world lane's and hasn't landed, so a scenario runs whole only
-- once it does. Until then each one's static operations are replayed (where a block may stand, a wall's yield, which
-- conduits a directed output turns away, the save bytes read), and WAITING says why the rest of it can't run. A
-- scenario that gets further than WAITING says fails here, so the list can only shrink.

local assert = require("../../../../assert")
local json = require("../../../../../tools/json")
local replay = require("../../../../productionreplay")
local fs = require("@lune/fs")

local vectors: any = json.decode(fs.readFile("data/upstream/vectors/productionworld.json"))

-- The error each scenario stops at when it runs whole.
local WAITING = "Tile: not yet ported (Vars.world)"

-- The scenarios whose static operations wait too, for Building's relativeTo (the world lane's).
local STATIC_WAITING: { [string]: string } = {
	["rotated output"] = "missing method 'relativeTo'",
}

local tests: { [string]: () -> () } = {}

for _, scenario in vectors.scenarios do
	local staticWaiting = STATIC_WAITING[scenario.name]
	if staticWaiting ~= nil then
		tests[`{scenario.name}: what needs no running building waits too`] = function()
			assert.errors(function()
				replay.run(scenario, true)
			end, staticWaiting)
		end
	else
		tests[`{scenario.name}: what needs no running building is Java's`] = function()
			replay.run(scenario, true)
		end
	end
	tests[`{scenario.name}: the whole of it waits for the world lane`] = function()
		assert.errors(function()
			replay.run(scenario)
		end, WAITING)
	end
end

return tests
