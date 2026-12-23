--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- zlib streams (RFC 1950) around deflate (RFC 1951), as java.util.zip's Inflater and Deflater read and write them:
-- Mindustry's maps, saves and schematics are zlib streams. Zlib.inflate reads any valid stream (stored, fixed and
-- dynamic Huffman blocks) and checks its Adler-32. Zlib.deflate writes a valid one: LZ77 matches with hash chains,
-- coded with the fixed Huffman codes, or stored blocks at level 0 or when the codes wouldn't shrink the data. Java's Inflater reads what it writes, though the
-- bytes differ from what Java's Deflater would write (nothing compares compressed bytes).

local Zlib = {}

local band, bor, lshift, rshift = bit32.band, bit32.bor, bit32.lshift, bit32.rshift

-- Length codes 257..285: base length and extra bits. Distance codes 0..29: base distance and extra bits.
local LENGTH_BASE = {
	3,
	4,
	5,
	6,
	7,
	8,
	9,
	10,
	11,
	13,
	15,
	17,
	19,
	23,
	27,
	31,
	35,
	43,
	51,
	59,
	67,
	83,
	99,
	115,
	131,
	163,
	195,
	227,
	258,
}
local LENGTH_EXTRA = { 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 }
local DIST_BASE = {
	1,
	2,
	3,
	4,
	5,
	7,
	9,
	13,
	17,
	25,
	33,
	49,
	65,
	97,
	129,
	193,
	257,
	385,
	513,
	769,
	1025,
	1537,
	2049,
	3073,
	4097,
	6145,
	8193,
	12289,
	16385,
	24577,
}
local DIST_EXTRA = { 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 }
-- The order code length code lengths come in, in a dynamic block's header.
local CLEN_ORDER = { 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 }

local MOD_ADLER = 65521

-- The Adler-32 checksum of `length` bytes of `data` from `offset`.
function Zlib.adler32(data: buffer, offset: number?, length: number?): number
	local from = offset or 0
	local to = from + (length or (buffer.len(data) - from)) - 1
	local s1, s2 = 1, 0
	-- 5552 bytes is the most that keeps s2 under 2^53 before reducing; do it more often to stay well clear.
	local i = from
	while i <= to do
		local stop = math.min(i + 3999, to)
		for j = i, stop do
			s1 += buffer.readu8(data, j)
			s2 += s1
		end
		s1 %= MOD_ADLER
		s2 %= MOD_ADLER
		i = stop + 1
	end
	return s2 * 65536 + s1
end

-- A canonical Huffman code, puff-style: how many codes have each length, and the symbols in code order.
type Huffman = { counts: { number }, symbols: { number } }

local function huffman(lengths: { number }, n: number): Huffman
	local counts = table.create(16, 0)
	for i = 1, n do
		counts[lengths[i] + 1] += 1
	end
	-- offs[len]: where the codes of length len start in symbols (counts[len + 1] is how many have length len).
	local offs = table.create(16, 0)
	for len = 1, 14 do
		offs[len + 1] = offs[len] + counts[len + 1]
	end
	local symbols = table.create(n, 0)
	for sym = 0, n - 1 do
		local len = lengths[sym + 1]
		if len ~= 0 then
			offs[len] += 1
			symbols[offs[len]] = sym
		end
	end
	return { counts = counts, symbols = symbols }
end

local fixedLit: Huffman, fixedDist: Huffman
do
	local lengths = table.create(288, 0)
	for i = 0, 287 do
		lengths[i + 1] = if i < 144 then 8 elseif i < 256 then 9 elseif i < 280 then 7 else 8
	end
	fixedLit = huffman(lengths, 288)
	fixedDist = huffman(table.create(30, 5), 30)
end

