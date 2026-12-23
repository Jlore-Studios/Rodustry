--!strict
-- Rodustry: derived from Arc extensions/g3d/src/arc/math/geom/Intersector3D.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: floats rounded per step; float[]s from 1; overloads dispatch on arguments.

-- The translation:
-- - Java's overloads of a name are one function that tells them apart as it runs (each says how).
-- - A float[] and a short[] are Luau arrays, from 1. The indices a short[] holds stay Java's, from 0.
-- - A BoundingBox isn't ported (nothing upstream uses one): the two functions that take one take any object with its
--   min, max, contains, getCenter and getDimensions.
-- - SplitTriangle is Intersector3D.SplitTriangle, with new(numAttributes). Its offsets count from 0.
local Intersector = require("./Intersector")
local Mathf = require("../Mathf")
local Num = require("../../../java/Num")
local Plane = require("./Plane")
local Ray = require("./Ray")
local Seq = require("../../struct/Seq")
local Vec3 = require("./Vec3")

local f32 = Num.f32
local PlaneSide = Plane.PlaneSide
local FLOAT_MAX_VALUE = 3.4028234663852886e38

local v0 = Vec3.new()
local v1 = Vec3.new()
local v2 = Vec3.new()
local p = Plane.new(Vec3.new(), 0)
local i = Vec3.new()
local best = Vec3.new()
local tmp = Vec3.new()
local tmp1 = Vec3.new()
local tmp2 = Vec3.new()
local tmp3 = Vec3.new()
local intersectionPoint = Vec3.new()

local Intersector3D = {}

-- Intersects a Ray and a Plane. The intersection point is stored in intersection (optional) in case an intersection is
-- present. Returns whether one is.
function Intersector3D.intersectRayPlane(ray: Ray.Ray, plane: Plane.Plane, intersection: Vec3.Vec3?): boolean
	local denom = ray.direction:dot(plane.normal)
	if denom ~= 0 then
		local t = f32(-f32(ray.origin:dot(plane.normal) + plane.d) / denom)
		if t < 0 then
			return false
		end

		if intersection ~= nil then
			intersection:set(ray.origin):add(v0:set(ray.direction):scl(t))
		end
		return true
	elseif plane:testPoint(ray.origin) == PlaneSide.onPlane then
		if intersection ~= nil then
			intersection:set(ray.origin)
		end
		return true
	else
		return false
	end
end

-- Intersects a line and a plane. The intersection is returned as the distance from the first point to the plane. In
-- case an intersection happened, the return value is in the range [0,1]. The intersection point can be recovered by
-- point1 + t * (point2 - point1) where t is the return value of this function.
function Intersector3D.intersectLinePlane(
	x: number,
	y: number,
	z: number,
	x2: number,
	y2: number,
	z2: number,
	plane: Plane.Plane,
	intersection: Vec3.Vec3?
): number
	local direction = tmp:set(x2, y2, z2):sub(x, y, z)
	local origin = tmp2:set(x, y, z)
	local denom = direction:dot(plane.normal)
	if denom ~= 0 then
		local t = f32(-f32(origin:dot(plane.normal) + plane.d) / denom)
		if intersection ~= nil then
			intersection:set(origin):add(direction:scl(t))
		end
		return t
	elseif plane:testPoint(origin) == PlaneSide.onPlane then
		if intersection ~= nil then
			intersection:set(origin)
		end
		return 0
	end

	return -1
end

-- Intersects a Ray and a triangle, returning the intersection point in intersection (optional). Returns whether an
-- intersection is present.
function Intersector3D.intersectRayTriangle(
	ray: Ray.Ray,
	t1: Vec3.Vec3,
	t2: Vec3.Vec3,
	t3: Vec3.Vec3,
	intersection: Vec3.Vec3?
): boolean
	local edge1 = v0:set(t2):sub(t1)
	local edge2 = v1:set(t3):sub(t1)

	local pvec = v2:set(ray.direction):crs(edge2)
	local det = edge1:dot(pvec)
	if Mathf.zero(det) then
		p:set(t1, t2, t3)
		if p:testPoint(ray.origin) == PlaneSide.onPlane and Intersector.isInTriangle(ray.origin, t1, t2, t3) then
			if intersection ~= nil then
				intersection:set(ray.origin)
			end
			return true
		end
		return false
	end

	det = f32(1 / det)

	local tvec = i:set(ray.origin):sub(t1)
	local u = f32(tvec:dot(pvec) * det)
	if u < 0 or u > 1 then
		return false
	end

	local qvec = tvec:crs(edge1)
	local v = f32(ray.direction:dot(qvec) * det)
	if v < 0 or f32(u + v) > 1 then
		return false
	end

	local t = f32(edge2:dot(qvec) * det)
	if t < 0 then
		return false
	end

	if intersection ~= nil then
		if t <= Mathf.FLOAT_ROUNDING_ERROR then
			intersection:set(ray.origin)
		else
			ray:getEndPoint(intersection, t)
		end
	end

	return true
