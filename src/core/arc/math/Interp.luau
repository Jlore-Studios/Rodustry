--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/Interp.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: an Interp is a function; floats rounded per step.

-- Takes a linear value in the range of 0-1 and outputs a (usually) non-linear, interpolated value.
-- @author Nathan Sweet
--
-- The translation:
-- - Interp is a functional interface, so an Interp is a Luau function of a to the interpolated value, and
--   interp.apply(a) is interp(a). Its default method apply(start, end, a) lives here: Interp.apply(interp, start,
--   end, a). A Java lambda assigned to an Interp is a plain function.
-- - Each class (Pow, PowIn, ..., SwingIn) is a table whose new() returns its Interp: a function closed over what
--   the constructor computes. Their fields are package-private, so nothing outside reads them. Constructors that
--   differ in a parameter's type (Pow(int) and Pow(float)) are one, as Java widens the int.
-- - Each float operation rounds to a 32-bit float (Num.f32), and Math.pow is Luau's ^, as Mathf.pow does. Java's
--   Math.cbrt is a cube root refined by a Newton step, which rounds to the same float.
-- - A float[] is a Luau array, from 1: Java's widths[0] is widths[1].
local Mathf = require("./Mathf")
local Num = require("../../java/Num")

local f32 = Num.f32
local fmod, sqrt, abs = math.fmod, math.sqrt, math.abs

export type Interp = (a: number) -> number

local Interp = {}

-- Math.cbrt: the cube root, negative for a negative x, and x itself for zeros, NaN and the infinities.
local function cbrt(x: number): number
	if x == 0 or x ~= x or x == math.huge or x == -math.huge then
		return x
	end
	local m = abs(x)
	local y = m ^ (1 / 3)
	y -= (y * y * y - m) / (3 * y * y)
	return if x < 0 then -y else y
end

-- The default method: start + (end - start) * interp(a).
function Interp.apply(interp: Interp, start: number, end_: number, a: number): number
	return f32(start + f32(f32(end_ - start) * interp(a)))
end

-- a * a * (3 - 2 * a)
local function smooth(a: number): number
	return f32(f32(a * a) * f32(3 - f32(2 * a)))
end

-- Pow: an ease in and out by power.
Interp.Pow = {}

function Interp.Pow.new(power: number): Interp
	local sign = if fmod(power, 2) == 0 then -2 else 2
	return function(a: number): number
		if a <= 0.5 then
			return f32(f32(f32(a * 2) ^ power) / 2)
		end
		return f32(f32(f32(f32(f32(a - 1) * 2) ^ power) / sign) + 1)
	end
end

-- PowIn: an ease in by power.
Interp.PowIn = {}

function Interp.PowIn.new(power: number): Interp
	return function(a: number): number
		return f32(a ^ power)
	end
end

-- PowOut: an ease out by power.
Interp.PowOut = {}

function Interp.PowOut.new(power: number): Interp
	local sign = if fmod(power, 2) == 0 then -1 else 1
	return function(a: number): number
		return f32(f32(f32(f32(a - 1) ^ power) * sign) + 1)
	end
end

-- The parts of an Exp: min = value^-power, scale = 1 / (1 - min).
local function expParts(value: number, power: number): (number, number)
	local min = f32(value ^ -power)
	return min, f32(1 / f32(1 - min))
end

-- Exp: an exponential ease in and out.
Interp.Exp = {}

function Interp.Exp.new(value: number, power: number): Interp
	local min, scale = expParts(value, power)
	return function(a: number): number
		local t = f32(f32(a * 2) - 1)
		if a <= 0.5 then
			return f32(f32(f32(f32(value ^ f32(power * t)) - min) * scale) / 2)
		end
		return f32(f32(2 - f32(f32(f32(value ^ f32(-power * t)) - min) * scale)) / 2)
	end
end

-- ExpIn: an exponential ease in.
Interp.ExpIn = {}

function Interp.ExpIn.new(value: number, power: number): Interp
	local min, scale = expParts(value, power)
	return function(a: number): number
		return f32(f32(f32(value ^ f32(power * f32(a - 1))) - min) * scale)
	end
end

-- ExpOut: an exponential ease out.
Interp.ExpOut = {}

function Interp.ExpOut.new(value: number, power: number): Interp
	local min, scale = expParts(value, power)
	return function(a: number): number
		return f32(1 - f32(f32(f32(value ^ f32(-power * a)) - min) * scale))
	end
end

-- The bounces field of an Elastic: bounces * PI, negative for an odd count.
local function elasticBounces(bounces: number): number
	return f32(f32(bounces * Mathf.PI) * (if bounces % 2 == 0 then 1 else -1))
end

-- value^(power * (a - 1)) * sin(a * bounces) * scale
local function elasticWave(value: number, power: number, bounces: number, scale: number, a: number): number
	return f32(f32(f32(value ^ f32(power * f32(a - 1))) * Mathf.sin(f32(a * bounces))) * scale)
end

