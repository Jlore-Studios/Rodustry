--!strict
-- Rodustry: original file (GPL-3.0).
-- Every power block at work, held to Java's bit for bit: the worlds tools/extract/VectorsPower.java ran in Mindustry,
-- replayed by tests/powerreplay.luau.
local assert = require("../../../../assert")
local powerreplay = require("../../../../powerreplay")

local tests: { [string]: () -> () } = {}

-- The worlds with bullets: a thorium reactor's fireballs and burning arkycite's. Those wait for the bullets lane, first
-- to be made (BulletType) and then to fly (FireBulletType). Each world stops there until they are ported, having matched
-- Java up to it, and is held to all of Java's from then on. Then this list can go.
local WAITS = { "BulletType: not yet ported (entities (M9))", "FireBulletType: not yet ported (entities (M9))" }
local waiting: { [string]: boolean } = {
	["explosion, thorium-reactor"] = true,
	["meltdown"] = true,
	["meltdown, rule 1"] = true,
	["meltdown, rule 2"] = true,
	["odd explosion"] = true,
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
	assert.equal(#scenarios, 34)
end

return tests
