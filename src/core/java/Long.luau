--!strict
-- Rodustry: original file (GPL-3.0).
-- Java's long (a 64-bit two's complement integer) on Luau's doubles, which hold only 53 bits exactly. A long is a pair
-- of unsigned 32-bit numbers, hi and lo, passed and returned as two values so no table is allocated: Long.add(ahi,
-- alo, bhi, blo) returns hi, lo. Every operation wraps at 64 bits, as Java's does.

local Num = require("./Num")

local Long = {}

local TWO32 = 4294967296
local TWO31 = 2147483648
local TWO16 = 65536

local f32 = Num.f32
local band, bor, bxor, lshift, rshift = bit32.band, bit32.bor, bit32.bxor, bit32.lshift, bit32.rshift

-- The low 32 bits of a * b, for a and b in [0, 2^32): each partial product stays under 2^53.
local function mul32(a: number, b: number): number
	local ah, al = a // TWO16, a % TWO16
	return (al * b + ((ah * b) % TWO16) * TWO16) % TWO32
end

-- The full 64-bit product of a and b in [0, 2^32), as hi, lo.
local function mul32wide(a: number, b: number): (number, number)
	local a1, a0 = a // TWO16, a % TWO16
	local b1, b0 = b // TWO16, b % TWO16
	local p00 = a0 * b0
	local mid = a0 * b1 + a1 * b0 + p00 // TWO16
	local lo = p00 % TWO16 + (mid % TWO16) * TWO16
	local hi = a1 * b1 + mid // TWO16
	return hi, lo
end

