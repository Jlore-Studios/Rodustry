--!strict
-- Rodustry: original file (GPL-3.0).
-- InflaterInputStream (src/core/java/InflaterInputStream.luau): the zlib scripts of data/upstream/vectors/io.json
-- (tools/extract/Vectors.java's io(), replayed by tests/io.luau) read what Java's DeflaterOutputStream and Arc's
-- FastDeflaterOutputStream wrote back through it, under a CounterInputStream and a DataInputStream, with Java's
-- results and counts, and the errors Java's gives for a stream cut short or corrupt. By hand: what it does past the
-- end, skip, available and close.

local assert = require("../../assert")
local io = require("../../io")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local InflaterInputStream = require("../../../src/core/java/InflaterInputStream")
local Zlib = require("../../../src/core/java/Zlib")

local function inflater(text: string): any
	return InflaterInputStream.new(ByteArrayInputStream.new(Zlib.deflate(buffer.fromstring(text))))
end

return {
	["it reads what Java deflated, as Java's reads it"] = function()
		local failures = {}
		for i, script in io.vectors.zlib do
			io.replayZlib(script, `zlib script {i}`, failures)
		end
		assert.none(failures, io.summary(failures))
	end,

	["it hands out the inflated bytes, then -1"] = function()
		local s = inflater("hello")
		assert.equal(s:available(), 1)
		assert.equal(s:read(), string.byte("h"))
		local b = buffer.create(10)
		assert.equal(s:read(b, 2, 0), 0)
		assert.equal(s:read(b, 2, 8), 4)
		assert.equal(buffer.readstring(b, 2, 4), "ello")
		assert.equal(s:available(), 0)
		assert.equal(s:read(b), -1)
		assert.equal(s:read(), -1)
		assert.equal(s:read(b, 0, 0), 0, "nothing asked, nothing read, even at the end")
		assert.equal(s:available(), 0)
		assert.errors(function()
			s:read(b, 8, 3)
		end, "IndexOutOfBoundsException")
	end,

	["nothing asked reads nothing, so it doesn't inflate"] = function()
		-- Zlib reads this as a block of a type that doesn't exist.
		local corrupt = buffer.fromstring(string.char(0x78, 0x9c, 0x07, 0, 0, 0, 0, 0, 0, 0))
		local s = InflaterInputStream.new(ByteArrayInputStream.new(corrupt))
		assert.equal(s:read(buffer.create(4), 0, 0), 0)
		assert.equal(s:skip(0), 0)
		assert.equal(s:available(), 1)
		io.raises(function()
			s:read()
		end, "ZipException: bad block type", "then a read errors with Zlib's message")
	end,

	["a stream that stops in its checksum ends early"] = function()
		local data = Zlib.deflate(buffer.fromstring("hello"))
		for cut = 1, 4 do
			local short = buffer.create(buffer.len(data) - cut)
			buffer.copy(short, 0, data, 0, buffer.len(short))
			io.raises(function()
				InflaterInputStream.new(ByteArrayInputStream.new(short)):read()
			end, "EOFException: Unexpected end of ZLIB input stream", `{cut} bytes short`)
		end
	end,

	["skip skips inflated bytes"] = function()
		local s = inflater("abcdefgh")
		assert.equal(s:skip(0), 0)
		assert.equal(s:skip(1), 1)
		assert.equal(s:skip(2), 2)
		assert.equal(s:read(), string.byte("d"))
		assert.equal(s:skip(4), 4)
		assert.equal(s:available(), 0, "every byte skipped or read")
		assert.equal(s:skip(5), 0)
		io.raises(function()
			s:skip(-1)
		end, "IllegalArgumentException: negative skip length")
		local whole = inflater("xyz")
		assert.equal(whole:skip(10), 3)
		assert.equal(whole:available(), 0)
	end,

	["it reads everything left of the stream it wraps, once"] = function()
		local data = Zlib.deflate(buffer.fromstring("payload"))
		local trailing = buffer.create(buffer.len(data) + 3)
		buffer.copy(trailing, 0, data, 0)
		local inner = ByteArrayInputStream.new(trailing)
		local s = InflaterInputStream.new(inner)
		assert.equal(s:read(), string.byte("p"))
		assert.equal(inner:available(), 0, "the bytes after the zlib stream are read too")
		assert.equal(buffer.tostring(s:readAllBytes()), "ayload")
	end,

	["a stream with a preset dictionary reads as empty, as Java's does"] = function()
		-- CMF 0x78, FLG with FDICT, a dictionary id, then a block.
		local s = InflaterInputStream.new(
			ByteArrayInputStream.new(
				buffer.fromstring(string.char(0x78, 0xbb, 0x00, 0x00, 0x00, 0x01, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01))
			)
		)
		assert.equal(s:read(), -1)
	end,

	["closed, it closes what it wraps and errors"] = function()
		local inner = ByteArrayInputStream.new(Zlib.deflate(buffer.fromstring("a")))
		local closed = 0
		inner.close = function()
			closed += 1
		end
		local s = InflaterInputStream.new(inner)
		s:close()
		s:close()
		assert.equal(closed, 1)
		for _, call in
			{
				function()
					s:read()
				end,
				function()
					s:read(buffer.create(2))
				end,
				function()
					s:read(buffer.create(2), 0, 1)
				end,
				function()
					s:available()
				end,
				function()
					s:skip(1)
				end,
			}
		do
			io.raises(call, "IOException: Stream closed")
		end
	end,

	["it has no marks"] = function()
		local s = inflater("a")
		assert.equal(s:markSupported(), false)
		s:mark(10)
		io.raises(function()
			s:reset()
		end, "IOException: mark/reset not supported")
	end,
}
