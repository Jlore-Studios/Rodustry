--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/Strings.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: partial: all but lowercasing a capital sigma (U+03A3).
--
-- Arc's string utilities: the number parsers, which never throw on bad text; the text helpers (stripColors, format,
-- join, the case converters, levenshtein, fixed and its kin, sanitizeFilename, sanitizeVersion and the rest); the
-- error helpers; and sha256, deflate and the charsets.
--
-- The translation:
-- - A string is read as Java holds it, as UTF-16 code units: lengths, indices (from 0, as Java's), substrings and
--   searches count those, and a char is a unit's number (0 to 0xffff). A Luau string is UTF-8, but for a surrogate
--   that isn't half of a pair, which only a cut through a pair makes (truncate's), held as UTF-8 would write its
--   number (WTF-8). Bytes that are neither read as one unit each, as Obj.utf16 reads them. A digit is whatever Java's
--   Character.digit takes and a case is Character's (src/core/java/Character.luau), Unicode's others among them. A
--   range past the string's end errors, as Java's charAt does.
-- - Where Java writes a String as bytes (sha256, encode, deflate), a surrogate that isn't half of a pair is '?', as
--   Java's getBytes writes it; undeflate reads its bytes as Java's new String(bytes, UTF_8) does, U+FFFD for each
--   malformed sequence.
-- - A byte[] is a Luau array of Java's signed bytes (-128 to 127); a long is hi, lo (Long.luau); a Charset is its
--   name (utf8 is "UTF-8", ascii "US-ASCII"); a Throwable is src/core/java/Throwable.luau's stand-in; Object... is a
--   Luau array, whose n, if set, counts trailing nils.
-- - A StringBuilder Java returns is its text: fixedBuilder returns fixed's string, and replace(builder, find,
--   replace) returns builder's text with the replacements, where Java changes the builder and returns it.
-- - Java's overloads by arity are one function each: parseInt(s), parseInt(s, defaultValue), parseInt(s, radix,
--   defaultValue) and parseInt(s, radix, defaultValue, start, end); parseLong(s, default), parseLong(s, radix,
--   default) and parseLong(s, radix, start, end, default), whose default and result are longs; parseFloat(s) and
--   parseFloat(s, defaultValue); truncate(s, length, ellipsis?); neatError(e, stacktrace?); parseColor(s,
--   defaultValue?), whose one-argument form's default is a new Color. join(separator, strings) takes an array (Java's
--   String...) or any Iterable of strings, such as a Seq. Renamed: count(CharSequence, char) is countChar, and
--   replace(StringBuilder, char, String) is replaceChar.
-- - The parsers work in Java's int and long arithmetic step for step: the long ones through Long, so a long's 64 bits
--   are exact, and parseDouble rounds where Java's long-to-double conversions do. fixed, autoFixed and
--   biasedLevenshtein round each float step as Java's do.
-- - matches and biasedLevenshtein lowercase whole strings as Java's String.toLowerCase does in a locale without
--   Turkish or Lithuanian rules (Locale.ROOT, en): by code point, and U+0130 as "i" and U+0307. Java lowercases a
--   capital sigma by its place in a word, which takes Java's word BreakIterator: that is not yet ported, so lowercasing
--   text with one errors.
-- - count(str, "") and replace(builder, "", replace) loop forever in Java; here they error. undeflate errors on a
--   stream that stops short, where Java's would wait for more forever.
-- - deflate writes Zlib's bytes, not Java's Deflater's; undeflate reads either.
local Character = require("../../java/Character")
local Color = require("../graphics/Color")
local Colors = require("../graphics/Colors")
local Long = require("../../java/Long")
local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local Seq = require("../struct/Seq")
local Throwable = require("../../java/Throwable")
local Zlib = require("../../java/Zlib")

local Strings = {}

local INT_MIN = -2147483648
local INT_MAX = 2147483647
-- Long.MIN_VALUE and Long.MAX_VALUE, hi and lo.
local LONG_MIN_HI, LONG_MIN_LO = 0x80000000, 0
local LONG_MAX_HI, LONG_MAX_LO = 0x7fffffff, 0xffffffff

local CHAR_PLUS, CHAR_MINUS, CHAR_DOT = 43, 45, 46
local CHAR_0, CHAR_9 = 48, 57
local CHAR_UPPER_E, CHAR_LOWER_E, CHAR_UPPER_F, CHAR_LOWER_F = 69, 101, 70, 102

-- (-Integer.MAX_VALUE) / 36, in Java's truncating division.
local LIMIT_FOR_MAX_RADIX = Num.idiv(-INT_MAX, 36)

