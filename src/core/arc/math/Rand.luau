--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/math/Rand.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: longs as 32-bit halves; no clock seed; int overloads renamed.

-- This class implements the xorshift128+ algorithm that is a very fast, top-quality 64-bit pseudo-random number
-- generator. The quality of this PRNG is much higher than Random's, and its cycle length is 2^128 - 1, which is more
-- than enough for any single-thread application. More details and algorithms can be found at
-- http://xorshift.di.unimi.it/.
--
-- Instances of RandomXS128 are not thread-safe.
-- @author Inferno
-- @author davebaol
--
-- The translation:
-- - A long is two unsigned 32-bit halves (src/core/java/Long.luau). The state is seed0hi, seed0lo, seed1hi and
--   seed1lo. nextLong() and getState() return a long as hi, lo, and setState() takes each long as hi, lo.
-- - Java's no-argument constructor seeds from the clock, which the pure core never reads (CLAUDE.md, rule 2). Rand.new()
--   with no seed starts where Java's new Rand(0) does. A caller whose results depend on it seeds it from world state.
-- - Java overloads random() and range() by int or float arguments. The float ones keep the names, and the int ones are
--   randomInt() and rangeInt(). Arity overloads are optional arguments.
-- - setSeed() takes a number (an integer within 2^53 of zero), and setSeedLong() takes a long as hi, lo.
-- - Java's nextLong(long n) is nextLongBounded(n). It and nextInt(n) take bounds up to 2^37 (Long.remSmall).
local Long = require("../../java/Long")
local Num = require("../../java/Num")

local f32, int32 = Num.f32, Num.int32
local band, bor, bxor, lshift, rshift = bit32.band, bit32.bor, bit32.bxor, bit32.lshift, bit32.rshift

local TWO32 = 4294967296
local TWO31 = 2147483648
-- Normalization constant for double.
local NORM_DOUBLE = 1.0 / 2 ^ 53
-- Normalization constant for float.
local NORM_FLOAT = 1.0 / 2 ^ 24

local Rand = {}
Rand.__index = Rand

type Fields = {
	-- The first half of the internal state of this pseudo-random number generator, as hi and lo.
	seed0hi: number,
	seed0lo: number,
	-- The second half of the internal state of this pseudo-random number generator, as hi and lo.
	seed1hi: number,
	seed1lo: number,
}

export type Rand = typeof(setmetatable({} :: Fields, Rand))

-- Creates a new random number generator using a single long seed (a number here), or as Java's new Rand(0) does.
function Rand.new(seed: number?): Rand
	local self = setmetatable({ seed0hi = 0, seed0lo = 0, seed1hi = 0, seed1lo = 0 } :: Fields, Rand)
	self:setSeed(seed or 0)
	return self
end

-- Creates a new random number generator using two long seeds, each as hi, lo.
function Rand.fromState(seed0hi: number, seed0lo: number, seed1hi: number, seed1lo: number): Rand
	local self = setmetatable({ seed0hi = 0, seed0lo = 0, seed1hi = 0, seed1lo = 0 } :: Fields, Rand)
	self:setState(seed0hi, seed0lo, seed1hi, seed1lo)
	return self
end

local function murmurHash3(hi: number, lo: number): (number, number)
	hi, lo = Long.bxor(hi, lo, Long.ushr(hi, lo, 33))
	hi, lo = Long.mul(hi, lo, 0xff51afd7, 0xed558ccd)
	hi, lo = Long.bxor(hi, lo, Long.ushr(hi, lo, 33))
	hi, lo = Long.mul(hi, lo, 0xc4ceb9fe, 0x1a85ec53)
	hi, lo = Long.bxor(hi, lo, Long.ushr(hi, lo, 33))
	return hi, lo
end

