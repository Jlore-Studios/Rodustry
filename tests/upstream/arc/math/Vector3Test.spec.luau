--!strict
-- Rodustry: derived from Arc arc-core/test/math/Vector3Test.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: JUnit's assertEquals is assert.equal and Vec3.equals.

local assert = require("../../../assert")
local Num = require("../../../../src/core/java/Num")
local Vec3 = require("../../../../src/core/arc/math/geom/Vec3")

local f32 = Num.f32

return {
	testToString = function()
		assert.equal(Vec3.new(-5, f32(42.00055), f32(44444.32)):toString(), "(-5.0,42.00055,44444.32)")
	end,

	testFromString = function()
		assert.truthy(
			Vec3.new(-5, f32(42.00055), f32(44444.32)):equals(Vec3.new():fromString("(-5,42.00055,44444.32)"))
		)
	end,
}
