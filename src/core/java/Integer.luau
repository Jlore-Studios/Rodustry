--!strict
-- Rodustry: original file (GPL-3.0).
-- java.lang.Integer's statics that upstream calls, and Java's int operators that bit32 doesn't give as Java does
-- (CLAUDE.md, rule 3). bit32 works on unsigned 32-bit numbers and takes a shift count as it is; Java's ints are signed,
-- and a shift takes its count mod 32. So `a << n` is Integer.shl(a, n), `a >> n` Integer.shr and `a >>> n`
-- Integer.ushr, and `a & b`, `a | b`, `a ^ b` and `~a` are Integer.band, bor, bxor and bnot, each giving the signed
-- int Java does. An operand must be an integer; one outside the int range wraps first, as a cast to int would.
-- Renames: parseInt(s, radix) and valueOf(s, radix) take the radix as an optional second argument; toString(i,
-- radix) likewise.

local Character = require("./Character")
local JavaString = require("./JavaString")
local Num = require("./Num")

local Integer = {}

local int32 = Num.int32
local band, bor, bxor, bnot = bit32.band, bit32.bor, bit32.bxor, bit32.bnot
local lshift, rshift, arshift = bit32.lshift, bit32.rshift, bit32.arshift
local countlz = bit32.countlz

Integer.MIN_VALUE = -2147483648
Integer.MAX_VALUE = 2147483647
Integer.SIZE = 32

-- a << n: n mod 32, as Java takes it.
@native
function Integer.shl(a: number, n: number): number
	return int32(lshift(a, band(n, 31)))
end

-- a >> n: the sign shifts in.
function Integer.shr(a: number, n: number): number
	return int32(arshift(a, band(n, 31)))
end

-- a >>> n: zeros shift in.
function Integer.ushr(a: number, n: number): number
	return int32(rshift(a, band(n, 31)))
end

@native
function Integer.band(a: number, b: number): number
	return int32(band(a, b))
end

@native
function Integer.bor(a: number, b: number): number
	return int32(bor(a, b))
end

function Integer.bxor(a: number, b: number): number
	return int32(bxor(a, b))
end

function Integer.bnot(a: number): number
	return int32(bnot(a))
end

function Integer.numberOfLeadingZeros(i: number): number
	return countlz(i)
end

function Integer.compare(x: number, y: number): number
	return if x < y then -1 elseif x == y then 0 else 1
end

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"

-- Integer.toString(i, radix): lowercase digits and a leading '-'. A radix outside 2 to 36 is 10, as Java takes it.
function Integer.toString(i: number, radix: number?): string
	local r = radix or 10
	if r < Character.MIN_RADIX or r > Character.MAX_RADIX then
		r = 10
	end
	if r == 10 then
		return string.format("%d", i)
	end
	-- Built negative, as Java does, so MIN_VALUE needs no special case: -i would leave the int range.
	local negative = i < 0
	local n = if negative then i else -i
	local out = {}
	repeat
		local digit = -Num.imod(n, r)
		table.insert(out, 1, string.sub(DIGITS, digit + 1, digit + 1))
		n = Num.idiv(n, r)
	until n == 0
	return (if negative then "-" else "") .. table.concat(out)
end

-- Integer.toHexString(i): the int's 32 bits as unsigned hex, lowercase, without leading zeros.
function Integer.toHexString(i: number): string
	return string.format("%x", i % 4294967296)
end

local CHAR_PLUS, CHAR_MINUS, CHAR_0 = 43, 45, 48

-- NumberFormatException.forInputString's message.
local function forInputString(s: string, radix: number): string
	return `For input string: "{s}"` .. (if radix == 10 then "" else ` under radix {radix}`)
end

-- Integer.parseInt(s, radix): the int s writes in radix (10 if not given), with an optional leading '+' or '-'.
-- Errors with Java's NumberFormatException message if s isn't one. Digits are Character.digit's, so Unicode's other
-- decimal digits count, as they do in Java. A code point past U+FFFF, two chars in Java, is no digit to either: it
-- has none past U+FFFF.
function Integer.parseInt(s: string, radix: number?): number
	local r = radix or 10
	if r < Character.MIN_RADIX then
		error(`radix {r} less than Character.MIN_RADIX`, 2)
	elseif r > Character.MAX_RADIX then
		error(`radix {r} greater than Character.MAX_RADIX`, 2)
	end
	local units = JavaString.codePoints(s)
	local len = #units
	if len == 0 then
		error(forInputString(s, r), 2)
	end
	local negative = false
	local i = 1
	local limit = -Integer.MAX_VALUE
	local first = units[1]
	if first < CHAR_0 then
		if first == CHAR_MINUS then
			negative = true
			limit = Integer.MIN_VALUE
		elseif first ~= CHAR_PLUS then
			error(forInputString(s, r), 2)
		end
		if len == 1 then
			error(forInputString(s, r), 2)
		end
		i = 2
	end
	-- Accumulated negative, as Java does, so MIN_VALUE fits. Java also checks result against limit / radix before the
	-- multiply, so the int can't wrap; a double doesn't wrap, so the check after it is enough.
	local result = 0
	while i <= len do
		local digit = Character.digit(units[i], r)
		if digit < 0 then
			error(forInputString(s, r), 2)
		end
		result *= r
		if result < limit + digit then
			error(forInputString(s, r), 2)
		end
		result -= digit
		i += 1
	end
	-- + 0 turns -0 (from "0") into 0: Java's ints have no negative zero.
	return if negative then result else -result + 0
end

-- Integer.valueOf(s, radix): parseInt's int (Java boxes it).
function Integer.valueOf(s: string, radix: number?): number
	return Integer.parseInt(s, radix)
end

return table.freeze(Integer)
