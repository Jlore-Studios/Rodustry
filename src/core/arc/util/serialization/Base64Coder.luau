--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/serialization/Base64Coder.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: a Java byte[] is a buffer and a char[] a string; offsets stay Java's, from 0.
--
-- A Java char[] is a Luau string throughout: encode returns the encoded text, and decode takes it. A byte[] is a
-- buffer, read and written with 0-based offsets. encodeString and decodeString go by the string's UTF-8, as Java's
-- getBytes writes it and new String reads it (JavaString). A decoding map is a CharMap or the table getDecodingMap gives.
local JavaString = require("../../../java/JavaString")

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
		return map.decoding or map
	end
	error("IllegalArgumentException: a decoding map is a CharMap or its table.", 0)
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

function Base64Coder.encodeString(s: string, useUrlSafeEncoding: boolean?): string
	local bytes = buffer.fromstring(JavaString.getBytes(s))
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

-- s with a byte for each of its chars, which offsets and lengths count: a char past ASCII, which no alphabet has, is 0xff.
local function charsOf(s: string): string
	if string.find(s, "[\128-\255]") == nil then
		return s
	end
	local chars, count = JavaString.toChars(s)
	local out = buffer.create(count)
	for i = 0, count - 1 do
		buffer.writeu8(out, i, math.min(buffer.readu16(chars, 2 * i), 0xff))
	end
	return buffer.tostring(out)
end

-- Java's decode overloads: (s), (s, map), and with iOff and iLen. The map is a CharMap; a character array is a
-- string here, so decode(char[]) is this same function.
function Base64Coder.decode(s: string, a: any, b: any, c: any): buffer
	s = charsOf(s)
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
	s = charsOf(s)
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
	return JavaString.fromBytes(buffer.tostring(bytes))
end

return table.freeze(Base64Coder)
