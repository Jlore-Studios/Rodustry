--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/io/Reads.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: b's and str's forms are one method each; errors aren't wrapped.
--
-- A wrapper for DataInput with more concise method names and no IOExceptions.
--
-- The translation:
-- - input is any DataInput: a DataInputStream (src/core/java), or an object with its methods.
-- - b(), b(int length), b(byte[] array) and b(byte[] array, offset, length) are one method, b(x?, offset?, length?):
--   nothing reads a byte, a number allocates a buffer of that many bytes and fills it, and a buffer (a byte[], as
--   src/core/java/InputStream.luau's header says) is filled, all of it or length bytes from offset. Each form that
--   reads an array returns it.
-- - str() and str(maxLen) are one method, str(maxLen?): without maxLen it is the input's readUTF, with it Arc's own
--   decoder, which errors "RuntimeException: String too long: <maxLen>" when maxLen is above 0 and the string is
--   longer. Strings come back as Luau strings, as src/core/java/JavaString.luau says.
-- - l returns a long as hi, lo (Long.luau). f returns a float's value and d a double's.
-- - Java catches each IOException and throws a RuntimeException around it. Luau's errors aren't checked, so the
--   input's error passes through as it is ("EOFException", "UTFDataFormatException: ..."), without the wrapper.
-- - checkEOF reads a byte when input is an InputStream (InputStream.instanceOf). close() closes input if it has a
--   close method, Java's `instanceof Closeable`.
local InputStream = require("../../../java/InputStream")
local JavaString = require("../../../java/JavaString")

local Reads = {}
Reads.__index = Reads

export type Reads = typeof(setmetatable(
	{} :: {
		input: any,
		bytearr: buffer?,
		chararr: buffer?,
	},
	Reads
))

local readu8, writeu16 = buffer.readu8, buffer.writeu16

function Reads.new(input: any): Reads
	return setmetatable({ input = input, bytearr = nil, chararr = nil }, Reads)
end

-- Deprecated: use the constructor instead.
function Reads.get(input: any): Reads
	return Reads.new(input)
end

-- The next byte, or -1 at the end or when input isn't an InputStream.
function Reads.checkEOF(self: Reads): number
	if InputStream.instanceOf(self.input) then
		return self.input:read()
	end
	return -1
end

-- Reads a long, as hi, lo.
function Reads.l(self: Reads): (number, number)
	return self.input:readLong()
end

-- Reads an int.
function Reads.i(self: Reads): number
	return self.input:readInt()
end

-- Reads a short.
function Reads.s(self: Reads): number
	return self.input:readShort()
end

-- Reads an unsigned short.
function Reads.us(self: Reads): number
	return self.input:readUnsignedShort()
end

-- b() reads a byte. b(length) allocates a buffer of length bytes and reads into it; b(array) reads into all of a
-- buffer and b(array, offset, length) into length bytes of it from offset. The array forms return the buffer.
function Reads.b(self: Reads, array: (number | buffer)?, offset: number?, length: number?): any
	if array == nil then
		return self.input:readByte()
	end
	if type(array) == "number" then
		if array < 0 then
			error(`NegativeArraySizeException: {array}`, 0)
		end
		local allocated = buffer.create(array)
		self.input:readFully(allocated)
		return allocated
	end
	if offset == nil or length == nil then
		self.input:readFully(array)
	else
		self.input:readFully(array, offset, length)
	end
	return array
end

-- Reads an unsigned byte.
function Reads.ub(self: Reads): number
	return self.input:readUnsignedByte()
end

-- Reads a boolean.
function Reads.bool(self: Reads): boolean
	return self.input:readBoolean()
end

-- Reads a float.
function Reads.f(self: Reads): number
	return self.input:readFloat()
end

-- Reads a double.
function Reads.d(self: Reads): number
	return self.input:readDouble()
end

-- Skips bytes.
function Reads.skip(self: Reads, amount: number)
	self.input:skipBytes(amount)
end

local function malformed(at: number): never
	error(`UTFDataFormatException: malformed input around byte {at}`, 0)
end

local function partial(): never
	error("UTFDataFormatException: malformed input: partial character at end", 0)
end

-- Reads a string (UTF), with an optional max length.
function Reads.str(self: Reads, maxLen: number?): string
	if maxLen == nil then
		return self.input:readUTF()
	end
	local input = self.input

	local utflen = input:readUnsignedShort()
	if maxLen > 0 and utflen > maxLen then
		error(`RuntimeException: String too long: {maxLen}`, 0)
	end

	local bytearr: buffer, chararr: buffer
	local held, heldChars = self.bytearr, self.chararr
	if held == nil or heldChars == nil or buffer.len(held) < utflen then
		bytearr = buffer.create(utflen * 2)
		chararr = buffer.create(utflen * 4)
		self.bytearr = bytearr
		self.chararr = chararr
	else
		bytearr, chararr = held, heldChars
	end

	local count = 0
	local chararrCount = 0
	input:readFully(bytearr, 0, utflen)

	while count < utflen do
		local c = readu8(bytearr, count)
		if c > 127 then
			break
		end
		count += 1
		writeu16(chararr, 2 * chararrCount, c)
		chararrCount += 1
	end

	while count < utflen do
		local c = readu8(bytearr, count)
		local kind = c // 16
		if kind <= 7 then
			count += 1
			writeu16(chararr, 2 * chararrCount, c)
			chararrCount += 1
		elseif kind == 12 or kind == 13 then
			count += 2
			if count > utflen then
				partial()
			end
			local char2 = readu8(bytearr, count - 1)
			if bit32.band(char2, 192) ~= 128 then
				malformed(count)
			end
			writeu16(chararr, 2 * chararrCount, bit32.bor(bit32.lshift(bit32.band(c, 31), 6), bit32.band(char2, 63)))
			chararrCount += 1
		elseif kind == 14 then
			count += 3
			if count > utflen then
				partial()
			end
			local char2 = readu8(bytearr, count - 2)
			local char3 = readu8(bytearr, count - 1)
			if bit32.band(char2, 192) ~= 128 or bit32.band(char3, 192) ~= 128 then
				malformed(count - 1)
			end
			writeu16(
				chararr,
				2 * chararrCount,
				bit32.bor(
					bit32.lshift(bit32.band(c, 15), 12),
					bit32.lshift(bit32.band(char2, 63), 6),
					bit32.band(char3, 63)
				)
			)
			chararrCount += 1
		else
			malformed(count)
		end
	end

	return JavaString.fromChars(chararr, 0, chararrCount)
end

function Reads.close(self: Reads)
	local input = self.input
	if type(input) == "table" and type(input.close) == "function" then
		input:close()
	end
end

return Reads
