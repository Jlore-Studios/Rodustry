--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.DataOutputStream: Java's primitives and modified UTF-8 strings, big-endian, into the OutputStream it wraps
-- (InputStream's header says how the stream modules translate Java). Mindustry writes its saves, maps, schematics and
-- packets through it, and through Arc's Writes on top of it.
--
-- - It writes as JDK 21's does, call for call: writeShort, writeChar, writeInt, writeLong, writeFloat and writeDouble
--   hand their bytes to out:write(b, 0, n) in one call, writeBoolean, writeByte and writeBytes one out:write(int) per
--   byte. size() is the count of bytes written, Java's `written`, which stops at 2^31 - 1.
-- - writeLong takes a long as hi, lo (Long.luau). writeFloat writes Float.floatToIntBits of its float (the number
--   rounded to a float, every NaN as 0x7fc00000), and writeDouble Double.doubleToLongBits (every NaN as
--   0x7ff8000000000000), as Java's do.
-- - A String is a Luau string, read as Java's chars as JavaString says. writeUTF writes Java's modified UTF-8: NUL
--   and every char from 0x80 in two or three bytes, a surrogate pair as two three-byte chars. A string over 65535
--   bytes errors "UTFDataFormatException: encoded string (<first 8 chars>...<last 8>) too long: <n> bytes" before
--   anything is written, and nil errors NullPointerException, as Java's do.
local FilterOutputStream = require("./FilterOutputStream")
local JavaString = require("./JavaString")
local Num = require("./Num")
local OutputStream = require("./OutputStream")

local DataOutputStream = setmetatable({}, FilterOutputStream)
DataOutputStream.__index = DataOutputStream

export type DataOutputStream = any

local INT_MAX = 2147483647
local UTF_MAX = 65535

local readu16, writeu8, writeu32 = buffer.readu16, buffer.writeu8, buffer.writeu32
local byteswap = bit32.byteswap

local scratch = buffer.create(8)
-- The chars of the string being written.
local chars = buffer.create(256)

function DataOutputStream.new(out: any): DataOutputStream
	local self: any = setmetatable({}, DataOutputStream)
	self.out = out
	self.closed = false
	self.written = 0
	self.bytearr = nil
	self.writeBuffer = buffer.create(8)
	return self
end

-- Whether x is a DataOutputStream, or an instance of a subclass of it.
function DataOutputStream.instanceOf(x: any): boolean
	return OutputStream.instanceOf(x, DataOutputStream)
end

local function incCount(self: DataOutputStream, value: number)
	local temp = self.written + value
	if temp > INT_MAX then
		temp = INT_MAX
	end
	self.written = temp
end

-- write(int) writes the number's low 8 bits; write(b) all of the buffer b (through write(b, 0, len)), and
-- write(b, off, len) b[off, off + len), in one call to the wrapped stream.
function DataOutputStream.write(self: DataOutputStream, b: number | buffer, off: number?, len: number?)
	if type(b) == "number" then
		self.out:write(b)
		incCount(self, 1)
		return
	end
	if off == nil or len == nil then
		self:write(b, 0, buffer.len(b))
		return
	end
	self.out:write(b, off, len)
	incCount(self, len)
end

function DataOutputStream.flush(self: DataOutputStream)
	self.out:flush()
end

function DataOutputStream.writeBoolean(self: DataOutputStream, v: boolean)
	self.out:write(if v then 1 else 0)
	incCount(self, 1)
end

function DataOutputStream.writeByte(self: DataOutputStream, v: number)
	self.out:write(v)
	incCount(self, 1)
end

local function writeTwo(self: DataOutputStream, v: number)
	local b = self.writeBuffer
	writeu8(b, 0, v // 256)
	writeu8(b, 1, v)
	self.out:write(b, 0, 2)
	incCount(self, 2)
end

-- The low 16 bits of v.
function DataOutputStream.writeShort(self: DataOutputStream, v: number)
	writeTwo(self, v)
end

-- The low 16 bits of v, a char's code unit.
function DataOutputStream.writeChar(self: DataOutputStream, v: number)
	writeTwo(self, v)
end

function DataOutputStream.writeInt(self: DataOutputStream, v: number)
	local b = self.writeBuffer
	writeu32(b, 0, byteswap(v))
	self.out:write(b, 0, 4)
	incCount(self, 4)
end

-- A long, as hi, lo.
function DataOutputStream.writeLong(self: DataOutputStream, hi: number, lo: number)
	local b = self.writeBuffer
	writeu32(b, 0, byteswap(hi))
	writeu32(b, 4, byteswap(lo))
	self.out:write(b, 0, 8)
	incCount(self, 8)
end

function DataOutputStream.writeFloat(self: DataOutputStream, v: number)
	local bits = 0x7fc00000
	if v == v then
		buffer.writef32(scratch, 0, v)
		bits = buffer.readu32(scratch, 0)
	end
	local b = self.writeBuffer
	writeu32(b, 0, byteswap(bits))
	self.out:write(b, 0, 4)
	incCount(self, 4)
end

function DataOutputStream.writeDouble(self: DataOutputStream, v: number)
	local hi, lo = 0x7ff80000, 0
	if v == v then
		buffer.writef64(scratch, 0, v)
		lo, hi = buffer.readu32(scratch, 0), buffer.readu32(scratch, 4)
	end
	local b = self.writeBuffer
	writeu32(b, 0, byteswap(hi))
	writeu32(b, 4, byteswap(lo))
	self.out:write(b, 0, 8)
	incCount(self, 8)
end

-- Each char's low 8 bits, one byte per char.
function DataOutputStream.writeBytes(self: DataOutputStream, s: string)
	local units, len = JavaString.toChars(s, chars)
	chars = units
	for i = 0, len - 1 do
		self.out:write(Num.int8(readu16(units, 2 * i)))
	end
	incCount(self, len)
end

-- Each char as two bytes.
function DataOutputStream.writeChars(self: DataOutputStream, s: string)
	local units, len = JavaString.toChars(s, chars)
	chars = units
	local b = self.writeBuffer
	for i = 0, len - 1 do
		local c = readu16(units, 2 * i)
		writeu8(b, 0, c // 256)
		writeu8(b, 1, c)
		self.out:write(b, 0, 2)
	end
	incCount(self, len * 2)
end

-- Java's message for a string whose encoding is too long: its first and last 8 chars, and the length it would have.
local function tooLongMsg(units: buffer, slen: number, utflen: number): string
	local head = JavaString.fromChars(units, 0, 8)
	local tail = JavaString.fromChars(units, slen - 8, 8)
	return `encoded string ({head}...{tail}) too long: {utflen} bytes`
end

-- writeUTF(str), and Java's static writeUTF(str, out) for a DataOutput: returns the bytes written.
local function writeUTF(str: string?, out: any): number
	if str == nil then
		error("NullPointerException", 0)
	end
	local units, strlen = JavaString.toChars(str, chars)
	chars = units
	local utflen = strlen
	for i = 0, strlen - 1 do
		local c = readu16(units, 2 * i)
		if c >= 0x80 or c == 0 then
			utflen += if c >= 0x800 then 2 else 1
		end
	end
	if utflen > UTF_MAX then
		error(`UTFDataFormatException: {tooLongMsg(units, strlen, utflen)}`, 0)
	end

	local bytearr: buffer
	if DataOutputStream.instanceOf(out) then
		if out.bytearr == nil or buffer.len(out.bytearr) < utflen + 2 then
			out.bytearr = buffer.create(utflen * 2 + 2)
		end
		bytearr = out.bytearr
	else
		bytearr = buffer.create(utflen + 2)
	end

	writeu8(bytearr, 0, utflen // 256)
	writeu8(bytearr, 1, utflen)
	local count = 2
	for i = 0, strlen - 1 do
		local c = readu16(units, 2 * i)
		if c < 0x80 and c ~= 0 then
			writeu8(bytearr, count, c)
			count += 1
		elseif c >= 0x800 then
			writeu8(bytearr, count, 0xe0 + c // 4096)
			writeu8(bytearr, count + 1, 0x80 + (c // 64) % 64)
			writeu8(bytearr, count + 2, 0x80 + c % 64)
			count += 3
		else
			writeu8(bytearr, count, 0xc0 + c // 64)
			writeu8(bytearr, count + 1, 0x80 + c % 64)
			count += 2
		end
	end
	out:write(bytearr, 0, utflen + 2)
	return utflen + 2
end

function DataOutputStream.writeUTF(self: DataOutputStream, str: string?)
	writeUTF(str, self)
end

-- The number of bytes written so far.
function DataOutputStream.size(self: DataOutputStream): number
	return self.written
end

return DataOutputStream
