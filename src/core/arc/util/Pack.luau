--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/util/Pack.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: a long is two unsigned 32-bit halves; renames below.
--
-- A byte, short or int is a number holding its signed value; a long is hi, lo (src/core/java/Long.luau), as an argument
-- and as a result. A Java byte[] or short[] is a Luau array, from 1.
--
-- Renames: u(byte) is u, u(short) uShort and u(int) uInt. leftByte(byte) and rightByte(byte) keep their names, the
-- halves of a byte; leftByte(short) and rightByte(short) are leftByteShort and rightByteShort, the bytes of a short.
-- intBytes(b1, b2, b3, b4) and intBytes(byte[]) are one method, told apart by whether its first argument is an array.

local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")

local Pack = {}

local band, bor, bnot, lshift, rshift, arshift =
	bit32.band, bit32.bor, bit32.bnot, bit32.lshift, bit32.rshift, bit32.arshift
local int32, int16, int8, f32, toInt = Num.int32, Num.int16, Num.int8, Num.f32, Num.toInt

local scratch = buffer.create(4)

-- Packs [0-1] texture coordinates or positions into a single float.
function Pack.packUv(x: number, y: number): number
	local bits = bor(toInt(f32(Mathf.clamp(x) * 65535)), lshift(toInt(f32(Mathf.clamp(y) * 65535)), 16))
	buffer.writeu32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end

-- byte -> unsigned byte
function Pack.u(b: number): number
	return band(b, 0xff)
end

-- short -> unsigned short
function Pack.uShort(b: number): number
	return band(b, 0xffff)
end

-- int -> unsigned int, as a long.
function Pack.uInt(b: number): (number, number)
	return 0, b % 4294967296
end

function Pack.byteValue(b: boolean): number
	return if b then 1 else 0
end

function Pack.shortInt(left: number, right: number): number
	return int32(bor(lshift(left, 16), band(right, 0xffff)))
end

function Pack.longInt(x: number, y: number): (number, number)
	return x % 4294967296, y % 4294967296
end

-- Packs two bytes with values 0-15 into one byte.
function Pack.byteByte(left: number, right: number): number
	return int8(bor(lshift(left, 4), right))
end

function Pack.leftByte(value: number): number
	return int8(band(arshift(value, 4), 0x0f))
end

function Pack.rightByte(value: number): number
	return int8(band(value, 0x0f))
end

function Pack.leftShort(field: number): number
	return int16(rshift(field, 16))
end

function Pack.rightShort(field: number): number
	return int16(band(field, 0xffff))
end

function Pack.leftInt(hi: number, _lo: number): number
	return int32(hi)
end

function Pack.rightInt(_hi: number, lo: number): number
	return int32(lo)
end

function Pack.leftByteShort(field: number): number
	return int8(arshift(field, 8))
end

function Pack.rightByteShort(field: number): number
	return int8(field)
end

function Pack.shortByte(left: number, right: number): number
	return int16(bor(lshift(left, 8), band(right, 0xff)))
end

-- The same array instance is returned each call.
function Pack.bytes(i: number, result: { number }): { number }
	result[1] = int8(arshift(i, 24))
	result[2] = int8(arshift(i, 16))
	result[3] = int8(arshift(i, 8))
	result[4] = int8(i)
	return result
end

-- The same array instance is returned each call.
function Pack.shorts(hi: number, lo: number, resultShort: { number }): { number }
	resultShort[1] = int16(rshift(hi, 16))
	resultShort[2] = int16(hi)
	resultShort[3] = int16(rshift(lo, 16))
	resultShort[4] = int16(lo)
	return resultShort
end

function Pack.longShorts(s: { number }): (number, number)
	return bor(lshift(band(s[1], 0xffff), 16), band(s[2], 0xffff)),
		bor(lshift(band(s[3], 0xffff), 16), band(s[4], 0xffff))
end

-- Packs 4 bytes into an int: intBytes(b1, b2, b3, b4), or intBytes(array) of an array's first four.
function Pack.intBytes(b1: number | { number }, b2: number?, b3: number?, b4: number?): number
	local a, b, c, d
	if type(b1) == "table" then
		a, b, c, d = b1[1], b1[2], b1[3], b1[4]
	else
		a, b, c, d = b1, b2 :: number, b3 :: number, b4 :: number
	end
	return int32(bor(lshift(band(a, 0xff), 24), lshift(band(b, 0xff), 16), lshift(band(c, 0xff), 8), band(d, 0xff)))
end

function Pack.bitmask(bits: number, mask: number, b: boolean): number
	return int32(if b then bor(bits, mask) else band(bits, bnot(mask)))
end

return table.freeze(Pack)
