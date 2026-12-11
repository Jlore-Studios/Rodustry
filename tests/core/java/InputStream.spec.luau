--!strict
-- Rodustry: original file (GPL-3.0).
-- The byte input streams of src/core/java: InputStream's default methods (reads by read(), skips by reading,
-- readAllBytes), FilterInputStream's hand-offs and ByteArrayInputStream, by hand, against what Java's do. Reads'
-- spec replays Java's own reads through ByteArrayInputStream (Arc's ReusableByteInStream) and FilterInputStream.

local assert = require("../../assert")
local io = require("../../io")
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

-- An InputStream that defines read(b, off, len), as a Java subclass that overrides it would, and keeps each call's
-- off and len: the bytes of text, each read giving at most what `limits` says for that call (all it can when nil).
local Scripted = setmetatable({}, InputStream)
Scripted.__index = Scripted

local function scripted(text: string, limits: { number }?): any
	return setmetatable({ text = text, at = 0, limits = limits or {}, calls = {} }, Scripted)
end

function Scripted.read(self: any, b: buffer?, off: number?, len: number?): number
	assert.truthy(b ~= nil and off ~= nil and len ~= nil, "only read(b, off, len) is called")
	local o, l = off :: number, len :: number
	table.insert(self.calls, `{o},{l}`)
	if l == 0 then
		return 0
	end
	if self.at >= #self.text then
		return -1
	end
	local n = math.min(l, #self.text - self.at, self.limits[#self.calls] or l)
	buffer.writestring(b :: buffer, o, string.sub(self.text, self.at + 1, self.at + n))
	self.at += n
	return n
end

return {
	["InputStream skips through reads of at most 2048 bytes, past reads of none, to the end"] = function()
		local s = scripted(string.rep("x", 5000) .. "yz")
		assert.equal(s:skip(5000), 5000)
		assert.equal(s.calls, { "0,2048", "0,2048", "0,904" })
		assert.equal(s:skip(1), 1)
		local stalls = scripted("abcdef", { 0, 2 })
		assert.equal(stalls:skip(3), 3, "a read of none doesn't stop it")
		assert.equal(stalls.calls, { "0,3", "0,3", "0,1" })
		assert.equal(stalls:skip(20), 3, "a read of -1 does")
		assert.equal(stalls.calls, { "0,3", "0,3", "0,1", "0,20", "0,17" })
	end,

	["InputStream's readAllBytes reads as Java's readNBytes"] = function()
		local s = scripted(string.rep("q", 20000))
		assert.equal(buffer.tostring(s:readAllBytes()), string.rep("q", 20000))
		-- A chunk of 16384 bytes is read until full (then a read of length 0 says so), then the next.
		assert.equal(s.calls, { "0,16384", "16384,0", "0,16384", "3616,12768" })
		local stalls = scripted("abcdef", { 2, 0 })
		assert.equal(buffer.tostring(stalls:readAllBytes()), "abcdef")
		-- A read of none ends the chunk; a new chunk follows until a read gives -1.
		assert.equal(stalls.calls, { "0,16384", "2,16382", "0,16384", "4,16380" })
		local trickle = scripted("abc", { 1 })
		assert.equal(buffer.tostring(trickle:readAllBytes()), "abc")
		assert.equal(trickle.calls, { "0,16384", "1,16383", "3,16381" }, "a read of one byte doesn't end the chunk")
		assert.equal(buffer.tostring(scripted("a"):readAllBytes()), "a")
		local one = scripted("hello")
		assert.equal(buffer.tostring(one:readAllBytes()), "hello")
		assert.equal(one.calls, { "0,16384", "5,16379" })
		local exact = scripted(string.rep("z", 16384))
		assert.equal(buffer.len(exact:readAllBytes()), 16384)
		assert.equal(exact.calls, { "0,16384", "16384,0", "0,16384" })
	end,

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
		io.raises(function()
			InputStream.read(setmetatable({}, InputStream))
		end, "AbstractMethodError: InputStream.read()")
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
		io.raises(function()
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

	["ByteArrayInputStream resets to the start before any mark"] = function()
		local s = ByteArrayInputStream.new(buffer.fromstring("abc"))
		assert.equal(s:read(), string.byte("a"))
		assert.equal(s:read(), string.byte("b"))
		s:reset()
		assert.equal(s:read(), string.byte("a"))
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
