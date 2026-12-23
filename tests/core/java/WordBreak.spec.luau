--!strict
-- Rodustry: original file (GPL-3.0).
-- WordBreak (src/core/java/WordBreak.luau), and the lowercase of a text with a capital sigma, against Java's, by
-- data/upstream/vectors/sigma.json (tools/extract/VectorsArcSigma.java): what each code point is to a word, and 6,000 random
-- texts.
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local JavaString = require("../../../src/core/java/JavaString")
local WordBreak = require("../../../src/core/java/WordBreak")

local vectors = json.decode(fs.readFile("data/upstream/vectors/sigma.json"))

return {
	["each code point is to a word what it is to Java's"] = function()
		local count = 0
		for class, runs in vectors.classes do
			assert.equal(WordBreak.CLASSES[class], runs, class)
			count += 1
		end
		assert.equal(count, 8)
		for _ in WordBreak.CLASSES do
			count -= 1
		end
		assert.equal(count, 0)
	end,

	["is finds both ends of a run, and not what's beside it"] = function()
		assert.equal({ WordBreak.is("letter", 0x40), WordBreak.is("letter", 0x41) }, { false, true })
		assert.equal({ WordBreak.is("letter", 0x5a), WordBreak.is("letter", 0x5b) }, { true, false })
		assert.equal({ WordBreak.is("danda", 0x964), WordBreak.is("danda", 0x966) }, { true, false })
		assert.equal(WordBreak.is("letter", 0x10ffff), false)
	end,

	["text with capital sigmas lowercases as Java's"] = function()
		assert.equal(#vectors.lower, 6000)
		for _, case in vectors.lower do
			assert.equal(JavaString.toLowerCase(case[1]), case[2], case[1])
		end
	end,
}
