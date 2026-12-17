--!strict
-- Rodustry: original file (GPL-3.0).
-- Base64Coder (src/core/arc/util/serialization/Base64Coder.luau): the RFC vectors, the url-safe alphabet, line
-- breaks, the overloads, and the error cases. A Java byte[] is a buffer here, and a char[] a string.

local assert = require("../../../../assert")
local Base64Coder = require("../../../../../src/core/arc/util/serialization/Base64Coder")

local function bytes(s: string): buffer
	return buffer.fromstring(s)
end

local function text(b: buffer): string
	return buffer.tostring(b)
end

return {
	["encode and decode round-trip the RFC vectors"] = function()
		local cases = {
			{ "", "" },
			{ "f", "Zg==" },
			{ "fo", "Zm8=" },
			{ "foo", "Zm9v" },
			{ "foob", "Zm9vYg==" },
			{ "fooba", "Zm9vYmE=" },
			{ "foobar", "Zm9vYmFy" },
			{ "Man", "TWFu" },
		}
		for _, case in cases do
			local plain, coded = case[1], case[2]
			assert.equal(Base64Coder.encode(bytes(plain)), coded, plain)
			assert.equal(text(Base64Coder.decode(coded)), plain, coded)
		end
	end,

	["encode takes offsets and lengths, and a CharMap or an alphabet"] = function()
		local input = bytes("foobar")
		assert.equal(Base64Coder.encode(input, 6), "Zm9vYmFy")
		assert.equal(Base64Coder.encode(input, 1, 3), "b29i")
		assert.equal(Base64Coder.encode(input, Base64Coder.urlsafeMap), "Zm9vYmFy")
		assert.equal(Base64Coder.encode(input, 0, 6, Base64Coder.urlsafeMap), "Zm9vYmFy")
		assert.equal(Base64Coder.encode(input, 0, 6, Base64Coder.urlsafeMap.encoding), "Zm9vYmFy")
	end,

	["the url-safe alphabet swaps + and / for - and _"] = function()
		local input = buffer.create(3)
		buffer.writeu8(input, 0, 251)
		buffer.writeu8(input, 1, 255)
		buffer.writeu8(input, 2, 190)
		assert.equal(Base64Coder.encode(input), "+/++")
		assert.equal(Base64Coder.encode(input, true), "-_--")
		assert.equal(Base64Coder.encodeString(">>>", true), "Pj4-")
	end,

	["encodeLines breaks lines at 76 characters with newlines"] = function()
		local input = bytes(string.rep("a", 57))
		local lines = Base64Coder.encodeLines(input)
		assert.equal(lines, string.rep("YWFh", 19) .. "\n")
		local custom = Base64Coder.encodeLines(input, 0, 57, 8, "\r\n", Base64Coder.regularMap)
		assert.equal(custom, string.rep("YWFhYWFh\r\n", 9) .. "YWFh\r\n")
	end,

	["decode takes offsets, lengths and maps, and decodeLines skips whitespace"] = function()
		assert.equal(text(Base64Coder.decode("Zm9vYmFy", 0, 8)), "foobar")
		assert.equal(text(Base64Coder.decode("xxZm9vYmFyxx", 2, 8)), "foobar")
		assert.equal(text(Base64Coder.decode("-_--", Base64Coder.urlsafeMap)), text(bytes("\251\255\190")))
		assert.equal(text(Base64Coder.decodeLines("Zm9v\r\n YmFy\t ")), "foobar")
	end,

	["decode errors as Java's IllegalArgumentException does"] = function()
		assert.errors(function()
			Base64Coder.decode("abc")
		end, "Length of Base64 encoded input string is not a multiple of 4.")
		assert.errors(function()
			Base64Coder.decode("****")
		end, "Illegal character in Base64 encoded data.")
		assert.errors(function()
			Base64Coder.decode("Zm9!")
		end, "Illegal character in Base64 encoded data.")
	end,

	["encodeString and decodeString cross UTF-8"] = function()
		assert.equal(Base64Coder.encodeString("hello"), "aGVsbG8=")
		assert.equal(Base64Coder.encodeString("hello", true), "aGVsbG8=")
		assert.equal(Base64Coder.decodeString("aGVsbG8="), "hello")
		assert.equal(Base64Coder.decodeString("YcOp"), "aé")
	end,

	["decodeString replaces each malformed byte with U+FFFD"] = function()
		assert.equal(Base64Coder.decodeString("/w=="), utf8.char(0xfffd))
		assert.equal(Base64Coder.decodeString("YcOp"), "aé")
	end,

	["binary bytes round-trip exactly"] = function()
		local input = buffer.create(256)
		for i = 0, 255 do
			buffer.writeu8(input, i, i)
		end
		local coded = Base64Coder.encode(input)
		local back = Base64Coder.decode(coded)
		assert.equal(buffer.len(back), 256)
		for i = 0, 255 do
			assert.equal(buffer.readu8(back, i), i, `byte {i}`)
		end
	end,
}
