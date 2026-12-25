--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- zlib streams (RFC 1950) around deflate (RFC 1951), as java.util.zip's Inflater and Deflater read and write them:
-- Mindustry's maps, saves and schematics are zlib streams. Zlib.inflate reads any valid stream (stored, fixed and
-- dynamic Huffman blocks) and checks its Adler-32. Zlib.deflate writes the bytes Java's Deflater does at levels 0 to 9,
-- so a save, a map or a schematic the port writes is the file upstream writes. Java's Deflater is zlib, whose output is
-- its algorithm's choices (which match it takes, where a block ends, how the codes are built), so those are zlib's own
-- deflate.c and trees.c step by step, with memLevel 8 and a 32K window as Java sets them.
--
-- A host may rest (Threads.rest) between two blocks, and in a long one it writes: a stream's state is its own.
--
-- One difference is left. zlib reads its input as it comes and slides its window when it nears the end, and it drops a
-- match exactly as far back as the window allows (32506) once it has slid. Zlib.deflate has all its input at once, as
-- Java does with one setInput. A stream Java wrote in small pieces can slide a few bytes sooner, which shows only if a
-- match that far back starts within those bytes.
--
-- zlib's notice, for the deflate side:
--   Copyright (C) 1995-2024 Jean-loup Gailly and Mark Adler
--   This software is provided 'as-is', without any express or implied warranty. In no event will the authors be held
--   liable for any damages arising from the use of this software.
--   Permission is granted to anyone to use this software for any purpose, including commercial applications, and to
--   alter it and redistribute it freely, subject to the following restrictions:
--   1. The origin of this software must not be misrepresented; you must not claim that you wrote the original
--      software. If you use this software in a product, an acknowledgment in the product documentation would be
--      appreciated but is not required.
--   2. Altered source versions must be plainly marked as such, and must not be misrepresented as being the original
--      software.
--   3. This notice may not be removed or altered from any source distribution.
-- This is an altered version: rewritten in Luau by Jlore Studios, 2026-12-23.

local lazy = require("./lazy")

-- It requires this module, by its log.
local Threads = lazy(function(): any
	return (require :: any)("../arc/util/Threads")
end)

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
-- How many bytes to sum up at a time, and in between two calls of Threads.rest.
local ADLER_BYTES, ADLER_REST = 4000, 32000

-- The Adler-32 checksum of `length` bytes of `data` from `offset`.
function Zlib.adler32(data: buffer, offset: number?, length: number?): number
	local from = offset or 0
	local to = from + (length or (buffer.len(data) - from)) - 1
	local s1, s2 = 1, 0
	-- 5552 bytes is the most that keeps s2 under 2^53 before reducing; do it more often to stay well clear.
	local i = from
	while i <= to do
		if (i - from) % ADLER_REST == 0 then
			Threads().rest()
		end
		local stop = math.min(i + ADLER_BYTES - 1, to)
		local eights = i + (stop + 1 - i) // 8 * 8
		for j = i, eights - 1, 8 do
			s1 += buffer.readu8(data, j)
			s2 += s1
			s1 += buffer.readu8(data, j + 1)
			s2 += s1
			s1 += buffer.readu8(data, j + 2)
			s2 += s1
			s1 += buffer.readu8(data, j + 3)
			s2 += s1
			s1 += buffer.readu8(data, j + 4)
			s2 += s1
			s1 += buffer.readu8(data, j + 5)
			s2 += s1
			s1 += buffer.readu8(data, j + 6)
			s2 += s1
			s1 += buffer.readu8(data, j + 7)
			s2 += s1
		end
		for j = eights, stop do
			s1 += buffer.readu8(data, j)
			s2 += s1
		end
		s1 %= MOD_ADLER
		s2 %= MOD_ADLER
		i = stop + 1
	end
	return s2 * 65536 + s1
end

-- A canonical Huffman code, puff-style: how many codes have each length, the symbols in code order, and the longest
-- length.
type Huffman = { counts: { number }, symbols: { number }, longest: number, empty: boolean }

-- The code with these lengths. A set of lengths that no code has, or that leaves some codes unused, is an error, `bad`,
-- as in zlib's inflate_table; but a set of one code of one bit is good if `one` says so, and so is an empty one.
local function huffman(lengths: { number }, n: number, one: boolean, bad: string): Huffman
	local counts = table.create(16, 0)
	for i = 1, n do
		counts[lengths[i] + 1] += 1
	end
	local longest, left = 0, 1
	for len = 1, 15 do
		left = left * 2 - counts[len + 1]
		if left < 0 then
			error("zlib: " .. bad, 0)
		end
		if counts[len + 1] > 0 then
			longest = len
		end
	end
	if left > 0 and longest > 0 and not (one and longest == 1) then
		error("zlib: " .. bad, 0)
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
	return { counts = counts, symbols = symbols, longest = math.max(1, longest), empty = longest == 0 }
end

local fixedLit: Huffman, fixedDist: Huffman
do
	local lengths = table.create(288, 0)
	for i = 0, 287 do
		lengths[i + 1] = if i < 144 then 8 elseif i < 256 then 9 elseif i < 280 then 7 else 8
	end
	fixedLit = huffman(lengths, 288, false, "bad lengths")
	-- the last two are no distance's
	fixedDist = huffman(table.create(32, 5), 32, false, "bad lengths")
