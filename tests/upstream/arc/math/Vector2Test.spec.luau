--!strict
-- Rodustry: derived from Arc arc-core/test/math/Vector2Test.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: JUnit's assertEquals is assert.equal and Vec2.equals.

local assert = require("../../../assert")
local Num = require("../../../../src/core/java/Num")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")

local f32 = Num.f32

return {
	testToString = function()
		assert.equal(Vec2.new(-5, f32(42.00055)):toString(), "(-5.0,42.00055)")
	end,

	testFromString = function()
		assert.truthy(Vec2.new(-5, f32(42.00055)):equals(Vec2.new():fromString("(-5,42.00055)")))
	end,
}
