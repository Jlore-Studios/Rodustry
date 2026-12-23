--!strict
-- Rodustry: original file (GPL-3.0).
-- Every power block at work, held to Java's bit for bit: the worlds tools/extract/VectorsPower.java ran in Mindustry,
-- replayed by tests/powerreplay.luau.
local assert = require("../../../../assert")
local powerreplay = require("../../../../powerreplay")

local tests: { [string]: () -> () } = {}

-- The worlds where burning arkycite throws fireballs (Damage.dynamicExplosion), which wait for the bullet entity. Each
-- stops there until it is ported, having matched Java up to it, and is held to all of Java's from then on. Then this
-- list can go.
local WAITS = "BulletType: not yet ported (entities (M9))"
local waiting: { [string]: boolean } = {
	["meltdown, rule 1"] = true,
	["neoplasia"] = true,
}

powerreplay.launch()
local scenarios = powerreplay.scenarios()
for _, scenario in scenarios do
	tests[scenario.name] = function()
		if waiting[scenario.name] then
			local ok, err = pcall(powerreplay.run, scenario)
			local waits = string.find(tostring(err), WAITS, 1, true) ~= nil
			assert.truthy(ok or waits, tostring(err))
		else
			powerreplay.run(scenario)
		end
	end
end

tests["every world Java ran is here"] = function()
	assert.equal(#scenarios, 34)
end

return tests