end

-- Inflates a bare deflate stream, without zlib's header and checksum, as a zip file holds them. Returns the bytes, the
-- offset after the stream, and nil; or for a stream that is cut short or malformed, the bytes before that, where it
-- stopped, and what's wrong, in zlib's words, which Java's exceptions pass on.
--
-- Java inflates only what is read of a stream, and this the whole of it. Where the data is a stranger's, `most` stops it
-- at so many bytes ("too large"): a stream can grow a thousandfold.
function Zlib.inflateRaw(data: buffer, offset: number, length: number, most: number?): (buffer, number, string?)
	local pos = offset
	local limit = pos + length
	local out = buffer.create(math.min(math.max(1024, (limit - pos) * 4), most or math.huge))
	local outLen = 0
	local function ensure(extra: number)
		local need = outLen + extra
		if need > buffer.len(out) then
			if most ~= nil and need > most then
				error("zlib: too large", 0)
			end
			local size = buffer.len(out)
			while size < need do
				size = math.max(1, size * 2)
			end
			size = math.min(size, most or math.huge)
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

	-- unused: what's wrong with bits that are no code's.
	local function decode(h: Huffman, unused: string): number
		local code, first, index = 0, 0, 0
		local counts, symbols = h.counts, h.symbols
		for len = 1, h.longest do
			code = bor(code, bits(1))
			local count = counts[len + 1]
			if code - count < first then
				return symbols[index + (code - first) + 1]
			end
			index += count
			first = (first + count) * 2
			code *= 2
		end
		error("zlib: " .. unused, 0)
	end

	local function codes(lit: Huffman, dist: Huffman)
		while true do
			local sym = decode(lit, "invalid literal/length code")
			if sym < 256 then
				ensure(1)
				buffer.writeu8(out, outLen, sym)
				outLen += 1
			elseif sym == 256 then
				return
			else
				sym -= 257
				if sym >= 29 then
					error("zlib: invalid literal/length code", 0)
				end
				local len = LENGTH_BASE[sym + 1] + bits(LENGTH_EXTRA[sym + 1])
				local dsym = decode(dist, "invalid distance code")
				if dsym >= 30 then
					error("zlib: invalid distance code", 0)
				end
				local d = DIST_BASE[dsym + 1] + bits(DIST_EXTRA[dsym + 1])
				if d > outLen then
					error("zlib: invalid distance too far back", 0)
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

	local function blocks()
		local last = 0
		while last == 0 do
			Threads().rest()
			last = bits(1)
			local kind = bits(2)
			if kind == 0 then
				bitBuf, bitCount = 0, 0
				if pos + 4 > limit then
					error("zlib: unexpected end of stream", 0)
				end
				local len = buffer.readu16(data, pos)
				local nlen = buffer.readu16(data, pos + 2)
				if band(len, 0xffff) ~= band(bit32.bnot(nlen), 0xffff) then
					error("zlib: invalid stored block lengths", 0)
				end
				pos += 4
				local have = math.min(len, limit - pos)
				ensure(have)
				buffer.copy(out, outLen, data, pos, have)
				outLen += have
				pos += have
				if have < len then
					error("zlib: unexpected end of stream", 0)
				end
			elseif kind == 1 then
				codes(fixedLit, fixedDist)
			elseif kind == 2 then
				local nlen, ndist, ncode = bits(5) + 257, bits(5) + 1, bits(4) + 4
				if nlen > 286 or ndist > 30 then
					error("zlib: too many length or distance symbols", 0)
				end
				local lengths = table.create(320, 0)
				for i = 1, ncode do
					lengths[CLEN_ORDER[i] + 1] = bits(3)
				end
				local lencode = huffman(lengths, 19, false, "invalid code lengths set")
				table.clear(lengths)
				local index = 0
				while index < nlen + ndist do
					-- a set of no code gives lengths of 0, for a bit each, until there's no end-of-block code
					local sym = if lencode.empty then bits(1) * 0 else decode(lencode, "invalid code lengths set")
					if sym < 16 then
						index += 1
						lengths[index] = sym
					else
						local len, rep = 0, 0
						if sym == 16 then
							rep = 3 + bits(2)
							if index == 0 then
								error("zlib: invalid bit length repeat", 0)
							end
							len = lengths[index]
						elseif sym == 17 then
							rep = 3 + bits(3)
						else
							rep = 11 + bits(7)
						end
						if index + rep > nlen + ndist then
							error("zlib: invalid bit length repeat", 0)
						end
						for _ = 1, rep do
							index += 1
							lengths[index] = len
						end
					end
				end
				if lengths[257] == 0 then
					error("zlib: invalid code -- missing end-of-block", 0)
				end
				local litLengths = table.create(nlen, 0)
				for i = 1, nlen do
					litLengths[i] = lengths[i]
				end
				local distLengths = table.create(ndist, 0)
				for i = 1, ndist do
					distLengths[i] = lengths[nlen + i]
				end
				codes(
					huffman(litLengths, nlen, true, "invalid literal/lengths set"),
					huffman(distLengths, ndist, true, "invalid distances set")
				)
			else
				error("zlib: invalid block type", 0)
			end
		end
	end

	local ok, message = pcall(blocks :: () -> any)
	local result = buffer.create(outLen)
	buffer.copy(result, 0, out, 0, outLen)
	if ok then
		return result, pos, nil
	end
	-- an error of Luau's own isn't the stream's
	local problem = string.match(tostring(message), "^zlib: (.*)$")
	if problem == nil then
		return error(message, 0)
	end
	return result, pos, problem
