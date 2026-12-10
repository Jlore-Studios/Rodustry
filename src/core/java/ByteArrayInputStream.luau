--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.ByteArrayInputStream: an InputStream over a buffer (a byte[]; InputStream's header says how the stream
-- modules translate Java). Its protected fields buf, pos and count are fields here too, which subclasses (Arc's
-- ReusableByteInStream) set; the field mark is markField, beside the method mark().
local InputStream = require("./InputStream")
local Objects = require("./Objects")

local ByteArrayInputStream = setmetatable({}, InputStream)
ByteArrayInputStream.__index = ByteArrayInputStream

export type ByteArrayInputStream = any

-- new(buf) reads all of buf; new(buf, offset, length) reads from offset, up to length bytes. Neither copies buf.
function ByteArrayInputStream.new(buf: buffer, offset: number?, length: number?): ByteArrayInputStream
	local self: any = setmetatable({}, ByteArrayInputStream)
	self.buf = buf
	if offset == nil or length == nil then
		self.pos = 0
		self.count = buffer.len(buf)
		self.markField = 0
	else
		self.pos = offset
		self.count = math.min(offset + length, buffer.len(buf))
		self.markField = offset
	end
	return self
end

-- read(): the next byte, 0 to 255, or -1 at the end. read(b, off, len): up to len bytes into b from off, the number
-- read, 0 when len is 0, or -1 at the end.
function ByteArrayInputStream.read(self: ByteArrayInputStream, b: buffer?, off: number?, len: number?): number
	if b == nil then
		if self.pos < self.count then
			local c = buffer.readu8(self.buf, self.pos)
			self.pos += 1
			return c
		end
		return -1
	end
	if off == nil or len == nil then
		return self:read(b, 0, buffer.len(b))
	end
	Objects.checkFromIndexSize(off, len, buffer.len(b))
	if self.pos >= self.count then
		return -1
	end
	local avail = self.count - self.pos
	if len > avail then
		len = avail
	end
	if len <= 0 then
		return 0
	end
	buffer.copy(b, off, self.buf, self.pos, len)
	self.pos += len
	return len
end

-- The rest of the bytes, copied, which leaves none.
function ByteArrayInputStream.readAllBytes(self: ByteArrayInputStream): buffer
	local size = math.max(0, self.count - self.pos)
	local result = buffer.create(size)
	buffer.copy(result, 0, self.buf, self.pos, size)
	self.pos = self.count
	return result
end

-- Skips n bytes, or as many as are left, and returns how many it skipped; none for a negative n.
function ByteArrayInputStream.skip(self: ByteArrayInputStream, n: number): number
	local k = self.count - self.pos
	if n < k then
		k = if n < 0 then 0 else n
	end
	self.pos += k
	return k
end

function ByteArrayInputStream.available(self: ByteArrayInputStream): number
	return self.count - self.pos
end

function ByteArrayInputStream.markSupported(_self: ByteArrayInputStream): boolean
	return true
end

function ByteArrayInputStream.mark(self: ByteArrayInputStream, _readAheadLimit: number)
	self.markField = self.pos
end

function ByteArrayInputStream.reset(self: ByteArrayInputStream)
	self.pos = self.markField
end

function ByteArrayInputStream.close(_self: ByteArrayInputStream) end

return ByteArrayInputStream
