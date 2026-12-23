--!strict
-- Rodustry: original file (GPL-3.0).
-- Character.digit (src/core/java/Character.luau) against Java 21's: RUNS must be the runs Java's Character.digit
-- gives over every char (data/upstream/vectors/character.json, which Java also checked the radix rule against for
-- every char and every radix from -1 to 40), and digit must read them by that rule. LOWER, UPPER and UPPERCASE must be
-- Java's case runs (data/upstream/vectors/strings.json's "case", which Java checked against toLowerCase, toUpperCase
-- and isUpperCase for every code point), and the functions must read them by their rule for every code point. isWhitespace
-- must be Java's for every char (numberformat.json's "whitespace").

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local Character = require("../../../src/core/java/Character")

local vectors = json.decode(fs.readFile("data/upstream/vectors/character.json"))
-- Java's case tables, which strings.json holds because Strings' case helpers are what read them.
local cases = json.decode(fs.readFile("data/upstream/vectors/strings.json")).case
local whitespace = json.decode(fs.readFile("data/upstream/vectors/numberformat.json")).whitespace

return {
	["isWhitespace is Java's for every char"] = function()
		local want = {}
		for _, ch in whitespace do
			want[ch] = true
		end
		for ch = 0, 0xffff do
			assert.equal(Character.isWhitespace(ch), want[ch] == true, `char {ch}`)
		end
	end,

	["RUNS is Java's table of digits, run for run"] = function()
		assert.equal(#Character.RUNS, #vectors.runs)
		for i, run in vectors.runs do
			assert.equal(Character.RUNS[i], run, `run {i}`)
		end
	end,

	["digit reads every char of every run, and the chars between, by the radix rule"] = function()
		local value: { [number]: number } = {}
		for _, run in vectors.runs do
			for ch = run[1], run[2] do
				value[ch] = run[3] + ch - run[1]
			end
		end
		for ch = 0, 0xffff do
			local v = value[ch] or -1
			for _, radix in { -1, 0, 1, 2, 8, 10, 11, 16, 35, 36, 37 } do
				local want = if v >= 0 and v < radix and radix >= 2 and radix <= 36 then v else -1
				local got = Character.digit(ch, radix)
				if got ~= want then
					error(`Character.digit({ch}, {radix}) is {got}, Java's is {want}`)
				end
			end
		end
	end,

	["ASCII, Arabic-Indic and fullwidth digits and letters"] = function()
		assert.equal(Character.digit(string.byte("7"), 10), 7)
		assert.equal(Character.digit(string.byte("7"), 7), -1)
		assert.equal(Character.digit(string.byte("f"), 16), 15)
		assert.equal(Character.digit(string.byte("Z"), 36), 35)
		assert.equal(Character.digit(0x0663, 10), 3, "ARABIC-INDIC DIGIT THREE")
		assert.equal(Character.digit(0xff19, 10), 9, "FULLWIDTH DIGIT NINE")
		assert.equal(Character.digit(0xff21, 11), 10, "FULLWIDTH LATIN CAPITAL LETTER A")
		assert.equal(Character.digit(0x00b2, 10), -1, "SUPERSCRIPT TWO is no decimal digit")
		assert.equal(Character.digit(string.byte(" "), 36), -1)
	end,

	["LOWER, UPPER and UPPERCASE are Java's case runs, run for run"] = function()
		assert.equal(Character.LOWER, cases.lower)
		assert.equal(Character.UPPER, cases.upper)
		assert.equal(Character.UPPERCASE, cases.isUpper)
	end,

	["toLowerCase, toUpperCase and isUpperCase read the runs for every code point"] = function()
		-- The answers the runs give, decoded here on their own, and every code point checked against them.
		local lower: { [number]: number } = {}
		local upper: { [number]: number } = {}
		local isUpper: { [number]: boolean } = {}
		for _, run in cases.lower do
			for ch = run[1], run[2], run[4] do
				lower[ch] = ch + run[3]
			end
		end
		for _, run in cases.upper do
			for ch = run[1], run[2], run[4] do
				upper[ch] = ch + run[3]
			end
		end
		for _, run in cases.isUpper do
			for ch = run[1], run[2], run[3] do
				isUpper[ch] = true
			end
		end
		for ch = 0, 0x10ffff do
			local l, u, up = Character.toLowerCase(ch), Character.toUpperCase(ch), Character.isUpperCase(ch)
			if l ~= (lower[ch] or ch) or u ~= (upper[ch] or ch) or up ~= (isUpper[ch] == true) then
				error(
					`code point {ch}: {l}, {u}, {up}; Java's {lower[ch] or ch}, {upper[ch] or ch}, {isUpper[ch] == true}`
				)
			end
		end
	end,

	["a char's case is a char: Strings' helpers map chars, as Java's Character.toUpperCase(char) does"] = function()
		for ch = 0, 0xffff do
			assert.truthy(Character.toLowerCase(ch) <= 0xffff and Character.toUpperCase(ch) <= 0xffff, `char {ch}`)
		end
	end,

	["isWhitespace is Java's for every char, by VectorsUi's list too"] = function()
		-- tools/extract/VectorsUi.java lists the chars.
		local spaces = {}
		for _, ch in json.decode(fs.readFile("data/upstream/vectors/whitespace.json")) do
			spaces[ch] = true
		end
		for ch = 0, 0xffff do
			assert.equal(Character.isWhitespace(ch), spaces[ch] == true, `char {ch}`)
		end
	end,

	["the case of letters in several scripts, and isDigit"] = function()
		assert.equal(Character.toLowerCase(string.byte("A")), string.byte("a"))
		assert.equal(Character.toUpperCase(0x00df), 0x00df, "sharp s has no one-char uppercase")
		assert.equal(Character.toUpperCase(0x01c6), 0x01c4, "dz digraph")
		assert.truthy(not Character.isUpperCase(0x01c5), "titlecase Dz is not uppercase")
		assert.equal(Character.toLowerCase(0x0130), 0x69, "dotted capital I, as one char")
		assert.equal(Character.toUpperCase(0x0345), 0x0399, "combining ypogegrammeni")
		assert.truthy(Character.isUpperCase(0x24b6), "circled A is Other_Uppercase")
		assert.equal(Character.toLowerCase(0x10400), 0x10428, "Deseret, past the BMP")
		assert.equal(Character.toLowerCase(0xd801), 0xd801, "a surrogate is itself")
		assert.truthy(Character.isDigit(0x0663) and Character.isDigit(string.byte("0")))
		assert.truthy(Character.isDigit(0x0669) and Character.isDigit(string.byte("9")), "nine, in every script")
		assert.truthy(not Character.isDigit(string.byte("a")) and not Character.isDigit(0x00b2))
	end,
}
