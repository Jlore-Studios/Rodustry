--!strict
-- Rodustry: original file (GPL-3.0).
-- Every power block at work, held to Java's bit for bit: the worlds tools/extract/VectorsPower.java ran in Mindustry,
-- replayed by tests/powerreplay.luau.
local assert = require("../../../../assert")
local powerreplay = require("../../../../powerreplay")

local tests: { [string]: () -> () } = {}

powerreplay.launch()
local scenarios = powerreplay.scenarios()
for _, scenario in scenarios do
	tests[scenario.name] = function()
		powerreplay.run(scenario)
	end
end

tests["every world Java ran is here"] = function()
	assert.equal(#scenarios, 20)
end

return tests
