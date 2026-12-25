--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/geom/Point2.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: int math wraps at 32 bits; overloads dispatch on arguments.

-- A point in 2D grid space with integer coordinates.
-- @author mzechner
--
-- The translation:
-- - x and y are Java ints: add, sub and the distances wrap at 32 bits (Num.int32, Num.imul), and dst and dst2 round
--   to a float, as Java's do.
-- - Java's statics x(pos) and y(pos) keep their names beside the fields x and y: the statics live on the class, the
--   fields on each point, so point.x is the field and Point2.x(pos) the static.
-- - Overloads that Luau can tell apart as it runs are one method: set, dst, dst2, add and sub take a Point2 or two
--   ints; pack(x, y) is the static and point:pack() the instance method; equals(x, y, ox, oy) is the static,
--   point:equals(x, y) compares with two ints, and point:equals(o) is Java's equals(Object).
local Num = require("../../../java/Num")

local int32, int16, imul, f32 = Num.int32, Num.int16, Num.imul, Num.f32

local Point2 = {}
Point2.__index = Point2

type Fields = {
	x: number,
	y: number,
}

export type Point2 = typeof(setmetatable({} :: Fields, Point2))

-- new(), at (0, 0); new(x, y); new(point), a copy.
function Point2.new(x: any?, y: number?): Point2
	if type(x) == "table" then
		return setmetatable({ x = x.x, y = x.y } :: Fields, Point2)
	end
	return setmetatable({ x = (x or 0) :: number, y = y or 0 } :: Fields, Point2)
end

-- The point packed in pos: x in the high 16 bits, y in the low, each a short.
function Point2.unpack(pos: number): Point2
	local bits = pos % 4294967296
	return Point2.new(int16(bits // 65536), int16(bits % 65536))
end

-- pack(x, y): x and y as shorts, x in the high 16 bits of an int and y in the low. point:pack(): the point's.
@native
function Point2.pack(a: any, b: number?): number
	if type(a) == "table" then
		return Point2.pack(a.x, a.y)
	end
	return int32(int16(a) * 65536 + int16(b :: number) % 65536)
end

-- The x of a packed position.
@native
function Point2.x(pos: number): number
	return int16((pos % 4294967296) // 65536)
end

-- The y of a packed position.
@native
function Point2.y(pos: number): number
	return int16(pos % 65536)
end

-- set(point) or set(x, y).
function Point2.set(self: Point2, a: any, b: number?): Point2
	if type(a) == "table" then
		self.x = a.x
		self.y = a.y
	else
		self.x = a
		self.y = b :: number
	end
	return self
end

-- The squared ints of the difference from this point to (x, y), as an int.
local function squared(self: Point2, x: number, y: number): number
	local xd, yd = int32(x - self.x), int32(y - self.y)
	return int32(imul(xd, xd) + imul(yd, yd))
end

-- The squared distance to a point, or to (x, y).
function Point2.dst2(self: Point2, a: any, b: number?): number
	if type(a) == "table" then
		return f32(squared(self, a.x, a.y))
	end
	return f32(squared(self, a, b :: number))
end

-- The distance to a point, or to (x, y).
function Point2.dst(self: Point2, a: any, b: number?): number
	local d = if type(a) == "table" then squared(self, a.x, a.y) else squared(self, a, b :: number)
	-- Java's Math.sqrt of a negative int (an overflowed square) is NaN, as Luau's is.
	return f32(math.sqrt(d))
end

-- Adds a point, or (x, y).
function Point2.add(self: Point2, a: any, b: number?): Point2
	if type(a) == "table" then
		self.x = int32(self.x + a.x)
		self.y = int32(self.y + a.y)
	else
		self.x = int32(self.x + a)
		self.y = int32(self.y + (b :: number))
	end
	return self
end

-- Subtracts a point, or (x, y).
function Point2.sub(self: Point2, a: any, b: number?): Point2
	if type(a) == "table" then
		self.x = int32(self.x - a.x)
		self.y = int32(self.y - a.y)
	else
		self.x = int32(self.x - a)
		self.y = int32(self.y - (b :: number))
	end
	return self
end

function Point2.cpy(self: Point2): Point2
	return Point2.new(self)
end

-- Turns the point 90 degrees steps times: counterclockwise for positive steps, clockwise for negative.
function Point2.rotate(self: Point2, steps: number): Point2
	for _ = 1, math.abs(steps) do
		local x = self.x
		if steps >= 0 then
			self.x = int32(-self.y)
			self.y = x
		else
			self.x = self.y
			self.y = int32(-x)
		end
	end
	return self
end

-- Point2.equals(x, y, ox, oy): whether the two pairs are equal. point:equals(x, y): whether the point is (x, y).
-- point:equals(o): Java's equals(Object), true for a point of the same class with the same x and y.
function Point2.equals(a: any, b: any?, c: number?, d: number?): boolean
	if type(a) == "number" then
		return a == c and b == d
	elseif type(b) == "number" and type(c) == "number" then
		return a.x == b and a.y == c
	end
	if rawequal(a, b) then
		return true
	elseif type(b) ~= "table" or getmetatable(b) ~= getmetatable(a) then
		return false
	end
	return a.x == b.x and a.y == b.y
end

function Point2.hashCode(self: Point2): number
	return int32(imul(self.x, 0xC13F) + imul(self.y, 0x91E1))
end

function Point2.toString(self: Point2): string
	return `({string.format("%d", self.x)}, {string.format("%d", self.y)})`
end

Point2.__tostring = function(self: Point2): string
	return self:toString()
end

return Point2