end

-- Intersects a Ray, its direction normalized, and a sphere, returning the intersection point in intersection
-- (optional). Returns whether an intersection is present.
function Intersector3D.intersectRaySphere(
	ray: Ray.Ray,
	center: Vec3.Vec3,
	radius: number,
	intersection: Vec3.Vec3?
): boolean
	local origin, direction = ray.origin, ray.direction
	local len = direction:dot(f32(center.x - origin.x), f32(center.y - origin.y), f32(center.z - origin.z))
	if len < 0 then -- behind the ray
		return false
	end
	local dst2 = center:dst2(
		f32(origin.x + f32(direction.x * len)),
		f32(origin.y + f32(direction.y * len)),
		f32(origin.z + f32(direction.z * len))
	)
	local r2 = f32(radius * radius)
	if dst2 > r2 then
		return false
	end
	if intersection ~= nil then
		intersection:set(direction):scl(f32(len - f32(math.sqrt(f32(r2 - dst2))))):add(origin)
	end
	return true
end

-- Intersects a Ray and a BoundingBox, returning the intersection point in intersection (optional). This intersection is
-- defined as the point on the ray closest to the origin which is within the specified bounds. Returns whether an
-- intersection is present.
--
-- The returned intersection (if any) is guaranteed to be within the bounds of the bounding box, but it can occasionally
-- diverge slightly from ray, due to small floating-point errors.
--
-- If the origin of the ray is inside the box, this returns true and the intersection point is set to the origin of the
-- ray, accordingly to the definition above.
function Intersector3D.intersectRayBounds(ray: Ray.Ray, box: any, intersection: Vec3.Vec3?): boolean
	if box:contains(ray.origin) then
		if intersection ~= nil then
			intersection:set(ray.origin)
		end
		return true
	end
	local origin, direction = ray.origin, ray.direction
	local min, max = box.min, box.max
	local lowest = 0
	local hit = false

	-- min x
	if origin.x <= min.x and direction.x > 0 then
		local t = f32(f32(min.x - origin.x) / direction.x)
		if t >= 0 then
			v2:set(direction):scl(t):add(origin)
			if v2.y >= min.y and v2.y <= max.y and v2.z >= min.z and v2.z <= max.z and (not hit or t < lowest) then
				hit = true
				lowest = t
			end
		end
	end
	-- max x
	if origin.x >= max.x and direction.x < 0 then
		local t = f32(f32(max.x - origin.x) / direction.x)
		if t >= 0 then
			v2:set(direction):scl(t):add(origin)
			if v2.y >= min.y and v2.y <= max.y and v2.z >= min.z and v2.z <= max.z and (not hit or t < lowest) then
				hit = true
				lowest = t
			end
		end
	end
	-- min y
	if origin.y <= min.y and direction.y > 0 then
		local t = f32(f32(min.y - origin.y) / direction.y)
		if t >= 0 then
			v2:set(direction):scl(t):add(origin)
			if v2.x >= min.x and v2.x <= max.x and v2.z >= min.z and v2.z <= max.z and (not hit or t < lowest) then
				hit = true
				lowest = t
			end
		end
	end
	-- max y
	if origin.y >= max.y and direction.y < 0 then
		local t = f32(f32(max.y - origin.y) / direction.y)
		if t >= 0 then
			v2:set(direction):scl(t):add(origin)
			if v2.x >= min.x and v2.x <= max.x and v2.z >= min.z and v2.z <= max.z and (not hit or t < lowest) then
				hit = true
				lowest = t
			end
		end
	end
	-- min z
	if origin.z <= min.z and direction.z > 0 then
		local t = f32(f32(min.z - origin.z) / direction.z)
		if t >= 0 then
			v2:set(direction):scl(t):add(origin)
			if v2.x >= min.x and v2.x <= max.x and v2.y >= min.y and v2.y <= max.y and (not hit or t < lowest) then
				hit = true
				lowest = t
			end
		end
	end
	-- max z
	if origin.z >= max.z and direction.z < 0 then
		local t = f32(f32(max.z - origin.z) / direction.z)
		if t >= 0 then
			v2:set(direction):scl(t):add(origin)
			if v2.x >= min.x and v2.x <= max.x and v2.y >= min.y and v2.y <= max.y and (not hit or t < lowest) then
				hit = true
				lowest = t
			end
		end
	end
	if hit and intersection ~= nil then
		intersection:set(direction):scl(lowest):add(origin)
		if intersection.x < min.x then
			intersection.x = min.x
		elseif intersection.x > max.x then
			intersection.x = max.x
		end
		if intersection.y < min.y then
			intersection.y = min.y
		elseif intersection.y > max.y then
			intersection.y = max.y
		end
		if intersection.z < min.z then
			intersection.z = min.z
		elseif intersection.z > max.z then
			intersection.z = max.z
		end
	end
	return hit
