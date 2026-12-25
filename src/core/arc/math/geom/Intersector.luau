--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/geom/Intersector.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: floats rounded per step; overloads dispatch on arguments.

-- Class offering various static methods for intersection testing between different geometric objects.
-- @author badlogicgames@gmail.com
-- @author jan.stria
-- @author Nathan Sweet
--
-- The translation:
-- - Each float operation rounds to a 32-bit float (Num.f32), as Java's does, and the spec holds Intersector to
--   Java's bits. isInsideHexagon's 0.25 and 0.5 are doubles in Java, so its last comparison is in doubles, as there.
-- - Java overloads by an argument's class and by arity. Here one function takes each set of overloads and tells them
--   apart as it runs: numbers by type(), a float[] as a table without a metatable, a Polygon, a Seq and a Vec3 by
--   their metatables, a Circle by its radius and a Rect by its width. intersectPolygons(float[], float[]) and
--   intersectPolygons(Polygon, Polygon, Polygon) are one function, as are the overloads of isInTriangle,
--   pointLineSide, isInPolygon, distanceLinePoint, distanceSegmentPoint, nearestSegmentPoint, intersectLines,
--   intersectSegmentRectangle, intersectSegments, overlaps and overlapConvexPolygons.
-- - A float[] is a Luau array, from 1: Java's verts[i] is verts[i + 1], and every offset and count stays Java's.
-- - The private and package-private statics (v0, floatArray, ip, tmp, v2tmp and the rest) are locals, shared by
--   every call as Java's are. det and detd are package-private and kept, as functions.
-- - MinimumTranslationVector is Intersector.MinimumTranslationVector, with new().
local FloatSeq = require("../../struct/FloatSeq")
local Mathf = require("../Mathf")
local Num = require("../../../java/Num")
local Polygon = require("./Polygon")
local Rect = require("./Rect")
local Seq = require("../../struct/Seq")
local Vec2 = require("./Vec2")
local Vec3 = require("./Vec3")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local abs, sqrt = math.abs, math.sqrt
local FLOAT_MAX_VALUE = 3.4028234663852886e38

local Intersector = {}

local v0 = Vec3.new()
local v1 = Vec3.new()
local v2 = Vec3.new()
local floatArray = FloatSeq.new()
local floatArray2 = FloatSeq.new()

local ip = Vec2.new()
local ep1 = Vec2.new()
local ep2 = Vec2.new()
local s = Vec2.new()
local e = Vec2.new()

local tmp = Vec3.new()
local tmp1 = Vec3.new()
local tmp2 = Vec3.new()
local tmp3 = Vec3.new()
local v2tmp = Vec2.new()

-- Java's (int)Math.signum(v): -1, 0 or 1, and 0 for NaN.
local function signum(v: number): number
	return if v > 0 then 1 elseif v < 0 then -1 else 0
end

-- Java's (x2 - x1) * (py - y1) - (y2 - y1) * (px - x1) in floats.
local function side(x1: number, y1: number, x2: number, y2: number, px: number, py: number): number
	return f32(f32(f32(x2 - x1) * f32(py - y1)) - f32(f32(y2 - y1) * f32(px - x1)))
end

-- Java's (y4 - y3) * (x2 - x1) - (x4 - x3) * (y2 - y1) in floats: the lines' cross product.
local function cross(
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	x4: number,
	y4: number
): number
	return f32(f32(f32(y4 - y3) * f32(x2 - x1)) - f32(f32(x4 - x3) * f32(y2 - y1)))
end

-- Java's ((ax) * yd - (ay) * xd) / d in floats.
local function along(ax: number, ay: number, yd: number, xd: number, d: number): number
	return f32(f32(f32(ax * yd) - f32(ay * xd)) / d)
end

-- Java's a * b + c * d in floats.
local function sum2(a: number, b: number, c: number, d: number): number
	return f32(f32(a * b) + f32(c * d))
end

-- The point x1 + (x2 - x1) * ua, y1 + (y2 - y1) * ua, in floats.
local function lerpTo(x1: number, y1: number, x2: number, y2: number, ua: number): (number, number)
	return f32(x1 + f32(f32(x2 - x1) * ua)), f32(y1 + f32(f32(y2 - y1) * ua))
end