-- A string's bytes as chars, one each, as Obj.utf16 reads what isn't UTF-8.
local function byteUnits(s: string): { number }
	local units = table.create(#s)
	for i = 1, #s do
		units[i] = string.byte(s, i)
	end
	return units
end

-- A Java String's chars: its UTF-16 code units. A Luau string is UTF-8, except that a surrogate that isn't half of a
-- pair is held as UTF-8 would write its number (WTF-8). Bytes that are neither read as one unit each.
local function chars(s: string): { number }
	if Obj.isAscii(s) then
		return byteUnits(s)
	end
	local n = #s
	local units = table.create(n)
	local i = 1
	while i <= n do
		local b = string.byte(s, i)
		local size, cp
		if b < 0x80 then
			size, cp = 1, b
		elseif b >= 0xc2 and b < 0xe0 then
			size, cp = 2, b - 0xc0
		elseif b >= 0xe0 and b < 0xf0 then
			size, cp = 3, b - 0xe0
		elseif b >= 0xf0 and b < 0xf5 then
			size, cp = 4, b - 0xf0
		else
			return byteUnits(s)
		end
		for k = 1, size - 1 do
			local c = string.byte(s, i + k)
			if c == nil or c < 0x80 or c > 0xbf then
				return byteUnits(s)
			end
			cp = cp * 64 + c - 0x80
		end
		-- The shortest form only, and nothing past U+10FFFF.
		if size == 3 and cp < 0x800 or size == 4 and (cp < 0x10000 or cp > 0x10ffff) then
			return byteUnits(s)
		end
		if cp >= 0x10000 then
			cp -= 0x10000
			table.insert(units, 0xd800 + cp // 0x400)
			table.insert(units, 0xdc00 + cp % 0x400)
		else
			table.insert(units, cp)
		end
		i += size
	end
	return units
end

-- Java's s.charAt(i), which throws past either end.
local function charAt(units: { number }, i: number): number
	if i < 0 or i >= #units then
		error(`StringIndexOutOfBoundsException: Index {i} out of bounds for length {#units}`, 3)
	end
	return units[i + 1]
end

local function isLongMin(hi: number, lo: number): boolean
	return hi == LONG_MIN_HI and lo == LONG_MIN_LO
end

-- The string of units: a surrogate pair as its code point, any other unit as itself.
local function fromUnits(units: { number }): string
	local parts = {}
	local i = 1
	while i <= #units do
		local unit = units[i]
		local nextUnit = units[i + 1]
		if unit >= 0xd800 and unit < 0xdc00 and nextUnit and nextUnit >= 0xdc00 and nextUnit < 0xe000 then
			table.insert(parts, utf8.char(0x10000 + (unit - 0xd800) * 0x400 + nextUnit - 0xdc00))
			i += 2
		else
			table.insert(parts, utf8.char(unit))
			i += 1
		end
	end
	return table.concat(parts)
end

-- The units of a, then those of b.
local function concatUnits(a: { number }, b: { number }): { number }
	local out = table.clone(a)
	table.move(b, 1, #b, #out + 1, out)
	return out
end

-- Java's String.getBytes(UTF_8): the string's UTF-8, with '?' for a surrogate that isn't half of a pair.
local function javaBytes(s: string): string
	if utf8.len(s) then
		return s
	end
	local units = chars(s)
	for i, unit in units do
		if unit >= 0xd800 and unit < 0xe000 then
			local high = unit < 0xdc00
			local partner = if high then units[i + 1] else units[i - 1]
			local paired = partner ~= nil
				and (if high then partner >= 0xdc00 and partner < 0xe000 else partner >= 0xd800 and partner < 0xdc00)
			if not paired then
				units[i] = 0x3f
			end
		end
	end
	return fromUnits(units)
end

-- The index, from 0, of the first run of units equal to target at or after from, or -1: Java's indexOf.
local function indexOf(units: { number }, target: { number }, from: number): number
	for i = math.max(from, 0), #units - #target do
		local found = true
		for k = 1, #target do
			if units[i + k] ~= target[k] then
				found = false
				break
			end
		end
		if found then
			return i
		end
	end
	return -1
end

local function startsWith(units: { number }, prefix: { number }): boolean
	if #prefix > #units then
		return false
	end
	for k = 1, #prefix do
		if units[k] ~= prefix[k] then
			return false
		end
	end
	return true
end

local CHAR_DOTTED_CAPITAL_I, CHAR_CAPITAL_SIGMA = 0x130, 0x3a3

-- Java's String.toLowerCase, in a locale without Turkish or Lithuanian rules (Locale.ROOT, en): each code point's
-- lowercase, and U+0130 as "i" and U+0307.
local function toLowerCase(units: { number }): { number }
	local out = table.create(#units)
	local i = 1
	while i <= #units do
		local cp = units[i]
		local size = 1
		local low = units[i + 1]
		if cp >= 0xd800 and cp < 0xdc00 and low and low >= 0xdc00 and low < 0xe000 then
			cp = 0x10000 + (cp - 0xd800) * 0x400 + low - 0xdc00
			size = 2
		end
		if cp == CHAR_DOTTED_CAPITAL_I then
			table.insert(out, 0x69)
			table.insert(out, 0x307)
		elseif cp == CHAR_CAPITAL_SIGMA then
			error("Not yet ported: lowercasing a capital sigma, which Java does by its place in a word", 3)
		else
			local lower = Character.toLowerCase(cp)
			if lower >= 0x10000 then
				lower -= 0x10000
				table.insert(out, 0xd800 + lower // 0x400)
				table.insert(out, 0xdc00 + lower % 0x400)
			else
				table.insert(out, lower)
			end
		end
		i += size
	end
	return out
end

-- Java's StringIndexOutOfBoundsException for s.substring(0, finish).
local function checkSubstring(finish: number, length: number)
	if finish < 0 then
		error(`StringIndexOutOfBoundsException: begin 0, end {finish}, length {length}`, 3)
	end
end

Strings.utf8 = "UTF-8"
Strings.ascii = "US-ASCII"

-- SHA-256's round constants and first hash.
local SHA_K = table.freeze({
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
})
local SHA_H = table.freeze({
	0x6a09e667,
	0xbb67ae85,
	0x3c6ef372,
	0xa54ff53a,
	0x510e527f,
	0x9b05688c,
	0x1f83d9ab,
	0x5be0cd19,
})
local TWO32 = 4294967296

-- The SHA-256 hash of the string's UTF-8 bytes (Java's MessageDigest "SHA-256"), as 32 signed bytes.
function Strings.sha256(str: string): { number }
	local bxor, band, rrotate, rshift = bit32.bxor, bit32.band, bit32.rrotate, bit32.rshift
	local bytes = javaBytes(str)
	local length = #bytes
	-- The message, a 1 bit, zeros to 56 bytes past a multiple of 64, and its length in bits as 64 bits, big-endian.
	local total = length + 1 + (55 - length) % 64 + 8
	local message = buffer.create(total)
	buffer.writestring(message, 0, bytes)
	buffer.writeu8(message, length, 0x80)
	buffer.writeu32(message, total - 8, bit32.byteswap(length * 8 // TWO32))
	buffer.writeu32(message, total - 4, bit32.byteswap(length * 8 % TWO32))
	local hash = table.clone(SHA_H)
	local w = table.create(64, 0)
	for chunk = 0, total - 1, 64 do
		for i = 1, 16 do
			w[i] = bit32.byteswap(buffer.readu32(message, chunk + (i - 1) * 4))
		end
		for i = 17, 64 do
			local w15, w2 = w[i - 15], w[i - 2]
			local s0 = bxor(rrotate(w15, 7), rrotate(w15, 18), rshift(w15, 3))
			local s1 = bxor(rrotate(w2, 17), rrotate(w2, 19), rshift(w2, 10))
			w[i] = (w[i - 16] + s0 + w[i - 7] + s1) % TWO32
		end
		local a, b, c, d, e, f, g, h = table.unpack(hash)
		for i = 1, 64 do
			local s1 = bxor(rrotate(e, 6), rrotate(e, 11), rrotate(e, 25))
			local ch = bxor(band(e, f), band(bit32.bnot(e), g))
			local temp1 = (h + s1 + ch + SHA_K[i] + w[i]) % TWO32
			local s0 = bxor(rrotate(a, 2), rrotate(a, 13), rrotate(a, 22))
			local maj = bxor(band(a, b), band(a, c), band(b, c))
			h, g, f, e, d, c, b, a = g, f, e, (d + temp1) % TWO32, c, b, a, (temp1 + s0 + maj) % TWO32
		end
		for i, v in { a, b, c, d, e, f, g, h } do
			hash[i] = (hash[i] + v) % TWO32
		end
	end
	local out = table.create(32)
	for _, word in hash do
		for shift = 24, 0, -8 do
			local byte = band(rshift(word, shift), 0xff)
			table.insert(out, if byte >= 128 then byte - 256 else byte)
		end
	end
	return out
end

-- The units formatByteCount steps through, kilo to exa.
local BYTE_UNITS = "kMGTPE"

-- A byte count, a long (hi, lo), for people: "999 B", "1.0 kB", "-2.6 MB".
function Strings.formatByteCount(hi: number, lo: number): string
	if Long.compare(hi, lo, Long.fromNumber(-1000)) > 0 and Long.compare(hi, lo, 0, 1000) < 0 then
		return Long.toDecimal(hi, lo) .. " B"
	end
	local unit = 1
	while Long.compare(hi, lo, Long.fromNumber(-999950)) <= 0 or Long.compare(hi, lo, 0, 999950) >= 0 do
		hi, lo = Long.div(hi, lo, 0, 1000)
		unit += 1
	end
	-- Java's String.format("%.1f %cB", bytes / 1000.0, unit). Under 999950 either way, bytes / 1000.0 prints as that
	-- decimal exactly, and Java's %.1f rounds its digits half up: whole tenths of |bytes| + 50 hundredths.
	local bytes = Long.toNumber(hi, lo)
	local tenths = (math.abs(bytes) + 50) // 100
	local sign = if bytes < 0 then "-" else ""
	return `{sign}{tenths // 10}.{tenths % 10} {string.sub(BYTE_UNITS, unit, unit)}B`
end

-- Two uppercase hex digits for each byte.
function Strings.bytesToHex(bytes: { number }): string
	local parts = table.create(#bytes)
	for i, b in bytes do
		parts[i] = string.format("%02X", b % 256)
	end
	return table.concat(parts)
end

-- What follows the last '.', or "".
function Strings.getFileExtension(path: string): string
	return string.match(path, "%.([^.]*)$") or ""
end

-- What follows the last '/'.
function Strings.getFileName(path: string): string
	return string.match(path, "[^/]*$") :: string
end

function Strings.getFileNameWithoutExtension(path: string): string
	local name = Strings.getFileName(path)
	return string.match(name, "^(.*)%.[^.]*$") or name
end

-- Whether the name matches the query; case-insensitive. Always returns true if query is empty.
function Strings.matches(query: string?, name: string?): boolean
	if query == nil or query == "" then
		return true
	end
	return name ~= nil and indexOf(toLowerCase(chars(name)), toLowerCase(chars(query)), 0) ~= -1
end

-- How many of s's chars are c. Java's count(CharSequence, char).
function Strings.countChar(s: string, c: number): number
	local total = 0
	for _, unit in chars(s) do
		if unit == c then
			total += 1
		end
	end
	return total
end

-- s cut to its first length chars, and ellipsis after it if it was cut.
function Strings.truncate(s: string, length: number, ellipsis: string?): string
	local units = chars(s)
	if #units <= length then
		return s
	end
	checkSubstring(length, #units)
	return fromUnits(concatUnits(table.move(units, 1, length, 1, {}), chars(ellipsis or "")))
end

-- e and each cause after it.
function Strings.getCauses(e: Throwable.Throwable?): Seq.Seq
	local arr = Seq.new()
	while e ~= nil do
		arr:add(e)
		e = e:getCause()
	end
	return arr
end

-- The last cause's simple class name, and ": " and its message if it has one.
function Strings.getSimpleMessage(e: Throwable.Throwable): string
	local fcause = Strings.getFinalCause(e)
	local name = Throwable.simpleName(fcause.className)
	local message = fcause:getMessage()
	return if message == nil then name else `{name}: {message}`
end

-- Each cause's simple class name and message, as getSimpleMessage writes them, joined by " -> ".
function Strings.getSimpleMessages(e: Throwable.Throwable?): string
	local parts = {}
	while e ~= nil do
		local name = Throwable.simpleName(e.className)
		local message = e:getMessage()
		table.insert(parts, if message ~= nil then `{name}: {message}` else name)
		e = e:getCause()
	end
	return table.concat(parts, " -> ")
end

-- The message of the last cause that has one, or nil.
function Strings.getFinalMessage(e: Throwable.Throwable): string?
	local message = e:getMessage()
	local cause = e:getCause()
	while cause ~= nil do
		e = cause
		if e:getMessage() ~= nil then
			message = e:getMessage()
		end
		cause = e:getCause()
	end
	return message
end

function Strings.getFinalCause(e: Throwable.Throwable): Throwable.Throwable
	local cause = e:getCause()
	while cause ~= nil do
		e = cause
		cause = e:getCause()
	end
	return e
end

-- What printStackTrace writes.
function Strings.getStackTrace(e: Throwable.Throwable): string
	return e:printStackTrace()
end

-- A neat error message of a throwable, with its stack trace unless stacktrace is false: a "> Name: 'message'" line
-- for it and each cause, the class names without "Exception", and the frames as "Class.method: line", leaving out
-- reflection's.
function Strings.neatError(e: Throwable.Throwable?, stacktrace: boolean?): string
	local build = {}
	while e ~= nil do
		local name = string.gsub(e.className, "Exception", "")
		name = string.match(name, "[^.]*$") :: string
		table.insert(build, "> " .. name)
		local message = e:getMessage()
		if message ~= nil then
			table.insert(build, `: '{message}'`)
		end
		if stacktrace ~= false then
			for _, s in e:getStackTrace() do
				local className = s:getClassName()
				local simple = string.match(className, "[^.]*$") :: string
				if string.find(className, "MethodAccessor", 1, true) or simple == "Method" then
					continue
				end
				table.insert(build, `\n{simple}.{s:getMethodName()}: {s:getLineNumber()}`)
			end
		end
		table.insert(build, "\n")
		e = e:getCause()
	end
	return table.concat(build)
end

local CHAR_OPEN, CHAR_CLOSE, CHAR_HASH = 91, 93, 35

local function isHexDigit(ch: number): boolean
	return ch >= 48 and ch <= 57 or ch >= 97 and ch <= 102 or ch >= 65 and ch <= 70
end

-- Java's parseColorMarkup, on bytes from 0: the length of the color tag whose name starts at start, -1 if there is
-- none, or -2 for "[[". Every char it stops at is ASCII, which UTF-8 never uses inside another char, so the bytes
-- stand in for the chars.
local function parseColorMarkup(str: string, start: number, finish: number): number
	if start >= finish then
		return -1 -- String ended with "[".
	end
	local first = string.byte(str, start + 1)
	if first == CHAR_HASH then
		-- Parse hex color RRGGBBAA where AA is optional and defaults to 0xFF if less than 6 chars are used.
		for i = start + 1, finish - 1 do
			local ch = string.byte(str, i + 1)
			if ch == CHAR_CLOSE then
				if i < start + 2 or i > start + 9 then
					break -- Illegal number of hex digits.
				end
				return i - start
			end
			if not isHexDigit(ch) then
				break -- Unexpected character in hex color.
			end
		end
		return -1
	elseif first == CHAR_OPEN then
		return -2 -- "[[" is an escaped left square bracket.
	elseif first == CHAR_CLOSE then
		return 0 -- "[]" is a "pop" color tag.
	end
	-- Parse named color.
	for i = start + 1, finish - 1 do
		if string.byte(str, i + 1) == CHAR_CLOSE then
			if Colors.get(string.sub(str, start + 1, i)) == nil then
				return -1 -- Unknown color name.
			end
			return i - start
		end
	end
	return -1 -- Unclosed color tag.
end

-- The text without its color tags ("[red]", "[#ff0000]", "[]"), and "[[" as "[".
function Strings.stripColors(str: string): string
	local out = {}
	local i, n = 0, #str
	while i < n do
		local c = string.byte(str, i + 1)
		-- Possible color tag.
		if c == CHAR_OPEN then
			local length = parseColorMarkup(str, i + 1, n)
			if length >= 0 then
				i += length + 2
			else
				table.insert(out, "[")
				-- escaped string
				i += 1
			end
		else
			table.insert(out, string.char(c))
			i += 1
		end
	end
	return table.concat(out)
end

-- The text without the private use chars, U+E000 to U+F8FF, where fonts keep icons.
function Strings.stripGlyphs(str: string): string
	local out = {}
	for _, c in chars(str) do
		if c >= 0xe000 and c <= 0xf8ff then
			continue
		end
		table.insert(out, c)
	end
	return fromUnits(out)
end

-- How many times substring is in str, not overlapping. Java loops forever on an empty substring; this errors.
function Strings.count(str: string, substring: string): number
	local units, target = chars(str), chars(substring)
	if #target == 0 then
		error("count of an empty substring never ends in Java", 2)
	end
	local lastIndex, count = 0, 0
	while true do
		lastIndex = indexOf(units, target, lastIndex)
		if lastIndex == -1 then
			return count
		end
		count += 1
		lastIndex += #target
	end
end

-- The line terminators Java's regex '.' doesn't match.
local LINE_TERMINATORS = table.freeze({ [0x0a] = true, [0x0d] = true, [0x85] = true, [0x2028] = true, [0x2029] = true })
local RESERVED_NAMES = table.freeze({ CON = true, AUX = true, PRN = true, NUL = true })

-- Whether the whole name matches (CON|AUX|PRN|NUL|(COM[0-9])|(LPT[0-9]))((\..*$)|$), ignoring ASCII case, as Java's
-- CASE_INSENSITIVE does without UNICODE_CASE: a reserved name, then nothing, or a '.' and no line terminator.
local function isReservedFilename(name: string): boolean
	local upper = string.upper(name)
	local prefix = string.sub(upper, 1, 3)
	local rest
	if RESERVED_NAMES[prefix] then
		rest = string.sub(name, 4)
	elseif (prefix == "COM" or prefix == "LPT") and string.find(upper, "^%d", 4) then
		rest = string.sub(name, 5)
	else
		return false
	end
	if rest == "" then
		return true
	elseif string.byte(rest, 1) ~= CHAR_DOT then
		return false
	end
	for _, c in chars(rest) do
		if LINE_TERMINATORS[c] then
			return false
		end
	end
	return true
end

-- Replaces non-safe filename characters with '_'. Handles reserved window file names.
function Strings.sanitizeFilename(str: string): string
	if str == "." then
		return "_"
	elseif str == ".." then
		return "__"
	elseif isReservedFilename(str) then
		-- turn things like con.msch -> _con.msch, which is no longer reserved
		str = "_" .. str
	end
	return (string.gsub(str, '[%z/"<>|:*?\\]', "_"))
end

function Strings.isSafeFilename(name: string): boolean
	return name ~= "." and name ~= ".." and not isReservedFilename(name) and not string.find(name, "[%z/\"'<>|:*!?\\]")
end

-- Java's URLEncoder.encode(str, "UTF-8"): letters, digits and ".-*_" as they are, ' ' as '+', and every other byte of
-- the UTF-8 as %XX.
function Strings.encode(str: string): string
	return (
		string.gsub(javaBytes(str), "[^%w.%-*_]", function(c: string): string
			return if c == " " then "+" else string.format("%%%02X", string.byte(c))
		end)
	)
end

-- Java's stringify: Arrays.deepToString of an array (a table without a metatable, whose n, if set, counts its
-- nils), "[...]" for one inside itself, and String.valueOf of anything else.
local function stringify(o: any, path: { [any]: boolean }?): string
	if type(o) ~= "table" or getmetatable(o) ~= nil then
		return Obj.toString(o)
	end
	local inside = path or {}
	if inside[o] then
		return "[...]"
	end
	inside[o] = true
	local parts = {}
	for i = 1, o.n or #o do
		parts[i] = stringify(o[i], inside)
	end
	inside[o] = nil
	return `[{table.concat(parts, ", ")}]`
end

-- text with each '@' in turn replaced by the next of args, as stringify writes it, until they run out.
function Strings.format(text: string, args: any): string
	local n = if args == nil then 0 else args.n or #args
	local argi = 0
	return (
		string.gsub(text, "@", function(at: string): string
			if argi < n then
				argi += 1
				return stringify(args[argi])
			end
			return at
		end)
	)
end

-- The strings with separator between each two. strings is an array (Java's String...), whose n, if set, counts its
-- nils, or any Iterable of strings, such as a Seq. Java throws for no strings and a separator.
function Strings.join(separator: string, strings: any): string
	local parts = {}
	if getmetatable(strings) == nil then
		for i = 1, strings.n or #strings do
			parts[i] = Obj.toString(strings[i])
		end
	else
		for _, s in strings do
			table.insert(parts, Obj.toString(s))
		end
	end
	if #parts == 0 and separator ~= "" then
		error(`StringIndexOutOfBoundsException: length {-#chars(separator)}`, 2)
	end
	return table.concat(parts, separator)
end

-- Java's levenshtein's table, over the chars of x and y: dp[i][j] (from 0) is the distance between their first i and
-- first j chars.
local function distance(x: { number }, y: { number }): number
	local dp = table.create(#x + 1)
	-- Row i + 1 is Java's dp[i], and its entry j + 1 Java's dp[i][j].
	for i = 1, #x + 1 do
		local row = table.create(#y + 1)
		dp[i] = row
		for j = 1, #y + 1 do
			if i == 1 then
				row[j] = j - 1
			elseif j == 1 then
				row[j] = i - 1
			else
				local above = dp[i - 1]
				row[j] = math.min(above[j - 1] + (if x[i - 1] == y[j - 1] then 0 else 1), above[j] + 1, row[j - 1] + 1)
			end
		end
	end
	return dp[#x + 1][#y + 1]
end

-- Returns the levenshtein distance between two strings.
function Strings.levenshtein(x: string, y: string): number
	return distance(chars(x), chars(y))
end

-- Returns the case-independent biased levenshtein distance between two strings: a third of it if one starts with the
-- other, two thirds if one contains the other.
function Strings.biasedLevenshtein(x: string, y: string): number
	local xs, ys = toLowerCase(chars(x)), toLowerCase(chars(y))
	local output = distance(xs, ys)
	if startsWith(ys, xs) or startsWith(xs, ys) then
		return Num.f32(output / 3)
	end
	return if indexOf(ys, xs, 0) ~= -1 or indexOf(xs, ys, 0) ~= -1 then Num.f32(output / 1.5) else output
end

-- replacement, |(int)(time / scale) % length| times. Java's % throws for a length of 0. The purity scan bans
-- time as a name, so the parameter is timeValue.
function Strings.animated(timeValue: number, length: number, scale: number, replacement: string): string
	return string.rep(replacement, math.abs(Num.imod(Num.toInt(Num.f32(timeValue / scale)), length)))
end

local CHAR_UNDERSCORE, CHAR_DASH, CHAR_SPACE = 95, 45, 32

-- kebab-case or snake_case to camelCase: each '_' and '-' left out, and the char after one uppercased.
function Strings.kebabToCamel(s: string): string
	local units = chars(s)
	local result = table.create(#units)
	for i, c in units do
		if c ~= CHAR_UNDERSCORE and c ~= CHAR_DASH then
			local before = units[i - 1]
			if i ~= 1 and (before == CHAR_UNDERSCORE or before == CHAR_DASH) then
				table.insert(result, Character.toUpperCase(c))
			else
				table.insert(result, c)
			end
		end
	end
	return fromUnits(result)
end

-- camelCase to kebab-case: a '-' before each uppercase char but the first, and every char lowercased.
function Strings.camelToKebab(s: string): string
	local result = {}
	for i, c in chars(s) do
		if i > 1 and Character.isUpperCase(c) then
			table.insert(result, CHAR_DASH)
		end
		table.insert(result, Character.toLowerCase(c))
	end
	return fromUnits(result)
end

-- Converts a snake_case or kebab-case string to Upper Case. For example: "test_string" -> "Test String".
function Strings.capitalize(s: string): string
	local units = chars(s)
	local result = table.create(#units)
	for i, c in units do
		local before = units[i - 1]
		if c == CHAR_UNDERSCORE or c == CHAR_DASH then
			table.insert(result, CHAR_SPACE)
		elseif i == 1 or before == CHAR_UNDERSCORE or before == CHAR_DASH then
			table.insert(result, Character.toUpperCase(c))
		else
			table.insert(result, c)
		end
	end
	return fromUnits(result)
end

-- Adds spaces to a camel/pascal case string.
function Strings.insertSpaces(s: string): string
	local result = {}
	for i, c in chars(s) do
		if i > 1 and Character.isUpperCase(c) then
			table.insert(result, CHAR_SPACE)
		end
		table.insert(result, c)
	end
	return fromUnits(result)
end

-- Converts a Space Separated string to camelCase. For example: "Camel Case" -> "camelCase".
function Strings.camelize(s: string): string
	local result = {}
	for i, c in chars(s) do
		if i == 1 then
			table.insert(result, Character.toLowerCase(c))
		elseif c ~= CHAR_SPACE then
			table.insert(result, c)
		end
	end
	return fromUnits(result)
end

-- Java's parseInt(s, radix, defaultValue, start, end), on the string's chars. It builds the number negative, where
-- an int has room for Integer.MIN_VALUE, checking before each step that it stays in range: Java's ints never wrap
-- here, so neither do these numbers.
local function parseIntRange(
	units: { number },
	radix: number,
	defaultValue: number,
	start: number,
	finish: number
): number
	local negative = false
	local i, len, limit = start, finish - start, -INT_MAX
	if len <= 0 then
		return defaultValue
	end
	local firstChar = charAt(units, i)
	if firstChar < CHAR_0 then
		if firstChar == CHAR_MINUS then
			negative = true
			limit = INT_MIN
		elseif firstChar ~= CHAR_PLUS then
			return defaultValue
		end
		if len == 1 then
			return defaultValue
		end
		i += 1
	end

	local limitBeforeMul = LIMIT_FOR_MAX_RADIX
	local result = 0
	while i < finish do
		local digit = Character.digit(charAt(units, i), radix)
		i += 1
		if digit < 0 then
			return defaultValue
		end
		if result < limitBeforeMul then
			if limitBeforeMul == LIMIT_FOR_MAX_RADIX then
				limitBeforeMul = Num.idiv(limit, radix)
				if result < limitBeforeMul then
					return defaultValue
				end
			else
				return defaultValue
			end
		end
		result *= radix
		if result < limit + digit then
			return defaultValue
		end
		result -= digit
	end
	-- 0 - result, not -result, which would make 0 into -0.
	return if negative then result else 0 - result
end

-- parseInt(s): Integer.MIN_VALUE if s isn't an int. parseInt(s, defaultValue), parseInt(s, radix, defaultValue) and
-- parseInt(s, radix, defaultValue, start, end): defaultValue if it isn't.
function Strings.parseInt(s: string, ...: number): number
	local count = select("#", ...)
	local units = chars(s)
	if count == 0 then
		return parseIntRange(units, 10, INT_MIN, 0, #units)
	elseif count == 1 then
		local defaultValue = ...
		return parseIntRange(units, 10, defaultValue, 0, #units)
	elseif count == 2 then
		local radix, defaultValue = ...
		return parseIntRange(units, radix, defaultValue, 0, #units)
	elseif count == 4 then
		local radix, defaultValue, start, finish = ...
		return parseIntRange(units, radix, defaultValue, start, finish)
	end
	error(`parseInt takes 1, 2, 3 or 5 arguments, not {count + 1}`, 2)
end

-- Java's parseLong(s, radix, start, end, defaultValue), on the string's chars, as parseIntRange but in longs.
local function parseLongRange(
	units: { number },
	radix: number,
	start: number,
	finish: number,
	defaultHi: number,
	defaultLo: number
): (number, number)
	local negative = false
	local i, len = start, finish - start
	-- -Long.MAX_VALUE
	local limitHi, limitLo = 0x80000000, 1
	if len <= 0 then
		return defaultHi, defaultLo
	end
	local firstChar = charAt(units, i)
	if firstChar < CHAR_0 then
		if firstChar == CHAR_MINUS then
			negative = true
			limitHi, limitLo = LONG_MIN_HI, LONG_MIN_LO
		elseif firstChar ~= CHAR_PLUS then
			return defaultHi, defaultLo
		end
		if len == 1 then
			return defaultHi, defaultLo
		end
		i += 1
	end

	-- Java divides before it reads a digit, so a radix of 0 throws here.
	local radixHi, radixLo = Long.fromNumber(radix)
	local multminHi, multminLo = Long.div(limitHi, limitLo, radixHi, radixLo)
	local resultHi, resultLo = 0, 0
	while i < finish do
		local digit = Character.digit(charAt(units, i), radix)
		i += 1
		if digit < 0 or Long.compare(resultHi, resultLo, multminHi, multminLo) < 0 then
			return defaultHi, defaultLo
		end
		resultHi, resultLo = Long.mul(resultHi, resultLo, radixHi, radixLo)
		local boundHi, boundLo = Long.add(limitHi, limitLo, 0, digit)
		if Long.compare(resultHi, resultLo, boundHi, boundLo) < 0 then
			return defaultHi, defaultLo
		end
		resultHi, resultLo = Long.sub(resultHi, resultLo, 0, digit)
	end
	if negative then
		return resultHi, resultLo
	end
	return Long.neg(resultHi, resultLo)
end

-- parseLong(s, default), parseLong(s, radix, default) and parseLong(s, radix, start, end, default): the long s
-- holds, or the default if it holds none. Each long is two values, hi and lo.
function Strings.parseLong(s: string, ...: number): (number, number)
	local count = select("#", ...)
	local units = chars(s)
	if count == 2 then
		local defaultHi, defaultLo = ...
		return parseLongRange(units, 10, 0, #units, defaultHi, defaultLo)
	elseif count == 3 then
		local radix, defaultHi, defaultLo = ...
		return parseLongRange(units, radix, 0, #units, defaultHi, defaultLo)
	elseif count == 5 then
		local radix, start, finish, defaultHi, defaultLo = ...
		return parseLongRange(units, radix, start, finish, defaultHi, defaultLo)
	end
	error(`parseLong takes a string, then 1, 2 or 4 ints and a long (hi, lo), not {count} numbers`, 2)
end

-- Java's Math.pow(10, exponent) for a long exponent, widened to a double first.
local function pow10(exponentHi: number, exponentLo: number): number
	return 10 ^ Long.toNumber(exponentHi, exponentLo)
end

-- Java's parseDouble: a decimal number, with an optional sign, dot, exponent and trailing f, F or dot, or
-- defaultValue. It reads the whole and decimal parts as longs, as Java's does, so it rounds as Java's does.
function Strings.parseDouble(value: string, defaultValue: number): number
	local units = chars(value)
	local len = #units
	if len == 0 then
		return defaultValue
	end

	local sign = 1
	local start, finish = 0, len
	local last, first = units[len], units[1]
	if last == CHAR_UPPER_F or last == CHAR_LOWER_F or last == CHAR_DOT then
		finish -= 1
	end
	if first == CHAR_PLUS then
		start = 1
	end
	if first == CHAR_MINUS then
		start = 1
		sign = -1
	end
	if start >= finish then
		return defaultValue
	end

	local dot, e = -1, -1
	local dotCount, eCount = 0, 0
	for i = start, finish - 1 do
		local c = units[i + 1]
		if c == CHAR_DOT then
			dot = i
			dotCount += 1
		end
		if c == CHAR_LOWER_E or c == CHAR_UPPER_E then
			e = i
			eCount += 1
		end
	end
	if dotCount > 1 or eCount > 1 then
		return defaultValue
	end
	if dot ~= -1 and e ~= -1 and dot > e then
		return defaultValue
	end

	local mantissaEnd = if e ~= -1 then e else finish

	local exponentHi, exponentLo = 0, 0
	if e ~= -1 then
		if e + 1 >= finish then
			return defaultValue
		end
		exponentHi, exponentLo = parseLongRange(units, 10, e + 1, finish, LONG_MIN_HI, LONG_MIN_LO)
		if isLongMin(exponentHi, exponentLo) then
			return defaultValue
		end
	end

	if dot ~= -1 and dot < finish then
		-- With nothing before the dot, the whole part is 0.
		local wholeHi, wholeLo = 0, 0
		if start ~= dot then
			wholeHi, wholeLo = parseLongRange(units, 10, start, dot, LONG_MIN_HI, LONG_MIN_LO)
		end
		if isLongMin(wholeHi, wholeLo) or Long.isNegative(wholeHi, wholeLo) then
			return defaultValue
		end

		local decDigits = mantissaEnd - (dot + 1)
		if decDigits == 0 then
			return Long.toNumber(wholeHi, wholeLo) * pow10(exponentHi, exponentLo) * sign
		end

		-- A long holds 18 decimal digits, and a double holds no more precision than that.
		local used = math.min(decDigits, 18)
		local decHi, decLo = parseLongRange(units, 10, dot + 1, dot + 1 + used, LONG_MIN_HI, LONG_MIN_LO)
		if Long.isNegative(decHi, decLo) then
			return defaultValue
		end

		-- The digits past those still have to be digits.
		for i = dot + 1 + used, mantissaEnd - 1 do
			local c = units[i + 1]
			if c < CHAR_0 or c > CHAR_9 then
				return defaultValue
			end
		end

		local pow = 10 ^ used
		local pHi, pLo = Long.fromDouble(pow)
		local mantissa
		local roomHi, roomLo = Long.sub(LONG_MAX_HI, LONG_MAX_LO, decHi, decLo)
		local fitHi, fitLo = Long.div(roomHi, roomLo, pHi, pLo)
		if Long.compare(wholeHi, wholeLo, fitHi, fitLo) <= 0 then
			-- whole * p + dec fits in a long: Java's more accurate path.
			local scaledHi, scaledLo = Long.mul(wholeHi, wholeLo, pHi, pLo)
			mantissa = Long.toNumber(Long.add(scaledHi, scaledLo, decHi, decLo)) / pow
		else
			mantissa = Long.toNumber(wholeHi, wholeLo) + Long.toNumber(decHi, decLo) / pow
		end
		return mantissa * pow10(exponentHi, exponentLo) * sign
	end

	-- Scientific notation without a dot.
	if e ~= -1 then
		local wholeHi, wholeLo = parseLongRange(units, 10, start, e, LONG_MIN_HI, LONG_MIN_LO)
		if isLongMin(wholeHi, wholeLo) then
			return defaultValue
		end
		return Long.toNumber(wholeHi, wholeLo) * pow10(exponentHi, exponentLo) * sign
	end

	-- A plain integer: Java multiplies it by sign as a long.
	local outHi, outLo = parseLongRange(units, 10, start, finish, LONG_MIN_HI, LONG_MIN_LO)
	if isLongMin(outHi, outLo) then
		return defaultValue
	end
	local signHi, signLo = Long.fromNumber(sign)
	return Long.toNumber(Long.mul(outHi, outLo, signHi, signLo))
end

-- parseFloat(s): Float.NEGATIVE_INFINITY if s isn't a number. parseFloat(s, defaultValue): defaultValue if it isn't.
-- parseDouble rounded to a float.
function Strings.parseFloat(value: string, defaultValue: number?): number
	return Num.f32(Strings.parseDouble(value, if defaultValue == nil then -math.huge else defaultValue))
end

function Strings.canParseInt(s: string): boolean
	return Strings.parseInt(s) ~= INT_MIN
end

function Strings.canParsePositiveInt(s: string): boolean
	return Strings.parseInt(s) >= 0
end

function Strings.canParseFloat(s: string): boolean
	return Strings.parseFloat(s, -math.huge) ~= -math.huge
end

function Strings.canParsePositiveFloat(s: string): boolean
	return Strings.parseFloat(s) >= 0
end

-- Java's parseHex: the hex number of units from to to (from 0), the first char worth 16 times its digit, or -1 if one
-- isn't a hex digit. Character.digit reads Unicode's digits and fullwidth letters too.
local function parseHex(units: { number }, from: number, to: number): number
	local total = 0
	for i = from, to - 1 do
		local digit = Character.digit(units[i + 1], 16)
		if digit < 0 then
			return -1
		end
		total += digit * (if i == from then 16 else 1)
	end
	return total
end

-- The named color (Colors.get, the map's own instance), else the hex color s spells (a new Color), else
-- defaultValue, which is a new, blank Color when there's none.
function Strings.parseColor(s: string, defaultValue: Color.Color?): Color.Color
	local default = if defaultValue == nil then Color.new() else defaultValue
	local col = Colors.get(s)
	if col == nil then
		col = Strings.parseColorOrNull(Color.new(), s)
	end
	if col == nil then
		return default
	end
	return col
end

-- color set to hex, "RRGGBB" or "RRGGBBAA" with or without a '#' first, or nil if hex isn't one.
function Strings.parseColorOrNull(color: Color.Color, hex: string?): Color.Color?
	if hex == nil or hex == "" then
		return nil
	end
	local units = chars(hex)
	local offset = if units[1] == CHAR_HASH then 1 else 0
	local len = #units - offset
	if len ~= 6 and len ~= 8 then
		return nil
	end
	local r = parseHex(units, offset, offset + 2)
	local g = parseHex(units, offset + 2, offset + 4)
	local b = parseHex(units, offset + 4, offset + 6)
	local a = if len ~= 8 then 255 else parseHex(units, offset + 6, offset + 8)
	if r < 0 or g < 0 or b < 0 or a < 0 then
		return nil
	end
	return color:set(Num.f32(r / 255), Num.f32(g / 255), Num.f32(b / 255), Num.f32(a / 255))
end

local F_0_001 = Num.f32(0.001)
local F_0_0001 = Num.f32(0.0001)

-- Whether a float is within 0.0001 of its floor: Math.abs(Mathf.floor(v) - v) < 0.0001f.
local function nearFloor(v: number): boolean
	return math.abs(Num.f32(Num.f32(Mathf.floor(v)) - v)) < F_0_0001
end

-- value with at most max decimal places, as few as show it to within 0.0001 after cutting the rest off.
function Strings.autoFixed(value: number, max: number): string
	-- truncate extra digits past the max
	local scale = Mathf.pow(10, max)
	value = Num.f32(Num.f32(Mathf.floor(Num.f32(Num.f32(value * scale) + F_0_001))) / scale)

	local precision = if nearFloor(value)
		then 0
		elseif nearFloor(Num.f32(value * 10)) then 1
		elseif nearFloor(Num.f32(value * 100)) then 2
		elseif nearFloor(Num.f32(value * 1000)) then 3
		else 4

	return Strings.fixed(value, math.min(max, precision))
end

function Strings.fixed(d: number, decimalPlaces: number): string
	return Strings.fixedBuilder(d, decimalPlaces)
end

-- Math.pow(10, n), exact, at n + 1, for the decimal places fixedBuilder takes.
local POW10 = table.freeze({ 1, 10, 100, 1000, 10000, 100000, 1000000, 10000000, 100000000 })

-- d with decimalPlaces (0 to 8) digits after the point, cut, not rounded, after adding 0.0001: the text of Java's
-- builder. Past an int's range the digits are Integer.MAX_VALUE's.
function Strings.fixedBuilder(d: number, decimalPlaces: number): string
	if decimalPlaces < 0 or decimalPlaces > 8 then
		error(`IllegalArgumentException: Unsupported number of decimal places: {decimalPlaces}`, 2)
	end
	local negative = d < 0
	d = math.abs(d)
	-- (int)(float)(d * Math.pow(10, decimalPlaces) + 0.0001f), in doubles until the cast to float.
	local dec = string.format("%d", Num.toInt(Num.f32(d * POW10[decimalPlaces + 1] + F_0_0001)))
	local sign = if negative then "-" else ""

	local decimalPosition = #dec - decimalPlaces
	if decimalPlaces == 0 then
		return sign .. dec
	elseif decimalPosition > 0 then
		-- Insert a dot in the right place
		return `{sign}{string.sub(dec, 1, decimalPosition)}.{string.sub(dec, decimalPosition + 1)}`
	end
	-- Insert leading zeroes into the decimal part
	return `{sign}0.{string.rep("0", -decimalPosition)}{dec}`
end

-- Java's append: pfx, then val (a long, hi and lo) padded with zeros to dgt digits.
local function append(tgt: { string }, pfx: string, dgt: number, hi: number, lo: number)
	table.insert(tgt, pfx)
	if dgt > 1 then
		local pad = dgt - 1
		local xhi, xlo = hi, lo
		while Long.compare(xhi, xlo, 0, 9) > 0 and pad > 0 do
			pad -= 1
			xhi, xlo = Long.div(xhi, xlo, 0, 10)
		end
		table.insert(tgt, string.rep("0", pad))
	end
	table.insert(tgt, Long.toDecimal(hi, lo))
end

-- A duration in milliseconds, a long (hi, lo), as hours:minutes:seconds, "-1:02:03".
function Strings.formatMillis(hi: number, lo: number): string
	local buf = {}
	local sgn = ""
	if Long.isNegative(hi, lo) then
		sgn = "-"
		-- Math.abs, which leaves Long.MIN_VALUE as it is.
		hi, lo = Long.neg(hi, lo)
	end
	append(buf, sgn, 0, Long.div(hi, lo, 0, 3600000))
	hi, lo = Long.rem(hi, lo, 0, 3600000)
	append(buf, ":", 2, Long.div(hi, lo, 0, 60000))
	hi, lo = Long.rem(hi, lo, 0, 60000)
	append(buf, ":", 2, Long.div(hi, lo, 0, 1000))
	return table.concat(buf)
end

-- Replaces all instances of find with replace, left to right, in builder's text, and returns the text. Java loops
-- forever on an empty find; this errors.
function Strings.replace(builder: string, find: string, replace: string): string
	local units, target, with = chars(builder), chars(find), chars(replace)
	if #target == 0 then
		error("replace of an empty find never ends in Java", 2)
	end
	local out = {}
	local last = 0
	while true do
		local index = indexOf(units, target, last)
		if index == -1 then
			break
		end
		table.move(units, last + 1, index, #out + 1, out)
		table.move(with, 1, #with, #out + 1, out)
		last = index + #target
	end
	table.move(units, last + 1, #units, #out + 1, out)
	return fromUnits(out)
end

-- Replaces every find char with replace, in builder's text, and returns the text. Java's replace(StringBuilder, char,
-- String).
function Strings.replaceChar(builder: string, find: number, replace: string): string
	local with = chars(replace)
	local out = {}
	for _, c in chars(builder) do
		if c == find then
			table.move(with, 1, #with, #out + 1, out)
		else
			table.insert(out, c)
		end
	end
	return fromUnits(out)
end

local function isDigitsOnly(units: { number }, from: number, to: number): boolean
	for i = from, to - 1 do
		if not Character.isDigit(units[i + 1]) then
			return false
		end
	end
	return true
end

-- Strips leading/trailing non-numeric, non-dot characters, normalizes a loose version string (e.g. "v1", "2.0",
-- "alpha 2.0.0 release") into an array. This can handle semver, but is adapted for a maximum of 4 components, since
-- people do that for some reason. Returns the parsed {major, minor, patch, build} array, or nil upon failure.
function Strings.sanitizeVersion(raw: string?): { number }?
	if raw == nil then
		return nil
	end
	-- Java trims the chars up to ' ' off both ends first, which the scans for digits below pass over anyway.
	local units = chars(raw)
	-- strip leading chars until first digit
	local start = 0
	while start < #units and not Character.isDigit(units[start + 1]) do
		start += 1
	end
	-- strip trailing chars after last digit
	local finish = #units - 1
	while finish >= 0 and not Character.isDigit(units[finish + 1]) do
		finish -= 1
	end
	if start > finish then
		return nil -- no digits at all
	end
	-- core.split("\\.", -1): each part's range, from 0, the end past it.
	local parts = {}
	local partStart = start
	for i = start, finish + 1 do
		if i == finish + 1 or units[i + 1] == CHAR_DOT then
			table.insert(parts, { partStart, i })
			partStart = i + 1
		end
	end
	if #parts < 1 or #parts > 4 then
		return nil
	end
	local nums = { 0, 0, 0, 0 } -- major, minor, patch, build
	for i, part in parts do
		local from, to = part[1], part[2]
		if from == to or not isDigitsOnly(units, from, to) then
			return nil
		end
		nums[i] = parseIntRange(units, 10, INT_MIN, from, to)
		if nums[i] == INT_MIN then
			return nil
		end
	end
	return nums
end

-- Whether semver version > target. If either is not a valid (or sanitizable) semver string, just whether they differ;
-- false if either is nil.
function Strings.checkNewerSemver(version: string?, target: string?): boolean
	if version == nil or target == nil then
		return false
	end
	local versionNums = Strings.sanitizeVersion(version)
	local targetNums = Strings.sanitizeVersion(target)
	if versionNums == nil or targetNums == nil then
		return version ~= target
	end
	for i = 1, 4 do
		if versionNums[i] ~= targetNums[i] then
			return versionNums[i] > targetNums[i]
		end
	end
	return false
end

-- The string's UTF-8 as a zlib stream, as signed bytes. Zlib writes it, not Java's Deflater, so the bytes differ from
-- Java's, though each reads the other's.
function Strings.deflate(str: string): { number }
	local deflated = Zlib.deflate(buffer.fromstring(javaBytes(str)))
	local out = table.create(buffer.len(deflated))
	for i = 0, buffer.len(deflated) - 1 do
		out[i + 1] = buffer.readi8(deflated, i)
	end
	return out
end

local REPLACEMENT_CHAR = utf8.char(0xfffd)

-- Java's new String(bytes, UTF_8): each malformed sequence as U+FFFD. One is a byte that can't start a sequence, the
-- longest start of one that stops short, or a whole three bytes that would be a surrogate (Java reads 0xED's second
-- byte as any other's, and finds the surrogate after).
local function decodeUtf8(raw: string): string
	if utf8.len(raw) then
		return raw
	end
	local out = {}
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
		table.insert(out, if good == size and not surrogate then string.sub(raw, i, i + size - 1) else REPLACEMENT_CHAR)
		i += good
	end
	return table.concat(out)
end

-- The UTF-8 text of a zlib stream of signed bytes. A stream that isn't zlib errors, and so does one that stops short,
-- where Java's loop would wait for more forever.
function Strings.undeflate(bytes: { number }): string
	local data = buffer.create(#bytes)
	for i, b in bytes do
		buffer.writei8(data, i - 1, b)
	end
	return decodeUtf8(buffer.tostring(Zlib.inflate(data)))
end

return Strings
