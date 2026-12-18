--!strict
-- Rodustry: derived from Arc extensions/g3d/src/arc/math/geom/Plane.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: floats rounded per step; overloads dispatch on arguments.

-- A plane defined via a unit length normal and the distance from the origin, as you learned in your math class.
-- @author badlogicgames@gmail.com
--
-- The translation:
-- - Each float operation rounds to a 32-bit float (Num.f32), as Java's does, usually inside Vec3's own operations,
--   and the spec holds Plane to Java's bits.
-- - Overloads by class and arity are one method that tells them apart as it runs: numbers by type(), a Vec3 by its
--   components (an x) and a Plane by its normal. PlaneSide is a JavaEnum (CLAUDE.md, rule 3).
-- - toString() writes d as Java's Float.toString() does (Num.floatToString).
-- - set returns self, where Java's returns nothing: no caller reads it, and the vectors hold a set by its result.
local JavaEnum = require("../../../java/JavaEnum")
local Num = require("../../../java/Num")
local Vec3 = require("./Vec3")

local f32 = Num.f32

local Plane = {}
Plane.__index = Plane

type Fields = {
	normal: Vec3.Vec3,
	d: number,
}
export type Plane = typeof(setmetatable({} :: Fields, Plane))

-- Plane(): all values 0. Plane(normal, d): the normal, normalized, and the distance. Plane(normal, point): the
-- normal, normalized, and a point on the plane. Plane(point1, point2, point3): the plane through the three points.
function Plane.new(a: any?, b: any?, c: any?): Plane
	local self = setmetatable({ normal = Vec3.new(), d = 0 } :: Fields, Plane)
	if a ~= nil then
		local anySelf: any = self
		if c ~= nil or b == nil then
			anySelf:set(a, b, c)
		else
			-- The two-argument constructors normalize the normal, where set(point, normal) doesn't.
			self.normal:set(a):nor()
			self.d = if type(b) == "number" then b else -self.normal:dot(b)
		end
	end
	return self
end

-- set(point1, point2, point3): through the three points. set(nx, ny, nz, d): a normal and a distance.
-- set(point, normal): a point on the plane and its normal, not normalized. set(px, py, pz, nx, ny, nz): the
-- point's and the normal's components. set(plane): a copy of another plane.
function Plane.set(self: Plane, a: any, b: any?, c: any?, d: any?, e: number?, g: number?): Plane
	if type(a) == "number" then
		local bx, cx, dx = b :: number, c :: number, d :: number
		self.normal:set(a, bx, cx)
		if e == nil then
			self.d = dx
		else
			local ex, gx = e :: number, g :: number
			self.normal:set(dx, ex, gx)
			self.d = -f32(f32(f32(a * dx) + f32(bx * ex)) + f32(cx * gx))
		end
	elseif b == nil then
		self.normal:set(a.normal)
		self.d = a.d
	elseif c == nil then
		self.normal:set(b)
		self.d = -a:dot(b)
	else
		self.normal:set(a):sub(b):crs(f32(b.x - c.x), f32(b.y - c.y), f32(b.z - c.z)):nor()
		self.d = -a:dot(self.normal)
	end
	return self
end

-- Projects the supplied vector onto this plane.
function Plane.project(self: Plane, v: Vec3.Vec3): Vec3.Vec3
	local npd = f32(self.normal:dot(v) + self.d)
	return v:sub(f32(npd * self.normal.x), f32(npd * self.normal.y), f32(npd * self.normal.z))
end

-- The shortest signed distance between the plane and the given point.
function Plane.distance(self: Plane, point: Vec3.Vec3): number
	return f32(self.normal:dot(point) + self.d)
end

-- testPoint(point) and testPoint(x, y, z): on which side the point lies relative to the plane and its normal.
-- PlaneSide.front is the side the plane normal points to.
function Plane.testPoint(self: Plane, a: any, b: number?, c: number?): JavaEnum.Value
	local dist = if type(a) == "number"
		then f32(self.normal:dot(a, b :: number, c :: number) + self.d)
		else f32(self.normal:dot(a) + self.d)

	if dist == 0 then
		return Plane.PlaneSide.onPlane
	elseif dist < 0 then
		return Plane.PlaneSide.back
	else
		return Plane.PlaneSide.front
	end
end

-- Whether the plane is facing the direction vector: whether the front side determined by its normal faces it.
function Plane.isFrontFacing(self: Plane, direction: Vec3.Vec3): boolean
	return self.normal:dot(direction) <= 0
end

-- The normal.
function Plane.getNormal(self: Plane): Vec3.Vec3
	return self.normal
end

-- The distance to the origin.
function Plane.getD(self: Plane): number
	return self.d
end

function Plane.toString(self: Plane): string
	return self.normal:toString() .. ", " .. Num.floatToString(self.d)
end

Plane.__tostring = Plane.toString

-- On which side a point lies respective to the plane and its normal. front is the side the normal points to.
-- @author mzechner
Plane.PlaneSide = table.freeze({
	onPlane = JavaEnum.value("onPlane", 0),
	back = JavaEnum.value("back", 1),
	front = JavaEnum.value("front", 2),
})

return Plane
