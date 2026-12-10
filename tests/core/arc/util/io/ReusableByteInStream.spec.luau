--!strict
-- Rodustry: original file (GPL-3.0).
-- ReusableByteInStream (src/core/arc/util/io/ReusableByteInStream.luau): Reads' spec replays Java's reads through it,
-- over whole buffers and parts of them (data/upstream/vectors/io.json), with its position() after each. By hand:
-- setBytes swaps the bytes, and both forms set the mark.

local assert = require("../../../../assert")
local ReusableByteInStream = require("../../../../../src/core/arc/util/io/ReusableByteInStream")

return {
	["it reads nothing until setBytes"] = function()
		local s = ReusableByteInStream.new()
		assert.equal(s:read(), -1)
		assert.equal(s:position(), 0)
	end,

	["setBytes swaps the bytes and starts the mark"] = function()
		local s = ReusableByteInStream.new()
		s:setBytes(buffer.fromstring("abc"))
		assert.equal(s:read(), string.byte("a"))
		s:setBytes(buffer.fromstring("0123456789"), 4, 3)
		assert.equal(s:position(), 4)
		assert.equal(s:available(), 3)
		assert.equal(s:read(), string.byte("4"))
		s:reset()
		assert.equal(s:position(), 4, "the mark is the offset")
		s:setBytes(buffer.fromstring("xy"), 1, 10)
		assert.equal(s:available(), 1, "count stops at the buffer's end")
		s:skip(1)
		s:setBytes(buffer.fromstring("pq"))
		assert.equal(s:position(), 0)
		s:read()
		s:reset()
		assert.equal(s:position(), 0)
	end,
}
