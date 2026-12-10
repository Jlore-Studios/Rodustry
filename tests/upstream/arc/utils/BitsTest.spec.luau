--!strict
-- Rodustry: derived from Arc arc-core/test/utils/BitsTest.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: assertEquals on Bits is equals; and and or are andBits and orBits.

local assert = require("../../../assert")
local Bits = require("../../../../src/core/arc/struct/Bits")

return {
	testHashcodeAndEquals = function()
		local b1 = Bits.new()
		local b2 = Bits.new()

		b1:set(1)
		b2:set(1)

		assert.equal(b1:hashCode(), b2:hashCode())
		assert.truthy(b1:equals(b2))

		-- setting then clearing one bit grows the backing array
		b2:set(420)
		b2:clear(420)

		assert.equal(b1:hashCode(), b2:hashCode())
		assert.truthy(b1:equals(b2))

		b1:set(810)
		b1:clear(810)

		assert.equal(b1:hashCode(), b2:hashCode())
		assert.truthy(b1:equals(b2))
	end,

	testXor = function()
		local b1 = Bits.new()
		local b2 = Bits.new()

		b2:set(200)

		-- b1 grows to hold b2's words
		b1:xor(b2)

		assert.truthy(b1:get(200))

		b1:set(1024)
		b2:xor(b1)

		assert.truthy(b2:get(1024))
	end,

	testOr = function()
		local b1 = Bits.new()
		local b2 = Bits.new()

		b2:set(200)

		-- b1 grows to hold b2's words
		b1:orBits(b2)

		assert.truthy(b1:get(200))

		b1:set(1024)
		b2:orBits(b1)

		assert.truthy(b2:get(1024))
	end,

	testAnd = function()
		local b1 = Bits.new()
		local b2 = Bits.new()

		b2:set(200)
		-- b1 clears b2's bit
		b2:andBits(b1)

		assert.truthy(not b2:get(200))

		b1:set(400)
		b1:andBits(b2)

		assert.truthy(not b1:get(400))
	end,
}
