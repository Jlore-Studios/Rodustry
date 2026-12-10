--!strict
-- Rodustry: derived from Arc arc-core/test/math/MathfTest.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: JUnit's assertEquals is assert.near.

local assert = require("../../../assert")
local Mathf = require("../../../../src/core/arc/math/Mathf")

return {
	lerpAngleDeg = function()
		assert.near(Mathf.slerp(10, 30, 0.0), 10, 0.01)
		assert.near(Mathf.slerp(10, 30, 0.5), 20, 0.01)
		assert.near(Mathf.slerp(10, 30, 1.0), 30, 0.01)
	end,

	lerpAngleDegCrossingZero = function()
		assert.near(Mathf.slerp(350, 10, 0.0), 350, 0.01)
		assert.near(Mathf.slerp(350, 10, 0.5), 0, 0.01)
		assert.near(Mathf.slerp(350, 10, 1.0), 10, 0.01)
	end,

	lerpAngleDegCrossingZeroBackwards = function()
		assert.near(Mathf.slerp(10, 350, 0.0), 10, 0.01)
		assert.near(Mathf.slerp(10, 350, 0.5), 0, 0.01)
		assert.near(Mathf.slerp(10, 350, 1.0), 350, 0.01)
	end,
}
