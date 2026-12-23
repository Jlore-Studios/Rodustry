--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/io/Streams.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: streams are java/'s; the ByteBuffer copies are left out.
--
-- Provides utility methods to copy streams.
--
-- The translation:
-- - Streams are the port's (src/core/java/InputStream.luau's header says how they translate Java), and a byte[] is a
--   buffer. copy(input, output), copy(input, output, bufferSize) and copy(input, output, buffer) are one method that
--   tells a number from a buffer; copyBytes(input, estimatedSize?) and copyString's estimatedSize are optional.
-- - copyProgress's totalLength, a long, is a number; progress is a function (Arc's Floatc).
-- - sha256 is SHA-256 (FIPS 180-4) in Luau, as Java's MessageDigest gives it.
-- - OptimizedByteArrayOutputStream is Streams.OptimizedByteArrayOutputStream, a subclass of ByteArrayOutputStream.
-- Left out: the copies into a java.nio.ByteBuffer, which nothing upstream calls and the port has none of. They error.
local ByteArrayOutputStream = require("../../../java/ByteArrayOutputStream")
local InputStreamReader = require("../../../java/InputStreamReader")
local Num = require("../../../java/Num")
local OutputStream = require("../../../java/OutputStream")

local Streams = {}

Streams.defaultBufferSize = 8192
Streams.emptyBytes = buffer.create(0)

-- A ByteArrayOutputStream which avoids copying of the byte array if possible.
local OptimizedByteArrayOutputStream = setmetatable({}, ByteArrayOutputStream)
OptimizedByteArrayOutputStream.__index = OptimizedByteArrayOutputStream
Streams.OptimizedByteArrayOutputStream = OptimizedByteArrayOutputStream

function OptimizedByteArrayOutputStream.new(initialSize: number): any
	local self: any = ByteArrayOutputStream.new(initialSize)
	return setmetatable(self, OptimizedByteArrayOutputStream)
end

-- The bytes written: the stream's own buffer when they fill it, else a copy.
function OptimizedByteArrayOutputStream.toByteArray(self: any): buffer
	if self.count == buffer.len(self.buf) then
		return self.buf
	end
	return ByteArrayOutputStream.toByteArray(self)
end

function OptimizedByteArrayOutputStream.getBuffer(self: any): buffer
	return self.buf
end

local function notPorted(what: string): never
	error(`Not yet ported: Streams.{what}`, 3)
end

-- Copy the data from an InputStream to an OutputStream, using a temporary buffer: `bufferOrSize` itself when it is a
-- buffer, a new one of that many bytes when it is a number, else one of defaultBufferSize. The stream is not closed.
function Streams.copy(input: any, output: any, bufferOrSize: (number | buffer)?)
	if not OutputStream.instanceOf(output) then
		notPorted("copy into a ByteBuffer")
	end
	local buf: buffer
	if bufferOrSize == nil then
		buf = buffer.create(Streams.defaultBufferSize)
	elseif type(bufferOrSize) == "number" then
		buf = buffer.create(bufferOrSize)
	else
		buf = bufferOrSize
	end
	while true do
		local bytesRead = input:read(buf)
		if bytesRead == -1 then
			break
		end
		output:write(buf, 0, bytesRead)
	end
end

-- Copy the data from an InputStream to an OutputStream, using a buffer of bufferSize bytes. The stream is not closed.
-- Provides progress as a 0-1 value through the specified listener, totalLength being the total byte length of the
-- input.
function Streams.copyProgress(
	input: any,
	output: any,
	totalLength: number,
	bufferSize: number,
	progress: (number) -> ()
)
	local buf = buffer.create(bufferSize)
	local totalRead = 0
	while true do
		local bytesRead = input:read(buf)
		if bytesRead == -1 then
			break
		end
		totalRead += bytesRead
		progress(Num.f32(Num.f32(totalRead) / Num.f32(totalLength)))
		output:write(buf, 0, bytesRead)
	end
end

-- Copy the data from an InputStream to a byte array. The stream is not closed. estimatedSize (the input's available()
-- by default) sizes the output's buffer, which is returned uncopied when the estimate was exact.
function Streams.copyBytes(input: any, estimatedSize: number?): buffer
	local size = if estimatedSize == nil then input:available() else estimatedSize
	local baos = OptimizedByteArrayOutputStream.new(math.max(0, size))
	Streams.copy(input, baos)
	return baos:toByteArray()
end

-- Copy the data from an InputStream to a string using the specified charset, UTF-8 by default.
function Streams.copyString(input: any, _estimatedSize: number?, charset: string?): string
	return InputStreamReader.new(input, charset):readAll()
end

-- Close and ignore all errors.
function Streams.close(c: any)
	if c ~= nil then
		pcall(function()
			c:close()
		end)
	end
end

