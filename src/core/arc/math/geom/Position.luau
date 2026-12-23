--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/math/geom/Position.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: an interface's default methods, for classes to copy.

-- Represents a point in 2-D space.
--
-- The translation: a class that implements Position defines getX and getY and copies the default methods it doesn't
-- define itself (Vec2.angleTo = Position.angleTo). Each default takes its overloads as one method: a Position, or x
-- and y. Floats round at every step, as Java's do.

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local Position = {}

export type Position = {
	getX: (self: any) -> number,
	getY: (self: any) -> number,
}

-- Angles requires Vec2, which implements Position, so this requires Angles when it first needs it.
local Angles: any

-- angleTo(other): the angle in degrees to another Position. angleTo(x, y): to the point (x, y).
function Position.angleTo(self: any, a: any, b: number?): number
	Angles = Angles or (require :: any)("../Angles")
	if b == nil then
		return Angles.angle(self:getX(), self:getY(), a:getX(), a:getY())
	end
	return Angles.angle(self:getX(), self:getY(), a, b)
end

-- dst2(other): the squared distance to another Position. dst2(x, y): to the point (x, y).
function Position.dst2(self: any, a: any, b: number?): number
	if b == nil then
		return self:dst2(a:getX(), a:getY())
	end
	local xd = f32(self:getX() - a)
	local yd = f32(self:getY() - b)
	return f32(f32(xd * xd) + f32(yd * yd))
end

-- dst(other): the distance to another Position. dst(x, y): to the point (x, y).
function Position.dst(self: any, a: any, b: number?): number
	if b == nil then
		return self:dst(a:getX(), a:getY())
	end
	local xd = f32(self:getX() - a)
	local yd = f32(self:getY() - b)
	return f32(math.sqrt(f32(f32(xd * xd) + f32(yd * yd))))
end

-- within(other, dst): whether another Position is within dst. within(x, y, dst): whether the point (x, y) is.
function Position.within(self: any, a: any, b: number, c: number?): boolean
	if c == nil then
		return self:within(a:getX(), a:getY(), b)
	end
	-- Mathf.dst2, in place
	local xd = f32(a - self:getX())
	local yd = f32(b - self:getY())
	return f32(f32(xd * xd) + f32(yd * yd)) < f32(c * c)
end

return table.freeze(Position)