-- Clips the points of floatArray2 by the edges of the polygon in clip (x and y in turn, n floats), Sutherland-Hodgman
-- style, leaving what is left in floatArray2. False if nothing is left at some edge.
local function clipBy(clip: { number }, n: number): boolean
	for i = 0, n - 1, 2 do
		ep1:set(clip[i + 1], clip[i + 2])
		-- wrap around to beginning of array if index points to end;
		if i < n - 2 then
			ep2:set(clip[i + 3], clip[i + 4])
		else
			ep2:set(clip[1], clip[2])
		end
		if floatArray2.size == 0 then
			return false
		end
		s:set(floatArray2:get(floatArray2.size - 2), floatArray2:get(floatArray2.size - 1))
		for j = 0, floatArray2.size - 1, 2 do
			e:set(floatArray2:get(j), floatArray2:get(j + 1))
			-- determine if point is inside clip edge
			if Intersector.pointLineSide(ep2, ep1, e) > 0 then
				if not (Intersector.pointLineSide(ep2, ep1, s) > 0) then
					Intersector.intersectLines(s, e, ep1, ep2, ip)
					if
						floatArray.size < 2
						or floatArray:get(floatArray.size - 2) ~= ip.x
						or floatArray:get(floatArray.size - 1) ~= ip.y
					then
						floatArray:add(ip.x)
						floatArray:add(ip.y)
					end
				end
				floatArray:add(e.x)
				floatArray:add(e.y)
			elseif Intersector.pointLineSide(ep2, ep1, s) > 0 then
				Intersector.intersectLines(s, e, ep1, ep2, ip)
				floatArray:add(ip.x)
				floatArray:add(ip.y)
			end
			s:set(e.x, e.y)
		end
		floatArray2:clear()
		floatArray2:addAll(floatArray)
		floatArray:clear()
	end
	return true
end

