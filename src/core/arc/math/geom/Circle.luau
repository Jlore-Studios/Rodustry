--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/geom/Circle.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: floats rounded per step; overloads dispatch on arguments.

-- A convenient 2D circle class.
-- @author mzechner
--
-- The translation:
-- - Each float operation rounds to a 32-bit float (Num.f32), as Java's does, and the spec holds Circle to Java's bits.
-- - Overloads by class are one method that tells them apart as it runs: numbers by type(), and an object by its
--   fields, so a subclass passes as its class does: one with a radius is a Circle, and any other a Vec2.
-- - toString() writes floats as Java's Float.toString() does (Num.floatToString).
-- - hashCode() reads each float's raw bits, as Java's does. A NaN's payload is whatever Luau's arithmetic gave it,
--   where Java's depends on the processor.
-- - It implements Shape2D, which has no default methods to copy.
local Mathf = require("../Mathf")
local Num = require("../../../java/Num")

local f32, int32, imul = Num.f32, Num.int32, Num.imul
local floatToString = Num.floatToString

local Circle = {}
Circle.__index = Circle

type Fields = {
	x: number,
	y: number,
	radius: number,
}

export type Circle = typeof(setmetatable({} :: Fields, Circle))

local scratch = buffer.create(4)

-- Float.floatToRawIntBits: a float's bits as a signed int, a NaN's payload included.
local function floatToRawIntBits(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readi32(scratch, 0)
end

-- Sets x, y and radius from what set() and new() take: (x, y, radius), (position, radius), (circle) or
-- (center, edge), whose radius is the distance from the center to the edge.
local function assign(self: Circle, a: any, b: any, c: number?)
	if type(a) == "number" then
		self.x = a
		self.y = b
		self.radius = c :: number
	elseif a.radius ~= nil then
		self.x = a.x
		self.y = a.y
		self.radius = a.radius
	elseif type(b) == "number" then
		self.x = a.x
		self.y = a.y
		self.radius = b
	else
		self.x = a.x
		self.y = a.y
		self.radius = Mathf.len(f32(a.x - b.x), f32(a.y - b.y))
	end
end

-- new(): a circle with all values zero. new(x, y, radius), new(position, radius): the center and radius.
-- new(circle): a copy of another circle. new(center, edge): the circle centered on center that passes through edge.
function Circle.new(a: any?, b: any?, c: number?): Circle
	local self = setmetatable({ x = 0, y = 0, radius = 0 } :: Fields, Circle)
	if a ~= nil then
		assign(self, a, b, c)
	end
	return self
end

-- set(x, y, radius), set(position, radius), set(circle), set(center, edge): as new() takes them. Returns this circle
-- for chaining.
function Circle.set(self: Circle, a: any, b: any?, c: number?): Circle
	assign(self, a, b, c)
	return self
end

-- setPosition(position), setPosition(x, y): the center, from a Vec2 or x and y. Returns this circle for chaining.
function Circle.setPosition(self: Circle, a: any, y: number?): Circle
	if y ~= nil then
		self.x = a
		self.y = y
	else
		self.x = a.x
		self.y = a.y
	end
	return self
end

function Circle.setX(self: Circle, x: number)
	self.x = x
end

function Circle.setY(self: Circle, y: number)
	self.y = y
end

function Circle.setRadius(self: Circle, radius: number)
	self.radius = radius
end

-- contains(x, y), contains(point): whether the point, as x and y or a Vec2, is inside this circle. contains(c):
-- whether the other circle is contained in this circle.
function Circle.contains(self: Circle, a: any, b: number?): boolean
	local dx: number, dy: number
	if type(a) == "number" then
		dx, dy = f32(self.x - a), f32(self.y - b :: number)
	elseif a.radius ~= nil then
		local radiusDiff = f32(self.radius - a.radius)
		if radiusDiff < 0 then
			return false -- Can't contain bigger circle
		end
		dx, dy = f32(self.x - a.x), f32(self.y - a.y)
		local dst = f32(f32(dx * dx) + f32(dy * dy))
		local radiusSum = f32(self.radius + a.radius)
		return not (f32(radiusDiff * radiusDiff) < dst) and (dst < f32(radiusSum * radiusSum))
	else
		dx, dy = f32(self.x - a.x), f32(self.y - a.y)
	end
	return f32(f32(dx * dx) + f32(dy * dy)) <= f32(self.radius * self.radius)
end

-- Whether this circle overlaps the other circle.
function Circle.overlaps(self: Circle, c: Circle): boolean
	local dx = f32(self.x - c.x)
	local dy = f32(self.y - c.y)
	local distance = f32(f32(dx * dx) + f32(dy * dy))
	local radiusSum = f32(self.radius + c.radius)
	return distance < f32(radiusSum * radiusSum)
end

function Circle.toString(self: Circle): string
	return `{floatToString(self.x)},{floatToString(self.y)},{floatToString(self.radius)}`
end

Circle.__tostring = function(self: Circle): string
	return self:toString()
end

-- The circumference of this circle (as 2 * PI * radius).
function Circle.circumference(self: Circle): number
	return f32(self.radius * Mathf.PI2)
end

-- The area of this circle (as PI * radius * radius).
function Circle.area(self: Circle): number
	return f32(f32(self.radius * self.radius) * Mathf.PI)
end

-- Java's equals: an object of the same class with the same x, y and radius, compared as floats are.
function Circle.equals(self: Circle, o: any): boolean
	if rawequal(o, self) then
		return true
	elseif o == nil or type(o) ~= "table" or getmetatable(o) ~= getmetatable(self) then
		return false
	end
	return self.x == o.x and self.y == o.y and self.radius == o.radius
end

function Circle.hashCode(self: Circle): number
	local prime = 41
	local result = 1
	result = int32(imul(prime, result) + floatToRawIntBits(self.radius))
	result = int32(imul(prime, result) + floatToRawIntBits(self.x))
	result = int32(imul(prime, result) + floatToRawIntBits(self.y))
	return result
end

return Circle
