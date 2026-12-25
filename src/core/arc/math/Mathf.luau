--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/Mathf.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: floats rounded per step; overloads by type renamed.
--
-- The translation:
-- - Each float operation rounds to a 32-bit float, as Java's float arithmetic does (Num.f32), so float arguments give
--   Java's results to the bit. tests/core/arc/math/Mathf.spec.luau holds every function to the results Arc's Mathf
--   gave (data/upstream/vectors/mathf.json). Arithmetic that Java does in doubles stays in doubles.
-- - Overloads that differ by argument type: the float one keeps the name; the int one takes Int (clampInt, powInt,
--   randomInt, rangeInt, roundInt, log2Int, modInt, randomSeedInt); round(float value, int step), which returns an
--   int, is roundIntStep. The long ones take Long (digitsLong, clampLong, randomLong), with each long as hi, lo
--   (src/core/java/Long.luau). sign(boolean) is signBool. The double overloads of clamp() and zero() are the float
--   ones, since Luau has one number type. arrive(Position, ...) is arrivePosition(). Overloads by arity are optional
--   arguments.
-- - randomSeed() and its kin take the seed as a number, an integer within 2^53 of zero: upstream passes ints.
-- - The sine table is a buffer of 32-bit floats, as Java's float[] holds them, read at 0-based indices.
-- - signs, zeroOne and booleans are Luau arrays: Java's signs[i] is signs[i + 1].
-- - rand starts as Java's new Rand(0) would (Rand.luau says why). Whatever depends on it seeds it from world state.
local Long = require("../../java/Long")
local Num = require("../../java/Num")
local Rand = require("./Rand")
local Time = require("../util/Time")

local int32, imod = Num.int32, Num.imod
local band, bor, arshift, countlz = bit32.band, bit32.bor, bit32.arshift, bit32.countlz
local abs, sqrt, fmod = math.abs, math.sqrt, math.fmod
local readf32, writef32 = buffer.readf32, buffer.writef32

-- Num.f32, Num.min, Num.max and Num.toInt, which the compiler inlines only from their own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local function jmin(a: number, b: number): number
	if a ~= a then
		return a
	elseif a == 0 and b == 0 and 1 / b < 0 then
		return b
	end
	return if a <= b then a else b
end

local function jmax(a: number, b: number): number
	if a ~= a then
		return a
	elseif a == 0 and b == 0 and 1 / a < 0 then
		return b
	end
	return if a >= b then a else b
end

local function toInt(x: number): number
	if x ~= x then
		return 0
	elseif x >= 2147483647 then
		return 2147483647
	elseif x <= -2147483648 then
		return -2147483648
	end
	return (if x < 0 then math.ceil(x) else math.floor(x)) + 0
end

-- Mathf.clamp of three floats and Mathf.lerp, inlined into what is built on them.
local function clampTo(value: number, min: number, max: number): number
	return jmax(jmin(value, max), min)
end

local function lerpTo(fromValue: number, toValue: number, progress: number): number
	return f32(fromValue + f32(f32(toValue - fromValue) * progress))
end

local Mathf = {}

Mathf.signs = table.freeze({ -1, 1 })
Mathf.zeroOne = table.freeze({ 0, 1 })
Mathf.booleans = table.freeze({ true, false })
Mathf.FLOAT_ROUNDING_ERROR = f32(0.000001) -- 32 bits
Mathf.PI = f32(3.1415927)
Mathf.pi = Mathf.PI
Mathf.halfPi = f32(Mathf.PI / 2)
Mathf.PI2 = f32(Mathf.PI * 2)
Mathf.E = f32(2.7182818)
Mathf.sqrt2 = f32(sqrt(2))
Mathf.sqrt3 = f32(sqrt(3))
-- multiply by this to convert from radians to degrees
Mathf.radiansToDegrees = f32(180 / Mathf.PI)
Mathf.radDeg = Mathf.radiansToDegrees
-- multiply by this to convert from degrees to radians
Mathf.degreesToRadians = f32(Mathf.PI / 180)
Mathf.degRad = Mathf.degreesToRadians
Mathf.doubleDegRad = 0.017453292519943295
Mathf.doubleRadDeg = 57.29577951308232

local PI, halfPi, PI2 = Mathf.PI, Mathf.halfPi, Mathf.PI2
local FLOAT_ROUNDING_ERROR = Mathf.FLOAT_ROUNDING_ERROR