end

-- Quick check whether the given Ray and BoundingBox intersect: intersectRayBoundsFast(ray, box), or
-- intersectRayBoundsFast(ray, center, dimensions) with the box's center and its width, height and depth.
function Intersector3D.intersectRayBoundsFast(ray: Ray.Ray, a: any, dimensions: Vec3.Vec3?): boolean
	if dimensions == nil then
		return Intersector3D.intersectRayBoundsFast(ray, a:getCenter(tmp1), a:getDimensions(tmp2))
	end
	local center: Vec3.Vec3 = a
	local divX = f32(1 / ray.direction.x)
	local divY = f32(1 / ray.direction.y)
	local divZ = f32(1 / ray.direction.z)

	local minx = f32(f32(f32(center.x - f32(dimensions.x * 0.5)) - ray.origin.x) * divX)
	local maxx = f32(f32(f32(center.x + f32(dimensions.x * 0.5)) - ray.origin.x) * divX)
	if minx > maxx then
		minx, maxx = maxx, minx
	end

	local miny = f32(f32(f32(center.y - f32(dimensions.y * 0.5)) - ray.origin.y) * divY)
	local maxy = f32(f32(f32(center.y + f32(dimensions.y * 0.5)) - ray.origin.y) * divY)
	if miny > maxy then
		miny, maxy = maxy, miny
	end

	local minz = f32(f32(f32(center.z - f32(dimensions.z * 0.5)) - ray.origin.z) * divZ)
	local maxz = f32(f32(f32(center.z + f32(dimensions.z * 0.5)) - ray.origin.z) * divZ)
	if minz > maxz then
		minz, maxz = maxz, minz
	end

	local min = Num.max(Num.max(minx, miny), minz)
	local max = Num.min(Num.min(maxx, maxy), maxz)

	return max >= 0 and max >= min
end

function Intersector3D.intersectSegmentPlane(
	start: Vec3.Vec3,
	finish: Vec3.Vec3,
	plane: Plane.Plane,
	intersection: Vec3.Vec3
): boolean
	local dir = v0:set(finish):sub(start)
	local denom = dir:dot(plane.normal)
	if denom == 0 then
		return false
	end
	local t = f32(-f32(start:dot(plane.normal) + plane.d) / denom)
	if t < 0 or t > 1 then
		return false
	end

	intersection:set(start):add(dir:scl(t))
	return true
end