-- The long with the value of x, an integer with |x| < 2^53.
function Long.fromNumber(x: number): (number, number)
	if x >= 0 then
		return (x // TWO32) % TWO32, x % TWO32
	end
	-- Two's complement: 2^64 + x, built without leaving exact range.
	local hi, lo = Long.fromNumber(-x)
	return Long.neg(hi, lo)
end

-- The long's value as a double: exact when it is within 2^53 of zero, the nearest double otherwise.
function Long.toNumber(hi: number, lo: number): number
	if hi >= TWO31 then
		local nhi, nlo = Long.neg(hi, lo)
		return -(nhi * TWO32 + nlo)
	end
	return hi * TWO32 + lo
end

-- Java's (float) cast of a long: rounded once. A long past 2^53 is first cut to 53 bits with the bits it drops folded
-- into the last (rounding to odd), which then rounds to a float as the whole long would.
function Long.toFloat(hi: number, lo: number): number
	local negative = hi >= 0x80000000
	if negative then
		hi, lo = Long.neg(hi, lo)
	end
	local value
	if hi < 0x200000 then
		value = hi * TWO32 + lo
	else
		-- hi has bitLength bits, at least 22 here.
		local bitLength = 22
		while hi >= 2 ^ bitLength do
			bitLength += 1
		end
		local drop = bitLength + 32 - 53
		local dropped = lo % 2 ^ drop
		local kept = lo - dropped
		if dropped ~= 0 then
			kept = bor(kept, 2 ^ drop)
		end
		value = hi * TWO32 + kept
	end
	value = f32(value)
	return if negative then -value else value
end

-- Java's (long) cast of a double: truncates toward zero, saturates at the long range, and takes NaN to 0.
function Long.fromDouble(x: number): (number, number)
	if x ~= x then
		return 0, 0
	elseif x >= 2 ^ 63 then
		return 0x7fffffff, 0xffffffff
	elseif x <= -(2 ^ 63) then
		return 0x80000000, 0
	elseif x < 0 then
		return Long.neg(Long.fromDouble(-x))
	end
	-- Past 2^53 a double is already an integer, and dividing it by 2^32 is exact.
	local t = math.floor(x)
	return t // TWO32, t % TWO32
end

-- Java's (int) cast of a long: its low 32 bits, signed.
function Long.toInt(_hi: number, lo: number): number
	return if lo >= TWO31 then lo - TWO32 else lo
end

-- The long written as 16 hex digits (an unsigned view of its bits), and back.
function Long.toHex(hi: number, lo: number): string
	return string.format("%08x%08x", hi, lo)
end

function Long.fromHex(text: string): (number, number)
	local digits = string.gsub(string.lower(text), "^0x", "")
	if not string.match(digits, "^%x+$") or #digits > 16 then
		error(`not a long in hex: {text}`, 2)
	end
	digits = string.rep("0", 16 - #digits) .. digits
	return tonumber(string.sub(digits, 1, 8), 16) :: number, tonumber(string.sub(digits, 9, 16), 16) :: number
end

-- Long.compare: -1, 0 or 1 as a < b, a == b or a > b, signed.
function Long.compare(ahi: number, alo: number, bhi: number, blo: number): number
	-- Flipping the sign bits turns the signed order of the high halves into their unsigned order.
	local a, b = bxor(ahi, 0x80000000), bxor(bhi, 0x80000000)
	if a ~= b then
		return if a < b then -1 else 1
	elseif alo ~= blo then
		return if alo < blo then -1 else 1
	end
	return 0
end

@native
function Long.isNegative(hi: number, _lo: number): boolean
	return hi >= TWO31
end

@native
function Long.neg(hi: number, lo: number): (number, number)
	return Long.add(bxor(hi, 0xffffffff), bxor(lo, 0xffffffff), 0, 1)
end

@native
function Long.add(ahi: number, alo: number, bhi: number, blo: number): (number, number)
	local lo = alo + blo
	local carry = if lo >= TWO32 then 1 else 0
	return (ahi + bhi + carry) % TWO32, lo % TWO32
end

@native
function Long.sub(ahi: number, alo: number, bhi: number, blo: number): (number, number)
	local nhi, nlo = Long.neg(bhi, blo)
	return Long.add(ahi, alo, nhi, nlo)
end

@native
function Long.mul(ahi: number, alo: number, bhi: number, blo: number): (number, number)
	local hi, lo = mul32wide(alo, blo)
	return (hi + mul32(ahi, blo) + mul32(alo, bhi)) % TWO32, lo
end

function Long.bxor(ahi: number, alo: number, bhi: number, blo: number): (number, number)
	return bxor(ahi, bhi), bxor(alo, blo)
end

function Long.band(ahi: number, alo: number, bhi: number, blo: number): (number, number)
	return band(ahi, bhi), band(alo, blo)
end

function Long.bor(ahi: number, alo: number, bhi: number, blo: number): (number, number)
	return bor(ahi, bhi), bor(alo, blo)
end

-- x << n, for n in [0, 63].
function Long.shl(hi: number, lo: number, n: number): (number, number)
	if n == 0 then
		return hi, lo
	elseif n < 32 then
		return bor(lshift(hi, n), rshift(lo, 32 - n)), lshift(lo, n)
	end
	return lshift(lo, n - 32), 0
end

-- x >>> n, for n in [0, 63]: zeros shift in.
function Long.ushr(hi: number, lo: number, n: number): (number, number)
	if n == 0 then
		return hi, lo
	elseif n < 32 then
		return rshift(hi, n), bor(rshift(lo, n), lshift(hi, 32 - n))
	end
	return 0, rshift(hi, n - 32)
end

-- x >> n, for n in [0, 63]: the sign bit shifts in.
function Long.shr(hi: number, lo: number, n: number): (number, number)
	local fill = if hi >= TWO31 then 0xffffffff else 0
	if n == 0 then
		return hi, lo
	elseif n < 32 then
		return bor(rshift(hi, n), lshift(fill, 32 - n)), bor(rshift(lo, n), lshift(hi, 32 - n))
	end
	return fill, bor(rshift(hi, n - 32), if n == 32 then 0 else lshift(fill, 64 - n))
end

-- Long.numberOfLeadingZeros: the zero bits above the highest one bit, 64 for 0.
function Long.numberOfLeadingZeros(hi: number, lo: number): number
	return if hi ~= 0 then bit32.countlz(hi) else 32 + bit32.countlz(lo)
end

-- Unsigned a / b and a % b, for 0 < b <= 2^63 and a < 2^64, by shifting and subtracting a bit at a time: the
-- remainder stays under b, so doubling it stays under 2^64.
@native
local function udivmod(ahi: number, alo: number, bhi: number, blo: number): (number, number, number, number)
	local qhi, qlo, rhi, rlo = 0, 0, 0, 0
	for i = 63, 0, -1 do
		local bit = if i >= 32 then band(rshift(ahi, i - 32), 1) else band(rshift(alo, i), 1)
		rhi, rlo = bor(lshift(rhi, 1), rshift(rlo, 31)), bor(lshift(rlo, 1), bit)
		if rhi > bhi or (rhi == bhi and rlo >= blo) then
			rhi, rlo = Long.sub(rhi, rlo, bhi, blo)
			if i >= 32 then
				qhi = bor(qhi, lshift(1, i - 32))
			else
				qlo = bor(qlo, lshift(1, i))
			end
		end
	end
	return qhi, qlo, rhi, rlo
end

-- |x| as an unsigned long: Long.MIN_VALUE's is 2^63.
local function magnitude(hi: number, lo: number): (number, number)
	if hi >= TWO31 then
		return Long.neg(hi, lo)
	end
	return hi, lo
end

-- Java's a / b on longs: truncates toward zero, Long.MIN_VALUE / -1 wraps to Long.MIN_VALUE, and b = 0 throws.
function Long.div(ahi: number, alo: number, bhi: number, blo: number): (number, number)
	if bhi == 0 and blo == 0 then
		error("ArithmeticException: / by zero", 2)
	end
	local negA, negB = ahi >= TWO31, bhi >= TWO31
	-- Negating Long.MIN_VALUE gives it back, which read unsigned is its magnitude, 2^63.
	local mhi, mlo = magnitude(ahi, alo)
	local nhi, nlo = magnitude(bhi, blo)
	local qhi, qlo = udivmod(mhi, mlo, nhi, nlo)
	if negA ~= negB then
		return Long.neg(qhi, qlo)
	end
	return qhi, qlo
end

-- Java's a % b on longs: the sign of a, and b = 0 throws.
function Long.rem(ahi: number, alo: number, bhi: number, blo: number): (number, number)
	if bhi == 0 and blo == 0 then
		error("ArithmeticException: / by zero", 2)
	end
	local negA = ahi >= TWO31
	local mhi, mlo = magnitude(ahi, alo)
	local nhi, nlo = magnitude(bhi, blo)
	local _, _, rhi, rlo = udivmod(mhi, mlo, nhi, nlo)
	if negA then
		return Long.neg(rhi, rlo)
	end
	return rhi, rlo
end

-- Unsigned x / n and x % n for x < 2^64 and n in [1, 2^37], sixteen bits at a time, so each step stays under 2^53.
local function udivSmall(hi: number, lo: number, n: number): (number, number, number)
	local r = 0
	local q = table.create(4, 0)
	for i, chunk in { hi // TWO16, hi % TWO16, lo // TWO16, lo % TWO16 } do
		local x = r * TWO16 + chunk
		q[i] = x // n
		r = x % n
	end
	return q[1] * TWO16 + q[2], q[3] * TWO16 + q[4], r
end

-- Java's Long.toString: the long in decimal, with a minus sign if it is negative.
function Long.toDecimal(hi: number, lo: number): string
	local negative = hi >= TWO31
	if negative then
		-- Long.MIN_VALUE negates to itself, 2^63 read unsigned: its magnitude.
		hi, lo = Long.neg(hi, lo)
	end
	local groups = {}
	repeat
		local r
		hi, lo, r = udivSmall(hi, lo, 1000000000)
		table.insert(groups, 1, r)
	until hi == 0 and lo == 0
	local parts = { string.format("%d", groups[1]) }
	for i = 2, #groups do
		parts[i] = string.format("%09d", groups[i])
	end
	return (if negative then "-" else "") .. table.concat(parts)
end

-- x % n for a non-negative long x and an integer n in [1, 2^37]: what Java's % gives for those.
function Long.remSmall(hi: number, lo: number, n: number): number
	if n < 1 or n > 137438953472 or Long.isNegative(hi, lo) then
		error("remSmall needs x >= 0 and 1 <= n <= 2^37", 2)
	end
	-- Sixteen bits at a time, so r * 2^16 + chunk stays under 2^53.
	local r = (hi // TWO16) % n
	r = (r * TWO16 + hi % TWO16) % n
	r = (r * TWO16 + lo // TWO16) % n
	return (r * TWO16 + lo % TWO16) % n
end

return table.freeze(Long)