-- Inflates the zlib stream in `data` (from `offset`, for `length` bytes) and returns the uncompressed bytes. Errors on
-- a malformed stream or a wrong checksum.
function Zlib.inflate(data: buffer, offset: number?, length: number?): buffer
	local pos = offset or 0
	local limit = pos + (length or (buffer.len(data) - pos))
	if limit - pos < 6 then
		error("zlib: stream too short", 2)
	end
	local cmf, flg = buffer.readu8(data, pos), buffer.readu8(data, pos + 1)
	if band(cmf, 0x0f) ~= 8 or (cmf * 256 + flg) % 31 ~= 0 then
		error("zlib: bad header", 2)
	end
	if band(flg, 0x20) ~= 0 then
		error("zlib: preset dictionaries are not supported", 2)
	end
	pos += 2

	local result, stop = Zlib.inflateRaw(data, pos, limit - pos)
	-- The Adler-32 trailer, big-endian, on a byte boundary.
	if stop + 4 > limit then
		error("zlib: missing checksum", 2)
	end
	local expected = buffer.readu8(data, stop) * 16777216
		+ buffer.readu8(data, stop + 1) * 65536
		+ buffer.readu8(data, stop + 2) * 256
		+ buffer.readu8(data, stop + 3)
	if Zlib.adler32(result) ~= expected then
		error("zlib: checksum mismatch", 2)
	end
	return result
end

-- Inflates a bare deflate stream, without zlib's header and checksum, as a zip file holds them. Returns the bytes and
-- the offset after the stream.
function Zlib.inflateRaw(data: buffer, offset: number, length: number): (buffer, number)
	local pos = offset
	local limit = pos + length
	local out = buffer.create(math.max(1024, (limit - pos) * 4))
	local outLen = 0
	local function ensure(extra: number)
		local need = outLen + extra
		if need > buffer.len(out) then
			local size = buffer.len(out)
			while size < need do
				size *= 2
			end
			local grown = buffer.create(size)
			buffer.copy(grown, 0, out, 0, outLen)
			out = grown
		end
	end

	local bitBuf, bitCount = 0, 0
	local function bits(need: number): number
		while bitCount < need do
			if pos >= limit then
				error("zlib: unexpected end of stream", 0)
			end
			bitBuf += lshift(buffer.readu8(data, pos), bitCount)
			pos += 1
			bitCount += 8
		end
		local v = band(bitBuf, lshift(1, need) - 1)
		bitBuf = rshift(bitBuf, need)
		bitCount -= need
		return v
	end

	local function decode(h: Huffman): number
		local code, first, index = 0, 0, 0
		local counts, symbols = h.counts, h.symbols
		for len = 1, 15 do
			code = bor(code, bits(1))
			local count = counts[len + 1]
			if code - count < first then
				return symbols[index + (code - first) + 1]
			end
			index += count
			first = (first + count) * 2
			code *= 2
		end
		error("zlib: bad Huffman code", 0)
	end

	local function codes(lit: Huffman, dist: Huffman)
		while true do
			local sym = decode(lit)
			if sym < 256 then
				ensure(1)
				buffer.writeu8(out, outLen, sym)
				outLen += 1
			elseif sym == 256 then
				return
			else
				sym -= 257
				if sym >= 29 then
					error("zlib: bad length code", 0)
				end
				local len = LENGTH_BASE[sym + 1] + bits(LENGTH_EXTRA[sym + 1])
				local dsym = decode(dist)
				if dsym >= 30 then
					error("zlib: bad distance code", 0)
				end
				local d = DIST_BASE[dsym + 1] + bits(DIST_EXTRA[dsym + 1])
				if d > outLen then
					error("zlib: distance too far back", 0)
				end
				ensure(len)
				local from = outLen - d
				if d >= len then
					buffer.copy(out, outLen, out, from, len)
				else
					for k = 0, len - 1 do
						buffer.writeu8(out, outLen + k, buffer.readu8(out, from + k))
					end
				end
				outLen += len
			end
		end
	end

	local last = 0
	while last == 0 do
		last = bits(1)
		local kind = bits(2)
		if kind == 0 then
			bitBuf, bitCount = 0, 0
			if pos + 4 > limit then
				error("zlib: unexpected end of stream", 2)
			end
			local len = buffer.readu16(data, pos)
			local nlen = buffer.readu16(data, pos + 2)
			if band(len, 0xffff) ~= band(bit32.bnot(nlen), 0xffff) then
				error("zlib: stored block length mismatch", 2)
			end
			pos += 4
			if pos + len > limit then
				error("zlib: unexpected end of stream", 2)
			end
			ensure(len)
			buffer.copy(out, outLen, data, pos, len)
			outLen += len
			pos += len
		elseif kind == 1 then
			codes(fixedLit, fixedDist)
		elseif kind == 2 then
			local nlen, ndist, ncode = bits(5) + 257, bits(5) + 1, bits(4) + 4
			local lengths = table.create(320, 0)
			for i = 1, ncode do
				lengths[CLEN_ORDER[i] + 1] = bits(3)
			end
			local lencode = huffman(lengths, 19)
			table.clear(lengths)
			local index = 0
			while index < nlen + ndist do
				local sym = decode(lencode)
				if sym < 16 then
					index += 1
					lengths[index] = sym
				else
					local len, rep = 0, 0
					if sym == 16 then
						if index == 0 then
							error("zlib: repeat with no previous length", 2)
						end
						len = lengths[index]
						rep = 3 + bits(2)
					elseif sym == 17 then
						rep = 3 + bits(3)
					else
						rep = 11 + bits(7)
					end
					if index + rep > nlen + ndist then
						error("zlib: too many lengths", 2)
					end
					for _ = 1, rep do
						index += 1
						lengths[index] = len
					end
				end
			end
			local litLengths = table.create(nlen, 0)
			for i = 1, nlen do
				litLengths[i] = lengths[i]
			end
			local distLengths = table.create(ndist, 0)
			for i = 1, ndist do
				distLengths[i] = lengths[nlen + i]
			end
			codes(huffman(litLengths, nlen), huffman(distLengths, ndist))
		else
			error("zlib: bad block type", 2)
		end
	end

	local result = buffer.create(outLen)
	buffer.copy(result, 0, out, 0, outLen)
	return result, pos
