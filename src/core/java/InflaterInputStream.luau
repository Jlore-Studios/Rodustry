--!strict
-- Rodustry: original file (GPL-3.0).
-- java.util.zip.InflaterInputStream, as Mindustry uses it (new InflaterInputStream(in), a zlib stream): the bytes a
-- zlib stream inflates to, on top of Zlib.inflate. InputStream's header says how the stream modules translate Java.
--
-- Zlib inflates a whole stream at once, so the first read takes everything the wrapped stream has left and inflates
-- it; later reads hand out what it inflated to. What a reader sees is what Java's gives, read for read in total, but:
-- - A stream that ends early gives the bytes before that, then errors "EOFException: Unexpected end of ZLIB input
--   stream", as Java's does. A corrupt one errors "ZipException: <zlib's message>" at the read that reaches the bad
--   bytes, as Java's does. A stream that asks for a preset dictionary reads as empty, as Java's does.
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

-- Zlib's errors that mean the input ended before the stream did.
local TRUNCATED = {
	["unexpected end of stream"] = true,
	["missing checksum"] = true,
}

function InflaterInputStream.new(input: any): InflaterInputStream
	local self: any = setmetatable({}, InflaterInputStream)
	self.in_ = input
	self.closed = false
	-- What the stream inflated to, once read, and the position in it.
	self.inflated = nil
	-- What's wrong with the stream after that, or nil.
	self.problem = nil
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
	local result, problem = Zlib.inflatePrefix(self.in_:readAllBytes())
	self.inflated = result
	if problem ~= "preset dictionaries are not supported" then
		self.problem = problem
	end
	return result
end

-- How many of the next `wanted` bytes there are, at least one; or 0 at the end. Errors where Java's inflater does.
local function ready(self: InflaterInputStream, wanted: number): number
	local left = buffer.len(inflate(self)) - self.pos
	local problem = self.problem
	if problem == nil or left > wanted then
		return math.min(left, wanted)
	elseif TRUNCATED[problem] then
		if left == 0 then
			error("EOFException: Unexpected end of ZLIB input stream", 0)
		end
		return math.min(left, wanted)
	end
	-- The inflater goes on to the bad bytes in the call that gives the last good ones, which are lost; but it looks at how
	-- far back a match is only once there's room for it.
	if left == wanted and problem == "invalid distance too far back" then
		return wanted
	end
	error(`ZipException: {problem}`, 0)
end

-- read(): the next inflated byte, or -1 at the end. read(b, off, len): up to len inflated bytes into b from off, the
-- number read, 0 when len is 0, or -1 at the end.
@native
function InflaterInputStream.read(self: InflaterInputStream, b: buffer?, off: number?, len: number?): number
	-- What is asked for is there, with more after it: whatever may be wrong with the stream comes later (ready). A map's
	-- save is read a few bytes at a time.
	local inflated, pos = self.inflated, self.pos
	if inflated ~= nil and not self.closed then
		local left = buffer.len(inflated) - pos
		if b == nil then
			if left > 1 then
				self.pos = pos + 1
				return buffer.readu8(inflated, pos)
			end
		elseif off ~= nil and len ~= nil and off >= 0 and len > 0 and left > len and off + len <= buffer.len(b) then
			buffer.copy(b, off, inflated, pos, len)
			self.pos = pos + len
			return len
		end
	end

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
	local n = ready(self, len)
	if n == 0 then
		return -1
	end
	buffer.copy(b, off, self.inflated, self.pos, n)
	self.pos += n
	return n
end

-- 0 once every inflated byte is read, else 1. (Java's reachEOF is that state: it inflates as it goes, and this whole
-- stream at the first read.)
function InflaterInputStream.available(self: InflaterInputStream): number
	ensureOpen(self)
	local inflated = self.inflated
	if inflated ~= nil and self.pos >= buffer.len(inflated) then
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
	-- Java's skip reads until it has them all
	local skipped = ready(self, max)
	if skipped < max and TRUNCATED[self.problem] then
		self.pos += skipped
		ready(self, max)
	end
	self.pos += skipped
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