-- Elastic: an elastic ease in and out. bounces is an int.
Interp.Elastic = {}

function Interp.Elastic.new(value: number, power: number, bounces: number, scale: number): Interp
	local b = elasticBounces(bounces)
	return function(a: number): number
		if a <= 0.5 then
			a = f32(a * 2)
			return f32(elasticWave(value, power, b, scale, a) / 2)
		end
		a = f32(1 - a)
		a = f32(a * 2)
		return f32(1 - f32(elasticWave(value, power, b, scale, a) / 2))
	end
end

-- ElasticIn: an elastic ease in. bounces is an int.
Interp.ElasticIn = {}

function Interp.ElasticIn.new(value: number, power: number, bounces: number, scale: number): Interp
	local b = elasticBounces(bounces)
	return function(a: number): number
		if a >= 0.99 then
			return 1
		end
		return elasticWave(value, power, b, scale, a)
	end
end

-- ElasticOut: an elastic ease out. bounces is an int.
Interp.ElasticOut = {}

function Interp.ElasticOut.new(value: number, power: number, bounces: number, scale: number): Interp
	local b = elasticBounces(bounces)
	return function(a: number): number
		if a == 0 then
			return 0
		end
		a = f32(1 - a)
		return f32(1 - elasticWave(value, power, b, scale, a))
	end
end

-- BounceOut's widths and heights: the arrays given, which must be the same length, or the table for 2 to 5 bounces,
-- whose first width is doubled.
local function bounceTables(a: any, heights: { number }?): ({ number }, { number })
	if type(a) == "table" then
		if #a ~= #(heights :: { number }) then
			error("Must be the same number of widths and heights.", 3)
		end
		return a, heights :: { number }
	end
	local bounces = a :: number
	if bounces < 2 or bounces > 5 then
		error(`bounces cannot be < 2 or > 5: {bounces}`, 3)
	end
	local widths: { number }, h: { number }
	if bounces == 2 then
		widths, h = { f32(0.6), f32(0.4) }, { 1, f32(0.33) }
	elseif bounces == 3 then
		widths, h = { f32(0.4), f32(0.4), f32(0.2) }, { 1, f32(0.33), f32(0.1) }
	elseif bounces == 4 then
		widths, h = { f32(0.34), f32(0.34), f32(0.2), f32(0.15) }, { 1, f32(0.26), f32(0.11), f32(0.03) }
	else
		widths, h =
			{ f32(0.3), f32(0.3), f32(0.2), f32(0.1), f32(0.1) }, { 1, f32(0.45), f32(0.3), f32(0.15), f32(0.06) }
	end
	widths[1] = f32(widths[1] * 2)
	return widths, h
end

-- BounceOut's apply.
local function bounceOut(widths: { number }, heights: { number }, a: number): number
	if a == 1 then
		return 1
	end
	a = f32(a + f32(widths[1] / 2))
	local width, height = 0, 0
	for i = 1, #widths do
		width = widths[i]
		if a <= width then
			height = heights[i]
			break
		end
		a = f32(a - width)
	end
	a = f32(a / width)
	local z = f32(f32(f32(4 / width) * height) * a)
	return f32(1 - f32(f32(z - f32(z * a)) * width))
end

-- BounceOut: a bouncing ease out. new(bounces), 2 to 5 of them, or new(widths, heights), two arrays of the same
-- length.
Interp.BounceOut = {}

function Interp.BounceOut.new(a: any, heights: { number }?): Interp
	local widths, h = bounceTables(a, heights)
	return function(x: number): number
		return bounceOut(widths, h, x)
	end
end

-- Bounce: a bouncing ease in and out. new(bounces) or new(widths, heights), as BounceOut takes them.
Interp.Bounce = {}

function Interp.Bounce.new(a: any, heights: { number }?): Interp
	local widths, h = bounceTables(a, heights)
	local function out(x: number): number
		local test = f32(x + f32(widths[1] / 2))
		if test < widths[1] then
			return f32(f32(test / f32(widths[1] / 2)) - 1)
		end
		return bounceOut(widths, h, x)
	end
	return function(x: number): number
		if x <= 0.5 then
			return f32(f32(1 - out(f32(1 - f32(x * 2)))) / 2)
		end
		return f32(f32(out(f32(f32(x * 2) - 1)) / 2) + 0.5)
	end
end

-- BounceIn: a bouncing ease in. new(bounces) or new(widths, heights), as BounceOut takes them.
Interp.BounceIn = {}

function Interp.BounceIn.new(a: any, heights: { number }?): Interp
	local widths, h = bounceTables(a, heights)
	return function(x: number): number
		return f32(1 - bounceOut(widths, h, f32(1 - x)))
	end
end

-- Swing: an ease in and out that swings past its ends by scale.
Interp.Swing = {}

