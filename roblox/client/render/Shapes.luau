--!strict
-- Rodustry: original file (GPL-3.0).
-- A draw list's quads as shapes flat parts can take: a rectangle when the corners make one (a line does), and right
-- triangles, each one wedge, when they don't.
local Shapes = {}

-- A rectangle's center, width, height and rotation in degrees, and whether it is mirrored.
export type Rect = { x: number, y: number, width: number, height: number, rotation: number, flipped: boolean }

-- A right triangle: half of a rectangle that is centered at x, y and turned by rotation, the half below the diagonal,
-- with the right angle at its right end. Flipped, it is the half above, with the right angle at the top right.
export type RightTriangle = { x: number, y: number, width: number, height: number, rotation: number, flipped: boolean }

-- Lengths below this, in world units, are nothing.
local TINY = 1e-4
-- How far corners may be off a rectangle's, relative to its size.
local SLACK = 1e-3
-- How much longer one of a strip's parallel sides may be than the other, in the list's units.
local STRIP = 1.5

-- The rectangle whose corners, in order around it, are the four points, as Rect has it: x (nil if there is none), y, width,
-- height, rotation and flipped. The width runs from the first to the last, the height from the first to the second: the
-- order of a sprite's corners (bottom left, top left, top right, bottom right).
function Shapes.box(
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	x4: number,
	y4: number
): (number?, number, number, number, number, boolean)
	local wx, wy, hx, hy = x4 - x1, y4 - y1, x2 - x1, y2 - y1
	local width, height = math.sqrt(wx * wx + wy * wy), math.sqrt(hx * hx + hy * hy)
	if width < TINY or height < TINY then
		return nil, 0, 0, 0, 0, false
	end
	local slack = SLACK * (if width > height then width else height)
	if
		math.abs(x1 + x3 - x2 - x4) > slack
		or math.abs(y1 + y3 - y2 - y4) > slack
		or math.abs(wx * hx + wy * hy) > SLACK * width * height
	then
		return nil, 0, 0, 0, 0, false
	end
	local rotation = if wy == 0 and wx > 0 then 0 else math.deg(math.atan2(wy, wx))
	return (x1 + x3) / 2, (y1 + y3) / 2, width, height, rotation, wx * hy - wy * hx < 0
end

-- The same as a table, or nil.
function Shapes.rect(
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	x4: number,
	y4: number
): Rect?
	local x, y, width, height, rotation, flipped = Shapes.box(x1, y1, x2, y2, x3, y3, x4, y4)
	return if x == nil
		then nil
		else { x = x, y = y, width = width, height = height, rotation = rotation, flipped = flipped }
end

-- The rectangle nearest to a quad whose corners, in order as rect has them, are each a little off one's: a tree's sway.
-- Nil where one is off by more than a quarter of the shorter side, which is another shape.
function Shapes.near(
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	x4: number,
	y4: number
): Rect?
	-- The middles of opposite sides are this far apart.
	local wx, wy, hx, hy =
		(x4 + x3 - x1 - x2) / 2, (y4 + y3 - y1 - y2) / 2, (x2 + x3 - x1 - x4) / 2, (y2 + y3 - y1 - y4) / 2
	local width, height = math.sqrt(wx * wx + wy * wy), math.sqrt(hx * hx + hy * hy)
	if width < TINY or height < TINY then
		return nil
	end
	local x, y = (x1 + x2 + x3 + x4) / 4, (y1 + y2 + y3 + y4) / 4
	local up = if wx * hy - wy * hx < 0 then -1 else 1
	-- Between where the width points and where the height has it.
	local angle = math.atan2(wy + -hx * up, wx + hy * up)
	local cos, sin = math.cos(angle), math.sin(angle)
	local most = math.min(width, height) / 4
	local function off(cornerX: number, cornerY: number, across: number, along: number): boolean
		local dx, dy = across * width / 2, along * up * height / 2
		return math.abs(x + dx * cos - dy * sin - cornerX) > most or math.abs(y + dx * sin + dy * cos - cornerY) > most
	end
	if off(x1, y1, -1, -1) or off(x2, y2, -1, 1) or off(x3, y3, 1, 1) or off(x4, y4, 1, -1) then
		return nil
	end
	return { x = x, y = y, width = width, height = height, rotation = math.deg(angle), flipped = up < 0 }
end

