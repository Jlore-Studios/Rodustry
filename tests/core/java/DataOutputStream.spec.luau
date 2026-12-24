--!strict
-- Rodustry: original file (GPL-3.0).
-- DataOutputStream (src/core/java/DataOutputStream.luau), by hand. Writes' spec replays Java's own writes through it
-- (data/upstream/vectors/io.json): every value's bytes, size() after each call, and writeUTF's limit and errors.
-- Here: the calls it makes on the stream it wraps, size()'s cap, the array writeUTF keeps, and floats Luau holds as
-- doubles.

local assert = require("../../assert")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local OutputStream = require("../../../src/core/java/OutputStream")

-- An OutputStream that records each call: "b" for write(int), "a<len>" for write(b, off, len).
local Recording = setmetatable({}, OutputStream)
Recording.__index = Recording

local function recording(): any
	return setmetatable({ calls = {} }, Recording)
end

function Recording.write(self: any, b: any, off: number?, len: number?)
	if type(b) == "number" then
		table.insert(self.calls, "b")
	elseif off ~= nil then
		table.insert(self.calls, `a{len}`)
	else
		table.insert(self.calls, "all")
	end
end

local function hex(b: buffer): string
	return (string.gsub(buffer.tostring(b), ".", function(c)
		return string.format("%02x", string.byte(c))
	end))
end

return {
	["each value reaches the stream in the calls Java's makes"] = function()
		local out = recording()
		local s = DataOutputStream.new(out)
		s:writeBoolean(true)
		s:writeByte(1)
		s:writeShort(2)
		s:writeChar(3)
		s:writeInt(4)
		s:writeLong(0, 5)
		s:writeFloat(6)
		s:writeDouble(7)
		s:writeBytes("ab")
		s:writeChars("cd")
		s:writeUTF("e")
		s:write(9)
		s:write(buffer.create(3))
		s:write(buffer.create(3), 1, 2)
		assert.equal(
			out.calls,
			{ "b", "b", "a2", "a2", "a4", "a8", "a4", "a8", "b", "b", "a2", "a2", "a3", "b", "a3", "a2" }
		)
		assert.equal(s:size(), 1 + 1 + 2 + 2 + 4 + 8 + 4 + 8 + 2 + 4 + 3 + 1 + 3 + 2)
	end,

	-- Numbers go straight into a ByteArrayOutputStream's buffer. They come to the bytes that any other stream is given.
	["a stream of bytes that has to grow holds what another is given"] = function()
		local values = { 0, -0.0, 1, -1, 255, 256, -32768, 65535, 2147483647, -2147483648, 1.5, 1e300, 0 / 0, -(0 / 0) }
		local function writeAll(s: any)
			for _, v in values do
				local whole = if v ~= v or math.abs(v) > 1e10 then 7 else math.floor(v)
				s:writeByte(whole)
				s:writeShort(whole)
				s:writeChar(whole)
				s:writeInt(whole)
				s:writeLong(4294967295, bit32.band(whole))
				s:writeFloat(v)
				s:writeDouble(v)
				s:writeUTF("ab")
			end
		end
		local got = {}
		local other = setmetatable({}, OutputStream)
		function other.write(_: any, b: any, off: number?, len: number?)
			table.insert(
				got,
				if type(b) == "number"
					then string.char(b % 256)
					else buffer.readstring(b, off or 0, len or buffer.len(b))
			)
		end
		writeAll(DataOutputStream.new(other))
		local want = table.concat(got)
		for size = 1, 9 do
			local bytes = ByteArrayOutputStream.new(size)
			local s = DataOutputStream.new(bytes)
			writeAll(s)
			assert.equal(hex(bytes:toByteArray()), hex(buffer.fromstring(want)), `begun with {size}`)
			assert.equal({ s:size(), bytes:size() }, { #want, #want })
		end
	end,

	["write(int) gets the int Java's passes: writeByte's as given, writeBytes' each char as a signed byte"] = function()
		local got = {}
		local flushed, closed = 0, 0
		local out = setmetatable({}, OutputStream)
		function out.write(_, b: any)
			table.insert(got, b)
		end
		function out.flush()
			flushed += 1
		end
		function out.close()
			closed += 1
		end
		local s = DataOutputStream.new(out)
		s:writeBoolean(true)
		s:writeBoolean(false)
		s:writeByte(300)
		s:writeBytes("a" .. utf8.char(0xff, 0x20ac, 0x141))
		assert.equal(got, { 1, 0, 300, 97, -1, -84, 65 })
		s:flush()
		assert.equal(flushed, 1, "flush flushes the wrapped stream")
		s:close()
		s:close()
		assert.equal({ flushed, closed }, { 2, 1 }, "close flushes and closes it, once")
	end,

	["size() stops at the largest int"] = function()
		local s = DataOutputStream.new(recording())
		s.written = 2147483646
		s:writeShort(1)
		assert.equal(s:size(), 2147483647)
		s:writeInt(1)
		assert.equal(s:size(), 2147483647)
	end,

	["floats are rounded to floats, NaNs written as Java's one NaN"] = function()
		local bytes = ByteArrayOutputStream.new()
		local s = DataOutputStream.new(bytes)
		s:writeFloat(0.1)
		s:writeFloat(0 / 0)
		s:writeFloat(-0.0)
		s:writeFloat(1e39)
		s:writeDouble(0 / 0)
		s:writeDouble(-(0 / 0))
		assert.equal(hex(bytes:toByteArray()), "3dcccccd7fc00000800000007f8000007ff80000000000007ff8000000000000")
	end,

	["writeUTF keeps one array, as Java's does"] = function()
		local s = DataOutputStream.new(ByteArrayOutputStream.new())
		s:writeUTF("abc")
		local held = s.bytearr
		assert.equal(buffer.len(held), 8, "twice the length, and two")
		s:writeUTF("ab")
		assert.truthy(rawequal(s.bytearr, held), "a shorter string reuses it")
		s:writeUTF("abcd")
		assert.truthy(rawequal(s.bytearr, held), "one that still fits reuses it")
		s:writeUTF("abcdefg")
		assert.equal(buffer.len(s.bytearr), 16, "a longer one gets a new one")
	end,

	["writeUTF reads a string that isn't UTF-8 one char per byte"] = function()
		local bytes = ByteArrayOutputStream.new()
		DataOutputStream.new(bytes):writeUTF("a" .. string.char(0xff))
		assert.equal(hex(bytes:toByteArray()), "000361c3bf")
	end,

	["instanceOf tells a DataOutputStream"] = function()
		assert.truthy(DataOutputStream.instanceOf(DataOutputStream.new(recording())))
		assert.truthy(not DataOutputStream.instanceOf(recording()))
	end,
}
