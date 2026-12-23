--!strict
-- Rodustry: original file (GPL-3.0).
-- The generated logic modules are what tools/logic-data.luau makes from upstream's files. Without upstream/ there is
-- nothing to compare with, and Logic.spec.luau still holds the ids to Java's.
local assert = require("../../assert")
local fs = require("@lune/fs")
local logicData = require("../../../tools/logic-data")

return {
	["the committed modules match upstream's files"] = function()
		if not fs.isDir("upstream/mindustry") then
			return
		end
		assert.equal(fs.readFile(logicData.LOGIC_IDS), logicData.logicIds())
		assert.equal(fs.readFile(logicData.ICONC), logicData.iconc())
		assert.equal(fs.readFile(logicData.ICON_PROPERTIES), logicData.iconProperties())
	end,
}
