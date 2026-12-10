--!strict
-- Rodustry: derived from Arc arc-core/test/math/RectangleTest.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: JUnit's assertEquals is assert.equal and Rect.equals.

local assert = require("../../../assert")
local Num = require("../../../../src/core/java/Num")
local Rect = require("../../../../src/core/arc/math/geom/Rect")

local f32 = Num.f32

return {
	testToString = function()
		assert.equal(Rect.new(5, f32(-4.1), f32(0.03), f32(-0.02)):toString(), "[5.0,-4.1,0.03,-0.02]")
	end,

	testFromString = function()
		local want = Rect.new(5, f32(-4.1), f32(0.03), f32(-0.02))
		assert.truthy(want:equals(Rect.new():fromString("[5.0,-4.1,0.03,-0.02]")))
	end,
}
