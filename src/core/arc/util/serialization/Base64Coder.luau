--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/serialization/Base64Coder.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: a Java byte[] is a buffer and a char[] a string; offsets stay Java's, from 0.
--
-- A Java char[] is a Luau string throughout: encode returns the encoded text, and decode takes it. A byte[] is a
-- buffer, read and written with 0-based offsets. encodeString reads the string's UTF-8 bytes; a surrogate on its own
-- encodes as the three bytes utf8.char writes it, where Java's getBytes writes '?'. decodeString decodes the bytes
-- as Java's UTF-8 decoder does, one U+FFFD per malformed byte.

local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"

local Base64Coder = {}
Base64Coder.__index = Base64Coder

export type CharMap = typeof(setmetatable({} :: { encoding: string, decoding: { number } }, Base64Coder))

export type Base64Coder = CharMap

-- Java's CharMap(char63, char64): the 64-char encoding alphabet, then the 128-entry decoding table (-1 for no
-- character). char63 and char64 are character codes.
function Base64Coder.new(char63: number, char64: number): CharMap
	local encoding = ALPHABET .. string.char(char63, char64)
	local decoding = table.create(128, -1)
	for i = 1, 64 do
		decoding[string.byte(encoding, i) + 1] = i - 1
	end
	return setmetatable({ encoding = encoding, decoding = decoding }, Base64Coder)
end

function Base64Coder.getEncodingMap(self: CharMap): string
	return self.encoding
end

function Base64Coder.getDecodingMap(self: CharMap): { number }
	return self.decoding
end

Base64Coder.regularMap = Base64Coder.new(string.byte("+"), string.byte("/"))
Base64Coder.urlsafeMap = Base64Coder.new(string.byte("-"), string.byte("_"))

-- The encoding alphabet of a CharMap or of a 64-char string, as Java's overloads take either.
local function alphabetOf(map: any): string
	if type(map) == "string" then
		return map
	end
	return (map :: CharMap).encoding
end

local function decodingOf(map: any): { number }
	if type(map) == "table" then
		return (map :: CharMap).decoding
	end
	error("IllegalArgumentException: a decoding map is a CharMap.", 0)
end