end

-- Inflates the zlib stream in `data` (from `offset`, for `length` bytes) as far as it can be read: returns the bytes,
-- and what's wrong with the rest, in zlib's words where zlib has any, or nil for a good stream with the right checksum.
-- `most` is inflateRaw's.
function Zlib.inflatePrefix(data: buffer, offset: number?, length: number?, most: number?): (buffer, string?)
	local pos = offset or 0
	local limit = pos + (length or (buffer.len(data) - pos))
	if limit - pos < 2 then
		return buffer.create(0), "unexpected end of stream"
	end
	local cmf, flg = buffer.readu8(data, pos), buffer.readu8(data, pos + 1)
	if (cmf * 256 + flg) % 31 ~= 0 then
		return buffer.create(0), "incorrect header check"
	elseif band(cmf, 0x0f) ~= 8 then
		return buffer.create(0), "unknown compression method"
	elseif cmf >= 0x80 then
		return buffer.create(0), "invalid window size"
	end
	if band(flg, 0x20) ~= 0 then
		return buffer.create(0), "preset dictionaries are not supported"
	end
	pos += 2

	local result, stop, problem = Zlib.inflateRaw(data, pos, limit - pos, most)
	if problem ~= nil then
		return result, problem
	end
	-- The Adler-32 trailer, big-endian, on a byte boundary.
	if stop + 4 > limit then
		return result, "missing checksum"
	end
	local expected = buffer.readu8(data, stop) * 16777216
		+ buffer.readu8(data, stop + 1) * 65536
		+ buffer.readu8(data, stop + 2) * 256
		+ buffer.readu8(data, stop + 3)
	if Zlib.adler32(result) ~= expected then
		return result, "incorrect data check"
	end
	return result, nil
end

-- Inflates the zlib stream in `data` (from `offset`, for `length` bytes) and returns the uncompressed bytes. Errors on
-- a malformed stream or a wrong checksum.
function Zlib.inflate(data: buffer, offset: number?, length: number?): buffer
	if (length or (buffer.len(data) - (offset or 0))) < 6 then
		error("zlib: stream too short", 2)
	end
	local result, problem = Zlib.inflatePrefix(data, offset, length)
	if problem ~= nil then
		error("zlib: " .. problem, 2)
	end
	return result
end

-- The deflate side: zlib's own algorithm (deflate.c and trees.c), step for step, so that Zlib.deflate writes the very
-- bytes java.util.zip's Deflater does at levels 1 to 9. The names are zlib's.

-- An LSB-first bit writer into a growing buffer.
type Writer = { out: buffer, len: number, bitBuf: number, bitCount: number }

-- Writes `value` in `count` bits, up to 16.
local function put(w: Writer, value: number, count: number)
	local bitBuf = w.bitBuf + lshift(value, w.bitCount)
	local bitCount = w.bitCount + count
	if bitCount >= 8 then
		local len = w.len
		if len + 4 > buffer.len(w.out) then
			local grown = buffer.create(buffer.len(w.out) * 2)
			buffer.copy(grown, 0, w.out, 0, len)
			w.out = grown
		end
		while bitCount >= 8 do
			buffer.writeu8(w.out, len, band(bitBuf, 0xff))
			len += 1
			bitBuf = rshift(bitBuf, 8)
			bitCount -= 8
		end
		w.len = len
	end
	w.bitBuf, w.bitCount = bitBuf, bitCount
end

local function flushByte(w: Writer)
	if w.bitCount > 0 then
		put(w, 0, 8 - w.bitCount)
	end
end

-- Writes data[at, at + len) on a byte boundary.
local function putBytes(w: Writer, data: buffer, at: number, len: number)
	if w.len + len > buffer.len(w.out) then
		local grown = buffer.create(math.max(buffer.len(w.out) * 2, w.len + len + 64))
		buffer.copy(grown, 0, w.out, 0, w.len)
		w.out = grown
	end
	buffer.copy(w.out, w.len, data, at, len)
	w.len += len
end

-- One stored block: its three header bits, then on a byte boundary its length, the length's complement and the bytes.
local function storedBlock(w: Writer, data: buffer, at: number, len: number, last: number)
	put(w, last, 3)
	flushByte(w)
	put(w, len, 16)
	put(w, bit32.bnot(len) % 65536, 16)
	putBytes(w, data, at, len)
end

local function reverse(code: number, len: number): number
	local r = 0
	for _ = 1, len do
		r = r * 2 + band(code, 1)
		code = rshift(code, 1)
	end
	return r
