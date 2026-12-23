--!strict
-- Rodustry: derived from Arc extensions/g3d/src/arc/math/geom/Ray.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads dispatch on arguments.

-- Encapsulates a ray having a starting position and a unit length direction.
-- @author badlogicgames@gmail.com
local Num = require("../../../java/Num")
local Vec3 = require("./Vec3")

local Ray = {}
Ray.__index = Ray

type Fields = {
	origin: Vec3.Vec3,
	direction: Vec3.Vec3,
}
export type Ray = typeof(setmetatable({} :: Fields, Ray))

-- Ray.new(): all zeros. Ray.new(origin, direction): the starting position and the direction, normalized.
function Ray.new(origin: Vec3.Vec3?, direction: Vec3.Vec3?): Ray
	local self = setmetatable({ origin = Vec3.new(), direction = Vec3.new() } :: Fields, Ray)
	if origin ~= nil then
		self.origin:set(origin)
		self.direction:set(direction :: Vec3.Vec3):nor()
	end
	return self
end

-- A copy of this ray.
function Ray.cpy(self: Ray): Ray
	return Ray.new(self.origin, self.direction)
end

-- The endpoint given the distance: startpoint + distance * direction.
function Ray.getEndPoint(self: Ray, out: Vec3.Vec3, distance: number): Vec3.Vec3
	return out:set(self.direction):scl(distance):add(self.origin)
end

-- set(origin, direction): the starting position and the direction, as they are. set(x, y, z, dx, dy, dz): their
-- components. set(ray): another ray's.
function Ray.set(self: Ray, a: any, b: any?, c: number?, d: number?, e: number?, f: number?): Ray
	if type(a) == "number" then
		self.origin:set(a, b, c)
		self.direction:set(d, e, f)
	elseif b == nil then
		self.origin:set(a.origin)
		self.direction:set(a.direction)
	else
		self.origin:set(a)
		self.direction:set(b)
	end
	return self
end

function Ray.toString(self: Ray): string
	return "ray [" .. self.origin:toString() .. ":" .. self.direction:toString() .. "]"
end

Ray.__tostring = Ray.toString

function Ray.equals(self: Ray, o: any): boolean
	if rawequal(o, self) then
		return true
	end
	if type(o) ~= "table" or getmetatable(o) ~= Ray then
		return false
	end
	return self.direction:equals(o.direction) and self.origin:equals(o.origin)
end

function Ray.hashCode(self: Ray): number
	local prime = 73
	local result = 1
	result = Num.int32(prime * result + self.direction:hashCode())
	result = Num.int32(prime * result + self.origin:hashCode())
	return result
end

return Ray
