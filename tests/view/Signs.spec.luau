--!strict
-- Rodustry: original file (GPL-3.0).
-- Where src/view/Signs breaks a text into lines, and where it puts it. Beginning.spec has it in the whole client.
local assert = require("../assert")
local Signs = require("../../src/view/Signs")

-- Every letter is as wide as the next.
local function letters(piece: string): number
	return utf8.len((string.gsub(string.gsub(piece, "%[%[", "("), "%[[%a%d#_]*%]", ""))) or 0
end

local function wrap(text: string, most: number): { string }
	return string.split(Signs.wrap(text, most, letters), "\n")
end

local SCREEN = { left = 0, bottom = 0, right = 100, top = 50 }

local tests = {}

tests["a text's lines end between its words, and its own lines stay"] = function()
	assert.equal(wrap("move near the ore\nand click", 10), { "move near", "the ore", "and click" })
	assert.equal(wrap("move near the ore\n\nand click", 40), { "move near the ore", "", "and click" })
	-- The spaces that it has stay where the line goes on.
	assert.equal(wrap("one  two three", 8), { "one  two", "three" })
	assert.equal(wrap("", 5), { "" })
end

tests["what is written for a color has no width and stays whole"] = function()
	assert.equal(wrap("the [accent]copper ore[] here", 10), { "the [accent]copper", "ore[] here" })
	assert.equal(wrap("ab[#ff00ff]cdefgh[]", 4), { "ab[#ff00ff]cd", "efgh[]" })
	assert.equal(wrap("aaa[[b]", 4), { "aaa[[", "b]" })
end

tests["a word that is longer than a line is broken"] = function()
	assert.equal(wrap("a Donaudampfschiff", 6), { "a", "Donaud", "ampfsc", "hiff" })
end

tests["a text without spaces is broken between its letters, but no line begins with a point"] = function()
	assert.equal(wrap("靠近地上的铜矿石", 4), { "靠近地上", "的铜矿石" })
	assert.equal(wrap("靠近地上。的铜矿石", 4), { "靠近地", "上。的铜", "矿石" })
	-- Thai writes some vowels over and under a letter.
	for _, line in wrap("เคลื่อนที่ไปใกล้แร่ทองแดง", 6) do
		local code = utf8.codepoint(line, 1)
		assert.equal(
			code == 0x0e31 or (code >= 0x0e33 and code <= 0x0e3a) or (code >= 0x0e47 and code <= 0x0e4e),
			false
		)
	end
end

tests["a text stays at its place where nothing is over it"] = function()
	assert.equal({ Signs.place(20, 20, 30, 10, SCREEN, {}) }, { 20, 20 })
	assert.equal(
		{ Signs.place(20, 20, 30, 10, SCREEN, { { left = 50, bottom = 0, right = 100, top = 50 } }) },
		{ 20, 20 }
	)
end

tests["a text goes the shortest way onto the screen, and beside what lies over it"] = function()
	assert.equal({ Signs.place(-15, 45, 30, 10, SCREEN, {}) }, { 0, 40 })
	-- 5 to the left, or 10 up.
	local right = { left = 45, bottom = 0, right = 100, top = 30 }
	assert.equal({ Signs.place(20, 20, 30, 10, SCREEN, { right }) }, { 15, 20 })
	-- The way to the left is taken too.
	local left = { left = 0, bottom = 0, right = 18, top = 50 }
	assert.equal({ Signs.place(20, 20, 30, 10, SCREEN, { right, left }) }, { 20, 30 })
end

tests["there is no place for a text where none is free"] = function()
	assert.equal({ Signs.place(20, 20, 101, 10, SCREEN, {}) }, {})
	assert.equal({ Signs.place(20, 20, 30, 10, SCREEN, { { left = 10, bottom = 5, right = 90, top = 45 } }) }, {})
end

return tests