end

-- The length code (0-based, of 257..285) for a match length less 3, and the distance code for a distance less 1.
local LENGTH_CODE = table.create(256, 0)
for code = 1, 28 do
	for len = LENGTH_BASE[code], math.min(LENGTH_BASE[code + 1] - 1, 257) do
		LENGTH_CODE[len - 3 + 1] = code - 1
	end
end
LENGTH_CODE[256] = 28
-- Distances to 256 one by one, then by their distance less 1 over 128, as zlib's _dist_code.
local DIST_NEAR, DIST_FAR = table.create(256, 0), table.create(256, 0)
for code = 1, 30 do
	local stop = if code < 30 then DIST_BASE[code + 1] - 1 else 32768
	for d = DIST_BASE[code], stop do
		if d <= 256 then
			DIST_NEAR[d] = code - 1
		else
			DIST_FAR[(d - 1) // 128 + 1] = code - 1
		end
	end
end

local L_CODES, D_CODES, BL_CODES = 286, 30, 19
local END_BLOCK = 256
-- 2 * L_CODES + 1: the most nodes a tree can have, and the size of its heap.
local HEAP_SIZE = 573

-- A Huffman tree over the counts of a block's symbols: freq, len, dad and code by symbol (from 1), and what the
-- codes cost besides. staticLen is the fixed codes' lengths, nil for the tree that codes the other two's lengths.
type Tree = {
	freq: { number },
	len: { number },
	dad: { number },
	code: { number },
	staticLen: { number }?,
	extra: { number },
	extraBase: number,
	elems: number,
	maxLength: number,
	maxCode: number,
}

local function newTree(staticLen: { number }?, extra: { number }, extraBase: number, elems: number, max: number): Tree
	return {
		freq = table.create(HEAP_SIZE, 0),
		len = table.create(HEAP_SIZE, 0),
		dad = table.create(HEAP_SIZE, 0),
		code = table.create(elems, 0),
		staticLen = staticLen,
		extra = extra,
		extraBase = extraBase,
		elems = elems,
		maxLength = max,
		maxCode = 0,
	}
end

-- The canonical codes, bit-reversed for an LSB-first writer, for the lengths of symbols 0 to maxCode.
local function genCodes(len: { number }, code: { number }, maxCode: number, blCount: { number })
	local nextCode = table.create(16, 0)
	local at = 0
	for bits = 1, 15 do
		at = (at + blCount[bits]) * 2
		nextCode[bits + 1] = at
	end
	for n = 1, maxCode + 1 do
		local l = len[n]
		if l ~= 0 then
			code[n] = reverse(nextCode[l + 1], l)
			nextCode[l + 1] += 1
		end
	end
end

-- The fixed literal/length and distance codes.
local STATIC_LLEN, STATIC_LCODE = table.create(288, 0), table.create(288, 0)
local STATIC_DLEN, STATIC_DCODE = table.create(30, 5), table.create(30, 0)
do
	local blCount = table.create(16, 0)
	for sym = 0, 287 do
		local l = if sym < 144 then 8 elseif sym < 256 then 9 elseif sym < 280 then 7 else 8
		STATIC_LLEN[sym + 1] = l
		blCount[l + 1] += 1
	end
	genCodes(STATIC_LLEN, STATIC_LCODE, 287, blCount)
	for d = 0, 29 do
		STATIC_DCODE[d + 1] = reverse(d, 5)
	end
end

local BL_EXTRA = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 3, 7 }

-- What a block costs in bits, under its own codes and under the fixed ones.
type Cost = { opt: number, static: number }

local heap, depth = table.create(HEAP_SIZE, 0), table.create(HEAP_SIZE, 0)
local heapLen = 0

-- Moves heap[k] down to where neither child is smaller: by frequency, then by depth.
local function pqDownHeap(freq: { number }, k: number)
	local v = heap[k]
	local vf, vd = freq[v], depth[v]
	local j = k * 2
	while j <= heapLen do
		local m = heap[j]
		if j < heapLen then
			local other = heap[j + 1]
			local of, mf = freq[other], freq[m]
			if of < mf or (of == mf and depth[other] <= depth[m]) then
				j += 1
				m = other
			end
		end
		local mf = freq[m]
		if vf < mf or (vf == mf and vd <= depth[m]) then
			break
		end
		heap[k] = m
		k = j
		j *= 2
	end
	heap[k] = v
end

