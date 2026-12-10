--!strict
-- Rodustry: original file (GPL-3.0).
-- Java's long on 32-bit halves (src/core/java/Long.luau), against values Java gives.

local assert = require("../../assert")
local Long = require("../../../src/core/java/Long")

local function hex(hi: number, lo: number): string
	return Long.toHex(hi, lo)
end

return {
	["fromNumber and toNumber round-trip, negatives in two's complement"] = function()
		assert.equal(hex(Long.fromNumber(0)), "0000000000000000")
		assert.equal(hex(Long.fromNumber(-1)), "ffffffffffffffff")
		assert.equal(hex(Long.fromNumber(9007199254740991)), "001fffffffffffff")
		assert.equal(hex(Long.fromNumber(-9007199254740991)), "ffe0000000000001")
		for _, x in { 0, 1, -1, 4294967296, -4294967297, 123456789012, -9007199254740991 } do
			assert.equal(Long.toNumber(Long.fromNumber(x)), x)
		end
		assert.equal(Long.toInt(Long.fromNumber(4294967295)), -1, "(int) keeps the low 32 bits")
	end,

	["add, sub and neg wrap at 64 bits"] = function()
		assert.equal(hex(Long.add(0x7fffffff, 0xffffffff, 0, 1)), "8000000000000000", "MAX_VALUE + 1")
		assert.equal(hex(Long.sub(0x80000000, 0, 0, 1)), "7fffffffffffffff", "MIN_VALUE - 1")
		assert.equal(hex(Long.neg(0x80000000, 0)), "8000000000000000", "-MIN_VALUE")
		assert.equal(hex(Long.add(0, 0xffffffff, 0, 1)), "0000000100000000", "carry")
	end,

	["mul keeps the low 64 bits of the product"] = function()
		-- murmurHash3's constants: 0xff51afd7ed558ccd * 0xc4ceb9fe1a85ec53 mod 2^64.
		assert.equal(hex(Long.mul(0xff51afd7, 0xed558ccd, 0xc4ceb9fe, 0x1a85ec53)), "ed77e7f1c90aa277")
		assert.equal(hex(Long.mul(0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff)), "0000000000000001", "-1 * -1")
		assert.equal(hex(Long.mul(0, 0xffffffff, 0, 0xffffffff)), "fffffffe00000001")
	end,

	["shifts: << and >>> fill zeros, >> fills the sign"] = function()
		local hi, lo = Long.fromHex("8000000000000001")
		assert.equal(hex(Long.shl(hi, lo, 1)), "0000000000000002")
		assert.equal(hex(Long.shl(hi, lo, 40)), "0000010000000000")
		assert.equal(hex(Long.ushr(hi, lo, 1)), "4000000000000000")
		assert.equal(hex(Long.ushr(hi, lo, 33)), "0000000040000000")
		assert.equal(hex(Long.shr(hi, lo, 1)), "c000000000000000")
		assert.equal(hex(Long.shr(hi, lo, 32)), "ffffffff80000000")
		assert.equal(hex(Long.shr(hi, lo, 63)), "ffffffffffffffff")
		assert.equal(hex(Long.shr(0x40000000, 0, 62)), "0000000000000001")
	end,

	["remSmall is Java's % for a non-negative long"] = function()
		local hi, lo = Long.fromHex("7fffffffffffffff")
		assert.equal(Long.remSmall(hi, lo, 1000), 807, "Long.MAX_VALUE % 1000")
		assert.equal(Long.remSmall(hi, lo, 2147483647), 1, "Long.MAX_VALUE % Integer.MAX_VALUE")
		assert.errors(function()
			Long.remSmall(0xffffffff, 0, 3)
		end, "x >= 0")
	end,

	["fromHex reads 16 hex digits, or fewer"] = function()
		assert.equal({ Long.fromHex("ff") }, { 0, 255 })
		assert.equal({ Long.fromHex("0x0000000100000002") }, { 1, 2 })
		assert.errors(function()
			Long.fromHex("xyz")
		end, "not a long")
	end,

	["fromDouble is Java's (long) cast: truncates, saturates, and takes NaN to 0"] = function()
		assert.equal(hex(Long.fromDouble(2.9)), "0000000000000002")
		assert.equal(hex(Long.fromDouble(-2.9)), "fffffffffffffffe")
		assert.equal(hex(Long.fromDouble(2 ^ 62 + 2 ^ 40)), "4000010000000000")
		assert.equal(hex(Long.fromDouble(-(2 ^ 62))), "c000000000000000")
		assert.equal(hex(Long.fromDouble(1e30)), "7fffffffffffffff")
		assert.equal(hex(Long.fromDouble(-1e30)), "8000000000000000")
		assert.equal(hex(Long.fromDouble(0 / 0)), "0000000000000000")
	end,

	["compare orders longs as signed"] = function()
		local function cmp(a: string, b: string): number
			local ahi, alo = Long.fromHex(a)
			local bhi, blo = Long.fromHex(b)
			return Long.compare(ahi, alo, bhi, blo)
		end
		assert.equal(cmp("1", "2"), -1)
		assert.equal(cmp("ffffffffffffffff", "0"), -1, "-1 < 0")
		assert.equal(cmp("8000000000000000", "7fffffffffffffff"), -1, "MIN_VALUE < MAX_VALUE")
		assert.equal(cmp("100000000", "ffffffff"), 1)
		assert.equal(cmp("12345", "12345"), 0)
	end,
	["div and rem are Java's: truncated toward zero, the remainder with the dividend's sign, MIN / -1 wrapping"] = function()
		-- { a, b, a / b, a % b }, worked out with Java's rules.
		for _, case in
			{
				{ "0000000000000007", "0000000000000002", "0000000000000003", "0000000000000001" },
				{ "fffffffffffffff9", "0000000000000002", "fffffffffffffffd", "ffffffffffffffff" },
				{ "0000000000000007", "fffffffffffffffe", "fffffffffffffffd", "0000000000000001" },
				{ "fffffffffffffff9", "fffffffffffffffe", "0000000000000003", "ffffffffffffffff" },
				{ "8000000000000000", "ffffffffffffffff", "8000000000000000", "0000000000000000" },
				{ "8000000000000000", "0000000000000001", "8000000000000000", "0000000000000000" },
				{ "7fffffffffffffff", "0000000000000001", "7fffffffffffffff", "0000000000000000" },
				{ "8000000000000000", "8000000000000000", "0000000000000001", "0000000000000000" },
				{ "0000000000000001", "8000000000000000", "0000000000000000", "0000000000000001" },
				{ "7fffffffffffffff", "0de0b6b3a7640000", "0000000000000009", "031993af1d7bffff" },
				{ "7fffffffffffffff", "0000000100000001", "000000007fffffff", "0000000080000000" },
				{ "8000000000000000", "0000000000000007", "edb6db6db6db6db7", "ffffffffffffffff" },
				{ "fffffefffffffffd", "0000000200000001", "ffffffffffffff81", "fffffffe0000007c" },
				{ "01b69b4ba630f34e", "ffffffffc521974f", "fffffffff88ca6c2", "00000000336b0f70" },
				{ "0000000000000000", "fffffffffffffffb", "0000000000000000", "0000000000000000" },
				{ "7fffffffffffffff", "7fffffffffffffff", "0000000000000001", "0000000000000000" },
				{ "8000000000000000", "7fffffffffffffff", "ffffffffffffffff", "ffffffffffffffff" },
			}
		do
			local ahi, alo = Long.fromHex(case[1])
			local bhi, blo = Long.fromHex(case[2])
			assert.equal(Long.toHex(Long.div(ahi, alo, bhi, blo)), case[3], `{case[1]} / {case[2]}`)
			assert.equal(Long.toHex(Long.rem(ahi, alo, bhi, blo)), case[4], `{case[1]} % {case[2]}`)
		end
		assert.errors(function()
			Long.div(0, 5, 0, 0)
		end, "ArithmeticException: / by zero")
		assert.errors(function()
			Long.rem(0, 5, 0, 0)
		end, "ArithmeticException: / by zero")
	end,
	["toDecimal writes a long as Java's Long.toString does"] = function()
		for digits, text in
			{
				["0000000000000000"] = "0",
				["0000000000000001"] = "1",
				["ffffffffffffffff"] = "-1",
				["7fffffffffffffff"] = "9223372036854775807",
				["8000000000000000"] = "-9223372036854775808",
				["000000003b9aca00"] = "1000000000",
				["000000003b9ac9ff"] = "999999999",
				["0de0b6b3a7640000"] = "1000000000000000000",
				["0020000000000001"] = "9007199254740993",
				["fffffffffffffc18"] = "-1000",
				["00000002540be3ff"] = "9999999999",
				-- 10^9 * 2^32: dividing by 10^9 leaves a low half of 0 and a high half of 1, so it isn't done yet.
				["3b9aca0000000000"] = "4294967296000000000",
			}
		do
			assert.equal(Long.toDecimal(Long.fromHex(digits)), text, digits)
		end
	end,
}
