--!strict
-- Rodustry: original file (GPL-3.0).
-- BlockGroup (src/core/world/meta/BlockGroup.luau) against BlockGroup.java: the 12 constants in order and anyReplace.

local assert = require("../../../assert")
local BlockGroup = require("../../../../src/core/world/meta/BlockGroup")

return {
	["the 12 groups have ordinals 0 to 11, with Java's anyReplace"] = function()
		local names = {
			"none",
			"walls",
			"projectors",
			"turrets",
			"transportation",
			"power",
			"liquids",
			"drills",
			"units",
			"logic",
			"payloads",
			"heat",
		}
		local replaceable = {
			walls = true,
			projectors = true,
			turrets = true,
			transportation = true,
			liquids = true,
			logic = true,
			payloads = true,
			heat = true,
		}
		for i, name in names do
			local group = BlockGroup[name]
			assert.equal(group.name, name, name)
			assert.equal(group.ordinal, i - 1, name)
			assert.equal(group.anyReplace, replaceable[name] == true, name)
		end
	end,
}
