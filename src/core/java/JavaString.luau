--!strict
-- Rodustry: original file (GPL-3.0).
-- A Java String's chars, its UTF-16 code units, to and from a Luau string, for code that works on them as Java's does
-- (DataOutputStream.writeUTF, DataInputStream.readUTF). The port holds a Java String as a Luau string in UTF-8, as
-- tools/json.luau decodes Java's text: a surrogate pair is the one 4-byte sequence of its code point, and a lone
-- surrogate (which Java allows, and UTF-8 doesn't) is the 3-byte sequence UTF-8 would give its value, ED A0 80 for
-- U+D800. A Luau string that isn't UTF-8 in that sense reads as one char per byte, as Obj.utf16 reads it.
--
-- Chars live in a buffer, each a u16 at byte 2 * i, so a char[] costs no table: toChars fills one, fromChars reads one.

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
	local _, count = JavaString.toChars(s)
	return count
end

return table.freeze(JavaString)