end

-- The deflate side: an LSB-first bit writer into a growing buffer.
type Writer = { out: buffer, len: number, bitBuf: number, bitCount: number }

local function put(w: Writer, value: number, count: number)
	w.bitBuf += lshift(value, w.bitCount)
	w.bitCount += count
	while w.bitCount >= 8 do
		if w.len >= buffer.len(w.out) then
			local grown = buffer.create(buffer.len(w.out) * 2)
			buffer.copy(grown, 0, w.out, 0, w.len)
			w.out = grown
		end
		buffer.writeu8(w.out, w.len, band(w.bitBuf, 0xff))
		w.len += 1
		w.bitBuf = rshift(w.bitBuf, 8)
		w.bitCount -= 8
	end
end

local function flushByte(w: Writer)
	if w.bitCount > 0 then
		put(w, 0, 8 - w.bitCount)
	end
end

local function reverse(code: number, len: number): number
	local r = 0
	for _ = 1, len do
		r = r * 2 + band(code, 1)
		code = rshift(code, 1)
	end
	return r
end

-- The fixed literal/length codes, bit-reversed for an LSB-first writer, and their lengths.
local FIXED_CODE, FIXED_LEN = table.create(288, 0), table.create(288, 0)
for sym = 0, 287 do
	local code, len
	if sym < 144 then
		code, len = 0x30 + sym, 8
	elseif sym < 256 then
		code, len = 0x190 + (sym - 144), 9
	elseif sym < 280 then
		code, len = sym - 256, 7
	else
		code, len = 0xc0 + (sym - 280), 8
	end
	FIXED_CODE[sym + 1], FIXED_LEN[sym + 1] = reverse(code, len), len
end
local DIST_CODE = table.create(30, 0)
for d = 0, 29 do
	DIST_CODE[d + 1] = reverse(d, 5)
end

-- The length code (0-based, of 257..285) for a match length, and the distance code for a distance.
local LENGTH_SYM = table.create(259, 0)
for code = 1, 29 do
	local stop = if code < 29 then LENGTH_BASE[code + 1] - 1 else 258
	if code == 28 then
		stop = 257
	end
	for len = LENGTH_BASE[code], stop do
		LENGTH_SYM[len + 1] = code - 1
	end
end
LENGTH_SYM[259] = 28

local function distSym(d: number): number
	local lo, hi = 1, 30
	while lo < hi do
		local mid = (lo + hi + 1) // 2
		if DIST_BASE[mid] <= d then
			lo = mid
		else
			hi = mid - 1
		end
	end
	return lo - 1
end

local WINDOW = 32768
local MIN_MATCH, MAX_MATCH = 3, 258
local HASH_SIZE = 65536

