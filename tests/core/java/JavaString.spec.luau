--!strict
-- Rodustry: original file (GPL-3.0).
-- JavaString (src/core/java/JavaString.luau): a Luau string's Java chars and back. UTF-8 reads as its code units, a
-- pair for a code point past U+FFFF, and a lone surrogate's 3-byte sequence as that surrogate; anything else that
-- isn't UTF-8 reads one char per byte, as Obj.utf16 reads it. The writers' and readers' specs (Writes, Reads) hold the
-- result to Java's bytes.

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local Character = require("../../../src/core/java/Character")
local Obj = require("../../../src/core/java/Obj")
local JavaString = require("../../../src/core/java/JavaString")

local function chars(s: string): { number }
	local buf, count = JavaString.toChars(s)
	local out = {}
	for i = 0, count - 1 do
		out[i + 1] = buffer.readu16(buf, 2 * i)
	end
	return out
end

local function fromChars(units: { number }): string
	local buf = buffer.create(2 * #units)
	for i, u in units do
		buffer.writeu16(buf, 2 * (i - 1), u)
	end
	return JavaString.fromChars(buf, 0, #units)
end

return {
	["UTF-8 reads as its UTF-16 units"] = function()
		assert.equal(chars(""), {})
		assert.equal(chars("a" .. string.char(0x00) .. "z"), { 0x61, 0, 0x7a })
		assert.equal(chars("é€"), { 0xe9, 0x20ac })
		assert.equal(chars(utf8.char(0x7f, 0x80, 0x7ff, 0x800, 0xffff)), { 0x7f, 0x80, 0x7ff, 0x800, 0xffff })
		assert.equal(chars(utf8.char(0x1f600)), { 0xd83d, 0xde00 })
		assert.equal(chars(utf8.char(0x10000, 0x10ffff)), { 0xd800, 0xdc00, 0xdbff, 0xdfff })
		assert.equal(chars(utf8.char(0x103ff, 0x10400)), { 0xd800, 0xdfff, 0xd801, 0xdc00 })
		assert.equal(chars(string.char(0xc2, 0x80, 0xdf, 0xbf, 0xe0, 0xa0, 0x80)), { 0x80, 0x7ff, 0x800 })
		for _, s in { "plain", "café €", utf8.char(0x4e2d, 0x6587, 0x1f600) } do
			assert.equal(chars(s), Obj.utf16(s), `{s}: as Obj.utf16 reads it`)
		end
	end,

	["a lone surrogate is its own 3-byte sequence"] = function()
		assert.equal(chars(string.char(0xed, 0xa0, 0x80)), { 0xd800 })
		assert.equal(chars("x" .. string.char(0xed, 0xbf, 0xbf) .. "y"), { 0x78, 0xdfff, 0x79 })
		-- Two lone halves in a row are the pair they make.
		assert.equal(chars(string.char(0xed, 0xa0, 0xbd, 0xed, 0xb8, 0x80)), { 0xd83d, 0xde00 })
	end,

	["what isn't UTF-8 reads one char per byte"] = function()
		for _, s in
			{
				string.char(0x80),
				"a" .. string.char(0xff) .. "b",
				string.char(0xc3),
				string.char(0xc0, 0x80),
				string.char(0xe0, 0x80, 0x80),
				string.char(0xf0, 0x80, 0x80, 0x80),
				string.char(0xf4, 0x90, 0x80, 0x80),
				string.char(0xe2, 0x82),
				string.char(0xe2, 0x41, 0xac),
				string.char(0xf8, 0x88, 0x80, 0x80, 0x80),
				-- Each next to UTF-8 that would read as chars, were it alone.
				string.char(0x80) .. "é",
				"é" .. string.char(0xc1, 0xbf),
				"é" .. string.char(0xc3, 0x7f),
				"é" .. string.char(0xc3, 0xc0),
				"é" .. string.char(0xc3, 0x41),
				"é" .. string.char(0xe0, 0x9f, 0xbf),
				"é" .. string.char(0xf0, 0x8f, 0xbf, 0xbf),
			}
		do
			local want = {}
			for i = 1, #s do
				want[i] = string.byte(s, i)
			end
			assert.equal(chars(s), want, string.format("%q", s))
		end
	end,

	["chars go back to the same string"] = function()
		for _, s in
			{
				"",
				"a",
				"a" .. string.char(0x00) .. "b",
				"é€",
				utf8.char(0x1f600, 0x10ffff, 0xffff),
				string.char(0xed, 0xa0, 0x80),
				string.char(0xed, 0xbf, 0xbf) .. "z",
				utf8.char(0x1000, 0x3000, 0xfff, 0x7ff, 0x800),
				utf8.char(0x10000, 0x10400, 0x3ffff, 0x40000, 0x7ffff, 0x80000, 0x100000),
			}
		do
			assert.equal(fromChars(chars(s)), s, string.format("%q", s))
		end
	end,

	["fromChars pairs a high surrogate with a low one only"] = function()
		assert.equal(fromChars({ 0xd83d, 0xde00 }), utf8.char(0x1f600))
		assert.equal(fromChars({ 0xde00, 0xd83d }), string.char(0xed, 0xb8, 0x80, 0xed, 0xa0, 0xbd))
		assert.equal(fromChars({ 0xd83d, 0x41 }), string.char(0xed, 0xa0, 0xbd) .. "A")
		assert.equal(fromChars({ 0xd83d }), string.char(0xed, 0xa0, 0xbd))
		-- The ends of each half's range.
		assert.equal(fromChars({ 0xd800, 0xdc00 }), utf8.char(0x10000))
		assert.equal(fromChars({ 0xdbff, 0xdfff }), utf8.char(0x10ffff))
		assert.equal(fromChars({ 0xd7ff, 0xdc00 }), string.char(0xed, 0x9f, 0xbf, 0xed, 0xb0, 0x80))
		assert.equal(fromChars({ 0xdc00, 0xdc00 }), string.char(0xed, 0xb0, 0x80, 0xed, 0xb0, 0x80))
		assert.equal(fromChars({ 0xd800, 0xdbff }), string.char(0xed, 0xa0, 0x80, 0xed, 0xaf, 0xbf))
		assert.equal(fromChars({ 0xd800, 0xe000 }), string.char(0xed, 0xa0, 0x80, 0xee, 0x80, 0x80))
		-- A pair split by the range given stays apart.
		local buf = buffer.create(4)
		buffer.writeu16(buf, 0, 0xd83d)
		buffer.writeu16(buf, 2, 0xde00)
		assert.equal(JavaString.fromChars(buf, 0, 1), string.char(0xed, 0xa0, 0xbd))
		assert.equal(JavaString.fromChars(buf, 1, 1), string.char(0xed, 0xb8, 0x80))
	end,

	["fromChars takes three bytes a char, however long the string"] = function()
		local ascii = table.create(100000, 0x61)
		assert.equal(fromChars(ascii), string.rep("a", 100000))
		local wide = table.create(140000, 0x4e2d)
		assert.equal(fromChars(wide), string.rep(utf8.char(0x4e2d), 140000))
	end,

	["toChars fills the buffer it is given when it is long enough"] = function()
		local into = buffer.create(64)
		local got, count = JavaString.toChars("abc", into)
		assert.truthy(rawequal(got, into), "the buffer given")
		assert.equal(count, 3)
		local grown = JavaString.toChars(string.rep("x", 40), into)
		assert.truthy(not rawequal(grown, into), "a new buffer for a longer string")
		assert.equal(JavaString.length("a" .. utf8.char(0x1f600)), 3)
	end,

	["getBytes writes a lone surrogate as '?', and fromBytes reads what isn't UTF-8 as U+FFFD"] = function()
		assert.equal(JavaString.getBytes("é😀"), "é😀")
		assert.equal(JavaString.getBytes(fromChars({ 0x61, 0xd800, 0x62 })), "a?b")
		assert.equal(JavaString.getBytes(fromChars({ 0xdc00, 0xd800, 0xdc00, 0xd800 })), `?{utf8.char(0x10000)}?`)
		assert.equal(JavaString.fromBytes("é😀"), "é😀")
		local bad = utf8.char(0xfffd)
		assert.equal(JavaString.fromBytes("a" .. string.char(0xff) .. "b" .. string.char(0xe4, 0xb8)), `a{bad}b{bad}`)
		assert.equal(JavaString.fromBytes(string.char(0xed, 0xa0, 0x80)), bad)
	end,
	["compareToIgnoreCase is String.CASE_INSENSITIVE_ORDER"] = function()
		local vectors = json.decode(fs.readFile("data/upstream/vectors/dialogs.json"))
		assert.equal(#vectors.orders, 400)
		for _, case in vectors.orders do
			assert.equal(JavaString.compareToIgnoreCase(case[1], case[2]), case[3], `{case[1]} and {case[2]}`)
		end
	end,

	["toUpperCase makes several of some, as Java does"] = function()
		local vectors = json.decode(fs.readFile("data/upstream/vectors/flabel.json"))
		assert.equal(#vectors.upper, 102)
		local many: { [number]: string } = {}
		for _, case in vectors.upper do
			many[case[1]] = case[2]
		end
		for ch = 0, 0x10ffff do
			if ch < 0xd800 or ch > 0xdfff then
				local got, want =
					JavaString.toUpperCase(utf8.char(ch)), many[ch] or utf8.char(Character.toUpperCase(ch))
				if got ~= want then
					error(`U+{string.format("%X", ch)} is {got}, Java's is {want}`)
				end
			end
		end
		assert.equal(JavaString.toUpperCase("aé1ßz"), "AÉ1SSZ")
		assert.equal(JavaString.toUpperCase("a" .. string.char(0xff)), "A" .. string.char(0xff), "not UTF-8")
	end,
}
