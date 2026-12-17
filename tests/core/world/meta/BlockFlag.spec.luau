--!strict
-- Rodustry: original file (GPL-3.0).
-- BlockFlag (src/core/world/meta/BlockFlag.luau) against BlockFlag.java: the 18 constants in order, and allLogic's 10.

local assert = require("../../../assert")
local BlockFlag = require("../../../../src/core/world/meta/BlockFlag")

return {
	["the 18 flags have ordinals 0 to 17, in Java's order"] = function()
		local names = {
			"core",
			"storage",
			"generator",
			"turret",
			"factory",
			"repair",
			"battery",
			"reactor",
			"extinguisher",
			"drill",
			"shield",
			"launchPad",
			"unitCargoUnloadPoint",
			"unitAssembler",
			"hasFogRadius",
			"steamVent",
			"blockRepair",
			"synced",
		}
		assert.equal(#names, 18)
		local ordinal = 0
		for _, name in names do
			assert.equal(BlockFlag[name].ordinal, ordinal, name)
			ordinal += 1
		end
		assert.equal(BlockFlag.all[1], BlockFlag.core)
		assert.equal(#BlockFlag.all, 18)
		for i, flag in BlockFlag.all do
			assert.equal(flag.ordinal, i - 1)
		end
	end,

	["allLogic holds the 10 gameplay flags"] = function()
		assert.equal(#BlockFlag.allLogic, 10)
		assert.equal(BlockFlag.allLogic[1], BlockFlag.core)
		assert.equal(BlockFlag.allLogic[10], BlockFlag.shield)
		for _, flag in BlockFlag.allLogic do
			assert.truthy(flag.ordinal <= BlockFlag.shield.ordinal)
		end
	end,
}
