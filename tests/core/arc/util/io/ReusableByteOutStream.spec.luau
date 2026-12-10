--!strict
-- Rodustry: original file (GPL-3.0).
-- ReusableByteOutStream (src/core/arc/util/io/ReusableByteOutStream.luau): Writes' spec replays Java's writes into it
-- (data/upstream/vectors/io.json), with the length of getBytes() after each, from capacities 0, 1, 7, 64 and the
-- default. By hand: getBytes is the buffer itself.

local assert = require("../../../../assert")
local ReusableByteOutStream = require("../../../../../src/core/arc/util/io/ReusableByteOutStream")

return {
	["getBytes hands out the buffer itself"] = function()
		local s = ReusableByteOutStream.new(4)
		s:write(buffer.fromstring("ab"))
		local held = s:getBytes()
		assert.equal(buffer.len(held), 4)
		assert.equal(buffer.readstring(held, 0, s:size()), "ab")
		s:reset()
		s:write(buffer.fromstring("cd"))
		assert.truthy(rawequal(s:getBytes(), held), "reset keeps it")
		assert.equal(buffer.len(ReusableByteOutStream.new():getBytes()), 32)
	end,
}
