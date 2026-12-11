--!strict
-- Rodustry: original file (GPL-3.0).
-- StatusEntry (src/core/entities/units/StatusEntry.luau): a status effect on a unit and its time left, with the dynamic
-- effect's multipliers.

local assert = require("../../../assert")
local StatusEntry = require("../../../../src/core/entities/units/StatusEntry")

return {
	["a new entry has no effect, no time, and the dynamic effect's neutral multipliers"] = function()
		local entry = StatusEntry.new()
		assert.equal(entry.effect, nil)
		assert.equal(entry.time, 0)
		assert.equal(entry.damageTime, 0)
		assert.equal(entry.damageMultiplier, 1)
		assert.equal(entry.healthMultiplier, 1)
		assert.equal(entry.speedMultiplier, 1)
		assert.equal(entry.reloadMultiplier, 1)
		assert.equal(entry.buildSpeedMultiplier, 1)
		assert.equal(entry.dragMultiplier, 1)
		assert.equal(entry.armorOverride, -1)
	end,

	["set gives the effect and its time, and returns the entry"] = function()
		local entry = StatusEntry.new()
		local effect = {}
		assert.equal(entry:set(effect, 120), entry)
		assert.equal(entry.effect, effect)
		assert.equal(entry.time, 120)
		assert.equal(entry.damageTime, 0, "set leaves interval damage alone")
		entry:set(nil, 0)
		assert.equal(entry.effect, nil)
		assert.equal(entry.time, 0)
	end,
}