-- Returns the next pseudo-random, uniformly distributed long value from this random number generator's sequence, as
-- hi, lo.
--
-- Subclasses should override this, as this is used by all other methods.
function Rand.nextLong(self: Rand): (number, number)
	local s1hi, s1lo = self.seed0hi, self.seed0lo
	local s0hi, s0lo = self.seed1hi, self.seed1lo
	self.seed0hi, self.seed0lo = s0hi, s0lo
	-- s1 ^= s1 << 23
	s1hi = bxor(s1hi, bor(lshift(s1hi, 23), rshift(s1lo, 9)))
	s1lo = bxor(s1lo, lshift(s1lo, 23))
	-- seed1 = s1 ^ s0 ^ (s1 >>> 17) ^ (s0 >>> 26)
	local hi = bxor(s1hi, s0hi, rshift(s1hi, 17), rshift(s0hi, 26))
	local lo = bxor(s1lo, s0lo, bor(rshift(s1lo, 17), lshift(s1hi, 15)), bor(rshift(s0lo, 26), lshift(s0hi, 6)))
	self.seed1hi, self.seed1lo = hi, lo
	-- return seed1 + s0
	lo += s0lo
	if lo >= TWO32 then
		return (hi + s0hi + 1) % TWO32, lo - TWO32
	end
	return (hi + s0hi) % TWO32, lo
end

-- Java's protected next(bits): the low `bits` bits (1 to 32) of the next long, as an int.
function Rand.next(self: Rand, bits: number): number
	local _, lo = self:nextLong()
	local masked = if bits >= 32 then lo else band(lo, lshift(1, bits) - 1)
	return if masked >= TWO31 then masked - TWO32 else masked
end

