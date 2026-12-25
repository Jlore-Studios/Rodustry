--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/geom/Geometry.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: floats rounded per step; d4 and its kin's arrays renamed.

-- The translation:
-- - The static arrays d4, d4x, d4y, d8 and d8edge share their names with static methods, so the arrays take a Field
--   suffix (d4Field, ...) and the methods keep theirs: Geometry.d4(i) is Geometry.d4Field[mod(i, 4) + 1]. d4c has no
--   method and keeps its name. Java arrays, these and every float[], are Luau arrays, from 1; indices stay Java's.
-- - Each float operation rounds to a 32-bit float (Num.f32), and int arithmetic wraps at 32 bits, as Java's do.
-- - Overloads that differ in arity are optional arguments (circle, ensureCCW); the others tell their arguments apart
--   as they run: raycastRect takes a Rect or its center and half extents, fromBarycoord three Vec2 or three floats,
--   and findClosest and findFurthest a Luau array (Java's T[]) or any Iterable, with an optional predicate.
-- - Raycaster, SolidChecker and the arc.func interfaces are functions.
-- - raycastRect, overlap, toBarycoord and iterateLine share three private Vec2 temporaries, as Java's do, and
--   raycastRect and overlap return one of them. overlap reads what the last of them left in it when the rectangles
--   don't overlap, as Java's does.
-- - An index past a float[]'s end errors, as Java's does, with Luau's message.
local Angles = require("../Angles")
local FloatSeq = require("../../struct/FloatSeq")
local IntSeq = require("../../struct/IntSeq")
local Mathf = require("../Mathf")
local Num = require("../../../java/Num")
local Point2 = require("./Point2")
local Seq = require("../../struct/Seq")
local Vec2 = require("./Vec2")

local int32, idiv, imod = Num.int32, Num.idiv, Num.imod

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end
local abs, sqrt = math.abs, math.sqrt
local FLOAT_ROUNDING_ERROR = Mathf.FLOAT_ROUNDING_ERROR

-- Float.NaN, with Java's bits.
local NAN = (function(): number
	local b = buffer.create(4)
	buffer.writeu32(b, 0, 0x7fc00000)
	return buffer.readf32(b, 0)
end)()

export type Raycaster = (x: number, y: number) -> boolean
export type SolidChecker = (index: number, x: number, y: number) -> boolean

local Geometry = {}

Geometry.d4Field = { Point2.new(1, 0), Point2.new(0, 1), Point2.new(-1, 0), Point2.new(0, -1) }

Geometry.d4c = { Point2.new(1, 0), Point2.new(0, 1), Point2.new(-1, 0), Point2.new(0, -1), Point2.new(0, 0) }

Geometry.d4xField = { 1, 0, -1, 0 }
Geometry.d4yField = { 0, 1, 0, -1 }

Geometry.d8Field = {
	Point2.new(1, 0),
	Point2.new(1, 1),
	Point2.new(0, 1),
	Point2.new(-1, 1),
	Point2.new(-1, 0),
	Point2.new(-1, -1),
	Point2.new(0, -1),
	Point2.new(1, -1),
}

Geometry.d8edgeField = { Point2.new(1, 1), Point2.new(-1, 1), Point2.new(-1, -1), Point2.new(1, -1) }

local tmp1, tmp2, tmp3 = Vec2.new(), Vec2.new(), Vec2.new()

-- Math.abs of an int: -2^31 is its own absolute value.
local function absInt(v: number): number
	return if v == -2147483648 then v else abs(v)
end

function Geometry.d4(i: number): any
	return Geometry.d4Field[Mathf.modInt(i, 4) + 1]
end

function Geometry.d4x(i: number): number
	return Geometry.d4xField[Mathf.modInt(i, 4) + 1]
end

function Geometry.d4y(i: number): number
	return Geometry.d4yField[Mathf.modInt(i, 4) + 1]
end

function Geometry.d8(i: number): any
	return Geometry.d8Field[Mathf.modInt(i, 8) + 1]
end

function Geometry.d8edge(i: number): any
	return Geometry.d8edgeField[Mathf.modInt(i, 4) + 1]
end

-- circle(x, y, radius, cons): calls cons with each point within radius of (x, y). circle(x, y, width, height, radius,
-- cons): only those inside a width by height grid from (0, 0).
function Geometry.circle(x: number, y: number, a: number, b: any, c: number?, d: ((number, number) -> ())?)
	if c == nil then
		local radius, cons = a, b :: (number, number) -> ()
		for dx = -radius, radius do
			for dy = -radius, radius do
				if Mathf.within(dx, dy, radius) then
					cons(int32(dx + x), int32(dy + y))
				end
			end
		end
		return
	end
	local width, height, radius, cons = a, b :: number, c, d :: (number, number) -> ()
	for dx = math.max(int32(x - radius), 0), math.min(int32(x + radius), int32(width - 1)) do
		for dy = math.max(int32(y - radius), 0), math.min(int32(y + radius), int32(height - 1)) do
			if Mathf.within(dx, dy, x, y, radius) then
				cons(dx, dy)
			end
		end
	end
end

-- The vectors' coordinates, in order, as a FloatSeq.
function Geometry.vectorsToFloats(result: any): any
	local out = FloatSeq.new(result.size * 2)
	result:each(function(v: any)
		out:add(v.x, v.y)
	end)
	return out
end

-- The Position in list (a Luau array or an Iterable) nearest (x, y), or furthest from it, of those the predicate
-- accepts; the first of equals; nil for none.
local function extreme(x: number, y: number, list: any, predicate: ((any) -> boolean)?, furthest: boolean): any
	local best, bestDst = nil, 0
	local function consider(t: any)
		if predicate ~= nil and not predicate(t) then
			return
		end
		local dst = t:dst2(x, y)
		if best == nil or (if furthest then dst > bestDst else dst < bestDst) then
			best = t
			bestDst = dst
		end
	end
	if getmetatable(list) == nil then
		for i = 1, #list do
			consider(list[i])
		end
	else
		for _, t in list do
			consider(t)
		end
	end
	return best
end

-- findClosest(x, y, list, predicate?): the Position in list (a Luau array or an Iterable) nearest (x, y), of those the
-- predicate accepts.
function Geometry.findClosest(x: number, y: number, list: any, predicate: ((any) -> boolean)?): any
	return extreme(x, y, list, predicate, false)
end

-- findFurthest(x, y, list, predicate?): the Position in list furthest from (x, y), of those the predicate accepts.
function Geometry.findFurthest(x: number, y: number, list: any, predicate: ((any) -> boolean)?): any
	return extreme(x, y, list, predicate, true)
end

-- The default SolidChecker: within index - 0.5 of the center (index, index).
local function inCircle(index: number, x: number, y: number): boolean
	return Mathf.dst(x, y, index, index) < f32(index - 0.5)
end

-- The outline of a pixel circle of radius index, as a Luau array of Vec2 around its edge. checker says which pixels
-- are solid: by default, those within index - 0.5 of the center.
function Geometry.pixelCircle(index: number, checker: SolidChecker?): { any }
	local solid = checker or inCircle
	local size = Num.toInt(f32(index * 2))
	local row = int32(size + 1)
	local ints = IntSeq.new()
	-- add edges (bottom left corner)
	for x = -1, size do
		for y = -1, size do
			-- As Java's || and && do, each stops calling the checker once it knows its answer.
			if
				(solid(index, x, y) or solid(index, x - 1, y) or solid(index, x, y - 1) or solid(index, x - 1, y - 1))
				and not (
					solid(index, x, y)
					and solid(index, x - 1, y)
					and solid(index, x, y - 1)
					and solid(index, x - 1, y - 1)
				)
			then
				ints:add(int32(x + Num.imul(y, row)))
			end
		end
	end

	-- size = 3 needs special sorting due to conflicts
	if size == 3 then
		local boxed = Seq.new()
		ints:each(function(i: number)
			boxed:add(i)
		end)
		boxed:sortFloatf(function(i: number): number
			return Angles.angle(imod(i, row), idiv(i, row), index, index)
		end)
		ints:clear()
		boxed:each(function(i: number)
			ints:add(i)
		end)
	end

	local path = {}
	local half = idiv(size, 2)
	local cindex = 0
	while ints.size > 0 do
		local x = imod(ints:get(cindex), row)
		local y = idiv(ints:get(cindex), row)
		table.insert(path, Vec2.new(int32(x - half), int32(y - half)))
		ints:removeIndex(cindex)

		-- find nearby edge
		for i = 0, ints.size - 1 do
			local x2 = imod(ints:get(i), row)
			local y2 = idiv(ints:get(i), row)
			local ax, ay = absInt(int32(x2 - x)), absInt(int32(y2 - y))
			if ax <= 1 and ay <= 1 and not (ax == 1 and ay == 1) then
				cindex = i
				break
			end
		end
	end
	return path
end

-- The vertices of a regular polygon of amount sides and the given size, as a float[]: x then y for each, the first
-- straight up.
function Geometry.regPoly(amount: number, size: number): { number }
	local length = int32(amount * 2)
	if length < 0 then
		error(`NegativeArraySizeException: {length}`, 2)
	end
	local v = table.create(length, 0)
	local vec = Vec2.new(1, 1)
	vec:setLength(size)
	local each = f32(360 / amount)
	for i = 0, amount - 1 do
		vec:setAngle(f32(f32(each * i) + 90))
		v[i * 2 + 1] = vec.x
		v[i * 2 + 2] = vec.y
	end
	return v
end

-- Calls pos with each point a segment apart along the line from (x1, y1) to (x2, y2), and returns the line's length
-- less a step for each. start is unused, as in Java.
function Geometry.iterateLine(
	_start: number,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	segment: number,
	pos: (number, number) -> ()
): number
	local len = Mathf.dst(x1, y1, x2, y2)
	local steps = Num.toInt(f32(len / segment))
	local step = f32(1 / steps)
	local offset = len
	tmp2:set(x2, y2)
	for i = 0, steps - 1 do
		local s = f32(step * i)
		tmp1:set(x1, y1)
		tmp1:lerp(tmp2, s)
		pos(tmp1.x, tmp1.y)
		offset = f32(offset - step)
	end
	return offset
end

-- Calls it with each edge of the polygon in vertices: (x, y, x2, y2), the last back to the first.
function Geometry.iteratePolySegments(vertices: { number }, it: (number, number, number, number) -> ())
	local length = #vertices
	for i = 0, length - 1, 2 do
		local x = vertices[i + 1] :: number
		local y = vertices[i + 2] :: number
		local x2, y2
		if i == length - 2 then
			x2 = vertices[1]
			y2 = vertices[2]
		else
			x2 = vertices[i + 3] :: number
			y2 = vertices[i + 4] :: number
		end
		it(x, y, x2, y2)
	end
end

-- Calls path with each vertex of the polygon in vertices.
function Geometry.iteratePolygon(path: (number, number) -> (), vertices: { number })
	for i = 0, #vertices - 1, 2 do
		path(vertices[i + 1] :: number, vertices[i + 2] :: number)
	end
end

function Geometry.getD4Points(): { any }
	return Geometry.d4Field
end

function Geometry.getD8Points(): { any }
	return Geometry.d8Field
end

function Geometry.getD8EdgePoints(): { any }
	return Geometry.d8edgeField
end

-- Walks the grid line from (x0f, y0f) to (x1, y1), Bresenham's way, until cons accepts a point: true if one did.
function Geometry.raycast(x0f: number, y0f: number, x1: number, y1: number, cons: Raycaster): boolean
	local x0 = x0f
	local y0 = y0f
	local dx = absInt(int32(x1 - x0))
	local dy = absInt(int32(y1 - y0))

	local sx = if x0 < x1 then 1 else -1
	local sy = if y0 < y1 then 1 else -1

	local err = int32(dx - dy)
	while true do
		if cons(x0, y0) then
			return true
		end
		if x0 == x1 and y0 == y1 then
			return false
		end

		local e2 = int32(2 * err)
		if e2 > int32(-dy) then
			err = int32(err - dy)
			x0 = int32(x0 + sx)
		end

		if e2 < dx then
			err = int32(err + dx)
			y0 = int32(y0 + sy)
		end
	end
end

-- raycastRect(startx, starty, endx, endy, rect), raycastRect(startx, starty, endx, endy, x, y, halfx, halfy): where
-- the segment from start to end first meets the box centered on (x, y) with those half extents, or nil if it misses.
-- The hit is a temporary Vec2 Geometry shares.
function Geometry.raycastRect(
	startx: number,
	starty: number,
	endx: number,
	endy: number,
	a: any,
	b: number?,
	c: number?,
	d: number?
): any
	local x: number, y: number, halfx: number, halfy: number
	if type(a) == "table" then
		x, y = f32(a.x + f32(a.width / 2)), f32(a.y + f32(a.height / 2))
		halfx, halfy = f32(a.width / 2), f32(a.height / 2)
	else
		x, y, halfx, halfy = a, b :: number, c :: number, d :: number
	end
	local deltax, deltay = f32(endx - startx), f32(endy - starty)

	local hit = tmp1

	local scaleX = f32(1 / deltax)
	local scaleY = f32(1 / deltay)
	local signX = Mathf.sign(scaleX)
	local signY = Mathf.sign(scaleY)
	local nearTimeX = f32(f32(f32(x - f32(signX * halfx)) - startx) * scaleX)
	local nearTimeY = f32(f32(f32(y - f32(signY * halfy)) - starty) * scaleY)
	local farTimeX = f32(f32(f32(x + f32(signX * halfx)) - startx) * scaleX)
	local farTimeY = f32(f32(f32(y + f32(signY * halfy)) - starty) * scaleY)

	if nearTimeX > farTimeY or nearTimeY > farTimeX then
		return nil
	end

	local nearTime = Num.max(nearTimeX, nearTimeY)
	local farTime = Num.min(farTimeX, farTimeY)

	if nearTime >= 1 or farTime <= 0 then
		return nil
	end

	local htime = Mathf.clamp(nearTime)
	local hdeltax = f32(htime * deltax)
	local hdeltay = f32(htime * deltay)
	hit.x = f32(startx + hdeltax)
	hit.y = f32(starty + hdeltay)

	return hit
end

-- The correction that moves rectangle a out of b along the axis of least penetration. x is unused, as in Java. The
-- result is a temporary Vec2 Geometry shares.
function Geometry.overlap(a: any, b: any, _x: boolean): any
	local penetration = 0

	local ax, bx = f32(a.x + f32(a.width / 2)), f32(b.x + f32(b.width / 2))
	local ay, by = f32(a.y + f32(a.height / 2)), f32(b.y + f32(b.height / 2))

	-- Vector from A to B
	local nx = f32(ax - bx)
	local ny = f32(ay - by)

	-- Calculate half extends along x axis
	local aex = f32(a.width / 2)
	local bex = f32(b.width / 2)

	-- Overlap on x axis
	local xoverlap = f32(f32(aex + bex) - abs(nx))

	if abs(xoverlap) > 0 then
		-- Calculate half extends along y axis
		local aey = f32(a.height / 2)
		local bey = f32(b.height / 2)

		-- Overlap on x axis
		local yoverlap = f32(f32(aey + bey) - abs(ny))

		if abs(yoverlap) > 0 then
			-- Find out which axis is the axis of least penetration
			if abs(xoverlap) < abs(yoverlap) then
				-- Point towards B knowing that n points from A to B
				tmp1.x = if nx < 0 then 1 else -1
				tmp1.y = 0
				penetration = xoverlap
			else
				-- Point towards B knowing that n points from A to B
				tmp1.x = 0
				tmp1.y = if ny < 0 then 1 else -1
				penetration = yoverlap
			end
		end
	end

	local m = Num.max(penetration, 0)

	-- Apply correctional impulse
	local cx = f32(m * tmp1.x)
	local cy = f32(m * tmp1.y)

	tmp1.x = -cx
	tmp1.y = -cy

	return tmp1
end

-- Sets barycentricOut to the barycentric coordinates of p in the triangle a, b, c, and returns it.
function Geometry.toBarycoord(p: any, a: any, b: any, c: any, barycentricOut: any): any
	local v0 = tmp1:set(b):sub(a)
	local v1 = tmp2:set(c):sub(a)
	local v2 = tmp3:set(p):sub(a)
	local d00 = v0:dot(v0)
	local d01 = v0:dot(v1)
	local d11 = v1:dot(v1)
	local d20 = v2:dot(v0)
	local d21 = v2:dot(v1)
	local denom = f32(f32(d00 * d11) - f32(d01 * d01))
	barycentricOut.x = f32(f32(f32(d11 * d20) - f32(d01 * d21)) / denom)
	barycentricOut.y = f32(f32(f32(d00 * d21) - f32(d01 * d20)) / denom)
	return barycentricOut
end

-- Whether the barycentric coordinates are inside their triangle.
function Geometry.barycoordInsideTriangle(barycentric: any): boolean
	return barycentric.x >= 0 and barycentric.y >= 0 and f32(barycentric.x + barycentric.y) <= 1
end

-- fromBarycoord(barycentric, a, b, c, interpolatedOut): sets interpolatedOut to the point the barycentric
-- coordinates give in the triangle a, b, c, and returns it. fromBarycoord(barycentric, a, b, c): the value they
-- interpolate between three floats.
function Geometry.fromBarycoord(barycentric: any, a: any, b: any, c: any, interpolatedOut: any?): any
	local bx, by = barycentric.x, barycentric.y
	local u = f32(f32(1 - bx) - by)
	if type(a) == "number" then
		return f32(f32(f32(u * a) + f32(bx * b)) + f32(by * c))
	end
	local out = interpolatedOut :: any
	out.x = f32(f32(f32(u * a.x) + f32(bx * b.x)) + f32(by * c.x))
	-- out may be the coordinates themselves: Java reads them again.
	bx, by = barycentric.x, barycentric.y
	out.y = f32(f32(f32(u * a.y) + f32(bx * b.y)) + f32(by * c.y))
	return out
end

-- The lowest positive root of the quadratic a * x^2 + b * x + c, or NaN if it has none.
function Geometry.lowestPositiveRoot(a: number, b: number, c: number): number
	local det = f32(f32(b * b) - f32(f32(4 * a) * c))
	if det < 0 then
		return NAN
	end

	local sqrtD = f32(sqrt(det))
	local invA = f32(1 / f32(2 * a))
	local r1 = f32(f32(-b - sqrtD) * invA)
	local r2 = f32(f32(-b + sqrtD) * invA)

	if r1 > r2 then
		r1, r2 = r2, r1
	end

	if r1 > 0 then
		return r1
	end
	if r2 > 0 then
		return r2
	end
	return NAN
end

-- Whether the three points are on one line, within Mathf.FLOAT_ROUNDING_ERROR.
function Geometry.colinear(x1: number, y1: number, x2: number, y2: number, x3: number, y3: number): boolean
	local dx21, dy21 = f32(x2 - x1), f32(y2 - y1)
	local dx32, dy32 = f32(x3 - x2), f32(y3 - y2)
	local det = f32(f32(dx32 * dy21) - f32(dx21 * dy32))
	return abs(det) < FLOAT_ROUNDING_ERROR
end

-- Sets centroid to the triangle's centroid and returns it.
function Geometry.triangleCentroid(
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	centroid: any
): any
	centroid.x = f32(f32(f32(x1 + x2) + x3) / 3)
	centroid.y = f32(f32(f32(y1 + y2) + y3) / 3)
	return centroid
end

-- Sets circumcenter to the center of the circle through the triangle's points and returns it. Errors if they are
-- colinear.
function Geometry.triangleCircumcenter(
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	circumcenter: any
): any
	local dx21, dy21 = f32(x2 - x1), f32(y2 - y1)
	local dx32, dy32 = f32(x3 - x2), f32(y3 - y2)
	local dx13, dy13 = f32(x1 - x3), f32(y1 - y3)
	local det = f32(f32(dx32 * dy21) - f32(dx21 * dy32))
	if abs(det) < FLOAT_ROUNDING_ERROR then
		error("Triangle points must not be colinear.", 2)
	end
	det = f32(det * 2)
	local sqr1 = f32(f32(x1 * x1) + f32(y1 * y1))
	local sqr2 = f32(f32(x2 * x2) + f32(y2 * y2))
	local sqr3 = f32(f32(x3 * x3) + f32(y3 * y3))
	circumcenter:set(
		f32(f32(f32(f32(sqr1 * dy32) + f32(sqr2 * dy13)) + f32(sqr3 * dy21)) / det),
		f32(-f32(f32(f32(sqr1 * dx32) + f32(sqr2 * dx13)) + f32(sqr3 * dx21)) / det)
	)
	return circumcenter
end

-- The radius of the circle through the triangle's points.
function Geometry.triangleCircumradius(x1: number, y1: number, x2: number, y2: number, x3: number, y3: number): number
	local m1, m2, mx1, mx2, my1, my2, x, y
	if abs(f32(y2 - y1)) < FLOAT_ROUNDING_ERROR then
		m2 = f32(-f32(x3 - x2) / f32(y3 - y2))
		mx2 = f32(f32(x2 + x3) / 2)
		my2 = f32(f32(y2 + y3) / 2)
		x = f32(f32(x2 + x1) / 2)
		y = f32(f32(m2 * f32(x - mx2)) + my2)
	elseif abs(f32(y3 - y2)) < FLOAT_ROUNDING_ERROR then
		m1 = f32(-f32(x2 - x1) / f32(y2 - y1))
		mx1 = f32(f32(x1 + x2) / 2)
		my1 = f32(f32(y1 + y2) / 2)
		x = f32(f32(x3 + x2) / 2)
		y = f32(f32(m1 * f32(x - mx1)) + my1)
	else
		m1 = f32(-f32(x2 - x1) / f32(y2 - y1))
		m2 = f32(-f32(x3 - x2) / f32(y3 - y2))
		mx1 = f32(f32(x1 + x2) / 2)
		mx2 = f32(f32(x2 + x3) / 2)
		my1 = f32(f32(y1 + y2) / 2)
		my2 = f32(f32(y2 + y3) / 2)
		x = f32(f32(f32(f32(f32(m1 * mx1) - f32(m2 * mx2)) + my2) - my1) / f32(m1 - m2))
		y = f32(f32(m1 * f32(x - mx1)) + my1)
	end
	local dx, dy = f32(x1 - x), f32(y1 - y)
	return f32(sqrt(f32(f32(dx * dx) + f32(dy * dy))))
end

-- The ratio of the shortest of the points' distances from the origin to the circumradius: 1 for an equilateral
-- triangle around the origin.
function Geometry.triangleQuality(x1: number, y1: number, x2: number, y2: number, x3: number, y3: number): number
	local length1 = f32(sqrt(f32(f32(x1 * x1) + f32(y1 * y1))))
	local length2 = f32(sqrt(f32(f32(x2 * x2) + f32(y2 * y2))))
	local length3 = f32(sqrt(f32(f32(x3 * x3) + f32(y3 * y3))))
	local shortest = Num.min(length1, Num.min(length2, length3))
	return f32(shortest / Geometry.triangleCircumradius(x1, y1, x2, y2, x3, y3))
end

function Geometry.triangleArea(x1: number, y1: number, x2: number, y2: number, x3: number, y3: number): number
	return f32(abs(f32(f32(f32(x1 - x3) * f32(y2 - y1)) - f32(f32(x1 - x2) * f32(y3 - y1)))) * 0.5)
end

-- Sets centroid to the quadrilateral's centroid and returns it.
function Geometry.quadrilateralCentroid(
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	x4: number,
	y4: number,
	centroid: any
): any
	local avgX1 = f32(f32(f32(x1 + x2) + x3) / 3)
	local avgY1 = f32(f32(f32(y1 + y2) + y3) / 3)
	local avgX2 = f32(f32(f32(x1 + x4) + x3) / 3)
	local avgY2 = f32(f32(f32(y1 + y4) + y3) / 3)
	centroid.x = f32(avgX1 - f32(f32(avgX1 - avgX2) / 2))
	centroid.y = f32(avgY1 - f32(f32(avgY1 - avgY2) / 2))
	return centroid
end

-- Sets centroid to the centroid of the polygon in count floats of polygon from offset, and returns it: (0, 0) for a
-- polygon of no area. Errors for fewer than three points.
function Geometry.polygonCentroid(polygon: { number }, offset: number, count: number, centroid: any): any
	if count < 6 then
		error("A polygon must have 3 or more coordinate pairs.", 2)
	end
	local x, y = 0, 0

	local signedArea = 0
	local i = offset
	local n = int32(offset + count - 2)
	while i < n do
		local x0 = polygon[i + 1] :: number
		local y0 = polygon[i + 2] :: number
		local x1 = polygon[i + 3] :: number
		local y1 = polygon[i + 4] :: number
		local a = f32(f32(x0 * y1) - f32(x1 * y0))
		signedArea = f32(signedArea + a)
		x = f32(x + f32(f32(x0 + x1) * a))
		y = f32(y + f32(f32(y0 + y1) * a))
		i += 2
	end

	local x0 = polygon[i + 1] :: number
	local y0 = polygon[i + 2] :: number
	local x1 = polygon[offset + 1] :: number
	local y1 = polygon[offset + 2] :: number
	local a = f32(f32(x0 * y1) - f32(x1 * y0))
	signedArea = f32(signedArea + a)
	x = f32(x + f32(f32(x0 + x1) * a))
	y = f32(y + f32(f32(y0 + y1) * a))

	if signedArea == 0 then
		centroid.x = 0
		centroid.y = 0
	else
		signedArea = f32(signedArea * 0.5)
		centroid.x = f32(x / f32(6 * signedArea))
		centroid.y = f32(y / f32(6 * signedArea))
	end
	return centroid
end

-- The signed area of the polygon in count floats of polygon from offset: positive counterclockwise.
function Geometry.polygonArea(polygon: { number }, offset: number, count: number): number
	local area = 0
	local n = int32(offset + count)
	for i = offset, n - 1, 2 do
		local y1 = i + 1
		local x2 = imod(i + 2, n)
		if x2 < offset then
			x2 += offset
		end
		local y2 = imod(i + 3, n)
		if y2 < offset then
			y2 += offset
		end
		area = f32(area + f32((polygon[i + 1] :: number) * (polygon[y2 + 1] :: number)))
		area = f32(area - f32((polygon[x2 + 1] :: number) * (polygon[y1 + 1] :: number)))
	end
	area = f32(area * 0.5)
	return area
end

-- ensureCCW(polygon, offset?, count?): reverses the order of the points in count floats of polygon from offset (by
-- default all of them) if they run clockwise.
function Geometry.ensureCCW(polygon: { number }, offset: number?, count: number?)
	local first = offset or 0
	local n = count or #polygon
	if not Geometry.isClockwise(polygon, first, n) then
		return
	end
	local lastX = int32(first + n - 2)
	for i = first, int32(first + idiv(n, 2)) - 1, 2 do
		local other = lastX - i
		local x = polygon[i + 1]
		local y = polygon[i + 2]
		polygon[i + 1] = polygon[other + 1]
		polygon[i + 2] = polygon[other + 2]
		polygon[other + 1] = x
		polygon[other + 2] = y
	end
end

-- Whether the points in count floats of polygon from offset run clockwise.
function Geometry.isClockwise(polygon: { number }, offset: number, count: number): boolean
	if count <= 2 then
		return false
	end
	local area = 0
	local p1x: number, p1y: number, p2x: number, p2y: number
	for i = offset, int32(offset + count - 3) - 1, 2 do
		p1x = polygon[i + 1] :: number
		p1y = polygon[i + 2] :: number
		p2x = polygon[i + 3] :: number
		p2y = polygon[i + 4] :: number
		area = f32(area + f32(f32(p1x * p2y) - f32(p2x * p1y)))
	end
	p1x = polygon[offset + count - 1] :: number
	p1y = polygon[offset + count] :: number
	p2x = polygon[offset + 1] :: number
	p2y = polygon[offset + 2] :: number
	return f32(f32(area + f32(p1x * p2y)) - f32(p2x * p1y)) < 0
end

return Geometry
