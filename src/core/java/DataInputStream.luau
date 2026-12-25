--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.DataInputStream: Java's primitives and modified UTF-8 strings, big-endian, from the InputStream it wraps
-- (InputStream's header says how the stream modules translate Java). Mindustry reads its saves, maps, schematics and
-- packets through it, and through Arc's Reads on top of it.
--
-- - It reads as JDK 21's does, call for call: readShort, readChar, readInt, readLong, readFloat and readDouble read
--   their bytes with readFully, which calls in_:read(b, off, len) until it has them all, and the bytes readByte,
--   readUnsignedByte and readBoolean come from in_:read(). A stream that counts what it hands out (Arc's
--   CounterInputStream) counts the same. The end of the input, part-way through a value too, errors
--   "EOFException" once the bytes that were there are consumed.
-- - From a ByteArrayInputStream that reads as that class does, the shorts, ints and floats are read where they lie. That is
--   the same but for the calls, which nobody sees: a snapshot has thousands of them. (tools/frame)
-- - readLong returns a long as hi, lo (Long.luau). readFloat returns the float's value as a number; a NaN's payload
--   doesn't survive Luau's number, as nothing the port does tells NaNs apart.
-- - readUTF reads Java's modified UTF-8 (an unsigned short length, then that many bytes) and errors
--   "UTFDataFormatException: ..." with Java's messages where Java's does. The string comes back as a Luau string, as
--   JavaString says (a lone surrogate is its 3-byte sequence, a pair is its code point). readUTF(input) is also the
--   static DataInputStream.readUTF(DataInput), for any object with readUnsignedShort and readFully.
-- - readLine isn't here: it is deprecated, and nothing the port runs calls it.
local ByteArrayInputStream = require("./ByteArrayInputStream")
local FilterInputStream = require("./FilterInputStream")
local InputStream = require("./InputStream")
local JavaString = require("./JavaString")
local Num = require("./Num")
local Objects = require("./Objects")

local DataInputStream = setmetatable({}, FilterInputStream)
DataInputStream.__index = DataInputStream

export type DataInputStream = any

local readu8, readu32, writeu16 = buffer.readu8, buffer.readu32, buffer.writeu16
local byteswap = bit32.byteswap

local scratch = buffer.create(8)

local bytesRead = ByteArrayInputStream.read

-- readFully of the first bytes of a buffer that has room for them. Most streams give them all at once.
local function fill(self: any, b: buffer, size: number)
	local count = self.in_:read(b, 0, size)
	if count ~= size then
		if count < 0 then
			error("EOFException", 0)
		end
		self:readFully(b, count, size - count)
	end
end

-- The buffer to read the next size bytes from, and where in it.
local function take(self: any, size: number): (buffer, number)
	local input = self.in_
	if input.read == bytesRead then
		local pos = input.pos
		if pos + size <= input.count then
			input.pos = pos + size
			return input.buf, pos
		end
	end
	local b = self.readBuffer
	fill(self, b, size)
	return b, 0
end

function DataInputStream.new(input: any): DataInputStream
	local self: any = setmetatable({}, DataInputStream)
	self.in_ = input
	-- readUTF's arrays: bytes, and chars as u16s (80 of each, as Java's start).
	self.bytearr = buffer.create(80)
	self.chararr = buffer.create(160)
	self.readBuffer = buffer.create(8)
	return self
end

-- Whether x is a DataInputStream, or an instance of a subclass of it.
function DataInputStream.instanceOf(x: any): boolean
	return InputStream.instanceOf(x, DataInputStream)
end

-- read(), read(b) and read(b, off, len) read straight from the wrapped stream.
function DataInputStream.read(self: DataInputStream, b: buffer?, off: number?, len: number?): number
	return self.in_:read(b, off, len)
end

-- Reads exactly len bytes into b from off (all of b without them), or errors EOFException at the end of the input.
function DataInputStream.readFully(self: DataInputStream, b: buffer, off: number?, len: number?)
	local from = off or 0
	local size = len or buffer.len(b)
	Objects.checkFromIndexSize(from, size, buffer.len(b))
	local input = self.in_
	local n = 0
	while n < size do
		local count = input:read(b, from + n, size - n)
		if count < 0 then
			error("EOFException", 0)
		end
		n += count
	end
end