-- Deflates `data` into a zlib stream. `level` 0 stores it; any other level (default 6) compresses, longer chains
-- searched at higher levels.
function Zlib.deflate(data: buffer, level: number?): buffer
	local n = buffer.len(data)
	local lvl = level or 6
	local w: Writer = { out = buffer.create(math.max(64, n // 2 + 64)), len = 0, bitBuf = 0, bitCount = 0 }
	-- zlib header: deflate with a 32K window; FLEVEL says roughly how hard it tried.
	put(w, 0x78, 8)
	put(w, if lvl == 0 then 0x01 elseif lvl < 6 then 0x5e elseif lvl == 6 then 0x9c else 0xda, 8)

	if lvl == 0 then
		local at = 0
		repeat
			local len = math.min(65535, n - at)
			local final = if at + len >= n then 1 else 0
			put(w, final, 1)
			put(w, 0, 2)
			flushByte(w)
			put(w, len, 16)
			put(w, bit32.bnot(len) % 65536, 16)
			for i = at, at + len - 1 do
				put(w, buffer.readu8(data, i), 8)
			end
			at += len
		until at >= n
	else
		local maxChain = if lvl <= 3 then 8 elseif lvl <= 6 then 32 else 128
		local head = table.create(HASH_SIZE, -1)
		local prev = table.create(WINDOW, -1)
		local function hashAt(i: number): number
			return band(
				buffer.readu8(data, i) * 1024 + buffer.readu8(data, i + 1) * 32 + buffer.readu8(data, i + 2),
				HASH_SIZE - 1
			)
		end
		local function insert(i: number)
			local h = hashAt(i) + 1
			prev[band(i, WINDOW - 1) + 1] = head[h]
			head[h] = i
		end

		put(w, 1, 1) -- the one and final block
		put(w, 1, 2) -- fixed Huffman codes
		local i = 0
		while i < n do
			local bestLen, bestDist = 0, 0
			if i + MIN_MATCH <= n then
				local candidate = head[hashAt(i) + 1]
				local chain = maxChain
				local maxLen = math.min(MAX_MATCH, n - i)
				while candidate >= 0 and i - candidate <= WINDOW and chain > 0 do
					local len = 0
					while len < maxLen and buffer.readu8(data, candidate + len) == buffer.readu8(data, i + len) do
						len += 1
					end
					if len > bestLen then
						bestLen, bestDist = len, i - candidate
						if len == maxLen then
							break
						end
					end
					candidate = prev[band(candidate, WINDOW - 1) + 1]
					chain -= 1
				end
			end

			if bestLen >= MIN_MATCH then
				local code = LENGTH_SYM[bestLen + 1]
				local sym = 257 + code
				put(w, FIXED_CODE[sym + 1], FIXED_LEN[sym + 1])
				put(w, bestLen - LENGTH_BASE[code + 1], LENGTH_EXTRA[code + 1])
				local dcode = distSym(bestDist)
				put(w, DIST_CODE[dcode + 1], 5)
				put(w, bestDist - DIST_BASE[dcode + 1], DIST_EXTRA[dcode + 1])
				for k = i, i + bestLen - 1 do
					if k + MIN_MATCH <= n then
						insert(k)
					end
				end
				i += bestLen
			else
				local byte = buffer.readu8(data, i)
				put(w, FIXED_CODE[byte + 1], FIXED_LEN[byte + 1])
				if i + MIN_MATCH <= n then
					insert(i)
				end
				i += 1
			end
		end
		put(w, FIXED_CODE[257], FIXED_LEN[257]) -- end of block
	end

	flushByte(w)
	local adler = Zlib.adler32(data)
	for shift = 24, 0, -8 do
		put(w, band(rshift(adler, shift), 0xff), 8)
	end
	-- Incompressible data comes out bigger under the fixed codes: store it instead, as Java's Deflater would.
	local stored = 2 + 5 * math.max(1, math.ceil(n / 65535)) + n + 4
	if lvl ~= 0 and w.len > stored then
		return Zlib.deflate(data, 0)
	end
	local result = buffer.create(w.len)
	buffer.copy(result, 0, w.out, 0, w.len)
	return result
end

return table.freeze(Zlib)