-- SHA-256's round constants: the first 32 bits of the fractional parts of the cube roots of the first 64 primes.
local K = {
	0x428a2f98,
	0x71374491,
	0xb5c0fbcf,
	0xe9b5dba5,
	0x3956c25b,
	0x59f111f1,
	0x923f82a4,
	0xab1c5ed5,
	0xd807aa98,
	0x12835b01,
	0x243185be,
	0x550c7dc3,
	0x72be5d74,
	0x80deb1fe,
	0x9bdc06a7,
	0xc19bf174,
	0xe49b69c1,
	0xefbe4786,
	0x0fc19dc6,
	0x240ca1cc,
	0x2de92c6f,
	0x4a7484aa,
	0x5cb0a9dc,
	0x76f988da,
	0x983e5152,
	0xa831c66d,
	0xb00327c8,
	0xbf597fc7,
	0xc6e00bf3,
	0xd5a79147,
	0x06ca6351,
	0x14292967,
	0x27b70a85,
	0x2e1b2138,
	0x4d2c6dfc,
	0x53380d13,
	0x650a7354,
	0x766a0abb,
	0x81c2c92e,
	0x92722c85,
	0xa2bfe8a1,
	0xa81a664b,
	0xc24b8b70,
	0xc76c51a3,
	0xd192e819,
	0xd6990624,
	0xf40e3585,
	0x106aa070,
	0x19a4c116,
	0x1e376c08,
	0x2748774c,
	0x34b0bcb5,
	0x391c0cb3,
	0x4ed8aa4a,
	0x5b9cca4f,
	0x682e6ff3,
	0x748f82ee,
	0x78a5636f,
	0x84c87814,
	0x8cc70208,
	0x90befffa,
	0xa4506ceb,
	0xbef9a3f7,
	0xc67178f2,
}

-- The initial hash: the first 32 bits of the fractional parts of the square roots of the first 8 primes.
local H = { 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 }

local TWO32 = 4294967296

-- The SHA-256 hash of a byte array: 32 bytes.
function Streams.sha256(bytes: buffer): buffer
	local band, bxor, bnot, rrotate, rshift, byteswap =
		bit32.band, bit32.bxor, bit32.bnot, bit32.rrotate, bit32.rshift, bit32.byteswap
	local n = buffer.len(bytes)
	-- The message, a 1 bit, 0s, and its length in bits as 64 bits, big-endian, to a multiple of 64 bytes.
	local total = ((n + 8) // 64 + 1) * 64
	local msg = buffer.create(total)
	buffer.copy(msg, 0, bytes, 0, n)
	buffer.writeu8(msg, n, 0x80)
	local bits = n * 8
	buffer.writeu32(msg, total - 8, byteswap(bits // TWO32))
	buffer.writeu32(msg, total - 4, byteswap(bits % TWO32))

	local h0, h1, h2, h3, h4, h5, h6, h7 = H[1], H[2], H[3], H[4], H[5], H[6], H[7], H[8]
	local w = table.create(64, 0)
	for chunk = 0, total - 1, 64 do
		for i = 1, 16 do
			w[i] = byteswap(buffer.readu32(msg, chunk + 4 * (i - 1)))
		end
		for i = 17, 64 do
			local w15, w2 = w[i - 15], w[i - 2]
			local s0 = bxor(rrotate(w15, 7), rrotate(w15, 18), rshift(w15, 3))
			local s1 = bxor(rrotate(w2, 17), rrotate(w2, 19), rshift(w2, 10))
			w[i] = (w[i - 16] + s0 + w[i - 7] + s1) % TWO32
		end
		local a, b, c, d, e, f, g, h = h0, h1, h2, h3, h4, h5, h6, h7
		for i = 1, 64 do
			local s1 = bxor(rrotate(e, 6), rrotate(e, 11), rrotate(e, 25))
			local ch = bxor(band(e, f), band(bnot(e), g))
			local temp1 = h + s1 + ch + K[i] + w[i]
			local s0 = bxor(rrotate(a, 2), rrotate(a, 13), rrotate(a, 22))
			local maj = bxor(band(a, b), band(a, c), band(b, c))
			h = g
			g = f
			f = e
			e = (d + temp1) % TWO32
			d = c
			c = b
			b = a
			a = (temp1 + s0 + maj) % TWO32
		end
		h0 = (h0 + a) % TWO32
		h1 = (h1 + b) % TWO32
		h2 = (h2 + c) % TWO32
		h3 = (h3 + d) % TWO32
		h4 = (h4 + e) % TWO32
		h5 = (h5 + f) % TWO32
		h6 = (h6 + g) % TWO32
		h7 = (h7 + h) % TWO32
	end

	local digest = buffer.create(32)
	for i, v in { h0, h1, h2, h3, h4, h5, h6, h7 } do
		buffer.writeu32(digest, 4 * (i - 1), byteswap(v))
	end
	return digest
end

return Streams
