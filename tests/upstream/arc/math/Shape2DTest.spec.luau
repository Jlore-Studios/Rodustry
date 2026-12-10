--!strict
-- Rodustry: derived from Arc arc-core/test/math/Shape2DTest.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: JUnit's assertTrue and assertFalse are assert.truthy.

local assert = require("../../../assert")
local Circle = require("../../../../src/core/arc/math/geom/Circle")
local Rect = require("../../../../src/core/arc/math/geom/Rect")

return {
	testCircle = function()
		local c1 = Circle.new(0, 0, 1)
		local c2 = Circle.new(0, 0, 1)
		local c3 = Circle.new(2, 0, 1)
		local c4 = Circle.new(0, 0, 2)

		assert.truthy(c1:overlaps(c1))
		assert.truthy(c1:overlaps(c2))
		assert.truthy(not c1:overlaps(c3))
		assert.truthy(c1:overlaps(c4))
		assert.truthy(c4:overlaps(c1))
		assert.truthy(c1:contains(0, 1))
		assert.truthy(not c1:contains(0, 2))
		assert.truthy(c1:contains(c1))
		assert.truthy(not c1:contains(c4))
		assert.truthy(c4:contains(c1))
	end,

	testRectangle = function()
		local r1 = Rect.new(0, 0, 1, 1)
		local r2 = Rect.new(1, 0, 2, 1)

		assert.truthy(r1:overlaps(r1))
		assert.truthy(not r1:overlaps(r2))
		assert.truthy(r1:contains(0, 0))
	end,
}