function Interp.Swing.new(scale: number): Interp
	local s = f32(scale * 2)
	local s1 = f32(s + 1)
	return function(a: number): number
		if a <= 0.5 then
			a = f32(a * 2)
			return f32(f32(f32(a * a) * f32(f32(s1 * a) - s)) / 2)
		end
		a = f32(a - 1)
		a = f32(a * 2)
		return f32(f32(f32(f32(a * a) * f32(f32(s1 * a) + s)) / 2) + 1)
	end
end

-- SwingOut: an ease out that swings past its end by scale.
Interp.SwingOut = {}

function Interp.SwingOut.new(scale: number): Interp
	local s1 = f32(scale + 1)
	return function(a: number): number
		a = f32(a - 1)
		return f32(f32(f32(a * a) * f32(f32(s1 * a) + scale)) + 1)
	end
end

-- SwingIn: an ease in that swings past its start by scale.
Interp.SwingIn = {}

function Interp.SwingIn.new(scale: number): Interp
	local s1 = f32(scale + 1)
	return function(a: number): number
		return f32(f32(a * a) * f32(f32(s1 * a) - scale))
	end
end

Interp.linear = function(a: number): number
	return a
end

Interp.reverse = function(a: number): number
	return f32(1 - a)
end

Interp.smooth = smooth

Interp.smooth2 = function(a: number): number
	return smooth(smooth(a))
end

Interp.one = function(_a: number): number
	return 1
end

Interp.zero = function(_a: number): number
	return 0
end

Interp.slope = Mathf.slope

Interp.smoother = function(a: number): number
	return f32(f32(f32(a * a) * a) * f32(f32(a * f32(f32(a * 6) - 15)) + 10))
end

Interp.fade = Interp.smoother

Interp.pow2 = Interp.Pow.new(2)
Interp.pow2In = Interp.PowIn.new(2)
Interp.slowFast = Interp.pow2In
Interp.pow2Out = Interp.PowOut.new(2)
Interp.fastSlow = Interp.pow2Out

Interp.pow2InInverse = function(a: number): number
	return f32(sqrt(a))
end

Interp.pow2OutInverse = function(a: number): number
	return f32(1 - f32(sqrt(-f32(a - 1))))
end

Interp.pow3 = Interp.Pow.new(3)
Interp.pow3In = Interp.PowIn.new(3)
Interp.pow3Out = Interp.PowOut.new(3)

Interp.pow3InInverse = function(a: number): number
	return f32(cbrt(a))
end

Interp.pow3OutInverse = function(a: number): number
	return f32(1 - f32(cbrt(-f32(a - 1))))
end

Interp.pow4 = Interp.Pow.new(4)
Interp.pow4In = Interp.PowIn.new(4)
Interp.pow4Out = Interp.PowOut.new(4)
Interp.pow5 = Interp.Pow.new(5)
Interp.pow5In = Interp.PowIn.new(5)
Interp.pow10In = Interp.PowIn.new(10)
Interp.pow10Out = Interp.PowOut.new(10)
Interp.pow5Out = Interp.PowOut.new(5)

Interp.sine = function(a: number): number
	return f32(f32(1 - Mathf.cos(f32(a * Mathf.PI))) / 2)
end

Interp.sineIn = function(a: number): number
	return f32(1 - Mathf.cos(f32(f32(a * Mathf.PI) / 2)))
end

Interp.sineOut = function(a: number): number
	return Mathf.sin(f32(f32(a * Mathf.PI) / 2))
end

Interp.exp10 = Interp.Exp.new(2, 10)
Interp.exp10In = Interp.ExpIn.new(2, 10)
Interp.exp10Out = Interp.ExpOut.new(2, 10)
Interp.exp5 = Interp.Exp.new(2, 5)
Interp.exp5In = Interp.ExpIn.new(2, 5)
Interp.exp5Out = Interp.ExpOut.new(2, 5)

Interp.circle = function(a: number): number
	if a <= 0.5 then
		a = f32(a * 2)
		return f32(f32(1 - f32(sqrt(f32(1 - f32(a * a))))) / 2)
	end
	a = f32(a - 1)
	a = f32(a * 2)
	return f32(f32(f32(sqrt(f32(1 - f32(a * a)))) + 1) / 2)
end

Interp.circleIn = function(a: number): number
	return f32(1 - f32(sqrt(f32(1 - f32(a * a)))))
end

Interp.circleOut = function(a: number): number
	a = f32(a - 1)
	return f32(sqrt(f32(1 - f32(a * a))))
end

Interp.elastic = Interp.Elastic.new(2, 10, 7, 1)
Interp.elasticIn = Interp.ElasticIn.new(2, 10, 6, 1)
Interp.elasticOut = Interp.ElasticOut.new(2, 10, 7, 1)
Interp.swing = Interp.Swing.new(f32(1.5))
Interp.swingIn = Interp.SwingIn.new(2)
Interp.swingOut = Interp.SwingOut.new(2)
Interp.bounce = Interp.Bounce.new(4)
Interp.bounceIn = Interp.BounceIn.new(4)
Interp.bounceOut = Interp.BounceOut.new(4)

return Interp