local sinBits = 14 -- 16KB. Adjust for accuracy.
local sinMask = bit32.bnot(bit32.lshift(-1, sinBits))
local sinCount = sinMask + 1
local sinTable = buffer.create(sinCount * 4)
local radFull = f32(PI * 2)
local degFull = 360
local radToIndex = f32(sinCount / radFull)
local degToIndex = f32(sinCount / degFull)
local BIG_ENOUGH_INT = 16 * 1024
local BIG_ENOUGH_FLOOR = BIG_ENOUGH_INT
local CEIL = 0.9999999
local BIG_ENOUGH_ROUND = BIG_ENOUGH_INT + 0.5
local seedr = Rand.new()

do
	for i = 0, sinCount - 1 do
		writef32(sinTable, i * 4, math.sin(f32(f32(f32(i + 0.5) / sinCount) * radFull)))
	end
	for i = 0, 359, 90 do
		writef32(sinTable, band(toInt(f32(i * degToIndex)), sinMask) * 4, math.sin(f32(i * Mathf.degreesToRadians)))
	end
	writef32(sinTable, 0, 0)
	writef32(sinTable, band(toInt(f32(90 * degToIndex)), sinMask) * 4, 1)
	writef32(sinTable, band(toInt(f32(180 * degToIndex)), sinMask) * 4, 0)
	writef32(sinTable, band(toInt(f32(270 * degToIndex)), sinMask) * 4, -1)
end

-- The sine table, private in Java: 2^14 floats over one turn. The spec checks it against Java's.
Mathf.sinTable = sinTable

Mathf.rand = Rand.new()

