--!strict
-- Rodustry: original file (GPL-3.0).
-- Every power block at work, held to Java's bit for bit: the worlds tools/extract/VectorsPower.java ran in Mindustry,
-- replayed by tests/powerreplay.luau.
local assert = require("../../../../assert")
local powerreplay = require("../../../../powerreplay")

local tests: { [string]: () -> () } = {}

-- The worlds where something is destroyed: Building.onDestroyed waits for the world lane, and burning liquid's fireballs
-- after it for the bullet entity. Each stops there until it is ported, having matched Java up to it, and is held to all
-- of Java's from then on. Then this list can go.
local WAITS = { "BuildingComp: not yet ported (Damage.dynamicExplosion)", "BulletType: not yet ported (entities (M9))" }
local waiting: { [string]: boolean } = {
	["meltdown"] = true,
	["meltdown, rule 0"] = true,
	["meltdown, rule 1"] = true,
	["meltdown, rule 2"] = true,
	["odd explosion"] = true,
	["flux instability"] = true,
	["broken"] = true,
	["neoplasia"] = true,
}

powerreplay.launch()
local scenarios = powerreplay.scenarios()
for _, scenario in scenarios do
	tests[scenario.name] = function()
		if waiting[scenario.name] then
			local ok, err = pcall(powerreplay.run, scenario)
			local waits = false
			for _, wait in WAITS do
				waits = waits or string.find(tostring(err), wait, 1, true) ~= nil
			end
			assert.truthy(ok or waits, tostring(err))
		else
			powerreplay.run(scenario)
		end
	end
end

tests["every world Java ran is here"] = function()
	assert.equal(#scenarios, 33)
end

return tests
