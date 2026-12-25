--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.ByteArrayOutputStream: an OutputStream into a buffer that grows (a byte[]; InputStream's header says how the
-- stream modules translate Java). Its protected fields buf and count are fields here too, which subclasses (Arc's
-- ReusableByteOutStream, Streams.OptimizedByteArrayOutputStream) read: buffer.len(buf) is Java's capacity, which
-- grows as Java's does, to twice what it was or to what is needed if that is more.
--
-- toString() (the bytes decoded as UTF-8) isn't here: nothing the port runs needs it.
local Objects = require("./Objects")
local OutputStream = require("./OutputStream")

local ByteArrayOutputStream = setmetatable({}, OutputStream)
ByteArrayOutputStream.__index = ByteArrayOutputStream

export type ByteArrayOutputStream = any

local DEFAULT_SIZE = 32

-- A stream with room for `size` bytes (32 by default) before it grows.
function ByteArrayOutputStream.new(size: number?): ByteArrayOutputStream
	local capacity = size or DEFAULT_SIZE
	if capacity < 0 then
		error(`IllegalArgumentException: Negative initial size: {capacity}`, 0)
	end
	local self: any = setmetatable({}, ByteArrayOutputStream)
	self.buf = buffer.create(capacity)
	self.count = 0
	return self
end

-- Grows buf to hold minCapacity bytes: to twice its length, or to minCapacity if that is more.
local function ensureCapacity(self: ByteArrayOutputStream, minCapacity: number)
	local oldCapacity = buffer.len(self.buf)
	local minGrowth = minCapacity - oldCapacity
	if minGrowth > 0 then
		local grown = buffer.create(oldCapacity + math.max(minGrowth, oldCapacity))
		buffer.copy(grown, 0, self.buf, 0, self.count)
		self.buf = grown
	end
end

-- Not Java's: makes room for `size` bytes more and returns where in buf they are to be written.
@native
function ByteArrayOutputStream.room(self: ByteArrayOutputStream, size: number): number
	local at = self.count
	if at + size > buffer.len(self.buf) then
		ensureCapacity(self, at + size)
	end
	self.count = at + size
	return at
end

-- write(b) of a number writes its low 8 bits; of a buffer, all of it; write(b, off, len) writes b[off, off + len).
@native
function ByteArrayOutputStream.write(self: ByteArrayOutputStream, b: number | buffer, off: number?, len: number?)
	if type(b) == "number" then
		local count = self.count
		if count >= buffer.len(self.buf) then
			ensureCapacity(self, count + 1)
		end
		buffer.writeu8(self.buf, count, b)
		self.count = count + 1
		return
	end
	if off == nil or len == nil then
		self:write(b, 0, buffer.len(b))
		return
	end
	Objects.checkFromIndexSize(off, len, buffer.len(b))
	ensureCapacity(self, self.count + len)
	buffer.copy(self.buf, self.count, b, off, len)
	self.count += len
end

-- Writes all of b: write(b, 0, b.length).
function ByteArrayOutputStream.writeBytes(self: ByteArrayOutputStream, b: buffer)
	self:write(b, 0, buffer.len(b))
end

-- Writes what this holds to another stream.
function ByteArrayOutputStream.writeTo(self: ByteArrayOutputStream, out: any)
	out:write(self.buf, 0, self.count)
end

-- Empties the stream, keeping its buffer.
function ByteArrayOutputStream.reset(self: ByteArrayOutputStream)
	self.count = 0
end

-- A copy of the bytes written.
function ByteArrayOutputStream.toByteArray(self: ByteArrayOutputStream): buffer
	local result = buffer.create(self.count)
	buffer.copy(result, 0, self.buf, 0, self.count)
	return result
end

function ByteArrayOutputStream.size(self: ByteArrayOutputStream): number
	return self.count
end

function ByteArrayOutputStream.close(_self: ByteArrayOutputStream) end

return ByteArrayOutputStream
