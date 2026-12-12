--!strict
-- Rodustry: original file (GPL-3.0).
-- Category (src/core/type/Category.luau) against Category.java: the 10 constants in order, with prev and next.

local assert = require("../../assert")
local Category = require("../../../src/core/type/Category")

return {
	["the 10 categories have ordinals 0 to 9, in Java's order"] = function()
		local names = {
			"turret",
			"production",
			"distribution",
			"liquid",
			"power",
			"defense",
			"crafting",
			"units",
			"effect",
			"logic",
		}
		assert.equal(#Category.all, 10)
		for i, name in names do
			assert.equal(Category[name].ordinal, i - 1, name)
			assert.equal(Category.all[i], Category[name], name)
		end
	end,

	["prev and next wrap around, as Java's do"] = function()
		assert.equal(Category.turret:prev(), Category.logic)
		assert.equal(Category.logic:next(), Category.turret)
		assert.equal(Category.power:prev(), Category.liquid)
		assert.equal(Category.power:next(), Category.defense)
	end,
}