local function stripOf(
	-- One of the parallel sides, and the other in the same direction.
	ax: number,
	ay: number,
	bx: number,
	by: number,
	cx: number,
	cy: number,
	dx: number,
	dy: number,
	upright: boolean
): Rect?
	local ux, uy, vx, vy = bx - ax, by - ay, dx - cx, dy - cy
	local first, second = math.sqrt(ux * ux + uy * uy), math.sqrt(vx * vx + vy * vy)
	local long = math.max(first, second)
	if math.min(first, second) < TINY or math.abs(first - second) > STRIP or ux * vx + uy * vy <= 0 then
		return nil
	end
	-- From the middle of one to the middle of the other, which is square to both.
	local mx, my = (cx + dx - ax - bx) / 2, (cy + dy - ay - by) / 2
	local across = math.sqrt(mx * mx + my * my)
	if
		across < TINY
		or math.abs(ux * vy - uy * vx) > 0.02 * first * second
		or math.abs(ux * mx + uy * my) > 0.02 * first * across
	then
		return nil
	end
	local x, y = (ax + bx + cx + dx) / 4, (ay + by + cy + dy) / 4
	return if upright
		then { x = x, y = y, width = across, height = long, rotation = math.deg(math.atan2(my, mx)), flipped = false }
		else {
			x = x,
			y = y,
			width = long,
			height = across,
			rotation = math.deg(math.atan2(uy, ux)),
			flipped = false,
		}
end

-- The rectangle to show for a segment of a ring: a quad with two parallel sides, one a little longer, and two equal
-- ones. It is as long as the longer side, so that the ring has no gaps, and its segments overlap inside. Nil for any
-- other quad. And how far two of them cover each other at a corner, in the line's widths: 1 in a square, 0.58 with six sides, 0.41 with eight.
function Shapes.strip(
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	x4: number,
	y4: number
): (Rect?, number)
	local rect = stripOf(x1, y1, x2, y2, x4, y4, x3, y3, true)
	if rect ~= nil then
		-- Its sides are the first to the second corner and the fourth to the third.
		local apart = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) - math.sqrt((x3 - x4) ^ 2 + (y3 - y4) ^ 2)
		return rect, math.abs(apart) / 2 / rect.width
	end
	rect = stripOf(x1, y1, x4, y4, x2, y2, x3, y3, false)
	if rect ~= nil then
		local apart = math.sqrt((x4 - x1) ^ 2 + (y4 - y1) ^ 2) - math.sqrt((x3 - x2) ^ 2 + (y3 - y2) ^ 2)
		return rect, math.abs(apart) / 2 / rect.height
	end
	return nil, 0
end

-- A segment of a line whose ends are cut askew where it bends: a quad with two parallel sides, far longer than it is
-- thick. The rectangle between them, and into `ends` the triangles that are left at either end. As triangles alone, each
-- as long as the line, it would show a seam along it. Nil for any other quad.
local function barOf(
	ends: { { number } },
	ax: number,
	ay: number,
	bx: number,
	by: number,
	cx: number,
	cy: number,
	dx: number,
	dy: number
): Rect?
	-- Along a to b, and c to d.
	local ux, uy = bx - ax, by - ay
	local long = math.sqrt(ux * ux + uy * uy)
	if long < TINY then
		return nil
	end
	ux, uy = ux / long, uy / long
	local cAlong, dAlong = (cx - ax) * ux + (cy - ay) * uy, (dx - ax) * ux + (dy - ay) * uy
	local thick, thick2 = (cy - ay) * ux - (cx - ax) * uy, (dy - ay) * ux - (dx - ax) * uy
	local from, to = math.max(0, cAlong), math.min(long, dAlong)
	if
		math.abs(thick) < TINY
		or math.abs(thick - thick2) > 0.02 * math.abs(thick)
		or to - from < 4 * math.abs(thick)
	then
		return nil
	end
	local nx, ny = -uy * thick, ux * thick
	-- The longer side's end, and the corners of the rectangle's end.
	local function add(at: number, x: number, y: number)
		local x1, y1 = ax + ux * at, ay + uy * at
		local offX, offY = x - x1, y - y1
		local low, high = offX * offX + offY * offY, (offX - nx) ^ 2 + (offY - ny) ^ 2
		if low > TINY * TINY and high > TINY * TINY then
			table.insert(ends, { x, y, x1, y1, x1 + nx, y1 + ny })
		end
	end
	if cAlong > 0 then
		add(from, ax, ay)
	else
		add(from, cx, cy)
	end
	if dAlong < long then
		add(to, bx, by)
	else
		add(to, dx, dy)
	end
	local middle = (from + to) / 2
	return {
		x = ax + ux * middle + nx / 2,
		y = ay + uy * middle + ny / 2,
		width = to - from,
		height = math.abs(thick),
		rotation = math.deg(math.atan2(uy, ux)),
		flipped = false,
	}