-- Intersects the given ray with a list of triangles. Returns whether they intersect, and the nearest intersection point
-- in intersection (optional). By the arguments:
-- - intersectRayTriangles(ray, triangles, intersection): a float[], each successive 3 elements a vertex, or a Seq of
--   Vec3s.
-- - intersectRayTriangles(ray, vertices, indices, vertexSize, intersection): the vertices, each vertexSize floats, and
--   the indices, each successive 3 shorts the 3 vertices of a triangle.
function Intersector3D.intersectRayTriangles(ray: Ray.Ray, a: any, b: any, vertexSize: number?, e: Vec3.Vec3?): boolean
	local intersection: Vec3.Vec3? = b
	local min_dist = FLOAT_MAX_VALUE
	local hit = false

	local function try(t1: Vec3.Vec3, t2: Vec3.Vec3, t3: Vec3.Vec3)
		if Intersector3D.intersectRayTriangle(ray, t1, t2, t3, tmp) then
			local dist = ray.origin:dst2(tmp)
			if dist < min_dist then
				min_dist = dist
				best:set(tmp)
				hit = true
			end
		end
	end

	if vertexSize ~= nil then
		local vertices: { number }, indices: { number } = a, b
		intersection = e
		if #indices % 3 ~= 0 then
			error("triangle list size is not a multiple of 3", 2)
		end

		for k = 1, #indices, 3 do
			local i1 = indices[k] * vertexSize
			local i2 = indices[k + 1] * vertexSize
			local i3 = indices[k + 2] * vertexSize
			try(
				tmp1:set(vertices[i1 + 1], vertices[i1 + 2], vertices[i1 + 3]),
				tmp2:set(vertices[i2 + 1], vertices[i2 + 2], vertices[i2 + 3]),
				tmp3:set(vertices[i3 + 1], vertices[i3 + 2], vertices[i3 + 3])
			)
		end
	elseif Seq.instanceOf(a) then
		if a.size % 3 ~= 0 then
			error("triangle list size is not a multiple of 3", 2)
		end

		for k = 0, a.size - 3, 3 do
			try(a:get(k), a:get(k + 1), a:get(k + 2))
		end
	else
		local triangles: { number } = a
		if #triangles // 3 % 3 ~= 0 then
			error("triangle list size is not a multiple of 3", 2)
		end

		for k = 1, #triangles - 6, 9 do
			try(
				tmp1:set(triangles[k], triangles[k + 1], triangles[k + 2]),
				tmp2:set(triangles[k + 3], triangles[k + 4], triangles[k + 5]),
				tmp3:set(triangles[k + 6], triangles[k + 7], triangles[k + 8])
			)
		end
	end

	if not hit then
		return false
	else
		if intersection ~= nil then
			intersection:set(best)
		end
		return true
	end
end

local SplitTriangle = {}
SplitTriangle.__index = SplitTriangle
Intersector3D.SplitTriangle = SplitTriangle

type SplitFields = {
	front: { number },
	back: { number },
	numFront: number,
	numBack: number,
	total: number,
	edgeSplit: { number },
	frontCurrent: boolean,
	frontOffset: number,
	backOffset: number,
}
export type SplitTriangle = typeof(setmetatable({} :: SplitFields, SplitTriangle))

-- Creates a new instance, assuming numAttributes attributes per triangle vertex, at least 3.
function SplitTriangle.new(numAttributes: number): SplitTriangle
	return setmetatable(
		{
			front = table.create(numAttributes * 3 * 2, 0),
			back = table.create(numAttributes * 3 * 2, 0),
			numFront = 0,
			numBack = 0,
			total = 0,
			edgeSplit = table.create(numAttributes, 0),
			frontCurrent = false,
			frontOffset = 0,
			backOffset = 0,
		} :: SplitFields,
		SplitTriangle
	)
end

local function floatsToString(values: { number }): string
	local parts = {}
	for k, value in values do
		parts[k] = Num.floatToString(value)
	end
	return "[" .. table.concat(parts, ", ") .. "]"
end

function SplitTriangle.toString(self: SplitTriangle): string
	return `SplitTriangle [front={floatsToString(self.front)}, back={floatsToString(self.back)}, numFront={self.numFront}`
		.. `, numBack={self.numBack}, total={self.total}]`
end

SplitTriangle.__tostring = SplitTriangle.toString

function SplitTriangle.getSide(self: SplitTriangle): boolean
	return self.frontCurrent
end

function SplitTriangle.setSide(self: SplitTriangle, front: boolean)
	self.frontCurrent = front
end

function SplitTriangle.add(self: SplitTriangle, vertex: { number }, offset: number, stride: number)
	if self.frontCurrent then
		table.move(vertex, offset + 1, offset + stride, self.frontOffset + 1, self.front)
		self.frontOffset += stride
	else
		table.move(vertex, offset + 1, offset + stride, self.backOffset + 1, self.back)
		self.backOffset += stride
	end
