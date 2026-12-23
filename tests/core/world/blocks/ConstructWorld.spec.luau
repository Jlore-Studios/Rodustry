--!strict
-- Rodustry: original file (GPL-3.0).
-- Building and breaking against Java: tools/extract/VectorsWorld.java's 4,000 random operations on a small world
-- (placing over anything, building up and tearing down from a core's stock, rotating, repairing derelicts, saving),
-- replayed by tests/worldreplay.luau. Every result, event and changed building matches, floats to the bit.

local assert = require("../../../assert")
local worldreplay = require("../../../worldreplay")

return {
	["4,000 operations on a world of construction sites do what Java's do"] = function()
		worldreplay.run("world-construct")
	end,

	["the build sounds' pitches are Java's"] = function()
		local ours, java = worldreplay.pitches()
		assert.equal(#java, 82)
		assert.equal(ours, java)
	end,
}
