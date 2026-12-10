--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/geom/Bezier.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: floats rounded per step; set's overloads are one method.

-- The translation:
-- - Each float operation rounds to a 32-bit float (Num.f32), as Java's does; the vectors' own methods round theirs.
-- - Bezier<T> works on any Vector (a Vec2 or a Vec3), through the methods both have: set, scl, add, sub, cpy, dst
--   and dst2.
-- - Java's set(T...) and the constructor's T... are varargs, so a Luau array: Bezier.new({ p0, p1 }). The overloads
--   are one method that tells them apart as it runs: set(array) and set(array, offset, length) by a Luau array, set(seq)
--   and set(seq, offset, length) by a Seq, and set(p1, p2, p3) by a vector.
local Mathf = require("../Mathf")
local Num = require("../../../java/Num")
local Seq = require("../../struct/Seq")

local f32 = Num.f32
local sqrt = math.sqrt

local Bezier = {}
Bezier.__index = Bezier

local DEGREES = "Only first, second and third degree Bezier curves are supported."

type Fields = {
	points: Seq.Seq,
	tmp: any,
	tmp2: any,
	tmp3: any,
}
export type Bezier = typeof(setmetatable({} :: Fields, Bezier))

-- Bezier.new(), Bezier.new(points) with a Luau array (Java's varargs), Bezier.new(points, offset, length) with a Luau
-- array or a Seq.
function Bezier.new(points: any?, offset: number?, length: number?): Bezier
	local self = setmetatable({ points = Seq.new(), tmp = nil, tmp2 = nil, tmp3 = nil } :: Fields, Bezier)
	if points ~= nil then
		self:set(points, offset, length)
	end
	return self
end

-- Simple Linear interpolation
-- @param out The Vector to set to the result.
-- @param t The location (ranging 0..1) on the line.
-- @param p0 The start point.
-- @param p1 The end point.
-- @param tmp A temporary vector to be used by the calculation.
-- @return The value specified by out for chaining
function Bezier.linear(out: any, t: number, p0: any, p1: any, tmp: any): any
	-- B1(t) = p0 + (p1-p0)*t
	return out:set(p0):scl(f32(1 - t)):add(tmp:set(p1):scl(t)) -- Could just use lerp...
end

-- Simple Linear interpolation derivative
-- @param out The Vector to set to the result.
-- @param t The location (ranging 0..1) on the line.
-- @param p0 The start point.
-- @param p1 The end point.
-- @param tmp A temporary vector to be used by the calculation.
-- @return The value specified by out for chaining
function Bezier.linearDerivative(out: any, _t: number, p0: any, p1: any, _tmp: any): any
	-- B1'(t) = p1-p0
	return out:set(p1):sub(p0)
end

-- Quadratic Bezier curve
-- @param out The Vector to set to the result.
-- @param t The location (ranging 0..1) on the curve.
-- @param p0 The first bezier point.
-- @param p1 The second bezier point.
-- @param p2 The third bezier point.
-- @param tmp A temporary vector to be used by the calculation.
-- @return The value specified by out for chaining
function Bezier.quadratic(out: any, t: number, p0: any, p1: any, p2: any, tmp: any): any
	-- B2(t) = (1 - t) * (1 - t) * p0 + 2 * (1-t) * t * p1 + t*t*p2
	local dt = f32(1 - t)
	return out:set(p0):scl(f32(dt * dt)):add(tmp:set(p1):scl(f32(f32(2 * dt) * t))):add(tmp:set(p2):scl(f32(t * t)))
end

-- Quadratic Bezier curve derivative
-- @param out The Vector to set to the result.
-- @param t The location (ranging 0..1) on the curve.
-- @param p0 The first bezier point.
-- @param p1 The second bezier point.
-- @param p2 The third bezier point.
-- @param tmp A temporary vector to be used by the calculation.
-- @return The value specified by out for chaining
function Bezier.quadraticDerivative(out: any, t: number, p0: any, p1: any, p2: any, tmp: any): any
	-- B2'(t) = 2 * (1 - t) * (p1 - p0) + 2 * t * (p2 - p1)
	return out:set(p1):sub(p0):scl(2):scl(f32(1 - t)):add(tmp:set(p2):sub(p1):scl(t):scl(2))
end

-- Cubic Bezier curve
-- @param out The Vector to set to the result.
-- @param t The location (ranging 0..1) on the curve.
-- @param p0 The first bezier point.
-- @param p1 The second bezier point.
-- @param p2 The third bezier point.
-- @param p3 The fourth bezier point.
-- @param tmp A temporary vector to be used by the calculation.
-- @return The value specified by out for chaining
function Bezier.cubic(out: any, t: number, p0: any, p1: any, p2: any, p3: any, tmp: any): any
	-- B3(t) = (1-t) * (1-t) * (1-t) * p0 + 3 * (1-t) * (1-t) * t * p1 + 3 * (1-t) * t * t * p2 + t * t * t * p3
	local dt = f32(1 - t)
	local dt2 = f32(dt * dt)
	local t2 = f32(t * t)
	return out:set(p0)
		:scl(f32(dt2 * dt))
		:add(tmp:set(p1):scl(f32(f32(3 * dt2) * t)))
		:add(tmp:set(p2):scl(f32(f32(3 * dt) * t2)))
		:add(tmp:set(p3):scl(f32(t2 * t)))
end

-- Cubic Bezier curve derivative
-- @param out The Vector to set to the result.
-- @param t The location (ranging 0..1) on the curve.
-- @param p0 The first bezier point.
-- @param p1 The second bezier point.
-- @param p2 The third bezier point.
-- @param p3 The fourth bezier point.
-- @param tmp A temporary vector to be used by the calculation.
-- @return The value specified by out for chaining
function Bezier.cubicDerivative(out: any, t: number, p0: any, p1: any, p2: any, p3: any, tmp: any): any
	-- B3'(t) = 3 * (1-t) * (1-t) * (p1 - p0) + 6 * (1 - t) * t * (p2 - p1) + 3 * t * t * (p3 - p2)
	local dt = f32(1 - t)
	local dt2 = f32(dt * dt)
	local t2 = f32(t * t)
	return out:set(p1)
		:sub(p0)
		:scl(f32(dt2 * 3))
		:add(tmp:set(p2):sub(p1):scl(f32(f32(dt * t) * 6)))
		:add(tmp:set(p3):sub(p2):scl(f32(t2 * 3)))
end

-- set(points) with a Luau array or a Seq, set(points, offset, length) with either, or set(p1, p2, p3) with three
-- vectors. Every form but the last errors unless it is given 2 to 4 points.
function Bezier.set(self: Bezier, a: any, b: any?, c: any?): Bezier
	if Seq.instanceOf(a) then
		local points = a :: Seq.Seq
		local offset, length = b or 0, c or points.size
		if length < 2 or length > 4 then
			error(DEGREES, 2)
		end
		if self.tmp == nil then
			self.tmp = points:get(0):cpy()
		end
		if self.tmp2 == nil then
			self.tmp2 = points:get(0):cpy()
		end
		if self.tmp3 == nil then
			self.tmp3 = points:get(0):cpy()
		end
		self.points:clear()
		self.points:addAll(points, offset, length)
		return self
	elseif getmetatable(a) == nil then
		local points = a :: { any }
		local offset, length = b or 0, c or #points
		if length < 2 or length > 4 then
			error(DEGREES, 2)
		end
		if self.tmp == nil or self.tmp2 == nil or self.tmp3 == nil then
			if #points == 0 then
				error("Index 0 out of bounds for length 0", 2)
			end
		end
		if self.tmp == nil then
			self.tmp = points[1]:cpy()
		end
		if self.tmp2 == nil then
			self.tmp2 = points[1]:cpy()
		end
		if self.tmp3 == nil then
			self.tmp3 = points[1]:cpy()
		end
		self.points:clear()
		self.points:addAll(points, offset, length)
		return self
	end
	local p1, p2, p3 = a, b :: any, c :: any
	if self.tmp == nil then
		self.tmp = p1:cpy()
	end
	if self.tmp2 == nil then
		self.tmp2 = p2:cpy()
	end
	if self.tmp3 == nil then
		self.tmp3 = p3:cpy()
	end
	self.points:clear()
	self.points:add(p1, p2, p3)
	return self
end

function Bezier.valueAt(self: Bezier, out: any, t: number): any
	local points = self.points
	local n = points.size
	if n == 2 then
		Bezier.linear(out, t, points:get(0), points:get(1), self.tmp)
	elseif n == 3 then
		Bezier.quadratic(out, t, points:get(0), points:get(1), points:get(2), self.tmp)
	elseif n == 4 then
		Bezier.cubic(out, t, points:get(0), points:get(1), points:get(2), points:get(3), self.tmp)
	end
	return out
end

function Bezier.derivativeAt(self: Bezier, out: any, t: number): any
	local points = self.points
	local n = points.size
	if n == 2 then
		Bezier.linearDerivative(out, t, points:get(0), points:get(1), self.tmp)
	elseif n == 3 then
		Bezier.quadraticDerivative(out, t, points:get(0), points:get(1), points:get(2), self.tmp)
	elseif n == 4 then
		Bezier.cubicDerivative(out, t, points:get(0), points:get(1), points:get(2), points:get(3), self.tmp)
	end
	return out
end

function Bezier.approximate(self: Bezier, v: any): number
	-- TODO: make a real approximate method
	local p1 = self.points:get(0)
	local p2 = self.points:get(self.points.size - 1)
	local l1Sqr = p1:dst2(p2)
	local l2Sqr = v:dst2(p2)
	local l3Sqr = v:dst2(p1)
	local l1 = f32(sqrt(l1Sqr))
	local s = f32(f32(f32(l2Sqr + l1Sqr) - l3Sqr) / f32(2 * l1))
	return Mathf.clamp(f32(f32(l1 - s) / l1), 0, 1)
end

function Bezier.locate(self: Bezier, v: any): number
	-- TODO implement a precise method
	return self:approximate(v)
end

function Bezier.approxLength(self: Bezier, samples: number): number
	local tempLength = 0
	for i = 0, samples - 1 do
		self.tmp2:set(self.tmp3)
		self:valueAt(self.tmp3, f32(i / f32(f32(samples) - 1)))
		if i > 0 then
			tempLength = f32(tempLength + self.tmp2:dst(self.tmp3))
		end
	end
	return tempLength
end

return Bezier