end

function Shapes.bar(
	ends: { { number } },
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	x4: number,
	y4: number
): Rect?
	return barOf(ends, x1, y1, x2, y2, x4, y4, x3, y3) or barOf(ends, x1, y1, x4, y4, x2, y2, x3, y3)
end

local function rightTriangle(
	out: { RightTriangle },
	-- The base's far end, the right angle, and the top.
	ax: number,
	ay: number,
	rx: number,
	ry: number,
	tx: number,
	ty: number
)
	local bx, by, ux, uy = rx - ax, ry - ay, tx - rx, ty - ry
	local width, height = math.sqrt(bx * bx + by * by), math.sqrt(ux * ux + uy * uy)
	if width < TINY or height < TINY then
		return
	end
	table.insert(out, {
		x = (ax + tx) / 2,
		y = (ay + ty) / 2,
		width = width,
		height = height,
		rotation = math.deg(math.atan2(by, bx)),
		-- The top is on the base's right hand, so the right angle is at the top.
		flipped = bx * uy - by * ux < 0,
	})
end

-- Adds a triangle's one or two right triangles to out, and to joins the side that two have in common: x, y and x, y.
function Shapes.triangle(
	out: { RightTriangle },
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	joins: { { number } }?
)
	-- The longest side is the base: the altitude onto it falls inside.
	local d12 = (x2 - x1) ^ 2 + (y2 - y1) ^ 2
	local d23 = (x3 - x2) ^ 2 + (y3 - y2) ^ 2
	local d31 = (x1 - x3) ^ 2 + (y1 - y3) ^ 2
	if d23 >= d12 and d23 >= d31 then
		x1, y1, x2, y2, x3, y3 = x2, y2, x3, y3, x1, y1
	elseif d31 >= d12 and d31 >= d23 then
		x1, y1, x2, y2, x3, y3 = x3, y3, x1, y1, x2, y2
	end
	local bx, by = x2 - x1, y2 - y1
	local long = bx * bx + by * by
	if long < TINY * TINY then
		return
	end
	local t = ((x3 - x1) * bx + (y3 - y1) * by) / long
	local fx, fy = x1 + bx * t, y1 + by * t
	local before = #out
	rightTriangle(out, x1, y1, fx, fy, x3, y3)
	rightTriangle(out, x2, y2, fx, fy, x3, y3)
	if joins ~= nil and #out == before + 2 then
		table.insert(joins, { fx, fy, x3, y3 })
	end
end

-- How thick a convex shape is, of points as x, y after x, y: its area over the length between the two corners farthest apart.
function Shapes.thickness(points: { number }): number
	local twice, long = 0, 0
	for i = 1, #points, 2 do
		local n = if i + 2 > #points then 1 else i + 2
		twice += points[i] * points[n + 1] - points[n] * points[i + 1]
		for k = 1, i - 2, 2 do
			long = math.max(long, (points[k] - points[i]) ^ 2 + (points[k + 1] - points[i + 1]) ^ 2)
		end
	end
	return if long == 0 then 0 else math.abs(twice) / 2 / math.sqrt(long)
end

-- What of a convex shape, of points as x, y after x, y, is within a box: left, bottom, right, top. Nothing of it is no
-- points.
function Shapes.within(points: { number }, box: { number }): { number }
	for side = 1, 4 do
		local axis = (side - 1) % 2
		local edge, sign = box[side], if side <= 2 then 1 else -1
		local out = {}
		for i = 1, #points, 2 do
			local n = if i + 2 > #points then 1 else i + 2
			local here, there = (points[i + axis] - edge) * sign, (points[n + axis] - edge) * sign
			if here >= 0 then
				table.insert(out, points[i])
				table.insert(out, points[i + 1])
			end
			if (here > 0 and there < 0) or (here < 0 and there > 0) then
				local t = here / (here - there)
				table.insert(out, points[i] + (points[n] - points[i]) * t)
				table.insert(out, points[i + 1] + (points[n + 1] - points[i + 1]) * t)
			end
		end
		points = out
	end
	return points
end

-- A quad that isn't a rectangle, as right triangles.
function Shapes.quad(
	out: { RightTriangle },
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	x4: number,
	y4: number
)
	-- Corners that meet make a triangle.
	Shapes.triangle(out, x1, y1, x2, y2, x3, y3)
	Shapes.triangle(out, x1, y1, x3, y3, x4, y4)
end

return Shapes
