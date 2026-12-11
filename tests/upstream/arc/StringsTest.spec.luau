--!strict
-- Rodustry: derived from Arc arc-core/test/StringsTest.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: Java's own parsers as stand-ins; JUnit's deltas as near.

-- The tests hold Arc's parsers to Java's: Double.parseDouble, Float.parseFloat, Long.parseLong and Integer.parseInt.
-- Here those are stand-ins for the text the tests read: Num.parseFloat for Float.parseFloat, and the ones below.
local assert = require("../../assert")
local Long = require("../../../src/core/java/Long")
local Num = require("../../../src/core/java/Num")
local Seq = require("../../../src/core/arc/struct/Seq")
local Strings = require("../../../src/core/arc/util/Strings")

-- Double.parseDouble, for the decimals these tests read: a sign, digits around a '.', an exponent, and an f, F, d or
-- D suffix, which Java takes and ignores.
local function parseDouble(value: string): number
	return tonumber((string.gsub(value, "[fFdD]$", ""))) :: number
end

-- Long.parseLong, or nil where Java throws: a sign and decimal digits, within a long's range.
local function parseLong(value: string): (number?, number?)
	local sign, digits = string.match(value, "^([+-]?)(%d+)$")
	if sign == nil or digits == nil then
		return nil
	end
	local magnitude = string.match(digits, "^0*(%d+)$") :: string
	local limit = if sign == "-" then "9223372036854775808" else "9223372036854775807"
	if #magnitude > #limit or #magnitude == #limit and magnitude > limit then
		return nil
	end
	local hi, lo = 0, 0
	for digit in string.gmatch(magnitude, "%d") do
		hi, lo = Long.mul(hi, lo, 0, 10)
		hi, lo = Long.add(hi, lo, 0, tonumber(digit) :: number)
	end
	if sign == "-" then
		hi, lo = Long.neg(hi, lo)
	end
	return hi, lo
end

-- Integer.parseInt, or nil where Java throws.
local function parseInt(value: string): number?
	local number = if string.match(value, "^[+-]?%d+$") then tonumber(value) else nil
	if number == nil or number < -2147483648 or number > 2147483647 then
		return nil
	end
	return number + 0
end

-- JUnit's assertEquals(message, expected, actual, delta): equal, NaN included, or within delta.
local function assertEqualsDelta(message: string, expected: number, actual: number, delta: number)
	if expected == actual or expected ~= expected and actual ~= actual then
		return
	end
	assert.near(actual, expected, delta, message)
end

local function checkFloat(value: string)
	assertEqualsDelta(`For value: {value}`, parseDouble(value), Strings.parseDouble(value, 0 / 0), 0.00001)
	assertEqualsDelta(`For value: {value}`, Num.parseFloat(value) :: number, Strings.parseFloat(value, 0 / 0), 0.00001)
end

local function checkInteger(value: string)
	local expectedHi, expectedLo = parseLong(value)
	if expectedHi == nil then
		-- out-of-range values should fail, so retain the placeholder 'wrong' value (essentially, checks if both failed)
		expectedHi, expectedLo = 0, 67
	end
	assert.equal(
		Long.toHex(Strings.parseLong(value, 0, 67)),
		Long.toHex(expectedHi :: number, expectedLo :: number),
		`Long parse: {value}`
	)

	local expected = parseInt(value) or 67
	assert.equal(Strings.parseInt(value, 67), expected, `Int parse: {value}`)
end

return {
	testSanitizeFilename = function()
		assert.equal(Strings.sanitizeFilename("test"), "test")
		assert.equal(Strings.sanitizeFilename("test.txt"), "test.txt")
		assert.equal(Strings.sanitizeFilename("test/test"), "test_test")
		assert.equal(Strings.sanitizeFilename("CON"), "_CON")
		assert.equal(Strings.sanitizeFilename("CON.a/test"), "_CON.a_test")
		assert.equal(Strings.sanitizeFilename("."), "_")
		assert.equal(Strings.sanitizeFilename(".."), "__")
		assert.equal(Strings.sanitizeFilename("..txt"), "..txt")
	end,

	testFixed = function()
		local values: { any } = {
			{ 3, Num.f32(1.327), "1.327" },
			{ 2, Num.f32(1.327), "1.32" },
			{ 1, Num.f32(1.327), "1.3" },
			{ 0, Num.f32(1.327), "1" },
			{ 3, Num.f32(1.3005), "1.3" },
			{ 2, Num.f32(0.0001), "0" },
			{ 4, Num.f32(0.0001), "0.0001" },
			{ 3, Num.f32(0.0001), "0" },
			{ 2, Num.f32(2.435), "2.43" },
			{ 2, Num.f32(2.99), "2.99" },
			{ 2, Num.f32(2.99999), "3" },
			{ 2, 0, "0" },
		}

		for _, value in values do
			assert.equal(Strings.autoFixed(value[2], value[1]), value[3])
		end
	end,

	testIntegerParse = function()
		Seq.with(
			"0",
			"+0",
			"-0",
			"235235",
			"99424",
			"1234",
			"1",
			"-24242",
			"170589",
			"-289157",
			"4246",
			"19284",
			"-672396",
			"-42412042040945",
			"1592835012852095",
			"9999999999999999999",
			"99999999999"
		):each(checkInteger)
	end,

	testInvalidFloat = function()
		-- parseFloat uses parseDouble and casts, so make sure the default value is returned correctly
		for _, f in { 0 / 0, -math.huge, math.huge, Num.intBitsToFloat(0x7f7fffff), Num.intBitsToFloat(1) } do
			assertEqualsDelta(`For value: {f}`, f, Strings.parseFloat("garbage", f), Num.f32(0.001))
		end
	end,

	testDoubleFloatParse = function()
		Seq.with(
			"0",
			"0.0",
			"123.456",
			"123f",
			"145.6",
			"1e10",
			"-512515",
			"-535.646",
			"999.9344",
			"0.24324",
			".325235",
			"3424324.",
			"+.31245",
			"-.51354",
			".0",
			"-.0",
			"+.0",
			"0.000002",
			"200000.2000",
			"2000.00004",
			"-0.5",
			"1e10",
			"1e154",
			"1.5e3",
			"1.32e-6",
			"6e10",

			-- decimal + exponent together
			"1.5e10",
			"-1.5e10",
			"1.5E10",
			"-1.5E-10",
			"3.14e2",
			"-3.14e-2",
			"2.5e0",
			"0.5e5",
			"-0.5e-5",

			-- trailing dot combined with exponent / suffix
			"1.e5",
			"-1.e5",
			"5.e-3",
			"3.f",
			"-3.f",
			"10.F",

			-- leading-dot combined with exponent
			".5e3",
			"-.5e3",
			"+.5e-3",

			-- plain signed integers/decimals
			"+123.456",
			"+5",
			"5",
			"-5",
			"1234567890.123456",
			"-1234567890.123456",

			-- zero variants
			"0e0",
			"-0e0",
			"0.0e0",
			"0e10",
			"0.000e5",

			-- small/negative exponents
			"1.32E-6",
			"9.999e-3",
			"-9.999e-3",

			-- multi-digit exponents
			"1.234e12",
			"-1.234e12",
			"5.5e20",
			"-5.5e20",

			-- ridiculous precision values
			"4.000000000000000000000000000000000000000005",
			"3.32798573289759823759832759382758392753275975239",
			"1.5e99999",
			"000123.4500",
			"7325897598275927589"
		):each(checkFloat)
	end,
}
