--!strict
-- Rodustry: original file (GPL-3.0).
-- Java's number semantics (src/core/java/Num.luau), against values Java gives.

local assert = require("../../assert")
local Num = require("../../../src/core/java/Num")

return {
	["f32 rounds to the nearest 32-bit float, as Java's (float) cast does"] = function()
		assert.equal(Num.f32(0.1), 0.10000000149011612)
		assert.equal(Num.f32(1 / 3), 0.3333333432674408)
		assert.equal(Num.f32(16777217), 16777216, "2^24 + 1 is not a float")
		assert.equal(Num.f32(1000.01), 1000.010009765625)
		assert.equal(Num.f32(240), 240, "small integers are exact")
		assert.equal(Num.f32(3.4028235e38), 3.4028234663852886e38, "Float.MAX_VALUE's literal")
		assert.equal(Num.f32(3.4028235677973366e38), math.huge, "halfway past MAX_VALUE rounds to infinity, to even")
	end,

	["idiv truncates toward zero like Java's int division"] = function()
		assert.equal(Num.idiv(7, 2), 3)
		assert.equal(Num.idiv(-7, 2), -3, "Luau's // gives -4")
		assert.equal(Num.idiv(7, -2), -3)
		assert.equal(Num.idiv(-7, -2), 3)
		assert.equal(1 / Num.idiv(-1, 2), math.huge, "-1 / 2 is 0, not -0")
		assert.equal(1 / Num.idiv(0, -5), math.huge, "0 / -5 is 0, not -0")
		assert.errors(function()
			Num.idiv(1, 0)
		end, "/ by zero")
	end,

	["imod takes the dividend's sign like Java's %"] = function()
		assert.equal(Num.imod(7, 3), 1)
		assert.equal(Num.imod(-7, 3), -1, "Luau's % gives 2")
		assert.equal(Num.imod(7, -3), 1)
		assert.equal(Num.imod(-7, -3), -1)
	end,

	["int32 wraps like Java's int"] = function()
		assert.equal(Num.int32(2147483647), 2147483647)
		assert.equal(Num.int32(2147483648), -2147483648, "Integer.MAX_VALUE + 1")
		assert.equal(Num.int32(-2147483649), 2147483647, "Integer.MIN_VALUE - 1")
		assert.equal(Num.int32(4294967296 + 5), 5)
		assert.equal(Num.int32(-1), -1)
	end,

	["toInt is Java's (int) cast: truncates, saturates, and takes NaN to 0"] = function()
		assert.equal(Num.toInt(2.9), 2)
		assert.equal(Num.toInt(-2.9), -2)
		assert.equal(1 / Num.toInt(-0.5), math.huge, "-0.5 casts to 0, not -0")
		assert.equal(1 / Num.toInt(-0), math.huge, "-0 casts to 0")
		assert.equal(Num.toInt(1e10), 2147483647)
		assert.equal(Num.toInt(-1e10), -2147483648)
		assert.equal(Num.toInt(math.huge), 2147483647)
		assert.equal(Num.toInt(-math.huge), -2147483648)
		assert.equal(Num.toInt(0 / 0), 0)
	end,

	["min and max are Java's Math.min and Math.max on floats: NaN wins, and -0 is below 0"] = function()
		local nan = 0 / 0
		assert.truthy(Num.min(1, nan) ~= Num.min(1, nan), "Math.min(1, NaN) is NaN; math.min gives 1")
		assert.truthy(Num.max(nan, 1) ~= Num.max(nan, 1))
		assert.equal(1 / Num.min(0, -0), -math.huge)
		assert.equal(1 / Num.min(-0, 0), -math.huge)
		assert.equal(1 / Num.max(-0, 0), math.huge, "math.max(-0, 0) gives -0")
		assert.equal(1 / Num.max(0, -0), math.huge)
		assert.equal(Num.min(2, 3), 2)
		assert.equal(Num.max(2, 3), 3)
	end,
}
