--!strict
-- Rodustry: original file (GPL-3.0).
-- What a building does as it dies, leaks and is taken apart (BuildingComp's onDestroyed, splashLiquid,
-- moveLiquidForward and onDeconstructed), and where units stop a block (Build.checkNoUnitOverlap), all against Java.

local assert = require("../../assert")
local keep = require("../../keep")
local worldreplay: any = require("../../worldreplay")

return keep({}, {
	["2,500 operations on a world that explodes and leaks do what Java's do"] = function()
		worldreplay.run("world-ruin")
	end,

	["a unit on the ground stops a solid block where it stands, and one that flies or walks on legs doesn't"] = function()
		local ours, java = worldreplay.overlap()
		assert.equal(#java, 5)
		assert.equal(ours, java)
	end,
})
