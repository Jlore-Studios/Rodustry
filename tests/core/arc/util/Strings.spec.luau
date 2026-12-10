--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Strings (src/core/arc/util/Strings.luau), its number parsers so far. Arc has no test of its own for them, so:
-- the calls Arc's Strings answered (data/upstream/vectors/strings.json, from tools/extract/Vectors.java) on
-- hand-picked text (signs, the int and long limits, Unicode digits, each shape of number parseDouble takes or refuses)
-- and on random text and numbers, through every overload, held to Java's results bit for bit. Then what the calls
-- don't reach: ranges past the end and a radix of 0, where Java throws.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local calls = require("../../../calls")
local json = require("../../../../tools/json")
local Long = require("../../../../src/core/java/Long")
local Strings = require("../../../../src/core/arc/util/Strings")

local vectors = json.decode(fs.readFile("data/upstream/vectors/strings.json"))

return {
	["strings.json: every parser call, as Arc's Strings answered it"] = function()
		local failures, covered = calls.replay(Strings, vectors.calls)
		assert.truthy(#failures == 0, calls.summary(failures))
		for _, fn in
			{
				"parseInt",
				"parseLong",
				"parseDouble",
				"parseFloat",
				"canParseInt",
				"canParsePositiveInt",
				"canParseFloat",
				"canParsePositiveFloat",
			}
		do
			assert.truthy(covered[fn], `the calls cover {fn}`)
		end
	end,

	["a range past the end throws, as Java's charAt does; an empty one returns the default first"] = function()
		assert.errors(function()
			Strings.parseInt("12", 10, 5, 1, 3)
		end, "StringIndexOutOfBoundsException: Index 2 out of bounds for length 2")
		assert.equal(Strings.parseInt("12", 10, 5, 3, 3), 5, "no char read")
		assert.equal(Strings.parseInt("12", 10, 5, 0, 1), 1)
		assert.errors(function()
			Strings.parseLong("9", 10, 0, 2, 0, 0)
		end, "StringIndexOutOfBoundsException")
	end,

	["parseLong divides by the radix before reading a digit, so a radix of 0 throws"] = function()
		assert.errors(function()
			Strings.parseLong("12", 0, 0, 7)
		end, "/ by zero")
		local hi, lo = Strings.parseLong("", 0, 0, 7)
		assert.truthy(hi == 0 and lo == 7, "empty text returns the default before the division")
		hi, lo = Strings.parseLong(" 1", 0, 0, 7)
		assert.truthy(hi == 0 and lo == 7, "and so does a first char below '0' that is no sign")
		assert.errors(function()
			Strings.parseLong("x", 0, 0, 7)
		end, "/ by zero", "x is above '0', so Java divides first")
	end,

	["longs keep all 64 bits; ints never come back as -0"] = function()
		assert.equal(Long.toHex(Strings.parseLong("-9223372036854775808", 0, 0)), "8000000000000000")
		assert.equal(Long.toHex(Strings.parseLong("9007199254740993", 0, 0)), "0020000000000001", "2^53 + 1")
		assert.equal(Long.toHex(Strings.parseLong("9223372036854775808", 0, 5)), "0000000000000005")
		local zero = Strings.parseInt("-0")
		assert.truthy(zero == 0 and 1 / zero > 0)
		assert.equal(Strings.parseInt("+0", 3), 0)
	end,

	["parseDouble refuses a signed whole part and non-digits past the 18 decimal digits it reads"] = function()
		assert.equal(Strings.parseDouble("--1.5", 9), 9, "the whole part, -1, is negative")
		assert.equal(Strings.parseDouble("+-2.5", 9), 9)
		assert.equal(Strings.parseDouble("0.1234567890123456789x5", 9), 9, "x is past the 18 digits read as a long")
		assert.equal(
			Strings.parseDouble("0.123456789012345678" .. utf8.char(0x663), 9),
			9,
			"so is an Arabic-Indic digit there"
		)
		assert.equal(Strings.parseDouble("0.1234567890123456789", 9), 0.12345678901234568, "digits there are fine")
	end,

	["the arity picks the overload, and a wrong one errors"] = function()
		assert.equal(Strings.parseInt("ff", 16, -1), 255)
		assert.equal(Strings.parseInt("ff", 9), 9)
		assert.equal(Strings.parseInt("ff"), -2147483648)
		assert.errors(function()
			(Strings.parseInt :: any)("1", 10, 0, 0)
		end, "parseInt takes 1, 2, 3 or 5 arguments, not 4")
		assert.errors(function()
			(Strings.parseLong :: any)("1", 0)
		end, "parseLong takes")
		assert.equal(Strings.parseFloat("x"), -math.huge)
		assert.equal(Strings.parseFloat("x", 2), 2)
	end,
}