-- Builds a tree from its frequencies: the code lengths, no longer than maxLength, and the codes. Adds what the block's
-- symbols cost to `cost`. Symbols are held one up here (heap, dad), so that they index the tree's arrays.
local function buildTree(tree: Tree, cost: Cost)
	local freq, len, dad, staticLen = tree.freq, tree.len, tree.dad, tree.staticLen
	local elems = tree.elems
	local maxCode = 0
	heapLen = 0
	local heapMax = HEAP_SIZE + 1
	for n = 1, elems do
		if freq[n] ~= 0 then
			heapLen += 1
			heap[heapLen] = n
			maxCode = n
			depth[n] = 0
		else
			len[n] = 0
		end
	end
	-- A tree needs two codes at least.
	while heapLen < 2 do
		local node = 1
		if maxCode < 3 then
			maxCode += 1
			node = maxCode
		end
		heapLen += 1
		heap[heapLen] = node
		freq[node] = 1
		depth[node] = 0
		cost.opt -= 1
		if staticLen then
			cost.static -= staticLen[node]
		end
	end
	tree.maxCode = maxCode - 1

	for n = heapLen // 2, 1, -1 do
		pqDownHeap(freq, n)
	end
	-- Joins the two least frequent nodes until one is left.
	local node = elems + 1
	repeat
		local n = heap[1]
		heap[1] = heap[heapLen]
		heapLen -= 1
		pqDownHeap(freq, 1)
		local m = heap[1]
		heap[heapMax - 1] = n
		heap[heapMax - 2] = m
		heapMax -= 2
		freq[node] = freq[n] + freq[m]
		depth[node] = math.max(depth[n], depth[m]) + 1
		dad[n] = node
		dad[m] = node
		heap[1] = node
		node += 1
		pqDownHeap(freq, 1)
	until heapLen < 2
	heapMax -= 1
	heap[heapMax] = heap[1]

	-- The code lengths, from the root down.
	local extra, base, maxLength = tree.extra, tree.extraBase, tree.maxLength
	local blCount = table.create(16, 0)
	local overflow = 0
	len[heap[heapMax]] = 0
	for h = heapMax + 1, HEAP_SIZE do
		local n = heap[h]
		local bits = len[dad[n]] + 1
		if bits > maxLength then
			bits = maxLength
			overflow += 1
		end
		len[n] = bits
		if n <= maxCode then
			blCount[bits + 1] += 1
			local xbits = if n > base then extra[n - base] else 0
			local f = freq[n]
			cost.opt += f * (bits + xbits)
			if staticLen then
				cost.static += f * (staticLen[n] + xbits)
			end
		end
	end
	if overflow > 0 then
		-- Some codes came out too long: makes room at maxLength, then hands the lengths out again.
		repeat
			local bits = maxLength - 1
			while blCount[bits + 1] == 0 do
				bits -= 1
			end
			blCount[bits + 1] -= 1
			blCount[bits + 2] += 2
			blCount[maxLength + 1] -= 1
			overflow -= 2
		until overflow <= 0
		local h = HEAP_SIZE + 1
		for bits = maxLength, 1, -1 do
			local n = blCount[bits + 1]
			while n ~= 0 do
				h -= 1
				local m = heap[h]
				if m <= maxCode then
					if len[m] ~= bits then
						cost.opt += (bits - len[m]) * freq[m]
						len[m] = bits
					end
					n -= 1
				end
			end
		end
	end
	genCodes(len, tree.code, tree.maxCode, blCount)
end

-- Runs through a tree's code lengths as a dynamic block's header holds them: a length, 16 (the last one 3 to 6 times),
-- 17 (3 to 10 zeros) or 18 (11 to 138 zeros). Counts them in the bit length tree, or with `w` writes them.
local function codeLengths(tree: Tree, bl: Tree, w: Writer?)
	local len = tree.len
	local function emit(sym: number, value: number, bits: number)
		if w then
			put(w, bl.code[sym + 1], bl.len[sym + 1])
			if bits > 0 then
				put(w, value, bits)
			end
		else
			bl.freq[sym + 1] += 1
		end
	end
	local prevLen, nextLen = -1, len[1]
	local count = 0
	local maxCount, minCount = 7, 4
	if nextLen == 0 then
		maxCount, minCount = 138, 3
	end
	for n = 0, tree.maxCode do
		local curLen = nextLen
		nextLen = if n < tree.maxCode then len[n + 2] else 0xffff
		count += 1
		if count < maxCount and curLen == nextLen then
			continue
		elseif count < minCount then
			for _ = 1, count do
				emit(curLen, 0, 0)
			end
		elseif curLen ~= 0 then
			if curLen ~= prevLen then
				emit(curLen, 0, 0)
				count -= 1
			end
			emit(16, count - 3, 2)
		elseif count <= 10 then
			emit(17, count - 3, 3)
		else
			emit(18, count - 11, 7)
		end
		count = 0
		prevLen = curLen
		if nextLen == 0 then
			maxCount, minCount = 138, 3
		elseif curLen == nextLen then
			maxCount, minCount = 6, 3
		else
			maxCount, minCount = 7, 4
		end
	end
end

local W_SIZE = 32768
local W_MASK = W_SIZE - 1
local MIN_MATCH, MAX_MATCH = 3, 258
local MIN_LOOKAHEAD = MAX_MATCH + MIN_MATCH + 1
local MAX_DIST = W_SIZE - MIN_LOOKAHEAD
-- A match of 3 bytes further back than this costs more than its literals.
local TOO_FAR = 4096
-- How many bytes to look for matches in between two calls of Threads.rest.
local REST_BYTES = 2048
local HASH_SIZE, HASH_MASK = 32768, 32767
-- How many symbols a block holds: zlib's lit_bufsize - 1 at the default memory level.
local SYM_END = 16383

