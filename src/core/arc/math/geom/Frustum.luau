--!strict
-- Rodustry: derived from Arc extensions/g3d/src/arc/math/geom/Frustum.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: floats rounded per step; planes, planePoints and their arrays from 1; overloads dispatch on arguments.

-- A truncated rectangular pyramid. Used to define the viewable region and its projection onto the screen.
--
-- A BoundingBox isn't ported (nothing upstream uses one): containsBounds takes any object with its getCorner methods.
local Mat3D = require("./Mat3D")
local Num = require("../../../java/Num")
local Plane = require("./Plane")
local Vec3 = require("./Vec3")

local f32 = Num.f32

-- stylua: ignore
local clipSpacePlanePointsArray = {
	-1, -1, -1, 1, -1, -1, 1, 1, -1, -1, 1, -1, -- near clip
	-1, -1, 1, 1, -1, 1, 1, 1, 1, -1, 1, 1, -- far clip
}
local tmpV = Vec3.new()

local Frustum = {}
Frustum.__index = Frustum

type Fields = {
	-- the six clipping planes, near, far, left, right, top, bottom
	planes: { Plane.Plane },
	-- eight points making up the near and far clipping "rectangles". order is counterclockwise, starting at bottom left
	planePoints: { Vec3.Vec3 },
	planePointsArray: { number },
}
export type Frustum = typeof(setmetatable({} :: Fields, Frustum))

function Frustum.new(): Frustum
	local planes, planePoints = {}, {}
	for i = 1, 6 do
		planes[i] = Plane.new(Vec3.new(), 0)
	end
	for i = 1, 8 do
		planePoints[i] = Vec3.new()
	end
	return setmetatable(
		{ planes = planes, planePoints = planePoints, planePointsArray = table.create(8 * 3, 0) } :: Fields,
		Frustum
	)
end

-- Updates the clipping planes based on the given inverse combined projection and view matrix.
function Frustum.update(self: Frustum, inverseProjectionView: Mat3D.Mat3D)
	local planePointsArray, planePoints, planes = self.planePointsArray, self.planePoints, self.planes
	table.move(clipSpacePlanePointsArray, 1, #clipSpacePlanePointsArray, 1, planePointsArray)
	Mat3D.prj(inverseProjectionView.val, planePointsArray, 0, 8, 3)
	for i, v in planePoints do
		local j = (i - 1) * 3
		v.x = planePointsArray[j + 1]
		v.y = planePointsArray[j + 2]
		v.z = planePointsArray[j + 3]
	end

	planes[1]:set(planePoints[2], planePoints[1], planePoints[3])
	planes[2]:set(planePoints[5], planePoints[6], planePoints[8])
	planes[3]:set(planePoints[1], planePoints[5], planePoints[4])
	planes[4]:set(planePoints[6], planePoints[2], planePoints[7])
	planes[5]:set(planePoints[3], planePoints[4], planePoints[7])
	planes[6]:set(planePoints[5], planePoints[1], planePoints[2])
end

-- containsPoint(point) and containsPoint(x, y, z): whether the point is in the frustum.
function Frustum.containsPoint(self: Frustum, a: any, y: number?, z: number?): boolean
	for _, plane in self.planes do
		if plane:testPoint(a, y, z) == Plane.PlaneSide.back then
			return false
		end
	end
	return true
end

-- Whether a sphere is on the front side of the planes from first on.
local function sphereInside(self: Frustum, first: number, x: number, y: number, z: number, radius: number): boolean
	for i = first, 6 do
		local plane = self.planes[i]
		local normal = plane.normal
		if f32(f32(f32(normal.x * x) + f32(normal.y * y)) + f32(normal.z * z)) < f32(-radius - plane.d) then
			return false
		end
	end
	return true
end

-- containsSphere(center, radius) and containsSphere(x, y, z, radius): whether the sphere is in the frustum.
function Frustum.containsSphere(self: Frustum, a: any, b: number, z: number?, radius: number?): boolean
	if type(a) ~= "number" then
		return sphereInside(self, 1, a.x, a.y, a.z, b)
	end
	return sphereInside(self, 1, a, b, z :: number, radius :: number)
end

-- containsSphere, not checking whether it is behind the near and far clipping plane.
function Frustum.containsSphereWithoutNearFar(self: Frustum, a: any, b: number, z: number?, radius: number?): boolean
	if type(a) ~= "number" then
		return sphereInside(self, 3, a.x, a.y, a.z, b)
	end
	return sphereInside(self, 3, a, b, z :: number, radius :: number)
end

-- By the arguments, whether the bounding box is in the frustum:
-- - containsBounds(bounds): a BoundingBox.
-- - containsBounds(center, dimensions).
-- - containsBounds(x, y, z, halfWidth, halfHeight, halfDepth): its center and half its dimensions.
function Frustum.containsBounds(
	self: Frustum,
	a: any,
	b: any,
	c: number?,
	halfWidth: number?,
	halfHeight: number?,
	halfDepth: number?
): boolean
	local back = Plane.PlaneSide.back
	if type(a) ~= "number" then
		if b ~= nil then
			return self:containsBounds(a.x, a.y, a.z, f32(b.x / 2), f32(b.y / 2), f32(b.z / 2))
		end
		for _, plane in self.planes do
			if
				plane:testPoint(a:getCorner000(tmpV)) == back
				and plane:testPoint(a:getCorner001(tmpV)) == back
				and plane:testPoint(a:getCorner010(tmpV)) == back
				and plane:testPoint(a:getCorner011(tmpV)) == back
				and plane:testPoint(a:getCorner100(tmpV)) == back
				and plane:testPoint(a:getCorner101(tmpV)) == back
				and plane:testPoint(a:getCorner110(tmpV)) == back
				and plane:testPoint(a:getCorner111(tmpV)) == back
			then
				return false
			end
		end
		return true
	end

	local x, y, z = a, b, c :: number
	local w, h, d = halfWidth :: number, halfHeight :: number, halfDepth :: number
	for _, plane in self.planes do
		if
			plane:testPoint(f32(x + w), f32(y + h), f32(z + d)) == back
			and plane:testPoint(f32(x + w), f32(y + h), f32(z - d)) == back
			and plane:testPoint(f32(x + w), f32(y - h), f32(z + d)) == back
			and plane:testPoint(f32(x + w), f32(y - h), f32(z - d)) == back
			and plane:testPoint(f32(x - w), f32(y + h), f32(z + d)) == back
			and plane:testPoint(f32(x - w), f32(y + h), f32(z - d)) == back
			and plane:testPoint(f32(x - w), f32(y - h), f32(z + d)) == back
			and plane:testPoint(f32(x - w), f32(y - h), f32(z - d)) == back
		then
			return false
		end
	end
	return true
end

return Frustum
