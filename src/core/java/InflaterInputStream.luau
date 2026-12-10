--!strict
-- Rodustry: original file (GPL-3.0).
-- java.util.zip.InflaterInputStream, as Mindustry uses it (new InflaterInputStream(in), a zlib stream): the bytes a
-- zlib stream inflates to, on top of Zlib.inflate. InputStream's header says how the stream modules translate Java.
--
-- Zlib inflates a whole stream at once, so the first read takes everything the wrapped stream has left and inflates
-- it; later reads hand out what it inflated to. What a reader sees is what Java's gives, read for read in total, but:
-- - A stream that ends early errors "EOFException: Unexpected end of ZLIB input stream", as Java's does, and a
--   corrupt one "ZipException: <Zlib's message>", on the first read rather than when the reader reaches the bad bytes.
--   A stream that asks for a preset dictionary reads as empty, as Java's does.
-- - Java's reads past the end of the zlib stream stay unread in the stream it wraps; here they are read and dropped.
-- - available() is 1 until every inflated byte is read, then 0, as Java's is when its reads fill the buffers given.
-- The constructors that take an Inflater or a buffer size aren't here: Mindustry doesn't call them.
local FilterInputStream = require("./FilterInputStream")
local Objects = require("./Objects")
local Zlib = require("./Zlib")

local InflaterInputStream = setmetatable({}, FilterInputStream)
InflaterInputStream.__index = InflaterInputStream

export type InflaterInputStream = any

local INT_MAX = 2147483647
local EMPTY = buffer.create(0)

-- Zlib's errors that mean the input ended before the stream did.
local TRUNCATED = {
	["stream too short"] = true,
	["unexpected end of stream"] = true,
	["missing checksum"] = true,
}

function InflaterInputStream.new(input: any): InflaterInputStream
	local self: any = setmetatable({}, InflaterInputStream)
	self.in_ = input
	self.closed = false
	self.reachEOF = false
	-- What the stream inflated to, once read, and the position in it.
	self.inflated = nil
	self.pos = 0
	self.singleByteBuf = buffer.create(1)
	return self
end

local function ensureOpen(self: InflaterInputStream)
	if self.closed then
		error("IOException: Stream closed", 0)
	end
end

local function inflate(self: InflaterInputStream): buffer
	local inflated = self.inflated
	if inflated ~= nil then
		return inflated
	end
	local data = self.in_:readAllBytes()
	local ok, result = pcall(Zlib.inflate, data)
	if not ok then
		local message = string.match(tostring(result), "zlib: (.*)$") or tostring(result)
		if TRUNCATED[message] then
			error("EOFException: Unexpected end of ZLIB input stream", 0)
		elseif message == "preset dictionaries are not supported" then
			result = EMPTY
		else
			error(`ZipException: {message}`, 0)
		end
	end
	self.inflated = result
	return result
end

-- read(): the next inflated byte, or -1 at the end. read(b, off, len): up to len inflated bytes into b from off, the
-- number read, 0 when len is 0, or -1 at the end.
function InflaterInputStream.read(self: InflaterInputStream, b: buffer?, off: number?, len: number?): number
	if b == nil then
		ensureOpen(self)
		local single = self.singleByteBuf
		return if self:read(single, 0, 1) == -1 then -1 else buffer.readu8(single, 0)
	end
	if off == nil or len == nil then
		return self:read(b, 0, buffer.len(b))
	end
	ensureOpen(self)
	Objects.checkFromIndexSize(off, len, buffer.len(b))
	if len == 0 then
		return 0
	end
	local inflated = inflate(self)
	local left = buffer.len(inflated) - self.pos
	if left <= 0 then
		self.reachEOF = true
		return -1
	end
	local n = math.min(len, left)
	buffer.copy(b, off, inflated, self.pos, n)
	self.pos += n
	return n
end

-- 0 once every inflated byte is read, else 1.
function InflaterInputStream.available(self: InflaterInputStream): number
	ensureOpen(self)
	if self.reachEOF then
		return 0
	end
	local inflated = self.inflated
	if inflated ~= nil and self.pos >= buffer.len(inflated) then
		self.reachEOF = true
		return 0
	end
	return 1
end

-- Skips up to n inflated bytes and returns how many it skipped.
function InflaterInputStream.skip(self: InflaterInputStream, n: number): number
	if n < 0 then
		error("IllegalArgumentException: negative skip length", 0)
	end
	ensureOpen(self)
	local max = math.min(n, INT_MAX)
	if max == 0 then
		return 0
	end
	local inflated = inflate(self)
	local skipped = math.max(0, math.min(max, buffer.len(inflated) - self.pos))
	self.pos += skipped
	if skipped < max then
		self.reachEOF = true
	end
	return skipped
end

function InflaterInputStream.close(self: InflaterInputStream)
	if not self.closed then
		self.in_:close()
		self.closed = true
	end
end

function InflaterInputStream.markSupported(_self: InflaterInputStream): boolean
	return false
end

function InflaterInputStream.mark(_self: InflaterInputStream, _readlimit: number) end

function InflaterInputStream.reset(_self: InflaterInputStream)
	error("IOException: mark/reset not supported", 0)
end

return InflaterInputStream