-- zlib's configuration_table by level: good_length, max_lazy, nice_length, max_chain, and whether it matches lazily.
local CONFIG: { { good: number, lazy: number, nice: number, chain: number, slow: boolean } } = {
	{ good = 4, lazy = 4, nice = 8, chain = 4, slow = false },
	{ good = 4, lazy = 5, nice = 16, chain = 8, slow = false },
	{ good = 4, lazy = 6, nice = 32, chain = 32, slow = false },
	{ good = 4, lazy = 4, nice = 16, chain = 16, slow = true },
	{ good = 8, lazy = 16, nice = 32, chain = 32, slow = true },
	{ good = 8, lazy = 16, nice = 128, chain = 128, slow = true },
	{ good = 8, lazy = 32, nice = 128, chain = 256, slow = true },
	{ good = 32, lazy = 128, nice = 258, chain = 1024, slow = true },
	{ good = 32, lazy = 258, nice = 258, chain = 4096, slow = true },
}

local function compress(w: Writer, input: buffer, level: number)
	local n = buffer.len(input)
	-- A match is compared past the end of the data, into zeros.
	local data = buffer.create(n + 2 * MAX_MATCH)
	buffer.copy(data, 0, input)
	local config = CONFIG[level]
	local maxLazy = config.lazy

	-- The block being gathered: its symbols (a distance, 0 for a literal, and a byte or a length less 3) and their
	-- counts.
	local syms = buffer.create(SYM_END * 4)
	local symNext = 0
	local lTree = newTree(STATIC_LLEN, LENGTH_EXTRA, END_BLOCK + 1, L_CODES, 15)
	local dTree = newTree(STATIC_DLEN, DIST_EXTRA, 0, D_CODES, 15)
	local blTree = newTree(nil, BL_EXTRA, 0, BL_CODES, 7)
	local lFreq, dFreq = lTree.freq, dTree.freq
	lFreq[END_BLOCK + 1] = 1
	local blockStart = 0
	-- Where zlib's 64K window starts in the data: a position at or before it can't be matched.
	local base = 0

	local function tally(dist: number, lc: number): boolean
		buffer.writeu32(syms, symNext * 4, dist + lc * 65536)
		symNext += 1
		if dist == 0 then
			lFreq[lc + 1] += 1
		else
			lFreq[LENGTH_CODE[lc + 1] + END_BLOCK + 2] += 1
			local code = if dist <= 256 then DIST_NEAR[dist] else DIST_FAR[(dist - 1) // 128 + 1]
			dFreq[code + 1] += 1
		end
		return symNext == SYM_END
	end

	local function compressBlock(lCode: { number }, lLen: { number }, dCode: { number }, dLen: { number })
		-- put() in place, two bytes at a time. A symbol is at most 48 bits.
		local most = w.len + symNext * 6 + 16
		if most > buffer.len(w.out) then
			local grown = buffer.create(math.max(buffer.len(w.out) * 2, most))
			buffer.copy(grown, 0, w.out, 0, w.len)
			w.out = grown
		end
		local out, len, bitBuf, bitCount = w.out, w.len, w.bitBuf, w.bitCount
		for at = 0, (symNext - 1) * 4, 4 do
			local sym = buffer.readu32(syms, at)
			local dist = band(sym, 0xffff)
			local lc = rshift(sym, 16)
			if dist == 0 then
				bitBuf += lshift(lCode[lc + 1], bitCount)
				bitCount += lLen[lc + 1]
			else
				local code = LENGTH_CODE[lc + 1]
				bitBuf += lshift(lCode[code + END_BLOCK + 2], bitCount)
				bitCount += lLen[code + END_BLOCK + 2]
				if bitCount >= 16 then
					buffer.writeu16(out, len, band(bitBuf, 0xffff))
					len += 2
					bitBuf = rshift(bitBuf, 16)
					bitCount -= 16
				end
				local extra = LENGTH_EXTRA[code + 1]
				if extra > 0 then
					bitBuf += lshift(lc + MIN_MATCH - LENGTH_BASE[code + 1], bitCount)
					bitCount += extra
					if bitCount >= 16 then
						buffer.writeu16(out, len, band(bitBuf, 0xffff))
						len += 2
						bitBuf = rshift(bitBuf, 16)
						bitCount -= 16
					end
				end
				code = if dist <= 256 then DIST_NEAR[dist] else DIST_FAR[(dist - 1) // 128 + 1]
				bitBuf += lshift(dCode[code + 1], bitCount)
				bitCount += dLen[code + 1]
				extra = DIST_EXTRA[code + 1]
				if extra > 0 then
					if bitCount >= 16 then
						buffer.writeu16(out, len, band(bitBuf, 0xffff))
						len += 2
						bitBuf = rshift(bitBuf, 16)
						bitCount -= 16
					end
					bitBuf += lshift(dist - DIST_BASE[code + 1], bitCount)
					bitCount += extra
				end
			end
			if bitCount >= 16 then
				buffer.writeu16(out, len, band(bitBuf, 0xffff))
				len += 2
				bitBuf = rshift(bitBuf, 16)
				bitCount -= 16
			end
		end
		-- put() starts with less than a byte left over.
		if bitCount >= 8 then
			buffer.writeu8(out, len, band(bitBuf, 0xff))
			len += 1
			bitBuf = rshift(bitBuf, 8)
			bitCount -= 8
		end
		w.len, w.bitBuf, w.bitCount = len, bitBuf, bitCount
		put(w, lCode[END_BLOCK + 1], lLen[END_BLOCK + 1])
	end

	-- Writes the block up to `stop` the cheapest way: stored, under the fixed codes or under its own.
	local function flushBlock(stop: number, last: number)
		Threads().rest()
		local cost: Cost = { opt = 0, static = 0 }
		buildTree(lTree, cost)
		buildTree(dTree, cost)
		codeLengths(lTree, blTree, nil)
		codeLengths(dTree, blTree, nil)
		buildTree(blTree, cost)
		-- How many bit length codes to send: at least 4, all up to the last one used.
		local maxBlIndex = BL_CODES - 1
		while maxBlIndex >= 3 and blTree.len[CLEN_ORDER[maxBlIndex + 1] + 1] == 0 do
			maxBlIndex -= 1
		end
		cost.opt += 3 * (maxBlIndex + 1) + 5 + 5 + 4

		local staticBytes = (cost.static + 3 + 7) // 8
		local optBytes = math.min((cost.opt + 3 + 7) // 8, staticBytes)
		local storedLen = stop - blockStart
		if storedLen + 4 <= optBytes and blockStart >= base then
			storedBlock(w, data, blockStart, storedLen, last)
		elseif staticBytes == optBytes then
			put(w, 2 + last, 3)
			compressBlock(STATIC_LCODE, STATIC_LLEN, STATIC_DCODE, STATIC_DLEN)
		else
			put(w, 4 + last, 3)
			put(w, lTree.maxCode + 1 - 257, 5)
			put(w, dTree.maxCode, 5)
			put(w, maxBlIndex + 1 - 4, 4)
			for rank = 1, maxBlIndex + 1 do
				put(w, blTree.len[CLEN_ORDER[rank] + 1], 3)
			end
			codeLengths(lTree, blTree, w)
			codeLengths(dTree, blTree, w)
			compressBlock(lTree.code, lTree.len, dTree.code, dTree.len)
		end

		for i = 1, L_CODES do
			lFreq[i] = 0
		end
		for i = 1, D_CODES do
			dFreq[i] = 0
		end
		for i = 1, BL_CODES do
			blTree.freq[i] = 0
		end
		lFreq[END_BLOCK + 1] = 1
		symNext = 0
		blockStart = stop
	end

	-- Hash chains: the last position each hash of three bytes was seen at, and the one before each position. -1 is
	-- none.
	local head = table.create(HASH_SIZE, -1)
	local prev = table.create(W_SIZE, -1)
	-- Adds the string at i, and returns the last position its hash was seen at.
	local function insertString(i: number): number
		local h = band(
			bit32.bxor(
				lshift(buffer.readu8(data, i), 10),
				lshift(buffer.readu8(data, i + 1), 5),
				buffer.readu8(data, i + 2)
			),
			HASH_MASK
		) + 1
		local last = head[h]
		prev[band(i, W_MASK) + 1] = last
		head[h] = i
		return last
	end

	-- The longest match for the string at strStart along the chain from curMatch, if longer than prevLength: its
	-- length and start.
	local matchStart = 0
	local function longestMatch(strStart: number, curMatch: number, prevLength: number): number
		local chainLength = config.chain
		local bestLen = prevLength
		local lookahead = n - strStart
		local niceMatch = math.min(config.nice, lookahead)
		local limit = math.max(strStart - MAX_DIST, base)
		if prevLength >= config.good then
			chainLength //= 4
		end
		local scanStart = buffer.readu16(data, strStart)
		local scanEnd = buffer.readu16(data, strStart + bestLen - 1)
		local text, chain = data, prev
		repeat
			if
				buffer.readu16(text, curMatch + bestLen - 1) == scanEnd
				and buffer.readu16(text, curMatch) == scanStart
			then
				-- Four bytes at a time from the third on, which come out even at MAX_MATCH, then the odd ones.
				local len = 2
				while
					len < MAX_MATCH and buffer.readu32(text, curMatch + len) == buffer.readu32(text, strStart + len)
				do
					len += 4
				end
				while len < MAX_MATCH and buffer.readu8(text, curMatch + len) == buffer.readu8(text, strStart + len) do
					len += 1
				end
				if len > bestLen then
					matchStart = curMatch
					bestLen = len
					if len >= niceMatch then
						break
					end
					scanEnd = buffer.readu16(text, strStart + bestLen - 1)
				end
			end
			curMatch = chain[band(curMatch, W_MASK) + 1]
			chainLength -= 1
		until curMatch <= limit or chainLength == 0
		return math.min(bestLen, lookahead)
	end

	-- zlib's fill_window reads into a 64K window, and once the string is near its end drops the first 32K. The window
	-- itself isn't needed, but where it starts is: position 0 of it reads as "no match".
	local filled = math.min(n, 2 * W_SIZE)
	local function fillWindow(strStart: number)
		if filled - strStart >= MIN_LOOKAHEAD then
			return
		end
		if strStart - base >= W_SIZE + MAX_DIST then
			base += W_SIZE
		end
		filled = math.min(n, base + 2 * W_SIZE)
	end

	local i = 0
	-- Where it last let a host rest.
	local rested = 0
	local function rest()
		if i - rested >= REST_BYTES then
			rested = i
			Threads().rest()
		end
	end
	if config.slow then
		-- Lazy matching: a match is taken only if the next position hasn't a longer one.
		local matchLength = MIN_MATCH - 1
		local matchAvailable = false
		-- insertString in place: every string is added, one after another, so each hash comes from the one before.
		local lastString = n - MIN_MATCH
		local hash = if n >= 2 then bit32.bxor(lshift(buffer.readu8(data, 0), 5), buffer.readu8(data, 1)) else 0
		while i < n do
			rest()
			if filled - i < MIN_LOOKAHEAD then
				fillWindow(i)
			end
			local hashHead = -1
			if i <= lastString then
				hash = band(bit32.bxor(lshift(hash, 5), buffer.readu8(data, i + 2)), HASH_MASK)
				hashHead = head[hash + 1]
				prev[band(i, W_MASK) + 1] = hashHead
				head[hash + 1] = i
			end
			local prevLength, prevMatch = matchLength, matchStart
			matchLength = MIN_MATCH - 1
			if hashHead > base and prevLength < maxLazy and i - hashHead <= MAX_DIST then
				matchLength = longestMatch(i, hashHead, prevLength)
				if matchLength == MIN_MATCH and i - matchStart > TOO_FAR then
					matchLength = MIN_MATCH - 1
				end
			end
			if prevLength >= MIN_MATCH and matchLength <= prevLength then
				local full = tally(i - 1 - prevMatch, prevLength - MIN_MATCH)
				local stop = i - 1 + prevLength
				for k = i + 1, math.min(stop - 1, lastString) do
					hash = band(bit32.bxor(lshift(hash, 5), buffer.readu8(data, k + 2)), HASH_MASK)
					prev[band(k, W_MASK) + 1] = head[hash + 1]
					head[hash + 1] = k
				end
				matchAvailable = false
				matchLength = MIN_MATCH - 1
				i = stop
				if full then
					flushBlock(i, 0)
				end
			elseif matchAvailable then
				-- tally(0, the byte before) in place
				local byte = buffer.readu8(data, i - 1)
				buffer.writeu32(syms, symNext * 4, byte * 65536)
				symNext += 1
				lFreq[byte + 1] += 1
				if symNext == SYM_END then
					flushBlock(i, 0)
				end
				i += 1
			else
				matchAvailable = true
				i += 1
			end
		end
		if matchAvailable then
			tally(0, buffer.readu8(data, i - 1))
		end
	else
		while i < n do
			rest()
			fillWindow(i)
			local hashHead = -1
			if n - i >= MIN_MATCH then
				hashHead = insertString(i)
			end
			local matchLength = 0
			if hashHead > base and i - hashHead <= MAX_DIST then
				matchLength = longestMatch(i, hashHead, MIN_MATCH - 1)
			end
			local full
			if matchLength >= MIN_MATCH then
				full = tally(i - matchStart, matchLength - MIN_MATCH)
				-- Only a short match's strings are added.
				if matchLength <= maxLazy and n - i - matchLength >= MIN_MATCH then
					for k = i + 1, i + matchLength - 1 do
						insertString(k)
					end
				end
				i += matchLength
			else
				full = tally(0, buffer.readu8(data, i))
				i += 1
			end
			if full then
				flushBlock(i, 0)
			end
		end
	end
	flushBlock(n, 1)
end

-- Deflates `data` into a zlib stream at a level from 0 to 9 (default 6). 0 stores it. `data` mustn't
-- change until this returns.
function Zlib.deflate(data: buffer, level: number?): buffer
	local n = buffer.len(data)
	local lvl = level or 6
	if lvl < 0 or lvl > 9 or lvl % 1 ~= 0 then
		error("zlib: invalid compression level", 2)
	end
	local w: Writer = { out = buffer.create(math.max(64, n // 2 + 64)), len = 0, bitBuf = 0, bitCount = 0 }
	-- zlib header: deflate with a 32K window; FLEVEL says roughly how hard it tried.
	put(w, 0x78, 8)
	put(w, if lvl < 2 then 0x01 elseif lvl < 6 then 0x5e elseif lvl == 6 then 0x9c else 0xda, 8)

	if lvl == 0 then
		local at = 0
		repeat
			local len = math.min(65535, n - at)
			storedBlock(w, data, at, len, if at + len >= n then 1 else 0)
			at += len
		until at >= n
	else
		compress(w, data, lvl)
	end

	flushByte(w)
	local adler = Zlib.adler32(data)
	for shift = 24, 0, -8 do
		put(w, band(rshift(adler, shift), 0xff), 8)
	end
	local result = buffer.create(w.len)
	buffer.copy(result, 0, w.out, 0, w.len)
	return result
end

return table.freeze(Zlib)
