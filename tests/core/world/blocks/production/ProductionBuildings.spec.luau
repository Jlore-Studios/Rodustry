--!strict
-- Rodustry: original file (GPL-3.0).
-- The production, heat and legacy buildings against Java: tools/extract/VectorsProduction.java's scenarios, replayed by
-- tests/productionreplay.luau. WAITING says why a scenario can't run whole yet. One that gets further than it says fails
-- here, so the list can only shrink.

local assert = require("../../../../assert")
local keep = require("../../../../keep")
local replay = require("../../../../productionreplay")
local Vars = require("../../../../../src/core/Vars")

-- The error a scenario stops at. None waits now.
local WAITING: { [string]: string } = {}

local tests: { [string]: () -> () } = {}

for _, scenario in replay.scenarios do
	local waiting = WAITING[scenario.name]
	if waiting ~= nil then
		tests[`{scenario.name}: waits`] = function()
			assert.errors(function()
				replay.run(scenario)
			end, waiting)
		end
	else
		tests[`{scenario.name}: is Java's`] = function()
			replay.run(scenario)
		end
	end
end

return keep({ Vars }, tests)
