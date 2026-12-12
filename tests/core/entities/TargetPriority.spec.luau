--!strict
-- Rodustry: original file (GPL-3.0).
-- TargetPriority (src/core/entities/TargetPriority.luau) against TargetPriority.java: the six priorities.

local assert = require("../../assert")
local TargetPriority = require("../../../src/core/entities/TargetPriority")

return {
	["the priorities are Java's floats, wall lowest and core highest"] = function()
		assert.equal(TargetPriority.wall, -3)
		assert.equal(TargetPriority.under, -2)
		assert.equal(TargetPriority.transport, -1)
		assert.equal(TargetPriority.base, 0)
		assert.equal(TargetPriority.turret, 1)
		assert.equal(TargetPriority.core, 2)
	end,
}
