--!strict
-- Rodustry: original file (GPL-3.0).
-- What every power block draws, and where its placement line keeps a block, held to Java's: the worlds the Draws of
-- tools/extract/VectorsPower.java ran in Mindustry, replayed by tests/powerdraws.luau.
local assert = require("../../../../assert")
local powerdraws = require("../../../../powerdraws")
local powerreplay = require("../../../../powerreplay")

local tests: { [string]: () -> () } = {}

powerreplay.launch()
local scenarios = powerdraws.scenarios()
for _, scenario in scenarios do
	tests[scenario.name] = function()
		powerdraws.run(scenario)
	end
end

tests["every world Java drew is here"] = function()
	assert.equal(#scenarios, 9)
end

return tests