-- Returns a pseudo-random, uniformly distributed long value between 0 (inclusive) and n (exclusive), drawn from this
-- random number generator's sequence. The algorithm used to generate the value guarantees that the result is uniform,
-- provided that the sequence of 64-bit values produced by this generator is. n is a number from 1 to 2^37.
function Rand.nextLongBounded(self: Rand, n: number): number
	if n <= 0 then
		error("IllegalArgumentException: n must be positive", 0)
	end
	local n1hi, n1lo = Long.fromNumber(n - 1)
	while true do
		-- bits = nextLong() >>> 1
		local hi, lo = self:nextLong()
		local bhi, blo = rshift(hi, 1), bor(rshift(lo, 1), lshift(hi, 31))
		local value = Long.remSmall(bhi, blo, n)
		-- if (bits - value + (n - 1) >= 0) return value: it is negative when the sum overflowed.
		local dhi, dlo = Long.sub(bhi, blo, value // TWO32, value % TWO32)
		local shi = Long.add(dhi, dlo, n1hi, n1lo)
		if shi < TWO31 then
			return value
		end
	end
end

-- With no bound, the next pseudo-random int (the low 32 bits of the next long). With a positive bound n, a
-- pseudo-random, uniformly distributed int between 0 (inclusive) and n (exclusive).
function Rand.nextInt(self: Rand, n: number?): number
	if n == nil then
		local _, lo = self:nextLong()
		return if lo >= TWO31 then lo - TWO32 else lo
	end
	return self:nextLongBounded(n)
end

-- Returns a pseudo-random, uniformly distributed double value between 0.0 and 1.0 from this random number
-- generator's sequence.
function Rand.nextDouble(self: Rand): number
	local hi, lo = self:nextLong()
	-- (nextLong() >>> 11) * NORM_DOUBLE: 53 bits, exact in a double.
	return (hi * 2097152 + rshift(lo, 11)) * NORM_DOUBLE
end

-- Returns a pseudo-random, uniformly distributed float value between 0.0 and 1.0 from this random number generator's
-- sequence.
function Rand.nextFloat(self: Rand): number
	local hi = self:nextLong()
	-- (float)((nextLong() >>> 40) * NORM_FLOAT): 24 bits, exact in a float.
	return rshift(hi, 8) * NORM_FLOAT
end

-- Whether nextFloat() would be less than limit. If so it isn't taken, and else it is. nextLong and nextFloat in place: what rests in a base
-- asks this hundreds of times a tick (Idle.drawn).
function Rand.nextFloatBelow(self: Rand, limit: number): boolean
	local s1hi, s1lo = self.seed0hi, self.seed0lo
	local s0hi, s0lo = self.seed1hi, self.seed1lo
	s1hi = bxor(s1hi, bor(lshift(s1hi, 23), rshift(s1lo, 9)))
	s1lo = bxor(s1lo, lshift(s1lo, 23))
	local hi = bxor(s1hi, s0hi, rshift(s1hi, 17), rshift(s0hi, 26))
	local lo = bxor(s1lo, s0lo, bor(rshift(s1lo, 17), lshift(s1hi, 15)), bor(rshift(s0lo, 26), lshift(s0hi, 6)))
	local top = if lo + s0lo >= TWO32 then hi + s0hi + 1 else hi + s0hi
	if rshift(top % TWO32, 8) * NORM_FLOAT < limit then
		return true
	end
	self.seed0hi, self.seed0lo, self.seed1hi, self.seed1lo = s0hi, s0lo, hi, lo
	return false
end

-- Returns a pseudo-random, uniformly distributed boolean value from this random number generator's sequence.
function Rand.nextBoolean(self: Rand): boolean
	local _, lo = self:nextLong()
	return band(lo, 1) ~= 0
end

-- Generates random bytes and places them into a user-supplied buffer, as Java fills a byte[]: from the end, eight
-- bytes per long, low byte first.
function Rand.nextBytes(self: Rand, bytes: buffer)
	local i = buffer.len(bytes)
	while i ~= 0 do
		local n = if i < 8 then i else 8
		local hi, lo = self:nextLong()
		while n ~= 0 do
			n -= 1
			i -= 1
			buffer.writeu8(bytes, i, band(lo, 0xff))
			hi, lo = Long.ushr(hi, lo, 8)
		end
	end
end

-- Sets the internal seed of this generator based on the given long value, as hi, lo.
--
-- The given seed is passed twice through a hash function. This way, if the user passes a small value we avoid the
-- short irregular transient associated with states having a very small number of bits set.
-- A nonzero seed for this generator (if zero, the generator will be seeded with Long.MIN_VALUE).
function Rand.setSeedLong(self: Rand, hi: number, lo: number)
	if hi == 0 and lo == 0 then
		hi = TWO31
	end
	local s0hi, s0lo = murmurHash3(hi, lo)
	self:setState(s0hi, s0lo, murmurHash3(s0hi, s0lo))
end

-- setSeed with a number: an integer within 2^53 of zero.
function Rand.setSeed(self: Rand, seed: number)
	local hi, lo = Long.fromNumber(seed)
	self:setSeedLong(hi, lo)
end

function Rand.chance(self: Rand, chance: number): boolean
	return self:nextDouble() < chance
end

-- A float in [-amount, amount).
function Rand.range(self: Rand, amount: number): number
	return f32(f32(self:nextFloat() * amount) * 2 - amount)
end

-- random(max): a float in [0, max). random(min, max): a float in [min, max).
function Rand.random(self: Rand, a: number, b: number?): number
	if b == nil then
		return f32(self:nextFloat() * a)
	end
	return f32(a + f32(f32(b - a) * self:nextFloat()))
end

-- Java's random(int max), inclusive: an int in [0, max]. With two arguments, random(int min, int max): an int in
-- [min, max], or min when min >= max.
function Rand.randomInt(self: Rand, a: number, b: number?): number
	if b == nil then
		return self:nextInt(int32(a + 1))
	end
	if a >= b then
		return a
	end
	return int32(a + self:nextInt(int32(b - a + 1)))
end

-- Java's range(int amount): an int in [-amount, amount].
function Rand.rangeInt(self: Rand, amount: number): number
	return int32(self:nextInt(int32(amount * 2 + 1)) - amount)
end

-- Sets the internal state of this generator: each half of the state as hi, lo.
function Rand.setState(self: Rand, seed0hi: number, seed0lo: number, seed1hi: number, seed1lo: number)
	self.seed0hi, self.seed0lo = seed0hi, seed0lo
	self.seed1hi, self.seed1lo = seed1hi, seed1lo
end

-- Returns one of the internal seeds, as hi, lo, to allow state saving. `seed` must be 0 or 1, designating which of
-- the 2 long seeds to return.
function Rand.getState(self: Rand, seed: number): (number, number)
	if seed == 0 then
		return self.seed0hi, self.seed0lo
	end
	return self.seed1hi, self.seed1lo
end

return Rand
