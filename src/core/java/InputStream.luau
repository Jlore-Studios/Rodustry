--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io.InputStream: the base of the port's byte input streams (ByteArrayInputStream, FilterInputStream and theirs),
-- with Java's default methods, so a subclass that defines only what Java's defines behaves as Java's does.
--
-- How the port writes Java's streams (every stream module in src/core/java follows this):
-- - A byte[] is a Luau buffer: Java's b.length is buffer.len(b), and b[i] is buffer.readi8(b, i) (or readu8 for
--   b[i] & 0xff). Offsets and lengths are Java's, from 0.
-- - Overloads by arity are one method with optional arguments: read() is read(), read(b) is read(b) and
--   read(b, off, len) is read(b, off, len). OutputStream's write(int) and write(byte[]) are one method that tells a
--   number from a buffer. A subclass overrides the one method and hands the forms Java doesn't override to its parent.
-- - Counts Java holds in a long (skip's) are numbers: no stream comes near 2^53 bytes.
-- - An exception is an error whose message is Java's exception and its message ("EOFException",
--   "IndexOutOfBoundsException: Range [0, 0 + 9) out of bounds for length 8"), raised at level 0 so the message is
--   only that. Java's IOException needs no catching here: Luau's errors aren't checked.
-- - A class is its instances' metatable, and a subclass's metatable is its parent class (CLAUDE.md, rule 3). Java's
--   protected field `in` is `in_`, since `in` is a Luau keyword.
local Objects = require("./Objects")

local InputStream = {}
InputStream.__index = InputStream

export type InputStream = any

local SKIP_BUFFER_SIZE = 2048
local READ_CHUNK = 8192

-- Whether x is an instance of class (InputStream by default) or of a subclass of it: Java's instanceof.
function InputStream.instanceOf(x: any, class: any?): boolean
	if type(x) ~= "table" then
		return false
	end
	local wanted = class or InputStream
	local mt = getmetatable(x)
	while mt ~= nil do
		if rawequal(mt, wanted) then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- read() is abstract: a subclass defines it. read(b) reads into all of b and read(b, off, len) into b[off, off + len)
-- by calls to read(), as Java's do: the number of bytes read, at least 1 unless len is 0, or -1 at the end.
function InputStream.read(self: InputStream, b: buffer?, off: number?, len: number?): number
	if b == nil then
		error("AbstractMethodError: InputStream.read()", 0)
	end
	if off == nil or len == nil then
		return self:read(b, 0, buffer.len(b))
	end
	Objects.checkFromIndexSize(off, len, buffer.len(b))
	if len == 0 then
		return 0
	end
	local c = self:read()
	if c == -1 then
		return -1
	end
	buffer.writeu8(b, off, c)
	local i = 1
	while i < len do
		c = self:read()
		if c == -1 then
			break
		end
		buffer.writeu8(b, off + i, c)
		i += 1
	end
	return i
end

-- Skips up to n bytes by reading them (in chunks of 2048) and returns how many it skipped.
function InputStream.skip(self: InputStream, n: number): number
	if n <= 0 then
		return 0
	end
	local remaining = n
	local size = math.min(SKIP_BUFFER_SIZE, remaining)
	local skipBuffer = buffer.create(size)
	while remaining > 0 do
		local nr = self:read(skipBuffer, 0, math.min(size, remaining))
		if nr < 0 then
			break
		end
		remaining -= nr
	end
	return n - remaining
end

-- Every byte left, read until the end, in a new buffer.
function InputStream.readAllBytes(self: InputStream): buffer
	local data = buffer.create(READ_CHUNK)
	local size = 0
	while true do
		if size == buffer.len(data) then
			local grown = buffer.create(2 * size)
			buffer.copy(grown, 0, data, 0, size)
			data = grown
		end
		local n = self:read(data, size, buffer.len(data) - size)
		if n < 0 then
			break
		end
		size += n
	end
	local result = buffer.create(size)
	buffer.copy(result, 0, data, 0, size)
	return result
end

-- An estimate of the bytes that can be read without blocking: 0 here.
function InputStream.available(_self: InputStream): number
	return 0
end

function InputStream.close(_self: InputStream) end

function InputStream.mark(_self: InputStream, _readlimit: number) end

function InputStream.reset(_self: InputStream)
	error("IOException: mark/reset not supported", 0)
end

function InputStream.markSupported(_self: InputStream): boolean
	return false
end

return InputStream
