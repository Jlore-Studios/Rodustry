--!strict
-- Rodustry: original file (GPL-3.0).
-- CounterInputStream (src/core/arc/util/io/CounterInputStream.luau): Reads' spec replays Java's counts after every read
-- of data/upstream/vectors/io.json, the end of the input included. By hand: each form of read and skip, and reset.

local assert = require("../../../../assert")
local ByteArrayInputStream = require("../../../../../src/core/java/ByteArrayInputStream")
local CounterInputStream = require("../../../../../src/core/arc/util/io/CounterInputStream")

return {
	["it counts what each read and skip returns"] = function()
		local c = CounterInputStream.new(ByteArrayInputStream.new(buffer.fromstring("abcdefgh")))
		assert.equal(c:read(), string.byte("a"))
		assert.equal(c.count, 1)
		local b = buffer.create(3)
		assert.equal(c:read(b), 3)
		assert.equal(c.count, 4)
		assert.equal(c:read(b, 1, 2), 2)
		assert.equal(c.count, 6)
		assert.equal(c:skip(5), 2)
		assert.equal(c.count, 8)
		c:resetCount()
		assert.equal(c.count, 0)
	end,

	["at the end, read() counts one and read(b) takes one off"] = function()
		local c = CounterInputStream.new(ByteArrayInputStream.new(buffer.create(0)))
		assert.equal(c:read(), -1)
		assert.equal(c.count, 1)
		assert.equal(c:read(buffer.create(2)), -1)
		assert.equal(c.count, 0)
		assert.equal(c:skip(-3), 0)
		assert.equal(c.count, 0)
	end,
}