-- intersectPolygons(p1, p2) with float[]s: whether the two polygons intersect, by the Sutherland-Hodgman clipping
-- algorithm. intersectPolygons(p1, p2, overlap) with Polygons: the same, and if they do and overlap is given, sets
-- overlap's vertices to their intersection. In both, the polygons are expected to be clockwise.
function Intersector.intersectPolygons(p1: any, p2: any, overlap: Polygon.Polygon?): boolean
	if getmetatable(p1) ~= Polygon then
		-- reusable points to trace edges around polygon
		floatArray2:clear()
		floatArray:clear()
		floatArray2:addAll(p1 :: { number })
		if #p1 == 0 or #p2 == 0 then
			return false
		end
		if not clipBy(p2, #p2) then
			return false
		end
		return not (floatArray2.size == 0)
	end

	local poly1, poly2 = p1 :: Polygon.Polygon, p2 :: Polygon.Polygon
	if #poly1:getVertices() == 0 or #poly2:getVertices() == 0 then
		return false
	end
	-- reusable points to trace edges around polygon
	floatArray2:clear()
	floatArray:clear()
	floatArray2:addAll(poly1:getTransformedVertices())
	local clip = poly2:getTransformedVertices()
	if not clipBy(clip, #clip) then
		return false
	end
	if floatArray2.size ~= 0 then
		if overlap ~= nil then
			local vertices = overlap:getVertices()
			if #vertices == floatArray2.size then
				table.move(floatArray2.items, 1, floatArray2.size, 1, vertices)
			else
				overlap:setVertices(floatArray2:toArray())
			end
		end
		return true
	end
	return false
end

-- isInTriangle(point, t1, t2, t3) with Vec3s: whether the point is in the triangle, assuming they are on the same
-- plane. isInTriangle(p, a, b, c) with Vec2s, and isInTriangle(px, py, ax, ay, bx, by, cx, cy): whether the point is
-- in the triangle.
function Intersector.isInTriangle(
	a: any,
	b: any,
	c: any,
	d: any,
	ex: number?,
	ey: number?,
	fx: number?,
	fy: number?
): boolean
	if type(a) ~= "number" and getmetatable(a) == Vec3 then
		v0:set(b):sub(a)
		v1:set(c):sub(a)
		v2:set(d):sub(a)

		local ab = v0:dot(v1)
		local ac = v0:dot(v2)
		local bc = v1:dot(v2)
		local cc = v2:dot(v2)

		if f32(f32(bc * ac) - f32(cc * ab)) < 0 then
			return false
		end
		local bb = v1:dot(v1)
		return not (f32(f32(ab * bc) - f32(ac * bb)) < 0)
	end

	local px, py, ax, ay, bx, by, cx, cy
	if type(a) == "number" then
		px, py, ax, ay, bx, by, cx, cy = a, b, c, d, ex :: number, ey :: number, fx :: number, fy :: number
	else
		px, py, ax, ay, bx, by, cx, cy = a.x, a.y, b.x, b.y, c.x, c.y, d.x, d.y
	end
	local px1 = f32(px - ax)
	local py1 = f32(py - ay)
	local side12 = f32(f32(f32(bx - ax) * py1) - f32(f32(by - ay) * px1)) > 0
	if (f32(f32(f32(cx - ax) * py1) - f32(f32(cy - ay) * px1)) > 0) == side12 then
		return false
	end
	return (side(bx, by, cx, cy, px, py) > 0) == side12
end

-- Whether (x, y) is in the hexagon of the given center and size d.
function Intersector.isInsideHexagon(cx: number, cy: number, d: number, x: number, y: number): boolean
	local dx = f32(abs(f32(x - cx)) / d)
	local dy = f32(abs(f32(y - cy)) / d)
	local a = f32(0.25 * Mathf.sqrt3)
	-- In Java, 0.25 and 0.5 are doubles, so this sum and its bound are doubles.
	return (dy <= a) and (f32(a * dx) + 0.25 * dy <= 0.5 * a)
end

-- Whether (x, y) is in the regular polygon of the given sides, center, radius and rotation in degrees.
function Intersector.isInRegularPolygon(
	sides: number,
	cx: number,
	cy: number,
	radius: number,
	rotation: number,
	x: number,
	y: number
): boolean
	-- The corners are needed only between the circle through them and the one that its sides touch: a margin leaves both to them.
	local dx, dy = x - cx, y - cy
	local square = dx * dx + dy * dy
	local outer = radius * 1.001 + 1
	if radius >= 0 and sides >= 3 and math.abs(cx) + math.abs(cy) < 1000000 then
		if square > outer * outer then
			return false
		end
		local inner = radius * math.cos(math.pi / sides) * 0.999 - 1
		if inner > 0 and square < inner * inner then
			return true
		end
	end

	floatArray:clear()
	for i = 0, sides - 1 do
		s:trns(f32(f32(f32(i * 360) / sides) + rotation), radius)
		floatArray:add(f32(cx + s.x), f32(cy + s.y))
	end
	return Intersector.isInPolygon(floatArray.items, 0, floatArray.size, x, y)
end

-- pointLineSide(linePoint1, linePoint2, point) with Vec2s, and pointLineSide(linePoint1X, linePoint1Y,
-- linePoint2X, linePoint2Y, pointX, pointY): which side of the line through the first two points the third is on:
-- -1 to the right, 1 to the left, 0 on it.
function Intersector.pointLineSide(a: any, b: any, c: any, d: number?, ex: number?, ey: number?): number
	if type(a) == "number" then
		return signum(side(a, b, c, d :: number, ex :: number, ey :: number))
	end
	return signum(side(a.x, a.y, b.x, b.y, c.x, c.y))
end

-- isInPolygon(polygon, point) with a Seq of Vec2 and a Vec2, and isInPolygon(polygon, offset, count, x, y) with a
-- float[]: whether the point is in the polygon, by the odd-even rule. The Seq form errors on an empty Seq.
function Intersector.isInPolygon(polygon: any, a: any, count: number?, x: number?, y: number?): boolean
	if getmetatable(polygon) ~= nil then
		local vertices = polygon :: Seq.Seq
		local point = a
		local lastVertice = vertices:peek()
		local oddNodes = false
		for i = 0, vertices.size - 1 do
			local vertice = vertices:get(i)
			if
				(vertice.y < point.y and lastVertice.y >= point.y)
				or (lastVertice.y < point.y and vertice.y >= point.y)
			then
				local at = f32(
					vertice.x
						+ f32(
							f32(f32(point.y - vertice.y) / f32(lastVertice.y - vertice.y))
								* f32(lastVertice.x - vertice.x)
						)
				)
				if at < point.x then
					oddNodes = not oddNodes
				end
			end
			lastVertice = vertice
		end
		return oddNodes
	end

	local values = polygon :: { number }
	local offset = a :: number
	local px, py = x :: number, y :: number
	local oddNodes = false
	local j = offset + (count :: number) - 2
	local n = j
	for i = offset, n, 2 do
		local yi = values[i + 2]
		local yj = values[j + 2]
		if (yi < py and yj >= py) or (yj < py and yi >= py) then
			local xi = values[i + 1]
			if f32(xi + f32(f32(f32(py - yi) / f32(yj - yi)) * f32(values[j + 1] - xi))) < px then
				oddNodes = not oddNodes
			end
		end
		j = i
	end
	return oddNodes
end

-- distanceLinePoint(start, end, point) with Vec2s, and distanceLinePoint(startX, startY, endX, endY, pointX,
-- pointY): the distance between a line and a point.
function Intersector.distanceLinePoint(a: any, b: any, c: any, d: number?, ex: number?, ey: number?): number
	local startX, startY, endX, endY, pointX, pointY
	if type(a) == "number" then
		startX, startY, endX, endY, pointX, pointY = a, b, c, d :: number, ex :: number, ey :: number
	else
		startX, startY, endX, endY, pointX, pointY = a.x, a.y, b.x, b.y, c.x, c.y
	end
	local dx, dy = f32(endX - startX), f32(endY - startY)
	local normalLength = f32(sqrt(f32(f32(dx * dx) + f32(dy * dy))))
	return f32(abs(f32(f32(f32(pointX - startX) * dy) - f32(f32(pointY - startY) * dx))) / normalLength)
end

-- distanceSegmentPoint(startX, startY, endX, endY, pointX, pointY), and distanceSegmentPoint(start, end, point) with
-- Vec2s: the distance between a line segment and a point.
function Intersector.distanceSegmentPoint(a: any, b: any, c: any, d: number?, ex: number?, ey: number?): number
	if type(a) == "number" then
		return Intersector.nearestSegmentPoint(a, b, c, d, ex, ey, v2tmp):dst(ex :: number, ey :: number)
	end
	return Intersector.nearestSegmentPoint(a, b, c, v2tmp):dst(c)
end

-- nearestSegmentPoint(start, end, point, nearest) with Vec2s, and nearestSegmentPoint(startX, startY, endX, endY,
-- pointX, pointY, nearest): sets nearest to the point on the segment nearest the given point, and returns it.
function Intersector.nearestSegmentPoint(
	a: any,
	b: any,
	c: any,
	d: any,
	ex: number?,
	ey: number?,
	out: Vec2.Vec2?
): Vec2.Vec2
	if type(a) ~= "number" then
		local start, end_, point, nearest = a, b, c, d :: Vec2.Vec2
		local length2 = start:dst2(end_)
		if length2 == 0 then
			return nearest:set(start)
		end
		local t = f32(
			f32(
				f32(f32(point.x - start.x) * f32(end_.x - start.x))
					+ f32(f32(point.y - start.y) * f32(end_.y - start.y))
			) / length2
		)
		if t < 0 then
			return nearest:set(start)
		end
		if t > 1 then
			return nearest:set(end_)
		end
		return nearest:set(lerpTo(start.x, start.y, end_.x, end_.y, t))
	end

	local startX, startY, endX, endY, pointX, pointY = a, b, c, d :: number, ex :: number, ey :: number
	local nearest = out :: Vec2.Vec2
	local xDiff = f32(endX - startX)
	local yDiff = f32(endY - startY)
	local length2 = f32(f32(xDiff * xDiff) + f32(yDiff * yDiff))
	if length2 == 0 then
		return nearest:set(startX, startY)
	end
	local t = f32(f32(f32(f32(pointX - startX) * xDiff) + f32(f32(pointY - startY) * yDiff)) / length2)
	if t < 0 then
		return nearest:set(startX, startY)
	end
	if t > 1 then
		return nearest:set(endX, endY)
	end
	return nearest:set(lerpTo(startX, startY, endX, endY, t))
end

-- Returns whether the given line segment intersects the given circle.
-- @param start The start point of the line segment
-- @param end The end point of the line segment
-- @param center The center of the circle
-- @param squareRadius The squared radius of the circle
function Intersector.intersectSegmentCircle(start: any, end_: any, center: any, squareRadius: number): boolean
	tmp:set(f32(end_.x - start.x), f32(end_.y - start.y), 0)
	tmp1:set(f32(center.x - start.x), f32(center.y - start.y), 0)
	local l = tmp:len()
	local u = tmp1:dot(tmp:nor())
	if u <= 0 then
		tmp2:set(start.x, start.y, 0)
	elseif u >= l then
		tmp2:set(end_.x, end_.y, 0)
	else
		tmp3:set(tmp:scl(u)) -- remember tmp is already normalized
		tmp2:set(f32(tmp3.x + start.x), f32(tmp3.y + start.y), 0)
	end

	local x = f32(center.x - tmp2.x)
	local y = f32(center.y - tmp2.y)

	return f32(f32(x * x) + f32(y * y)) <= squareRadius
end

-- Checks whether the line segment and the circle intersect and returns by how much and in what direction the line
-- has to move away from the circle to not intersect.
-- @param displacement The displacement vector set by the method having unit length
-- @return The displacement or Float.POSITIVE_INFINITY if no intersection is present
function Intersector.intersectSegmentCircleDisplace(
	start: any,
	end_: any,
	point: any,
	radius: number,
	displacement: Vec2.Vec2
): number
	local u = sum2(f32(point.x - start.x), f32(end_.x - start.x), f32(point.y - start.y), f32(end_.y - start.y))
	local d = start:dst(end_)
	u = f32(u / f32(d * d))
	if u < 0 or u > 1 then
		return math.huge
	end
	tmp:set(end_.x, end_.y, 0):sub(start.x, start.y, 0)
	tmp2:set(start.x, start.y, 0):add(tmp:scl(u))
	d = tmp2:dst(point.x, point.y, 0)
	if d < radius then
		displacement:set(point):sub(tmp2.x, tmp2.y):nor()
		return d
	end
	return math.huge
end

-- Intersect two 2D Rays and return the scalar parameter of the first ray at the intersection point. You can get the
-- intersection point by: Vec2 point(direction1).scl(scalar).add(start1); For more information, check:
-- http://stackoverflow.com/a/565282/1091440
-- @return the scalar parameter on the first ray describing the point where the intersection happens. May be
-- negative. In case the rays are collinear, Float.POSITIVE_INFINITY will be returned.
function Intersector.intersectRayRay(start1: any, direction1: any, start2: any, direction2: any): number
	local difx = f32(start2.x - start1.x)
	local dify = f32(start2.y - start1.y)
	local d1xd2 = f32(f32(direction1.x * direction2.y) - f32(direction1.y * direction2.x))
	if d1xd2 == 0 then
		return math.huge -- collinear
	end
	local d2sx = f32(direction2.x / d1xd2)
	local d2sy = f32(direction2.y / d1xd2)
	return f32(f32(difx * d2sy) - f32(dify * d2sx))
end

-- The eight coordinates and the intersection Vec2 of the overloads that take four Vec2s and a Vec2, or eight floats
-- and a Vec2.
local function lineArgs(
	a: any,
	b: any,
	c: any,
	d: any,
	e5: any,
	f: number?,
	g: number?,
	h: number?,
	i: any
): (number, number, number, number, number, number, number, number, Vec2.Vec2?)
	if type(a) == "number" then
		return a, b, c, d, e5, f :: number, g :: number, h :: number, i
	end
	return a.x, a.y, b.x, b.y, c.x, c.y, d.x, d.y, e5
end

-- intersectLines(p1, p2, p3, p4, intersection) with Vec2s, and intersectLines(x1, y1, x2, y2, x3, y3, x4, y4,
-- intersection): whether the lines through p1 and p2 and through p3 and p4 intersect; if so and intersection isn't
-- nil, sets it to where they do.
function Intersector.intersectLines(
	a: any,
	b: any,
	c: any,
	d: any,
	e5: any,
	f: number?,
	g: number?,
	h: number?,
	i: Vec2.Vec2?
): boolean
	local x1, y1, x2, y2, x3, y3, x4, y4, intersection = lineArgs(a, b, c, d, e5, f, g, h, i)
	local det = cross(x1, y1, x2, y2, x3, y3, x4, y4)
	if det == 0 then
		return false
	end
	if intersection ~= nil then
		local ua = along(f32(x4 - x3), f32(y4 - y3), f32(y1 - y3), f32(x1 - x3), det)
		intersection:set(lerpTo(x1, y1, x2, y2, ua))
	end
	return true
end

-- The polygon's transformed vertices, and its last vertex, which Java reads first: an empty polygon errors there.
local function lastVertex(polygon: Polygon.Polygon): ({ number }, number, number)
	local vertices = polygon:getTransformedVertices()
	local n = #vertices
	if n < 2 then
		error(`Index {n - 2} out of bounds for length {n}`, 3)
	end
	return vertices, vertices[n - 1], vertices[n]
end

-- Check whether the given line and polygon intersect.
-- @param p1 The first point of the line
-- @param p2 The second point of the line
-- @return Whether polygon and line intersects
function Intersector.intersectLinePolygon(p1: any, p2: any, polygon: Polygon.Polygon): boolean
	local vertices, x3, y3 = lastVertex(polygon)
	local x1, y1, x2, y2 = p1.x, p1.y, p2.x, p2.y
	for i = 1, #vertices, 2 do
		local x4, y4 = vertices[i], vertices[i + 1]
		local d = cross(x1, y1, x2, y2, x3, y3, x4, y4)
		if d ~= 0 then
			local yd = f32(y1 - y3)
			local xd = f32(x1 - x3)
			local ua = along(f32(x4 - x3), f32(y4 - y3), yd, xd, d)
			if ua >= 0 and ua <= 1 then
				return true
			end
		end
		x3 = x4
		y3 = y4
	end
	return false
end

-- Determines whether the given rectangles intersect and, if they do, sets the supplied intersection rectangle to
-- the area of overlap.
-- @return Whether the rectangles intersect
function Intersector.intersectRectangles(rect1: Rect.Rect, rect2: Rect.Rect, intersection: Rect.Rect): boolean
	if rect1:overlaps(rect2) then
		intersection.x = Num.max(rect1.x, rect2.x)
		intersection.width = f32(Num.min(f32(rect1.x + rect1.width), f32(rect2.x + rect2.width)) - intersection.x)
		intersection.y = Num.max(rect1.y, rect2.y)
		intersection.height = f32(Num.min(f32(rect1.y + rect1.height), f32(rect2.y + rect2.height)) - intersection.y)
		return true
	end
	return false
end

-- @return whether the segment intersects the rectangle. Thanks to https://noonat.github.io/intersect/
function Intersector.intersectSegmentRectangleFast(
	startx: number,
	starty: number,
	endx: number,
	endy: number,
	rectX: number,
	rectY: number,
	rectW: number,
	rectH: number
): boolean
	local deltax = f32(endx - startx)
	local deltay = f32(endy - starty)
	local x = f32(rectX + f32(rectW / 2))
	local y = f32(rectY + f32(rectH / 2))
	local halfx = f32(rectW / 2)
	local halfy = f32(rectH / 2)

	local scaleX = f32(1.0 / deltax)
	local scaleY = f32(1.0 / deltay)
	local signX = Mathf.sign(scaleX)
	local signY = Mathf.sign(scaleY)
	local nearTimeX = f32(f32(f32(x - f32(signX * halfx)) - startx) * scaleX)
	local nearTimeY = f32(f32(f32(y - f32(signY * halfy)) - starty) * scaleY)
	local farTimeX = f32(f32(f32(x + f32(signX * halfx)) - startx) * scaleX)
	local farTimeY = f32(f32(f32(y + f32(signY * halfy)) - starty) * scaleY)
	return nearTimeX < farTimeY
		and nearTimeY < farTimeX
		and Num.max(nearTimeX, nearTimeY) < 1
		and Num.min(farTimeX, farTimeY) > 0
end

-- intersectSegmentRectangle(startX, startY, endX, endY, rectX, rectY, rectW, rectH), intersectSegmentRectangle(startX,
-- startY, endX, endY, rect) and intersectSegmentRectangle(start, end, rect) with Vec2s: whether the segment
-- intersects the rectangle.
function Intersector.intersectSegmentRectangle(
	a: any,
	b: any,
	c: any,
	d: number?,
	e5: any,
	f: number?,
	g: number?,
	h: number?
): boolean
	local startX, startY, endX, endY
	if type(a) ~= "number" then
		startX, startY, endX, endY = a.x, a.y, b.x, b.y
		e5 = c
	else
		startX, startY, endX, endY = a, b, c, d :: number
	end
	if type(e5) == "number" then
		local rectX, rectY, rectW, rectH = e5, f :: number, g :: number, h :: number
		local rectangleEndX = f32(rectX + rectW)
		local rectangleEndY = f32(rectY + rectH)
		return Intersector.intersectSegments(startX, startY, endX, endY, rectX, rectY, rectX, rectangleEndY, nil)
			or Intersector.intersectSegments(startX, startY, endX, endY, rectX, rectY, rectangleEndX, rectY, nil)
			or Intersector.intersectSegments(
				startX,
				startY,
				endX,
				endY,
				rectangleEndX,
				rectY,
				rectangleEndX,
				rectangleEndY,
				nil
			)
			or Intersector.intersectSegments(
				startX,
				startY,
				endX,
				endY,
				rectX,
				rectangleEndY,
				rectangleEndX,
				rectangleEndY,
				nil
			)
			or Rect.contains(rectX, rectY, rectW, rectH, startX, startY)
	end

	local rect = e5 :: Rect.Rect
	local rectangleEndX = f32(rect.x + rect.width)
	local rectangleEndY = f32(rect.y + rect.height)

	if Intersector.intersectSegments(startX, startY, endX, endY, rect.x, rect.y, rect.x, rectangleEndY, nil) then
		return true
	end
	if Intersector.intersectSegments(startX, startY, endX, endY, rect.x, rect.y, rectangleEndX, rect.y, nil) then
		return true
	end
	if
		Intersector.intersectSegments(
			startX,
			startY,
			endX,
			endY,
			rectangleEndX,
			rect.y,
			rectangleEndX,
			rectangleEndY,
			nil
		)
	then
		return true
	end
	if
		Intersector.intersectSegments(
			startX,
			startY,
			endX,
			endY,
			rect.x,
			rectangleEndY,
			rectangleEndX,
			rectangleEndY,
			nil
		)
	then
		return true
	end
	return rect:contains(startX, startY)
end

-- Check whether the given line segment and polygon intersect.
-- @param p1 The first point of the segment
-- @param p2 The second point of the segment
-- @return Whether polygon and segment intersect
function Intersector.intersectSegmentPolygon(p1: any, p2: any, polygon: Polygon.Polygon): boolean
	local vertices, x3, y3 = lastVertex(polygon)
	local x1, y1, x2, y2 = p1.x, p1.y, p2.x, p2.y
	for i = 1, #vertices, 2 do
		local x4, y4 = vertices[i], vertices[i + 1]
		local d = cross(x1, y1, x2, y2, x3, y3, x4, y4)
		if d ~= 0 then
			local yd = f32(y1 - y3)
			local xd = f32(x1 - x3)
			local ua = along(f32(x4 - x3), f32(y4 - y3), yd, xd, d)
			if ua >= 0 and ua <= 1 then
				local ub = along(f32(x2 - x1), f32(y2 - y1), yd, xd, d)
				if ub >= 0 and ub <= 1 then
					return true
				end
			end
		end
		x3 = x4
		y3 = y4
	end
	return false
end

-- intersectSegments(p1, p2, p3, p4, intersection) with Vec2s, and intersectSegments(x1, y1, x2, y2, x3, y3, x4, y4,
-- intersection): whether the segments p1 to p2 and p3 to p4 intersect; if so and intersection isn't nil, sets it to
-- where they do.
function Intersector.intersectSegments(
	a: any,
	b: any,
	c: any,
	d: any,
	e5: any,
	f: number?,
	g: number?,
	h: number?,
	i: Vec2.Vec2?
): boolean
	local x1, y1, x2, y2, x3, y3, x4, y4, intersection = lineArgs(a, b, c, d, e5, f, g, h, i)
	local det = cross(x1, y1, x2, y2, x3, y3, x4, y4)
	if det == 0 then
		return false
	end

	local yd = f32(y1 - y3)
	local xd = f32(x1 - x3)
	local ua = along(f32(x4 - x3), f32(y4 - y3), yd, xd, det)
	if ua < 0 or ua > 1 then
		return false
	end

	local ub = along(f32(x2 - x1), f32(y2 - y1), yd, xd, det)
	if ub < 0 or ub > 1 then
		return false
	end

	if intersection ~= nil then
		intersection:set(lerpTo(x1, y1, x2, y2, ua))
	end
	return true
end

-- Java's package-private det(a, b, c, d): a * d - b * c in floats.
function Intersector.det(a: number, b: number, c: number, d: number): number
	return f32(f32(a * d) - f32(b * c))
end

-- Java's package-private detd(a, b, c, d): a * d - b * c in doubles.
function Intersector.detd(a: number, b: number, c: number, d: number): number
	return a * d - b * c
end

function Intersector.overlapsRect(
	x1: number,
	y1: number,
	w1: number,
	h1: number,
	x2: number,
	y2: number,
	w2: number,
	h2: number
): boolean
	return x1 < f32(x2 + w2) and f32(x1 + w1) > x2 and y1 < f32(y2 + h2) and f32(y1 + h1) > y2
end

-- overlaps(c1, c2) with Circles, overlaps(r1, r2) with Rects, and overlaps(c, r) with a Circle and a Rect: whether
-- they overlap.
function Intersector.overlaps(a: any, b: any): boolean
	if a.radius == nil then
		return (a :: Rect.Rect):overlaps(b)
	elseif b.radius ~= nil then
		return a:overlaps(b)
	end
	local c, r = a, b
	local closestX = c.x
	local closestY = c.y

	if c.x < r.x then
		closestX = r.x
	elseif c.x > f32(r.x + r.width) then
		closestX = f32(r.x + r.width)
	end

	if c.y < r.y then
		closestY = r.y
	elseif c.y > f32(r.y + r.height) then
		closestY = f32(r.y + r.height)
	end

	closestX = f32(closestX - c.x)
	closestX = f32(closestX * closestX)
	closestY = f32(closestY - c.y)
	closestY = f32(closestY * closestY)

	return f32(closestX + closestY) < f32(c.radius * c.radius)
end

-- One polygon's edges as separating axes against the other, as Java's two loops do: the edges of the polygon in
-- verts, the other in others. flip says whether the edges are the second polygon's, which counts its points into
-- numInNormalDir the other way round and projects them in the order Java does.
local function separates(
	verts1: { number },
	offset1: number,
	count1: number,
	verts2: { number },
	offset2: number,
	count2: number,
	second: boolean,
	state: { overlap: number, axisX: number, axisY: number }
): boolean
	local edges, edgeOffset, edgeCount = verts1, offset1, count1
	if second then
		edges, edgeOffset, edgeCount = verts2, offset2, count2
	end
	local end1 = offset1 + count1
	local end2 = offset2 + count2
	for i = edgeOffset, edgeOffset + edgeCount - 1, 2 do
		local x1 = edges[i + 1]
		local y1 = edges[i + 2]
		local x2 = edges[(i + 2) % edgeCount + 1]
		local y2 = edges[(i + 3) % edgeCount + 1]

		local axisX = f32(y1 - y2)
		local axisY = -f32(x1 - x2)

		local length = f32(sqrt(f32(f32(axisX * axisX) + f32(axisY * axisY))))
		axisX = f32(axisX / length)
		axisY = f32(axisY / length)

		-- -- Begin check for separation on this axis --//
		local numInNormalDir = 0

		-- Project polygon1 onto this axis
		local min1 = sum2(axisX, verts1[1], axisY, verts1[2])
		local max1 = min1
		for j = offset1, end1 - 1, 2 do
			local p = sum2(axisX, verts1[j + 1], axisY, verts1[j + 2])
			if second then
				-- Counts the number of points that are within the projected area.
				numInNormalDir -= Intersector.pointLineSide(x1, y1, x2, y2, verts1[j + 1], verts1[j + 2])
			end
			if p < min1 then
				min1 = p
			elseif p > max1 then
				max1 = p
			end
		end

		-- Project polygon2 onto this axis
		local min2 = sum2(axisX, verts2[1], axisY, verts2[2])
		local max2 = min2
		for j = offset2, end2 - 1, 2 do
			if not second then
				-- Counts the number of points that are within the projected area.
				numInNormalDir -= Intersector.pointLineSide(x1, y1, x2, y2, verts2[j + 1], verts2[j + 2])
			end
			local p = sum2(axisX, verts2[j + 1], axisY, verts2[j + 2])
			if p < min2 then
				min2 = p
			elseif p > max2 then
				max2 = p
			end
		end

		if not (min1 <= min2 and max1 >= min2 or min2 <= min1 and max2 >= min1) then
			return true
		else
			local o = f32(Num.min(max1, max2) - Num.max(min1, min2))
			if min1 < min2 and max1 > max2 or min2 < min1 and max2 > max1 then
				local mins = abs(f32(min1 - min2))
				local maxs = abs(f32(max1 - max2))
				if mins < maxs then
					o = f32(o + mins)
				else
					o = f32(o + maxs)
				end
			end
			if o < state.overlap then
				state.overlap = o
				-- Adjusts the direction based on the number of points found
				local keep = if second then numInNormalDir < 0 else numInNormalDir >= 0
				state.axisX = if keep then axisX else -axisX
				state.axisY = if keep then axisY else -axisY
			end
		end
		-- -- End check for separation on this axis --//
	end
	return false
end

-- overlapConvexPolygons(p1, p2, mtv?) with Polygons, overlapConvexPolygons(verts1, verts2, mtv?) with float[]s,
-- and overlapConvexPolygons(verts1, offset1, count1, verts2, offset2, count2, mtv?): whether the convex polygons
-- overlap, by the separating axis theorem. If they do and mtv isn't nil, sets it to the minimum magnitude vector
-- required to push the polygons apart.
function Intersector.overlapConvexPolygons(a: any, b: any, c: any, d: any, e5: number?, f: number?, g: any): boolean
	if getmetatable(a) == Polygon then
		return Intersector.overlapConvexPolygons(a:getTransformedVertices(), b:getTransformedVertices(), c)
	elseif type(b) ~= "number" then
		return Intersector.overlapConvexPolygons(a, 0, #a, b, 0, #b, c)
	end
	local verts1, offset1, count1, verts2, offset2, count2 = a, b, c :: number, d, e5 :: number, f :: number
	local mtv = g
	local state = { overlap = FLOAT_MAX_VALUE, axisX = 0, axisY = 0 }

	-- Get polygon1 axes
	if separates(verts1, offset1, count1, verts2, offset2, count2, false, state) then
		return false
	end
	-- Get polygon2 axes
	if separates(verts1, offset1, count1, verts2, offset2, count2, true, state) then
		return false
	end

	if mtv ~= nil then
		mtv.normal:set(state.axisX, state.axisY)
		mtv.depth = state.overlap
	end
	return true
end

-- Minimum translation required to separate two polygons.
Intersector.MinimumTranslationVector = {}

export type MinimumTranslationVector = {
	-- Unit length vector that indicates the direction for the separation
	normal: Vec2.Vec2,
	-- Distance of the translation required for the separation
	depth: number,
}

function Intersector.MinimumTranslationVector.new(): MinimumTranslationVector
	return { normal = Vec2.new(), depth = 0 }
end

return Intersector