-- Skips up to n bytes, through the wrapped stream's skip, until it skips none; returns how many it skipped.
function DataInputStream.skipBytes(self: DataInputStream, n: number): number
	local total = 0
	while total < n do
		local cur = self.in_:skip(n - total)
		if cur <= 0 then
			break
		end
		total += cur
	end
	return total
end

function DataInputStream.readBoolean(self: DataInputStream): boolean
	return self:readUnsignedByte() ~= 0
end

@native
function DataInputStream.readByte(self: DataInputStream): number
	return Num.int8(self:readUnsignedByte())
end

@native
function DataInputStream.readUnsignedByte(self: DataInputStream): number
	local ch = self.in_:read()
	if ch < 0 then
		error("EOFException", 0)
	end
	return ch
end

@native
function DataInputStream.readShort(self: DataInputStream): number
	return Num.int16(self:readUnsignedShort())
end

@native
function DataInputStream.readUnsignedShort(self: DataInputStream): number
	local b, at = take(self, 2)
	return readu8(b, at) * 256 + readu8(b, at + 1)
end

-- A char as its UTF-16 code unit, 0 to 65535.
function DataInputStream.readChar(self: DataInputStream): number
	return self:readUnsignedShort()
end

function DataInputStream.readInt(self: DataInputStream): number
	local b, at = take(self, 4)
	return Num.int32(byteswap(readu32(b, at)))
end

-- A long, as hi, lo.
function DataInputStream.readLong(self: DataInputStream): (number, number)
	local b = self.readBuffer
	fill(self, b, 8)
	return byteswap(readu32(b, 0)), byteswap(readu32(b, 4))
end

function DataInputStream.readFloat(self: DataInputStream): number
	local b, at = take(self, 4)
	buffer.writeu32(scratch, 0, byteswap(readu32(b, at)))
	return buffer.readf32(scratch, 0)
end

function DataInputStream.readDouble(self: DataInputStream): number
	local b = self.readBuffer
	fill(self, b, 8)
	buffer.writeu32(scratch, 0, byteswap(readu32(b, 4)))
	buffer.writeu32(scratch, 4, byteswap(readu32(b, 0)))
	return buffer.readf64(scratch, 0)
end

function DataInputStream.readLine(_self: DataInputStream): string
	error("Not yet ported: DataInputStream.readLine", 2)
end

local function malformed(at: number): never
	error(`UTFDataFormatException: malformed input around byte {at}`, 0)
end

local function partial(): never
	error("UTFDataFormatException: malformed input: partial character at end", 0)
end

-- A string in modified UTF-8 from input (a DataInputStream, or any DataInput).
function DataInputStream.readUTF(input: any): string
	local utflen = input:readUnsignedShort()
	local bytearr: buffer, chararr: buffer
	if DataInputStream.instanceOf(input) then
		if buffer.len(input.bytearr) < utflen then
			input.bytearr = buffer.create(utflen * 2)
			input.chararr = buffer.create(utflen * 4)
		end
		bytearr, chararr = input.bytearr, input.chararr
	else
		bytearr, chararr = buffer.create(utflen), buffer.create(utflen * 2)
	end
	input:readFully(bytearr, 0, utflen)

	local count = 0
	local chars = 0
	while count < utflen do
		local c = readu8(bytearr, count)
		local high = c // 16
		if high < 8 then
			-- 0xxxxxxx
			count += 1
			writeu16(chararr, 2 * chars, c)
		elseif high == 12 or high == 13 then
			-- 110x xxxx, 10xx xxxx
			count += 2
			if count > utflen then
				partial()
			end
			local char2 = readu8(bytearr, count - 1)
			if char2 // 64 ~= 2 then
				malformed(count)
			end
			writeu16(chararr, 2 * chars, (c % 32) * 64 + char2 % 64)
		elseif high == 14 then
			-- 1110 xxxx, 10xx xxxx, 10xx xxxx
			count += 3
			if count > utflen then
				partial()
			end
			local char2 = readu8(bytearr, count - 2)
			local char3 = readu8(bytearr, count - 1)
			if char2 // 64 ~= 2 or char3 // 64 ~= 2 then
				malformed(count - 1)
			end
			writeu16(chararr, 2 * chars, (c % 16) * 4096 + (char2 % 64) * 64 + char3 % 64)
		else
			-- 10xx xxxx, 1111 xxxx
			malformed(count)
		end
		chars += 1
	end
	return JavaString.fromChars(chararr, 0, chars)
end

return DataInputStream
