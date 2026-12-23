--!strict
-- Rodustry: original file (GPL-3.0).
-- java.nio.ByteBuffer, as much of it as the port needs: bytes, and big-endian shorts and ints, written and read from a
-- position that moves past them.
--
-- - allocate(capacity) is Java's, and wrap(bytes) shares the buffer it is given.
-- - put(b) takes a byte, or a buffer for Java's put(byte[]). get() returns a byte, signed as Java's is, and get(into)
--   fills a buffer.
-- - A put or a get that doesn't fit moves nothing and errors "BufferOverflowException" or "BufferUnderflowException".
-- - The limit is always the capacity: there is no flip, and no byte order but Java's own.
local ByteBuffer = {}
ByteBuffer.__index = ByteBuffer

local byteswap = bit32.byteswap

export type ByteBuffer = typeof(setmetatable({} :: { bytes: buffer, at: number }, ByteBuffer))

function ByteBuffer.wrap(bytes: buffer): ByteBuffer
	return setmetatable({ bytes = bytes, at = 0 }, ByteBuffer)
end

function ByteBuffer.allocate(capacity: number): ByteBuffer
	return ByteBuffer.wrap(buffer.create(capacity))
end

-- The bytes it holds, all of them: Java's array().
function ByteBuffer.array(self: ByteBuffer): buffer
	return self.bytes
end

function ByteBuffer.position(self: ByteBuffer): number
	return self.at
end

function ByteBuffer.remaining(self: ByteBuffer): number
	return buffer.len(self.bytes) - self.at
end

-- Where the next `count` bytes start, once the position is past them.
local function take(self: ByteBuffer, count: number, exception: string): number
	local from = self.at
	if count > buffer.len(self.bytes) - from then
		error(exception, 0)
	end
	self.at = from + count
	return from
end

function ByteBuffer.put(self: ByteBuffer, b: number | buffer)
	if type(b) == "number" then
		buffer.writeu8(self.bytes, take(self, 1, "BufferOverflowException"), b % 256)
	else
		buffer.copy(self.bytes, take(self, buffer.len(b), "BufferOverflowException"), b)
	end
end

function ByteBuffer.get(self: ByteBuffer, into: buffer?): number
	if into == nil then
		return buffer.readi8(self.bytes, take(self, 1, "BufferUnderflowException"))
	end
	local count = buffer.len(into)
	buffer.copy(into, 0, self.bytes, take(self, count, "BufferUnderflowException"), count)
	return count
end

function ByteBuffer.putShort(self: ByteBuffer, value: number)
	local from = take(self, 2, "BufferOverflowException")
	buffer.writeu16(self.bytes, from, byteswap(value % 65536) // 65536)
end

function ByteBuffer.getShort(self: ByteBuffer): number
	local from = take(self, 2, "BufferUnderflowException")
	return buffer.readi8(self.bytes, from) * 256 + buffer.readu8(self.bytes, from + 1)
end

function ByteBuffer.putInt(self: ByteBuffer, value: number)
	local from = take(self, 4, "BufferOverflowException")
	buffer.writeu32(self.bytes, from, byteswap(value % 4294967296))
end

function ByteBuffer.getInt(self: ByteBuffer): number
	local from = take(self, 4, "BufferUnderflowException")
	return buffer.readi8(self.bytes, from) * 16777216 + byteswap(buffer.readu32(self.bytes, from)) % 16777216
end

return ByteBuffer