-- Java's encode(byte[], iOff, iLen, char[]): the encoded text, without padding past oDataLen.
local function encodeRange(input: buffer, iOff: number, iLen: number, encoding: string): string
	local outLen = ((iLen + 2) // 3) * 4
	local dataLen = (iLen * 4 + 2) // 3
	local pieces = table.create(outLen)
	local ip, iEnd, op = iOff, iOff + iLen, 1
	while ip < iEnd do
		local i0 = buffer.readu8(input, ip)
		ip += 1
		local i1 = if ip < iEnd then buffer.readu8(input, ip) else 0
		if ip < iEnd then
			ip += 1
		end
		local i2 = if ip < iEnd then buffer.readu8(input, ip) else 0
		if ip < iEnd then
			ip += 1
		end
		local o0 = bit32.rshift(i0, 2)
		local o1 = bit32.bor(bit32.lshift(bit32.band(i0, 3), 4), bit32.rshift(i1, 4))
		local o2 = bit32.bor(bit32.lshift(bit32.band(i1, 0xf), 2), bit32.rshift(i2, 6))
		local o3 = bit32.band(i2, 0x3f)
		pieces[op] = string.sub(encoding, o0 + 1, o0 + 1)
		pieces[op + 1] = string.sub(encoding, o1 + 1, o1 + 1)
		pieces[op + 2] = if op + 1 < dataLen then string.sub(encoding, o2 + 1, o2 + 1) else "="
		pieces[op + 3] = if op + 2 < dataLen then string.sub(encoding, o3 + 1, o3 + 1) else "="
		op += 4
	end
	return table.concat(pieces)
end

-- Java's encode overloads: (in), (in, urlSafe), (in, map), (in, iLen) and (in, iOff, iLen, map?).
function Base64Coder.encode(input: buffer, a: any, b: any, c: any): string
	local off = 0
	local len = buffer.len(input)
	local encoding = Base64Coder.regularMap.encoding
	if type(a) == "boolean" then
		encoding = if a then Base64Coder.urlsafeMap.encoding else Base64Coder.regularMap.encoding
	elseif type(a) == "number" then
		if b == nil then
			len = a
		else
			off = a
			len = b
			if c ~= nil then
				encoding = alphabetOf(c)
			end
		end
	elseif a ~= nil then
		encoding = alphabetOf(a)
	end
	return encodeRange(input, off, len, encoding)
end

-- Java's encodeLines: the encoded text in lines of lineLen characters, each followed by lineSeparator.
-- The map is a CharMap or a 64-char string, as Java's overloads take either.
function Base64Coder.encodeLines(
	input: buffer,
	iOff: number?,
	iLen: number?,
	lineLen: number?,
	lineSeparator: string?,
	map: any?
): string
	local off: number = iOff or 0
	local len: number = iLen or buffer.len(input)
	local width: number = lineLen or 76
	local sep: string = lineSeparator or "\n"
	local encoding = if map == nil then Base64Coder.regularMap.encoding else alphabetOf(map)
	local blockLen = (width * 3) // 4
	if blockLen <= 0 then
		error("IllegalArgumentException", 0)
	end
	local ip = off
	local pieces = {}
	while ip < off + len do
		local block = math.min(off + len - ip, blockLen)
		table.insert(pieces, encodeRange(input, ip, block, encoding))
		table.insert(pieces, sep)
		ip += block
	end
	return table.concat(pieces)
end

-- The bytes of a string, as Java's String.getBytes(UTF_8) gives them, for text that is valid UTF-8.
local function utf8Bytes(s: string): buffer
	return buffer.fromstring(s)
end

-- Java's new String(bytes, UTF_8): valid runs decoded, one U+FFFD per malformed byte.
local function utf8String(input: buffer, iOff: number, iLen: number): string
	local pieces = {}
	local ip, iEnd = iOff, iOff + iLen
	while ip < iEnd do
		local b = buffer.readu8(input, ip)
		local cp = -1
		local width = 1
		if b < 0x80 then
			cp = b
		elseif b >= 0xc2 and b < 0xe0 and ip + 1 < iEnd then
			local b2 = buffer.readu8(input, ip + 1)
			if b2 >= 0x80 and b2 < 0xc0 then
				cp, width = (b - 0xc0) * 64 + b2 - 0x80, 2
			end
		elseif b >= 0xe0 and b < 0xf0 and ip + 2 < iEnd then
			local b2, b3 = buffer.readu8(input, ip + 1), buffer.readu8(input, ip + 2)
			if b2 >= 0x80 and b2 < 0xc0 and b3 >= 0x80 and b3 < 0xc0 then
				cp = (b - 0xe0) * 4096 + (b2 - 0x80) * 64 + b3 - 0x80
				width = 3
				if cp < 0x800 or (cp >= 0xd800 and cp < 0xe000) then
					cp = -1
				end
			end
		elseif b >= 0xf0 and b < 0xf5 and ip + 3 < iEnd then
			local b2, b3, b4 = buffer.readu8(input, ip + 1), buffer.readu8(input, ip + 2), buffer.readu8(input, ip + 3)
			if b2 >= 0x80 and b2 < 0xc0 and b3 >= 0x80 and b3 < 0xc0 and b4 >= 0x80 and b4 < 0xc0 then
				cp = (b - 0xf0) * 262144 + (b2 - 0x80) * 4096 + (b3 - 0x80) * 64 + b4 - 0x80
				width = 4
				if cp < 0x10000 or cp > 0x10ffff then
					cp = -1
				end
			end
		end
		if cp < 0 then
			table.insert(pieces, utf8.char(0xfffd))
		else
			table.insert(pieces, utf8.char(cp))
		end
		ip += width
	end
	return table.concat(pieces)
end

function Base64Coder.encodeString(s: string, useUrlSafeEncoding: boolean?): string
	local bytes = utf8Bytes(s)
	return Base64Coder.encode(bytes, if useUrlSafeEncoding then true else nil)
end

-- Java's decode(char[], iOff, iLen, byte[]): the decoded bytes. The input is a string here.
local function decodeRange(s: string, iOff: number, iLen: number, decoding: { number }): buffer
	if iLen % 4 ~= 0 then
		error("IllegalArgumentException: Length of Base64 encoded input string is not a multiple of 4.", 0)
	end
	while iLen > 0 and string.byte(s, iOff + iLen) == string.byte("=") do
		iLen -= 1
	end
	local outLen = (iLen * 3) // 4
	local out = buffer.create(outLen)
	local ip, iEnd, op = iOff, iOff + iLen, 0
	while ip < iEnd do
		local i0 = string.byte(s, ip + 1)
		ip += 1
		local i1 = string.byte(s, ip + 1)
		ip += 1
		local i2 = if ip < iEnd then string.byte(s, ip + 1) else string.byte("A")
		if ip < iEnd then
			ip += 1
		end
		local i3 = if ip < iEnd then string.byte(s, ip + 1) else string.byte("A")
		if ip < iEnd then
			ip += 1
		end
		if i0 > 127 or i1 > 127 or i2 > 127 or i3 > 127 then
			error("IllegalArgumentException: Illegal character in Base64 encoded data.", 0)
		end
		local b0, b1, b2, b3 = decoding[i0 + 1], decoding[i1 + 1], decoding[i2 + 1], decoding[i3 + 1]
		if b0 < 0 or b1 < 0 or b2 < 0 or b3 < 0 then
			error("IllegalArgumentException: Illegal character in Base64 encoded data.", 0)
		end
		local o0 = bit32.bor(bit32.lshift(b0, 2), bit32.rshift(b1, 4))
		local o1 = bit32.bor(bit32.lshift(bit32.band(b1, 0xf), 4), bit32.rshift(b2, 2))
		local o2 = bit32.bor(bit32.lshift(bit32.band(b2, 3), 6), b3)
		buffer.writeu8(out, op, o0)
		op += 1
		if op < outLen then
			buffer.writeu8(out, op, o1)
			op += 1
		end
		if op < outLen then
			buffer.writeu8(out, op, o2)
			op += 1
		end
	end
	return out
end

-- Java's decode overloads: (s), (s, map), and with iOff and iLen. The map is a CharMap; a character array is a
-- string here, so decode(char[]) is this same function.
function Base64Coder.decode(s: string, a: any, b: any, c: any): buffer
	local off = 0
	local len = #s
	local decoding = Base64Coder.regularMap.decoding
	if type(a) == "number" then
		off = a
		len = b
		if c ~= nil then
			decoding = decodingOf(c)
		end
	elseif a ~= nil then
		decoding = decodingOf(a)
	end
	return decodeRange(s, off, len, decoding)
end

-- Java's decodeLines: whitespace (space, CR, LF, tab) skipped, then decode.
function Base64Coder.decodeLines(s: string, map: any?): buffer
	local decoding = if map == nil then Base64Coder.regularMap.decoding else decodingOf(map)
	local kept = table.create(#s)
	for i = 1, #s do
		local byte = string.byte(s, i)
		if byte ~= 32 and byte ~= 13 and byte ~= 10 and byte ~= 9 then
			table.insert(kept, string.char(byte))
		end
	end
	local clean = table.concat(kept)
	return decodeRange(clean, 0, #clean, decoding)
end

function Base64Coder.decodeString(s: string, useUrlSafeEncoding: boolean?): string
	local bytes = Base64Coder.decode(s, if useUrlSafeEncoding then Base64Coder.urlsafeMap else nil)
	return utf8String(bytes, 0, buffer.len(bytes))
end

return table.freeze(Base64Coder)
