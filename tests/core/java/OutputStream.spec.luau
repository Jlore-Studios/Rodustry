--!strict
-- Rodustry: original file (GPL-3.0).
-- The byte output streams of src/core/java: OutputStream's default methods (arrays written by write(int)),
-- FilterOutputStream's hand-offs and its close, and ByteArrayOutputStream's growth, by hand, against what Java's do.
-- Writes' spec replays Java's own writes through ByteArrayOutputStream (Arc's ReusableByteOutStream), capacities
-- included.

local assert = require("../../assert")
local io = require("../../io")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local FilterOutputStream = require("../../../src/core/java/FilterOutputStream")
local OutputStream = require("../../../src/core/java/OutputStream")

-- An OutputStream that defines only write(int), as a minimal Java subclass would, and keeps what it is given.
local Keeping = setmetatable({}, OutputStream)
Keeping.__index = Keeping

local function keeping(): any
	return setmetatable({ got = {}, flushed = 0, closed = 0 }, Keeping)
end

function Keeping.write(self: any, b: any, off: number?, len: number?)
	if type(b) ~= "number" then
		OutputStream.write(self, b, off, len)
		return
	end
	table.insert(self.got, b)
end

function Keeping.flush(self: any)
	self.flushed += 1
end

function Keeping.close(self: any)
	self.closed += 1
end

return {
	["OutputStream writes arrays byte by byte, as signed bytes"] = function()
		local s = keeping()
		local b = buffer.create(4)
		buffer.writeu8(b, 0, 1)
		buffer.writeu8(b, 1, 0x80)
		buffer.writeu8(b, 2, 0xff)
		buffer.writeu8(b, 3, 7)
		s:write(b)
		s:write(b, 1, 2)
		assert.equal(s.got, { 1, -128, -1, 7, -128, -1 })
		assert.errors(function()
			s:write(b, 3, 2)
		end, "IndexOutOfBoundsException: Range [3, 3 + 2) out of bounds for length 4")
		io.raises(function()
			OutputStream.write(setmetatable({}, OutputStream), 1)
		end, "AbstractMethodError: OutputStream.write(int)")
		OutputStream.flush(s)
		OutputStream.close(s)
		assert.truthy(OutputStream.instanceOf(s), "a subclass's instance is an OutputStream")
		assert.truthy(not OutputStream.instanceOf(nil), "nil is not")
	end,

	["FilterOutputStream writes through its own write(int)"] = function()
		local inner = keeping()
		local s = FilterOutputStream.new(inner)
		s:write(300)
		s:write(buffer.fromstring("ab"))
		s:write(buffer.fromstring("xyz"), 1, 1)
		assert.equal(inner.got, { 300, 97, 98, 121 })
		assert.errors(function()
			s:write(buffer.create(2), -1, 1)
		end, "IndexOutOfBoundsException")
		s:flush()
		assert.equal(inner.flushed, 1)
	end,

	["FilterOutputStream closes once, flushing first"] = function()
		local inner = keeping()
		local s = FilterOutputStream.new(inner)
		s:close()
		s:close()
		assert.equal(inner.flushed, 1)
		assert.equal(inner.closed, 1, "a second close does nothing")
		local failing = keeping()
		failing.flush = function()
			error("flush failed", 0)
		end
		io.raises(function()
			FilterOutputStream.new(failing):close()
		end, "flush failed")
		assert.equal(failing.closed, 1, "a failed flush still closes")
		local both = keeping()
		both.flush = function()
			error("flush failed", 0)
		end
		both.close = function()
			error("close failed", 0)
		end
		io.raises(function()
			FilterOutputStream.new(both):close()
		end, "close failed", "when both fail, the close's error")
	end,

	["ByteArrayOutputStream grows to twice its size or to what it needs"] = function()
		local s = ByteArrayOutputStream.new()
		assert.equal(buffer.len(s.buf), 32, "32 bytes by default")
		s:write(buffer.create(33))
		assert.equal(buffer.len(s.buf), 64)
		s:write(buffer.create(100))
		assert.equal(buffer.len(s.buf), 133, "to what a write needs, past double")
		local empty = ByteArrayOutputStream.new(0)
		empty:write(5)
		assert.equal(buffer.len(empty.buf), 1)
		empty:write(6)
		assert.equal(buffer.len(empty.buf), 2)
		assert.equal(buffer.tostring(empty:toByteArray()), "\5\6")
		io.raises(function()
			ByteArrayOutputStream.new(-1)
		end, "IllegalArgumentException: Negative initial size: -1")
	end,

	["ByteArrayOutputStream keeps the low 8 bits, copies out, and resets"] = function()
		local s = ByteArrayOutputStream.new(4)
		s:write(0x141)
		s:write(-1)
		s:writeBytes(buffer.fromstring("cd"))
		assert.equal(s:size(), 4)
		local bytes = s:toByteArray()
		assert.equal(buffer.tostring(bytes), "A\255cd")
		assert.truthy(not rawequal(bytes, s.buf), "toByteArray copies")
		local other = keeping()
		s:writeTo(other)
		assert.equal(other.got, { 65, -1, 99, 100 })
		s:reset()
		assert.equal(s:size(), 0)
		assert.equal(buffer.len(s.buf), 4, "reset keeps the buffer")
		s:close()
		s:write(buffer.fromstring("z"))
		assert.equal(buffer.tostring(s:toByteArray()), "z", "close does nothing")
		assert.errors(function()
			s:write(buffer.create(3), 2, 2)
		end, "IndexOutOfBoundsException: Range [2, 2 + 2) out of bounds for length 3")
	end,
}
