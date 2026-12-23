--!strict
-- Rodustry: original file (GPL-3.0).
-- DataInputStream (src/core/java/DataInputStream.luau), by hand. Reads' spec replays Java's own reads through it
-- (data/upstream/vectors/io.json): every read, modified UTF-8 well and badly formed, and the end of the input in the
-- middle of every value. Here: the static readUTF over a DataInput that isn't a DataInputStream, the calls it makes
-- on the stream it wraps, and what isn't ported.

local assert = require("../../assert")
local io = require("../../io")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local DataInputStream = require("../../../src/core/java/DataInputStream")
local Long = require("../../../src/core/java/Long")

local function data(text: string): any
	return DataInputStream.new(ByteArrayInputStream.new(buffer.fromstring(text)))
end

return {
	["readUTF(input) reads any DataInput"] = function()
		local inner = data(string.char(0x00, 0x06) .. "h" .. string.char(0xc3, 0xa9, 0xe2, 0x82, 0xac))
		-- A DataInput that only hands on the two calls readUTF makes.
		local other = {
			readUnsignedShort = function()
				return inner:readUnsignedShort()
			end,
			readFully = function(_, b: buffer, off: number?, len: number?)
				inner:readFully(b, off, len)
			end,
		}
		assert.truthy(not DataInputStream.instanceOf(other), "it isn't a DataInputStream")
		assert.equal(DataInputStream.readUTF(other), "hé€")
		assert.errors(function()
			DataInputStream.readUTF(other)
		end, "EOFException")
		local ascii = string.rep("plain", 10)
		inner = data(string.char(0x00, #ascii) .. ascii)
		assert.equal(DataInputStream.readUTF(other), ascii, "a char for every byte")
	end,

	["readUTF reads 80 chars into the arrays it starts with"] = function()
		local text = string.rep("0123456789", 8)
		local s = data(string.char(0x00, 80) .. text)
		assert.equal(s:readUTF(), text)
		assert.equal(buffer.len(s.bytearr), 80, "not grown")
	end,

	["readUTF grows the arrays it keeps"] = function()
		local long = string.rep("ab", 100)
		local s = data(string.char(0x00, 0x02) .. "hi" .. string.char(0x00, 0xc8) .. long)
		assert.equal(s:readUTF(), "hi")
		assert.equal(buffer.len(s.bytearr), 80, "Java's first arrays")
		assert.equal(s:readUTF(), long)
		assert.equal(buffer.len(s.bytearr), 400, "twice the string's length")
	end,

	["reads take their bytes from read(b, off, len) until they have them"] = function()
		-- A stream that hands out one byte per read(b, off, len).
		local inner = ByteArrayInputStream.new(
			buffer.fromstring(string.char(0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0a, 0x0b, 0x0c))
		)
		local calls = 0
		local trickle = {
			read = function(_, b: buffer?, off: number?, _len: number?): number
				calls += 1
				if b == nil then
					return inner:read()
				end
				return inner:read(b, off, 1)
			end,
		}
		local s = DataInputStream.new(trickle)
		assert.equal(s:readInt(), 0x01020304)
		assert.equal(calls, 4)
		local hi, lo = s:readLong()
		assert.equal(Long.toHex(hi, lo), "05060708090a0b0c")
		assert.equal(calls, 12, "one call per byte")
		assert.errors(function()
			s:readByte()
		end, "EOFException")
	end,

	["a ByteArrayInputStream's values are the same read where they lie or through a read of its own"] = function()
		local bytes = string.char(0xff, 0xfe, 0x80, 0, 0, 1, 0xc0, 0x20, 0, 0, 0x81, 2, 0x3f, 0x80)
		local Own = setmetatable({}, ByteArrayInputStream) :: any
		Own.__index = Own
		local calls = 0
		function Own.read(self: any, b: buffer?, off: number?, len: number?): number
			calls += 1
			return ByteArrayInputStream.read(self, b, off, len)
		end
		local function values(input: any): { any }
			local stream = DataInputStream.new(input)
			local out: { any } =
				{ stream:readShort(), stream:readInt(), stream:readFloat(), stream:readUnsignedShort() }
			table.insert(out, input.pos)
			-- Two bytes are left, which a value cut short takes.
			assert.errors(function()
				stream:readInt()
			end, "EOFException")
			table.insert(out, input.pos)
			return out
		end
		local want = { -2, -2147483647, -2.5, 0x8102, 12, 14 }
		assert.equal(values(ByteArrayInputStream.new(buffer.fromstring(bytes))), want)
		assert.equal(values(setmetatable(ByteArrayInputStream.new(buffer.fromstring(bytes)), Own)), want)
		assert.equal(calls, 6)
		-- Not past the end of a part of a buffer.
		local part = DataInputStream.new(ByteArrayInputStream.new(buffer.fromstring(bytes), 2, 3))
		assert.errors(function()
			part:readFloat()
		end, "EOFException")
	end,

	["readFully reads on past a read of none"] = function()
		local inner = ByteArrayInputStream.new(buffer.fromstring("wxyz"))
		local first = true
		local stalling = {
			read = function(_, b: buffer, off: number, len: number): number
				if first then
					first = false
					return 0
				end
				return inner:read(b, off, len)
			end,
		}
		local b = buffer.create(4)
		DataInputStream.new(stalling):readFully(b)
		assert.equal(buffer.tostring(b), "wxyz")
	end,

	["skipBytes skips through the wrapped stream until it skips none"] = function()
		-- A stream that skips at most `most` bytes a call, and keeps what it was asked.
		local function stingy(size: number, most: number): any
			local s = { left = size, asked = {} }
			function s.skip(_, n: number): number
				table.insert(s.asked, n)
				local k = math.max(0, math.min(n, most, s.left))
				s.left -= k
				return k
			end
			return s
		end
		local three = stingy(10, 3)
		local s = DataInputStream.new(three)
		assert.equal(s:skipBytes(5), 5)
		assert.equal(three.asked, { 5, 2 })
		assert.equal(s:skipBytes(9), 5, "as many as are left")
		assert.equal(three.asked, { 5, 2, 9, 6, 4 })
		local one = stingy(10, 1)
		assert.equal(DataInputStream.new(one):skipBytes(3), 3, "one at a time")
		assert.equal(one.asked, { 3, 2, 1 })
		assert.equal(DataInputStream.new(stingy(10, 3)):skipBytes(0), 0)
		assert.equal(DataInputStream.new(stingy(10, 3)):skipBytes(-2), 0)
	end,

	["a value cut short errors EOFException"] = function()
		local s = data(string.char(0x01, 0x02, 0x03))
		assert.errors(function()
			s:readInt()
		end, "EOFException")
		assert.equal(s:read(), -1, "the bytes that were there are consumed")
	end,

	["read(b) reads straight from the wrapped stream"] = function()
		local s = data("abc")
		local b = buffer.create(5)
		assert.equal(s:read(b), 3)
		assert.equal(buffer.readstring(b, 0, 3), "abc")
		assert.equal(s:read(b), -1)
		assert.equal(s:read(b, 0, 0), -1, "ByteArrayInputStream's -1 at the end comes before len 0's 0")
	end,

	["readLine isn't ported"] = function()
		io.raisesEnding(function()
			data("x\n"):readLine()
		end, "Not yet ported: DataInputStream.readLine")
	end,
}
