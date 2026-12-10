--!strict
-- Rodustry: original file (GPL-3.0).
-- Character.digit (src/core/java/Character.luau) against Java 21's: RUNS must be the runs Java's Character.digit
-- gives over every char (data/upstream/vectors/character.json, which Java also checked the radix rule against for
-- every char and every radix from -1 to 40), and digit must read them by that rule.

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local Character = require("../../../src/core/java/Character")

local vectors = json.decode(fs.readFile("data/upstream/vectors/character.json"))

return {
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
}
