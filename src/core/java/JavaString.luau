--!strict
-- Rodustry: original file (GPL-3.0).
-- A Java String's chars, its UTF-16 code units, to and from a Luau string, for code that works on them as Java's does
-- (DataOutputStream.writeUTF, DataInputStream.readUTF). The port holds a Java String as a Luau string in UTF-8, as
-- tools/json.luau decodes Java's text: a surrogate pair is the one 4-byte sequence of its code point, and a lone
-- surrogate (which Java allows, and UTF-8 doesn't) is the 3-byte sequence UTF-8 would give its value, ED A0 80 for
-- U+D800. A Luau string that isn't UTF-8 in that sense reads as one char per byte, as Obj.utf16 reads it.
--
-- Chars live in a buffer, each a u16 at byte 2 * i, so a char[] costs no table: toChars fills one, fromChars reads one.

local Character = require("./Character")
local WordBreak = require("./WordBreak")

local JavaString = {}

local byte = string.byte
local readu16, writeu16, writeu8 = buffer.readu16, buffer.writeu16, buffer.writeu8

-- A buffer of at least `size` bytes: `into` itself when it is long enough.
local function atLeast(into: buffer?, size: number): buffer
	if into ~= nil and buffer.len(into) >= size then
		return into
	end
	return buffer.create(math.max(size, 16))
end

-- The UTF-16 chars of s, as Java holds it, into a buffer (`into` when it is long enough, else a new one): returns the
-- buffer and the number of chars, Java's s.length().
function JavaString.toChars(s: string, into: buffer?): (buffer, number)
	local n = #s
	local chars = atLeast(into, 2 * n)
	local count = 0
	local i = 1
	while i <= n do
		local b0 = byte(s, i)
		local unit, extra
		if b0 < 0x80 then
			writeu16(chars, 2 * count, b0)
			count += 1
			i += 1
			continue
		elseif b0 >= 0xc2 and b0 <= 0xdf then
			extra = 1
			unit = b0 - 0xc0
		elseif b0 >= 0xe0 and b0 <= 0xef then
			extra = 2
			unit = b0 - 0xe0
		elseif b0 >= 0xf0 and b0 <= 0xf4 then
			extra = 3
			unit = b0 - 0xf0
		else
			break
		end
		if i + extra > n then
			break
		end
		local ok = true
		for k = 1, extra do
			local b = byte(s, i + k)
			if b < 0x80 or b > 0xbf then
				ok = false
				break
			end
			unit = unit * 64 + (b - 0x80)
		end
		-- Overlong forms, and code points past U+10FFFF.
		if not ok or (extra == 2 and unit < 0x800) or (extra == 3 and (unit < 0x10000 or unit > 0x10ffff)) then
			break
		end
		if unit >= 0x10000 then
			unit -= 0x10000
			writeu16(chars, 2 * count, 0xd800 + unit // 0x400)
			writeu16(chars, 2 * count + 2, 0xdc00 + unit % 0x400)
			count += 2
		else
			writeu16(chars, 2 * count, unit)
			count += 1
		end
		i += extra + 1
	end
	if i <= n then
		-- Not UTF-8: one char per byte.
		for k = 1, n do
			writeu16(chars, 2 * (k - 1), byte(s, k))
		end
		count = n
	end
	return chars, count
end

local out = buffer.create(256)

-- Java's new String(chars, offset, count): the Luau string of `count` chars from char `offset` of the buffer. A high
-- surrogate followed by a low one is their code point; any other surrogate stands alone.
function JavaString.fromChars(chars: buffer, offset: number, count: number): string
	if buffer.len(out) < 3 * count then
		out = buffer.create(3 * count)
	end
	local n = 0
	local i = offset
	local stop = offset + count
	while i < stop do
		local c = readu16(chars, 2 * i)
		i += 1
		if c < 0x80 then
			writeu8(out, n, c)
			n += 1
		elseif c < 0x800 then
			writeu8(out, n, 0xc0 + c // 64)
			writeu8(out, n + 1, 0x80 + c % 64)
			n += 2
		else
			if c >= 0xd800 and c <= 0xdbff and i < stop then
				local low = readu16(chars, 2 * i)
				if low >= 0xdc00 and low <= 0xdfff then
					i += 1
					local cp = 0x10000 + (c - 0xd800) * 0x400 + (low - 0xdc00)
					writeu8(out, n, 0xf0 + cp // 0x40000)
					writeu8(out, n + 1, 0x80 + (cp // 0x1000) % 64)
					writeu8(out, n + 2, 0x80 + (cp // 64) % 64)
					writeu8(out, n + 3, 0x80 + cp % 64)
					n += 4
					continue
				end
			end
			writeu8(out, n, 0xe0 + c // 0x1000)
			writeu8(out, n + 1, 0x80 + (c // 64) % 64)
			writeu8(out, n + 2, 0x80 + c % 64)
			n += 3
		end
	end
	return buffer.readstring(out, 0, n)
end

-- Java's s.length(): the number of UTF-16 chars in s.
function JavaString.length(s: string): number
	-- ASCII has a char for each byte.
	if string.find(s, "[\128-\255]") == nil then
		return #s
	end
	local _, count = JavaString.toChars(s)
	return count
end

-- Java's s.codePoints(): a pair of surrogates is one, and a surrogate on its own is itself. Whether s is text at all is
-- the second result: one that isn't gives a char for each byte.
function JavaString.codePoints(s: string): ({ number }, boolean)
	local chars, count = JavaString.toChars(s)
	local points = table.create(count)
	local i = 0
	while i < count do
		local c = readu16(chars, 2 * i)
		i += 1
		if c >= 0xd800 and c <= 0xdbff and i < count then
			local low = readu16(chars, 2 * i)
			if low >= 0xdc00 and low <= 0xdfff then
				i += 1
				c = 0x10000 + (c - 0xd800) * 0x400 + (low - 0xdc00)
			end
		end
		table.insert(points, c)
	end
	-- Text with a byte past ASCII has fewer chars than bytes.
	return points, count < #s or string.find(s, "[\128-\255]") == nil
end

-- Java's s.getBytes(UTF_8), as a Luau string of the bytes: the string's UTF-8, with '?' for a surrogate that isn't half
-- of a pair.
function JavaString.getBytes(s: string): string
	if utf8.len(s) then
		return s
	end
	local units, count = JavaString.toChars(s)
	local i = 0
	while i < count do
		local unit = readu16(units, 2 * i)
		if unit >= 0xd800 and unit < 0xe000 then
			local low = if unit < 0xdc00 and i + 1 < count then readu16(units, 2 * i + 2) else 0
			if low >= 0xdc00 and low < 0xe000 then
				i += 1
			else
				writeu16(units, 2 * i, 0x3f)
			end
		end
		i += 1
	end
	return JavaString.fromChars(units, 0, count)
end

local REPLACEMENT_CHAR = utf8.char(0xfffd)

-- Java's new String(bytes, UTF_8): each malformed sequence as U+FFFD. One is a byte that can't start a sequence, the
-- longest start of one that stops short, or a whole three bytes that would be a surrogate (Java reads 0xED's second
-- byte as any other's, and finds the surrogate after).
function JavaString.fromBytes(raw: string): string
	if utf8.len(raw) then
		return raw
	end
	local parts = {}
	local i, n = 1, #raw
	while i <= n do
		local b = string.byte(raw, i)
		-- How many bytes the sequence b starts takes, and the range its second byte must be in.
		local size, low, high = 0, 0x80, 0xbf
		if b < 0x80 then
			size = 1
		elseif b >= 0xc2 and b <= 0xdf then
			size = 2
		elseif b >= 0xe0 and b <= 0xef then
			size = 3
			if b == 0xe0 then
				low = 0xa0
			end
		elseif b >= 0xf0 and b <= 0xf4 then
			size = 4
			if b == 0xf0 then
				low = 0x90
			elseif b == 0xf4 then
				high = 0x8f
			end
		end
		-- How many of them are there: the lead, then a second in low..high, then the rest in 0x80..0xbf.
		local good = 1
		local second = string.byte(raw, i + 1)
		if size > 1 and second ~= nil and second >= low and second <= high then
			good = 2
			while good < size do
				local c = string.byte(raw, i + good)
				if c == nil or c < 0x80 or c > 0xbf then
					break
				end
				good += 1
			end
		end
		local surrogate = b == 0xed and good == 3 and (second :: number) >= 0xa0
		table.insert(
			parts,
			if good == size and not surrogate then string.sub(raw, i, i + size - 1) else REPLACEMENT_CHAR
		)
		i += good
	end
	return table.concat(parts)
end

-- The code point that the char at i is half of, and whether that char is its first half; the char alone if it is no half.
local function pointAt(chars: buffer, i: number, count: number): (number, boolean)
	local c = readu16(chars, 2 * i)
	if c >= 0xdc00 and c < 0xe000 and i > 0 then
		local high = readu16(chars, 2 * i - 2)
		if high >= 0xd800 and high < 0xdc00 then
			return 0x10000 + (high - 0xd800) * 0x400 + (c - 0xdc00), false
		end
	elseif c >= 0xd800 and c < 0xdc00 and i + 1 < count then
		local low = readu16(chars, 2 * i + 2)
		if low >= 0xdc00 and low < 0xe000 then
			return 0x10000 + (c - 0xd800) * 0x400 + (low - 0xdc00), true
		end
	end
	return c, false
end

-- 0 if two code points' uppercases, or the lowercases of those, are the same, and else those lowercases' difference.
local function comparePoints(x: number, y: number): number
	x, y = Character.toUpperCase(x), Character.toUpperCase(y)
	return if x == y then 0 else Character.toLowerCase(x) - Character.toLowerCase(y)
end

-- Whether every char is Latin-1, as Java stores such a string.
local function isLatin1(chars: buffer, count: number): boolean
	for i = 0, count - 1 do
		if readu16(chars, 2 * i) > 0xff then
			return false
		end
	end
	return true
end

-- Java's StringUTF16.compareToCI: chars, and where two differ, the code points they are part of, but their chars alone
-- beside a string of Latin-1.
local function compareIgnoringCase(ca: buffer, count: number, cb: buffer, other: number): number
	local i, j = 0, 0
	while i < count and j < other do
		local x, y = readu16(ca, 2 * i), readu16(cb, 2 * j)
		if x ~= y and comparePoints(x, y) ~= 0 then
			if isLatin1(ca, count) or isLatin1(cb, other) then
				return comparePoints(x, y)
			end
			local px, wholeX = pointAt(ca, i, count)
			local py, wholeY = pointAt(cb, j, other)
			local difference = comparePoints(px, py)
			if difference ~= 0 then
				return difference
			end
			i += if wholeX then 1 else 0
			j += if wholeY then 1 else 0
		end
		i += 1
		j += 1
	end
	return count - other
end

-- Java's a.equalsIgnoreCase(b): the same chars, or code points whose uppercases, or the lowercases of those, are the same.
function JavaString.equalsIgnoreCase(a: string, b: string): boolean
	if a == b then
		return true
	end
	local ca, count = JavaString.toChars(a)
	local cb, other = JavaString.toChars(b)
	return count == other and compareIgnoringCase(ca, count, cb, other) == 0
end

-- s.substring(from, to), to its end without a to. Both count chars from 0.
function JavaString.substring(s: string, from: number, to: number?): string
	local units, n = JavaString.toChars(s)
	local stop = to or n
	if from < 0 or stop > n or from > stop then
		error(`StringIndexOutOfBoundsException: begin {from}, end {stop}, length {n}`, 0)
	end
	return JavaString.fromChars(units, from, stop - from)
end

-- String.CASE_INSENSITIVE_ORDER, and a.compareToIgnoreCase(b): by the first code points that differ in the lowercase of
-- their uppercase, and then by length. Below 0 if a is first, and what Java gives.
function JavaString.compareToIgnoreCase(a: string, b: string): number
	local ca, count = JavaString.toChars(a)
	local cb, other = JavaString.toChars(b)
	return compareIgnoringCase(ca, count, cb, other)
end

-- s.trim(): without the chars up to a space at both ends.
function JavaString.trim(s: string): string
	local first, last = 1, #s
	while first <= last and string.byte(s, first) <= 32 do
		first += 1
	end
	while last >= first and string.byte(s, last) <= 32 do
		last -= 1
	end
	return string.sub(s, first, last)
end

local CAPITAL_SIGMA, FINAL_SIGMA, SMALL_SIGMA = 0x3a3, 0x3c2, 0x3c3

-- s.toLowerCase(), in a locale without Turkish or Lithuanian rules (Locale.ROOT, en).
function JavaString.toLowerCase(s: string): string
	local chars, isText = JavaString.codePoints(s)
	if not isText then
		return string.lower(s)
	end
	local lower = {}
	for i, ch in chars do
		if ch == 0x130 then
			lower[i] = "i" .. utf8.char(0x307) -- a dot above, on its own
		elseif ch == CAPITAL_SIGMA then
			lower[i] = utf8.char(if WordBreak.endsWord(chars, i) then FINAL_SIGMA else SMALL_SIGMA)
		else
			lower[i] = utf8.char(Character.toLowerCase(ch))
		end
	end
	return table.concat(lower)
end

-- The code points whose upper case is more than one (Unicode's SpecialCasing). The Greek ones from U+1F80 to U+1FAF, with an
-- iota below, are a rule in toUpperCase: the capital, and a capital iota.
-- stylua: ignore
local UPPER: { [number]: { number } } = {
	[0xdf] = { 0x53, 0x53 }, [0x149] = { 0x2bc, 0x4e }, [0x1f0] = { 0x4a, 0x30c }, [0x390] = { 0x399, 0x308, 0x301 },
	[0x3b0] = { 0x3a5, 0x308, 0x301 }, [0x587] = { 0x535, 0x552 }, [0x1e96] = { 0x48, 0x331 },
	[0x1e97] = { 0x54, 0x308 }, [0x1e98] = { 0x57, 0x30a }, [0x1e99] = { 0x59, 0x30a }, [0x1e9a] = { 0x41, 0x2be },
	[0x1f50] = { 0x3a5, 0x313 }, [0x1f52] = { 0x3a5, 0x313, 0x300 }, [0x1f54] = { 0x3a5, 0x313, 0x301 },
	[0x1f56] = { 0x3a5, 0x313, 0x342 }, [0x1fb2] = { 0x1fba, 0x399 }, [0x1fb3] = { 0x391, 0x399 },
	[0x1fb4] = { 0x386, 0x399 }, [0x1fb6] = { 0x391, 0x342 }, [0x1fb7] = { 0x391, 0x342, 0x399 },
	[0x1fbc] = { 0x391, 0x399 }, [0x1fc2] = { 0x1fca, 0x399 }, [0x1fc3] = { 0x397, 0x399 }, [0x1fc4] = { 0x389, 0x399 },
	[0x1fc6] = { 0x397, 0x342 }, [0x1fc7] = { 0x397, 0x342, 0x399 }, [0x1fcc] = { 0x397, 0x399 },
	[0x1fd2] = { 0x399, 0x308, 0x300 }, [0x1fd3] = { 0x399, 0x308, 0x301 }, [0x1fd6] = { 0x399, 0x342 },
	[0x1fd7] = { 0x399, 0x308, 0x342 }, [0x1fe2] = { 0x3a5, 0x308, 0x300 }, [0x1fe3] = { 0x3a5, 0x308, 0x301 },
	[0x1fe4] = { 0x3a1, 0x313 }, [0x1fe6] = { 0x3a5, 0x342 }, [0x1fe7] = { 0x3a5, 0x308, 0x342 },
	[0x1ff2] = { 0x1ffa, 0x399 }, [0x1ff3] = { 0x3a9, 0x399 }, [0x1ff4] = { 0x38f, 0x399 }, [0x1ff6] = { 0x3a9, 0x342 },
	[0x1ff7] = { 0x3a9, 0x342, 0x399 }, [0x1ffc] = { 0x3a9, 0x399 }, [0xfb00] = { 0x46, 0x46 },
	[0xfb01] = { 0x46, 0x49 }, [0xfb02] = { 0x46, 0x4c }, [0xfb03] = { 0x46, 0x46, 0x49 },
	[0xfb04] = { 0x46, 0x46, 0x4c }, [0xfb05] = { 0x53, 0x54 }, [0xfb06] = { 0x53, 0x54 }, [0xfb13] = { 0x544, 0x546 },
	[0xfb14] = { 0x544, 0x535 }, [0xfb15] = { 0x544, 0x53b }, [0xfb16] = { 0x54e, 0x546 }, [0xfb17] = { 0x544, 0x53d },
}
local GREEK_FIRST, GREEK_LAST, CAPITAL_IOTA = 0x1f80, 0x1faf, 0x399
local GREEK_CAPITALS = { 0x1f08, 0x1f28, 0x1f68 }

-- s.toUpperCase(), in a locale without Turkish or Lithuanian rules (Locale.ROOT, en).
function JavaString.toUpperCase(s: string): string
	local chars, isText = JavaString.codePoints(s)
	if not isText then
		return string.upper(s)
	end
	local upper = {}
	for _, ch in chars do
		local many = UPPER[ch]
		if many ~= nil then
			table.insert(upper, utf8.char(table.unpack(many)))
		elseif ch >= GREEK_FIRST and ch <= GREEK_LAST then
			local place = ch - GREEK_FIRST
			table.insert(upper, utf8.char(GREEK_CAPITALS[place // 16 + 1] + place % 8, CAPITAL_IOTA))
		else
			table.insert(upper, utf8.char(Character.toUpperCase(ch)))
		end
	end
	return table.concat(upper)
end

return table.freeze(JavaString)