-- The scratch vectors arrive() uses (Java's v1 and v3), made on its first call: Vec2 requires this module, so this
-- one requires Vec2 only then.
local v1: any, v3: any

local function sinRad(radians: number): number
	return readf32(sinTable, band(toInt(f32(radians * radToIndex)), sinMask) * 4)
end

local function cosRad(radians: number): number
	return readf32(sinTable, band(toInt(f32(f32(radians + halfPi) * radToIndex)), sinMask) * 4)
end

-- sin(radians): the sine in radians from a lookup table. sin(scl, mag): sin(Time.time / scl) * mag.
-- sin(radians, scl, mag): sin(radians / scl) * mag.
@native
function Mathf.sin(a: number, b: number?, c: number?): number
	if c ~= nil then
		return f32(sinRad(f32(a / b :: number)) * c)
	elseif b ~= nil then
		return f32(sinRad(f32(Time.time / a)) * b)
	end
	return sinRad(a)
end

-- cos(radians): the cosine in radians from a lookup table. cos(radians, scl, mag): cos(radians / scl) * mag.
@native
function Mathf.cos(radians: number, scl: number?, mag: number?): number
	if scl ~= nil then
		return f32(cosRad(f32(radians / scl)) * mag :: number)
	end
	return cosRad(radians)
end

-- Returns the sine in degrees from a lookup table.
@native
function Mathf.sinDeg(degrees: number): number
	return readf32(sinTable, band(toInt(f32(degrees * degToIndex)), sinMask) * 4)
end

-- Returns the cosine in degrees from a lookup table.
@native
function Mathf.cosDeg(degrees: number): number
	return readf32(sinTable, band(toInt(f32(f32(degrees + 90) * degToIndex)), sinMask) * 4)
end

-- absin(scl, mag): absin(Time.time, scl, mag). absin(in, scl, mag): a sine wave shifted up to stay at or above 0.
function Mathf.absin(a: number, b: number, c: number?): number
	if c == nil then
		return Mathf.absin(Time.time, a, b)
	end
	return f32(f32(Mathf.sin(a, f32(b * 2), c) + c) / 2)
end

function Mathf.tan(radians: number, scl: number, mag: number): number
	return f32(f32(sinRad(f32(radians / scl)) / cosRad(f32(radians / scl))) * mag)
end

@native
function Mathf.angle(x: number, y: number): number
	local result = f32(Mathf.atan2(x, y) * Mathf.radDeg)
	if result < 0 then
		result = f32(result + 360)
	end
	return result
end

function Mathf.angleExact(x: number, y: number): number
	local result = f32(f32(math.atan2(y, x)) * Mathf.radDeg)
	if result < 0 then
		result = f32(result + 360)
	end
	return result
end

-- Wraps the given angle to the range [-PI, PI].
function Mathf.wrapAngleAroundZero(a: number): number
	if a >= 0 then
		local rotation = fmod(a, PI2)
		if rotation > PI then
			rotation = f32(rotation - PI2)
		end
		return rotation
	else
		local rotation = fmod(-a, PI2)
		if rotation > PI then
			rotation = f32(rotation - PI2)
		end
		return -rotation
	end
end

-- Math.copySign(magnitude, sign) for a sign that is not NaN.
local function copySign(magnitude: number, sign: number): number
	local negative = sign < 0 or (sign == 0 and 1 / sign < 0)
	return if negative then -abs(magnitude) else abs(magnitude)
end

-- A variant on atan that does not tolerate infinite inputs for speed reasons, and because infinite inputs only
-- should ever be an option for the atan2 function. The input is a double and the arithmetic is Java's, in doubles.
@native
local function atn(i: number): number
	local n = abs(i)
	local c = (n - 1.0) / (n + 1.0)
	local c2 = c * c
	local c3 = c * c2
	local c5 = c3 * c2
	local c7 = c5 * c2
	local c9 = c7 * c2
	local c11 = c9 * c2
	return f32(
		copySign(
			(math.pi * 0.25)
				+ (
					0.99997726 * c
					- 0.33262347 * c3
					+ 0.19354346 * c5
					- 0.11643287 * c7
					+ 0.05265332 * c9
					- 0.0117212 * c11
				),
			i
		)
	)
end

-- Close approximation of the frequently-used trigonometric method atan2, with higher precision than libGDX's atan2
-- approximation. Average error is 1.057E-6 radians; maximum error is 1.922E-6. Takes x and y (in that unusual order)
-- as floats, and returns the angle from the origin to that point in radians. Note the order: x first, then y.
@native
function Mathf.atan2(x: number, y: number): number
	local n = f32(y / x)
	if n ~= n then
		n = if y == x then 1 else -1 -- if both y and x are infinite, n would be NaN
	elseif n - n ~= n - n then
		x = 0 -- if n is infinite, y is infinitely larger than x.
	end
	if x > 0 then
		return atn(n)
	elseif x < 0 then
		return if y >= 0 then f32(atn(n) + PI) else f32(atn(n) - PI)
	elseif y > 0 then
		return f32(x + halfPi)
	elseif y < 0 then
		return f32(x - halfPi)
	end
	return x + y -- returns 0 for 0,0 or NaN if either y or x is NaN
end

-- The number of decimal digits in a non-negative int.
function Mathf.digits(n: number): number
	return if n < 100000
		then (if n < 100 then (if n < 10 then 1 else 2) else (if n < 1000 then 3 elseif n < 10000 then 4 else 5))
		else (if n < 10000000
			then (if n < 1000000 then 6 else 7)
			elseif n < 100000000 then 8
			elseif n < 1000000000 then 9
			else 10)
end

-- The number of decimal digits in a long, as hi, lo.
function Mathf.digitsLong(hi: number, lo: number): number
	if hi == 0 and lo == 0 then
		return 1
	end
	return toInt(math.log10(Long.toNumber(hi, lo)) + 1)
end

@native
function Mathf.sqrt(x: number): number
	return f32(sqrt(x))
end

function Mathf.sqr(x: number): number
	return f32(x * x)
end

-- map(value, froma, toa, fromb, tob): maps a value from one range to another.
-- map(value, from, to): maps a value from [0, 1] to [from, to].
function Mathf.map(value: number, a: number, b: number, c: number?, d: number?): number
	if c == nil then
		return Mathf.map(value, 0, 1, a, b)
	end
	local froma, toa, fromb, tob = a, b, c, d :: number
	return f32(fromb + f32(f32(f32(value - froma) * f32(tob - fromb)) / f32(toa - froma)))
end

-- Returns -1 if f < 0, 1 otherwise.
function Mathf.sign(f: number): number
	return if f < 0 then -1 else 1
end

-- Returns 1 if true, -1 if false.
function Mathf.signBool(b: boolean): number
	return if b then 1 else -1
end

-- Converts a boolean to an integer: 1 if true, 0 if false.
function Mathf.num(b: boolean): number
	return if b then 1 else 0
end

@native
function Mathf.pow(a: number, b: number): number
	return f32(a ^ b)
end

function Mathf.powInt(a: number, b: number): number
	return toInt(math.ceil(a ^ b))
end

-- range(range): a random float in [-range, range). range(min, max): a random float in [min, max) or (-max, -min].
function Mathf.range(a: number, b: number?): number
	if b == nil then
		return Mathf.random(-a, a)
	end
	if Mathf.chance(0.5) then
		return Mathf.random(a, b)
	end
	return -Mathf.random(a, b)
end

-- Returns a random number between -range and range, inclusive.
function Mathf.rangeInt(range: number): number
	return Mathf.randomInt(-range, range)
end

@native
function Mathf.chanceDelta(d: number): boolean
	return Mathf.rand:nextFloat() < d * Time.delta
end

function Mathf.chance(d: number): boolean
	return d >= 1 or Mathf.rand:nextFloat() < d
end

-- randomInt(range): a random int in [0, range]. randomInt(start, end): a random int in [start, end].
function Mathf.randomInt(a: number, b: number?): number
	if b == nil then
		return Mathf.rand:nextInt(int32(a + 1))
	end
	return int32(a + Mathf.rand:nextInt(int32(b - a + 1)))
end

-- randomLong(range): a random long in [0, range). randomLong(start, end): a random long in [start, end). Each long
-- is hi, lo.
function Mathf.randomLong(ahi: number, alo: number, bhi: number?, blo: number?): (number, number)
	if bhi == nil then
		return Long.fromDouble(Mathf.rand:nextDouble() * Long.toNumber(ahi, alo))
	end
	local dhi, dlo = Long.sub(bhi, blo :: number, ahi, alo)
	local rhi, rlo = Long.fromDouble(Mathf.rand:nextDouble() * Long.toNumber(dhi, dlo))
	return Long.add(ahi, alo, rhi, rlo)
end

-- randomBoolean(): a random boolean. randomBoolean(chance): true with the given chance, in [0, 1].
function Mathf.randomBoolean(chance: number?): boolean
	if chance == nil then
		return Mathf.rand:nextBoolean()
	end
	return Mathf.random() < chance
end

-- random(): a random float in [0, 1). random(range): in [0, range). random(start, end): in [start, end).
function Mathf.random(a: number?, b: number?): number
	if a == nil then
		return Mathf.rand:nextFloat()
	elseif b == nil then
		return f32(Mathf.rand:nextFloat() * a)
	end
	return f32(a + f32(Mathf.rand:nextFloat() * f32(b - a)))
end

-- Returns -1 or 1, randomly.
function Mathf.randomSign(): number
	return if Mathf.rand:nextInt() < 0 then -1 else 1
end

-- Inclusive.
function Mathf.randomSeedInt(seed: number, min: number, max: number): number
	seedr:setSeed(seed)
	if Mathf.isPowerOfTwo(max) then
		seedr:nextInt()
	end
	return int32(seedr:nextInt(int32(max - min + 1)) + min)
end

-- seedr.setSeed(seed * 99999), with the long multiplication's wrap.
local function setSeed99999(seed: number)
	local hi, lo = Long.fromNumber(seed)
	seedr:setSeedLong(Long.mul(hi, lo, 0, 99999))
end

-- randomSeed(seed): a float in [0, 1). randomSeed(seed, max): in [0, max). randomSeed(seed, min, max): in
-- [min, max). Each the same for the same seed.
function Mathf.randomSeed(seed: number, a: number?, b: number?): number
	if b ~= nil then
		local min, max = a :: number, b
		seedr:setSeed(seed)
		return f32(min + f32(seedr:nextFloat() * f32(max - min)))
	end
	setSeed99999(seed)
	if a ~= nil then
		return f32(seedr:nextFloat() * a)
	end
	return seedr:nextFloat()
end

-- Returns a random float between -range and range, the same for the same seed.
function Mathf.randomSeedRange(seed: number, range: number): number
	setSeed99999(seed)
	return f32(f32(range * f32(seedr:nextFloat() - 0.5)) * 2)
end

-- randomTriangular(): a triangularly distributed float in (-1, 1), 0 the most likely. randomTriangular(max): in
-- (-max, max). randomTriangular(min, max): in (min, max), (min + max) / 2 the most likely. randomTriangular(min, max,
-- mode): in (min, max), mode the most likely.
function Mathf.randomTriangular(a: number?, b: number?, c: number?): number
	if a == nil then
		local u = Mathf.rand:nextFloat()
		return f32(u - Mathf.rand:nextFloat())
	elseif b == nil then
		local u = Mathf.rand:nextFloat()
		return f32(f32(u - Mathf.rand:nextFloat()) * a)
	elseif c == nil then
		return Mathf.randomTriangular(a, b, f32(f32(a + b) * 0.5))
	end
	local min, max, mode = a, b, c
	local u = Mathf.rand:nextFloat()
	local d = f32(max - min)
	if u <= f32(f32(mode - min) / d) then
		return f32(min + f32(sqrt(f32(f32(u * d) * f32(mode - min)))))
	end
	return f32(max - f32(sqrt(f32(f32(f32(1 - u) * d) * f32(max - mode)))))
end

-- Returns the next power of two. Returns the specified value if the value is already a power of two.
function Mathf.nextPowerOfTwo(value: number): number
	if value == 0 then
		return 1
	end
	local v = int32(value - 1)
	v = bor(v, arshift(v, 1))
	v = bor(v, arshift(v, 2))
	v = bor(v, arshift(v, 4))
	v = bor(v, arshift(v, 8))
	v = bor(v, arshift(v, 16))
	return int32(v + 1)
end

function Mathf.isPowerOfTwo(value: number): boolean
	return value ~= 0 and band(value, value - 1) == 0
end

@native
function Mathf.clampInt(value: number, min: number, max: number): number
	return math.max(math.min(value, max), min)
end

-- Math.max(Math.min(value, max), min) on longs, each as hi, lo.
function Mathf.clampLong(
	hi: number,
	lo: number,
	minHi: number,
	minLo: number,
	maxHi: number,
	maxLo: number
): (number, number)
	if Long.compare(hi, lo, maxHi, maxLo) > 0 then
		hi, lo = maxHi, maxLo
	end
	if Long.compare(hi, lo, minHi, minLo) < 0 then
		hi, lo = minHi, minLo
	end
	return hi, lo
end

-- clamp(value): clamps to [0, 1]. clamp(value, min, max): clamps to [min, max].
@native
function Mathf.clamp(value: number, min: number?, max: number?): number
	return jmax(jmin(value, max or 1), min or 0)
end

function Mathf.maxZero(val: number): number
	return jmax(val, 0)
end

-- Approaches a value at linear speed.
@native
function Mathf.approach(from: number, to: number, speed: number): number
	return f32(from + clampTo(f32(to - from), -speed, speed))
end

-- Approaches a value at linear speed, multiplied by the delta.
@native
function Mathf.approachDelta(from: number, to: number, speed: number): number
	local step = f32(Time.delta * speed)
	return f32(from + clampTo(f32(to - from), -step, step))
end

-- Linearly interpolates between fromValue to toValue on progress position.
@native
function Mathf.lerp(fromValue: number, toValue: number, progress: number): number
	return lerpTo(fromValue, toValue, progress)
end

-- Linearly interpolates between two values, with the progress multiplied by the delta.
@native
function Mathf.lerpDelta(fromValue: number, toValue: number, progress: number): number
	return lerpTo(fromValue, toValue, clampTo(f32(progress * Time.delta), 0, 1))
end

-- Linearly interpolates between two angles in radians. Takes into account that angles wrap at two pi and always
-- takes the direction with the smallest delta angle.
function Mathf.slerpRad(fromRadians: number, toRadians: number, progress: number): number
	local delta = f32(fmod(f32(f32(f32(toRadians - fromRadians) + PI2) + PI), PI2) - PI)
	return fmod(f32(f32(fromRadians + f32(delta * progress)) + PI2), PI2)
end

-- Linearly interpolates between two angles in degrees. Takes into account that angles wrap at 360 degrees and
-- always takes the direction with the smallest delta angle.
@native
function Mathf.slerp(fromDegrees: number, toDegrees: number, progress: number): number
	local delta = f32(fmod(f32(f32(f32(toDegrees - fromDegrees) + 360) + 180), 360) - 180)
	return fmod(f32(f32(fromDegrees + f32(delta * progress)) + 360), 360)
end

function Mathf.slerpDelta(fromDegrees: number, toDegrees: number, progress: number): number
	return Mathf.slerp(fromDegrees, toDegrees, Mathf.clamp(f32(progress * Time.delta)))
end

-- Returns the largest integer less than or equal to the specified float. This method will only properly floor
-- floats from -(2^14) to (Float.MAX_VALUE - 2^14).
function Mathf.floor(value: number): number
	return int32(toInt(value + BIG_ENOUGH_FLOOR) - BIG_ENOUGH_INT)
end

-- Returns the largest integer less than or equal to the specified float. This method will only properly floor
-- floats that are positive. Note this method simply casts the float to int.
function Mathf.floorPositive(value: number): number
	return toInt(value)
end

-- Returns the smallest integer greater than or equal to the specified float. This method will only properly ceil
-- floats from -(2^14) to (Float.MAX_VALUE - 2^14).
@native
function Mathf.ceil(value: number): number
	return int32(BIG_ENOUGH_INT - toInt(BIG_ENOUGH_FLOOR - value))
end

-- Returns the smallest integer greater than or equal to the specified float. This method will only properly ceil
-- floats that are positive.
function Mathf.ceilPositive(value: number): number
	return toInt(value + CEIL)
end

-- round(value): the closest integer to the specified float. This method will only properly round floats from
-- -(2^14) to (Float.MAX_VALUE - 2^14). round(value, step): value rounded toward zero to a multiple of step, a float.
@native
function Mathf.round(value: number, step: number?): number
	if step ~= nil then
		return f32(toInt(f32(value / step)) * step)
	end
	return int32(toInt(value + BIG_ENOUGH_ROUND) - BIG_ENOUGH_INT)
end

-- An int rounded toward zero to a multiple of step.
function Mathf.roundInt(value: number, step: number): number
	return int32(Num.idiv(value, step) * step)
end

-- A float rounded toward zero to a multiple of an int step, as an int.
function Mathf.roundIntStep(value: number, step: number): number
	return int32(toInt(f32(value / step)) * step)
end

-- Returns the closest integer to the specified float. This method will only properly round floats that are
-- positive.
function Mathf.roundPositive(value: number): number
	return toInt(f32(value + 0.5))
end

-- zero(value): true if the value is zero, within FLOAT_ROUNDING_ERROR. zero(value, tolerance): within tolerance,
-- which is always positive.
@native
function Mathf.zero(value: number, tolerance: number?): boolean
	return abs(value) <= (tolerance or FLOAT_ROUNDING_ERROR)
end

-- equal(a, b): true if a is nearly equal to b, within FLOAT_ROUNDING_ERROR. equal(a, b, tolerance): within
-- tolerance, which is always positive.
@native
function Mathf.equal(a: number, b: number, tolerance: number?): boolean
	return abs(f32(a - b)) <= (tolerance or FLOAT_ROUNDING_ERROR)
end

-- The logarithm of value with base a.
function Mathf.log(a: number, value: number): number
	return f32(math.log(value) / math.log(a))
end

-- The logarithm of value with base 2.
function Mathf.log2(value: number): number
	return Mathf.log(2, value)
end

-- The logarithm of an int with base 2, rounded down: 31 - Integer.numberOfLeadingZeros(value), and 0 for 0.
function Mathf.log2Int(value: number): number
	return if value == 0 then 0 else 31 - countlz(value)
end

-- Mod function that works properly for negative numbers.
@native
function Mathf.mod(f: number, n: number): number
	return fmod(f32(fmod(f, n) + n), n)
end

@native
function Mathf.modInt(x: number, n: number): number
	-- Luau's % floors, which is what the rest comes to while x % n + n is an int.
	if n > 0 and n <= 0x40000000 then
		return x % n
	end
	return imod(int32(imod(x, n) + n), n)
end

-- A value linearly interpolated over an array (a Luau array) at t, in [0, 1]. Java calls t time, a name the purity
-- scan keeps for the clock.
function Mathf.sample(values: { number }, t: number): number
	t = Mathf.clamp(t)
	local last = #values - 1
	local pos = f32(t * last)
	local cur = math.min(toInt(f32(t * last)), last)
	local next = math.min(cur + 1, last)
	local mod = f32(pos - cur)
	return Mathf.lerp(values[cur + 1], values[next + 1], mod)
end

-- Returns 0 at 0 and 1, 1 at 0.5, in a linear arc.
function Mathf.slope(fin: number): number
	return f32(1 - f32(abs(f32(fin - 0.5)) * 2))
end

-- curve(f, offset): 0 below offset, then linear to 1 at 1. curve(f, from, to): 0 below from, 1 above to, linear
-- between.
function Mathf.curve(f: number, a: number, b: number?): number
	if b == nil then
		local offset = a
		if f < offset then
			return 0
		end
		return f32(f32(f - offset) / f32(1 - offset))
	end
	local from, to = a, b
	if f < from then
		return 0
	elseif f > to then
		return 1
	end
	return f32(f32(f - from) / f32(to - from))
end

-- Transforms a 0-1 value to a value with a 0.5 plateau in the middle. When margin = 0.5, this method doesn't do
-- anything.
function Mathf.curveMargin(f: number, marginLeft: number, marginRight: number?): number
	local right = marginRight or marginLeft
	if f < marginLeft then
		return f32(f32(f / marginLeft) * 0.5)
	end
	if f > f32(1 - right) then
		return f32(f32(f32(f32(f32(f - 1) + right) / right) * 0.5) + 0.5)
	end
	return 0.5
end

@native
function Mathf.len(x: number, y: number): number
	return f32(sqrt(f32(f32(x * x) + f32(y * y))))
end

function Mathf.len2(x: number, y: number): number
	return f32(f32(x * x) + f32(y * y))
end

function Mathf.dot(x1: number, y1: number, x2: number, y2: number): number
	return f32(f32(x1 * x2) + f32(y1 * y2))
end

-- dst(x1, y1): the length of (x1, y1). dst(x1, y1, x2, y2): the distance between two points.
@native
function Mathf.dst(x1: number, y1: number, x2: number?, y2: number?): number
	if x2 == nil then
		return f32(sqrt(f32(f32(x1 * x1) + f32(y1 * y1))))
	end
	local xd = f32(x2 - x1)
	local yd = f32(y2 :: number - y1)
	return f32(sqrt(f32(f32(xd * xd) + f32(yd * yd))))
end

-- dst2(x1, y1): the squared length of (x1, y1). dst2(x1, y1, x2, y2): the squared distance between two points.
@native
function Mathf.dst2(x1: number, y1: number, x2: number?, y2: number?): number
	if x2 == nil then
		return f32(f32(x1 * x1) + f32(y1 * y1))
	end
	local xd = f32(x2 - x1)
	local yd = f32(y2 :: number - y1)
	return f32(f32(xd * xd) + f32(yd * yd))
end

-- Manhattan distance.
function Mathf.dstm(x1: number, y1: number, x2: number, y2: number): number
	return f32(abs(f32(x1 - x2)) + abs(f32(y1 - y2)))
end

-- arrive() for two Positions.
function Mathf.arrivePosition(
	pos: any,
	target: any,
	curVel: any,
	radius: number,
	tolerance: number,
	speed: number,
	smoothTime: number
): any
	return Mathf.arrive(
		pos:getX(),
		pos:getY(),
		target:getX(),
		target:getY(),
		curVel,
		radius,
		tolerance,
		speed,
		smoothTime
	)
end

-- The velocity that brings (x, y) to (destX, destY) from curVel: speed until within radius, slower inside it, and
-- zero within tolerance. It returns a shared Vec2, which the next call overwrites.
function Mathf.arrive(
	x: number,
	y: number,
	destX: number,
	destY: number,
	curVel: any,
	radius: number,
	tolerance: number,
	speed: number,
	accel: number
): any
	if v1 == nil then
		local Vec2 = (require :: any)("./geom/Vec2")
		v1, v3 = Vec2.new(), Vec2.new()
	end
	local toTarget = v1:set(destX, destY):sub(x, y)
	local distance = toTarget:len()

	if distance <= tolerance then
		return v3:setZero()
	end
	local targetSpeed = speed
	if distance <= radius then
		targetSpeed = f32(targetSpeed * f32(distance / radius))
	end

	return toTarget:sub(f32(curVel.x / accel), f32(curVel.y / accel)):limit(targetSpeed)
end

-- within(x1, y1, x2, y2, dst): whether two points are within dst of each other. within(x1, y1, dst): whether
-- (x1, y1) is within dst of the origin.
function Mathf.within(x1: number, y1: number, a: number, b: number?, c: number?): boolean
	if b == nil then
		return f32(f32(x1 * x1) + f32(y1 * y1)) < f32(a * a)
	end
	return Mathf.dst2(x1, y1, a, b) < f32(c :: number * c :: number)
end

return Mathf
