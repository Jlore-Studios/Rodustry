--!strict
-- Rodustry: original file (GPL-3.0).
-- The byte input streams of src/core/java: InputStream's default methods (reads by read(), skips by reading,
-- readAllBytes), FilterInputStream's hand-offs and ByteArrayInputStream, by hand, against what Java's do. Reads'
-- spec replays Java's own reads through ByteArrayInputStream (Arc's ReusableByteInStream) and FilterInputStream.

local assert = require("../../assert")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local FilterInputStream = require("../../../src/core/java/FilterInputStream")
local InputStream = require("../../../src/core/java/InputStream")

-- An InputStream that defines only read(), as a minimal Java subclass would: the bytes of text, then -1.
local Counting = setmetatable({}, InputStream)
Counting.__index = Counting

local function counting(text: string): any
	return setmetatable({ text = text, at = 0, reads = 0 }, Counting)
end

function Counting.read(self: any, b: buffer?, off: number?, len: number?): number
	if b ~= nil then
		return InputStream.read(self, b, off, len)
	end
	self.reads += 1
	if self.at >= #self.text then
		return -1
	end
	self.at += 1
	return string.byte(self.text, self.at)
end

return {
	["InputStream reads arrays by read()"] = function()
		local s = counting("abcdef")
		local b = buffer.create(4)
		assert.equal(s:read(b, 1, 3), 3)
		assert.equal(buffer.tostring(b), "\0abc")
		assert.equal(s.reads, 3, "one read() per byte")
		assert.equal(s:read(b), 3, "read(b) stops at the end")
		assert.equal(buffer.readstring(b, 0, 3), "def")
		assert.equal(s:read(b), -1)
		assert.equal(s:read(b, 0, 0), 0, "nothing asked, nothing read, even at the end")
		assert.errors(function()
			s:read(b, 2, 3)
		end, "IndexOutOfBoundsException: Range [2, 2 + 3) out of bounds for length 4")
		assert.errors(function()
			InputStream.read(setmetatable({}, InputStream))
		end, "AbstractMethodError")
	end,

	["InputStream skips by reading, and reads everything left"] = function()
		local s = counting(string.rep("x", 5000) .. "yz")
		assert.equal(s:skip(0), 0)
		assert.equal(s:skip(-4), 0)
		assert.equal(s:skip(4999), 4999)
		assert.equal(buffer.tostring(s:readAllBytes()), "xyz")
		assert.equal(s:skip(10), 0, "nothing left to skip")
		assert.equal(buffer.len(counting(""):readAllBytes()), 0)
		local long = counting(string.rep("q", 20000))
		assert.equal(buffer.tostring(long:readAllBytes()), string.rep("q", 20000), "past its first chunk")
	end,

	["InputStream has no marks"] = function()
		local s = counting("a")
		assert.equal(s:available(), 0)
		assert.equal(s:markSupported(), false)
		s:mark(10)
		s:close()
		assert.errors(function()
			s:reset()
		end, "IOException: mark/reset not supported")
		assert.truthy(InputStream.instanceOf(s), "a subclass's instance is an InputStream")
		assert.truthy(not InputStream.instanceOf({}), "a table is not")
		assert.truthy(not InputStream.instanceOf(5), "a number is not")
	end,

	["ByteArrayInputStream reads, skips and marks"] = function()
		local s = ByteArrayInputStream.new(buffer.fromstring("hello"))
		assert.equal(s:read(), string.byte("h"))
		assert.equal(s:available(), 4)
		assert.equal(s:markSupported(), true)
		s:mark(0)
		assert.equal(s:skip(2), 2)
		assert.equal(s:read(), string.byte("l"))
		assert.equal(s:read(), string.byte("o"))
		assert.equal(s:read(), -1)
		s:reset()
		assert.equal(buffer.tostring(s:readAllBytes()), "ello")
		assert.equal(s:available(), 0)
		assert.equal(s:skip(3), 0)
		s:close()
		assert.equal(buffer.len(s:readAllBytes()), 0)
	end,

	["ByteArrayInputStream over part of a buffer"] = function()
		local data = buffer.fromstring("0123456789")
		local s = ByteArrayInputStream.new(data, 3, 4)
		assert.equal(s.pos, 3)
		assert.equal(s.count, 7)
		assert.equal(s.markField, 3, "the mark starts at the offset")
		local b = buffer.create(8)
		assert.equal(s:read(b, 0, 8), 4)
		assert.equal(buffer.readstring(b, 0, 4), "3456")
		s:reset()
		assert.equal(s:skip(-1), 0)
		assert.equal(s:skip(100), 4)
		local past = ByteArrayInputStream.new(data, 8, 100)
		assert.equal(past.count, 10, "count stops at the buffer's end")
		assert.equal(buffer.tostring(past:readAllBytes()), "89")
	end,

	["FilterInputStream hands every call on"] = function()
		local inner = ByteArrayInputStream.new(buffer.fromstring("abcdef"))
		local s = FilterInputStream.new(inner)
		assert.equal(s:read(), string.byte("a"))
		local b = buffer.create(2)
		assert.equal(s:read(b), 2)
		assert.equal(buffer.tostring(b), "bc")
		assert.equal(s:available(), 3)
		assert.equal(s:markSupported(), true)
		s:mark(5)
		assert.equal(s:skip(2), 2)
		s:reset()
		assert.equal(inner.pos, 3)
		local closed = false
		FilterInputStream.new({
			close = function()
				closed = true
			end,
		}):close()
		assert.truthy(closed, "close reaches the wrapped stream")
	end,

	["FilterInputStream's read(b) goes through its own read(b, off, len)"] = function()
		local Sub = setmetatable({}, FilterInputStream)
		Sub.__index = Sub
		local seen = {}
		function Sub.read(self: any, b: buffer?, off: number?, len: number?): number
			if b ~= nil and off ~= nil then
				table.insert(seen, `{off},{len}`)
			end
			return FilterInputStream.read(self, b, off, len)
		end
		local s: any = setmetatable(FilterInputStream.new(ByteArrayInputStream.new(buffer.fromstring("xyz"))), Sub)
		assert.equal(s:read(buffer.create(5)), 3)
		assert.equal(seen, { "0,5" })
	end,
}
