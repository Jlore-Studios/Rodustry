--!strict
-- Rodustry: original file (GPL-3.0).
-- Java enums (src/core/java/JavaEnum.luau).

local assert = require("../../assert")
local JavaEnum = require("../../../src/core/java/JavaEnum")

return {
	["values lists the constants by ordinal"] = function()
		local State = {
			menu = JavaEnum.value("menu", 2),
			paused = JavaEnum.value("paused", 0),
			playing = JavaEnum.value("playing", 1),
		}
		local names = {}
		for _, v in JavaEnum.values(State) do
			table.insert(names, v.name)
		end
		assert.equal(names, { "paused", "playing", "menu" })
	end,

	["values rejects ordinals that skip or repeat"] = function()
		assert.errors(function()
			JavaEnum.values({ a = JavaEnum.value("a", 0), b = JavaEnum.value("b", 2) })
		end, "ordinal 1")
		assert.errors(function()
			JavaEnum.values({ a = JavaEnum.value("a", 0), b = JavaEnum.value("b", 0) })
		end, "two constants with ordinal 0")
	end,

	["constants are frozen"] = function()
		local v = JavaEnum.value("x", 0)
		assert.truthy(table.isfrozen(v))
	end,
}