end

function SplitTriangle.reset(self: SplitTriangle)
	self.frontCurrent = false
	self.frontOffset = 0
	self.backOffset = 0
	self.numFront = 0
	self.numBack = 0
	self.total = 0
end

local function splitEdge(
	vertices: { number },
	s: number,
	e: number,
	stride: number,
	plane: Plane.Plane,
	split: { number },
	offset: number
)
	local t = Intersector3D.intersectLinePlane(
		vertices[s + 1],
		vertices[s + 2],
		vertices[s + 3],
		vertices[e + 1],
		vertices[e + 2],
		vertices[e + 3],
		plane,
		intersectionPoint
	)
	split[offset + 1] = intersectionPoint.x
	split[offset + 2] = intersectionPoint.y
	split[offset + 3] = intersectionPoint.z
	for k = 4, stride do
		local a = vertices[s + k]
		local b = vertices[e + k]
		split[offset + k] = f32(a + f32(t * f32(b - a)))
	end
end

-- Splits the triangle by the plane. The result is stored in the SplitTriangle. Depending on where the triangle is
-- relative to the plane, the result can be:
-- - Triangle is fully in front/behind: front or back will contain the original triangle, total will be one.
-- - Triangle has two vertices in front, one behind: front contains 2 triangles, back contains 1 triangles, total will
--   be 3.
-- - Triangle has one vertex in front, two behind: front contains 1 triangle, back contains 2 triangles, total will be
--   3.
--
-- The input triangle should have the form: x, y, z, x2, y2, z2, x3, y3, z3. One can add additional attributes per vertex
-- which will be interpolated if split, such as texture coordinates or normals. Note that these additional attributes
-- won't be normalized, as might be necessary in case of normals.
function Intersector3D.splitTriangle(triangle: { number }, plane: Plane.Plane, split: SplitTriangle)
	local stride = #triangle // 3
	local r1 = plane:testPoint(triangle[1], triangle[2], triangle[3]) == PlaneSide.back
	local r2 = plane:testPoint(triangle[1 + stride], triangle[2 + stride], triangle[3 + stride]) == PlaneSide.back
	local r3 = plane:testPoint(triangle[1 + stride * 2], triangle[2 + stride * 2], triangle[3 + stride * 2])
		== PlaneSide.back

	split:reset()

	-- easy case, triangle is on one side (point on plane means front).
	if r1 == r2 and r2 == r3 then
		split.total = 1
		if r1 then
			split.numBack = 1
			table.move(triangle, 1, #triangle, 1, split.back)
		else
			split.numFront = 1
			table.move(triangle, 1, #triangle, 1, split.front)
		end
		return
	end

	-- set number of triangles
	split.total = 3
	split.numFront = (if r1 then 0 else 1) + (if r2 then 0 else 1) + (if r3 then 0 else 1)
	split.numBack = split.total - split.numFront

	-- hard case, split the three edges on the plane
	-- determine which array to fill first, front or back, flip if we
	-- cross the plane
	split:setSide(not r1)

	local function edge(first: number, second: number, crosses: boolean)
		if crosses then
			-- split the edge
			splitEdge(triangle, first, second, stride, plane, split.edgeSplit, 0)

			-- add first edge vertex and new vertex to current side
			split:add(triangle, first, stride)
			split:add(split.edgeSplit, 0, stride)

			-- flip side and add new vertex and second edge vertex to current side
			split:setSide(not split:getSide())
			split:add(split.edgeSplit, 0, stride)
		else
			-- add both vertices
			split:add(triangle, first, stride)
		end
	end

	-- split first edge
	edge(0, stride, r1 ~= r2)
	-- split second edge
	edge(stride, stride + stride, r2 ~= r3)
	-- split third edge
	edge(stride + stride, 0, r3 ~= r1)

	-- triangulate the side with 2 triangles
	local side = if split.numFront == 2 then split.front else split.back
	table.move(side, stride * 2 + 1, stride * 4, stride * 3 + 1)
	table.move(side, 1, stride, stride * 5 + 1)
end

return Intersector3D
