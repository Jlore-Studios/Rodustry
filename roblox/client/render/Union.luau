--!strict
-- Rodustry: original file (GPL-3.0).
-- Shapes that lie over each other as one: pieces of them that don't overlap, each in the color of the shape that was
-- drawn last there, and the border around them all. It is what upstream's shield.frag makes of the shields, which are
-- drawn into one buffer: a border where the buffer has nothing and something is next to it, and one even fill.
--
--   local union = Union.new()
--   union:add(x1, y1, x2, y2, x3, y3, x4, y4, color, alpha)     a convex quad, its corners in order around it
--   union:pieces(function(x1, y1, x2, y2, x3, y3, x4, y4, color, alpha) end)
--   union:border(thickness, function(x1, y1, x2, y2, x3, y3, x4, y4, color) end)
--   union:clear()
local Union = {}
Union.__index = Union

-- A convex polygon, counterclockwise: x and y of each corner in turn.
type Polygon = { number }

type Shape = {
	corners: Polygon,
	left: number,
	bottom: number,
	right: number,
	top: number,
	color: number,
	alpha: number,
	-- Its place in the order they were drawn in.
	at: number,
}

export type Union = typeof(setmetatable({} :: { shapes: { Shape }, sorted: { Shape } }, Union))

type Show = (
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	x4: number,
	y4: number,
	color: number,
	alpha: number
) -> ()

-- An area below this, in square units, is nothing.
local TINY = 1e-3
-- How far outside a side to look for another shape, and the shortest piece of a border that is one: beside a corner, a
-- neighbor that shares it starts a little later.
local BESIDE, SHORTEST = 0.05, 0.2
-- shield.frag gives a border only to what is all but solid.
local SOLID = 0.9

function Union.new(): Union
	return setmetatable({ shapes = {}, sorted = {} }, Union)
end

function Union.clear(self: Union)
	table.clear(self.shapes)
	table.clear(self.sorted)
end

local function areaOf(corners: Polygon): number
	local area, count = 0, #corners
	local x, y = corners[count - 1], corners[count]
	for n = 1, count, 2 do
		local nextX, nextY = corners[n], corners[n + 1]
		area += x * nextY - nextX * y
		x, y = nextX, nextY
	end
	return area / 2
end

function Union.add(
	self: Union,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	x4: number,
	y4: number,
	color: number,
	alpha: number
)
	local corners = { x1, y1, x2, y2, x3, y3, x4, y4 }
	local area = areaOf(corners)
	if math.abs(area) < TINY then
		return
	elseif area < 0 then
		corners = { x4, y4, x3, y3, x2, y2, x1, y1 }
	end
	table.insert(self.shapes, {
		corners = corners,
		left = math.min(x1, x2, x3, x4),
		bottom = math.min(y1, y2, y3, y4),
		right = math.max(x1, x2, x3, x4),
		top = math.max(y1, y2, y3, y4),
		color = color,
		alpha = alpha,
		at = #self.shapes + 1,
	})
end

-- Those whose boxes touch a box, by the order they were drawn in.
local function near(self: Union, left: number, bottom: number, right: number, top: number): { Shape }
	local sorted = self.sorted
	if #sorted ~= #self.shapes then
		sorted = table.clone(self.shapes)
		table.sort(sorted, function(a: Shape, b: Shape): boolean
			return if a.left ~= b.left then a.left < b.left else a.at < b.at
		end)
		self.sorted = sorted
	end
	local out = {}
	for _, shape in sorted do
		if shape.left > right then
			break
		elseif shape.right >= left and shape.bottom <= top and shape.top >= bottom then
			table.insert(out, shape)
		end
	end
	table.sort(out, function(a: Shape, b: Shape): boolean
		return a.at < b.at
	end)
	return out
end

-- What of a polygon is on one side of the line through a and b: on its left if side is 1, on its right if it is -1.
local function half(corners: Polygon, ax: number, ay: number, bx: number, by: number, side: number): Polygon
	local out: Polygon, count = {}, #corners
	local x, y = corners[count - 1], corners[count]
	local from = ((bx - ax) * (y - ay) - (by - ay) * (x - ax)) * side
	for n = 1, count, 2 do
		local nextX, nextY = corners[n], corners[n + 1]
		local to = ((bx - ax) * (nextY - ay) - (by - ay) * (nextX - ax)) * side
		if (from > 0 and to < 0) or (from < 0 and to > 0) then
			local t = from / (from - to)
			table.insert(out, x + (nextX - x) * t)
			table.insert(out, y + (nextY - y) * t)
		end
		if to >= 0 then
			table.insert(out, nextX)
			table.insert(out, nextY)
		end
		x, y, from = nextX, nextY, to
	end
	return out
end

local function solid(corners: Polygon): boolean
	return #corners >= 6 and areaOf(corners) >= TINY
end

-- What of the polygons isn't in a shape.
local function without(polygons: { Polygon }, shape: Shape): { Polygon }
	local out, cut = {}, shape.corners
	for _, polygon in polygons do
		local inside, parts = polygon, {}
		local ax, ay = cut[#cut - 1], cut[#cut]
		for n = 1, #cut, 2 do
			local bx, by = cut[n], cut[n + 1]
			if ax ~= bx or ay ~= by then
				local outer = half(inside, ax, ay, bx, by, -1)
				if solid(outer) then
					table.insert(parts, outer)
				end
				inside = half(inside, ax, ay, bx, by, 1)
				if not solid(inside) then
					break
				end
			end
			ax, ay = bx, by
		end
		if solid(inside) then
			table.move(parts, 1, #parts, #out + 1, out)
		else
			-- It isn't in the shape at all, so it stays whole.
			table.insert(out, polygon)
		end
	end
	return out
end

-- Gives every piece as a quad. A triangle's last two corners are the same.
function Union.pieces(self: Union, show: Show)
	for _, shape in self.shapes do
		local polygons = { shape.corners }
		for _, other in near(self, shape.left, shape.bottom, shape.right, shape.top) do
			if other.at > shape.at then
				polygons = without(polygons, other)
			end
		end
		for _, p in polygons do
			for n = 3, #p - 3, 4 do
				local last = math.min(n + 4, #p - 1)
				show(p[1], p[2], p[n], p[n + 1], p[n + 2], p[n + 3], p[last], p[last + 1], shape.color, shape.alpha)
			end
		end
	end
end

-- Where a line from a by d goes into a shape and where it leaves it, in parts of d. Nothing if it doesn't.
local function through(shape: Shape, ax: number, ay: number, dx: number, dy: number): (number, number)
	local first, last, corners = 0, 1, shape.corners
	local x, y = corners[#corners - 1], corners[#corners]
	for n = 1, #corners, 2 do
		local nextX, nextY = corners[n], corners[n + 1]
		local sideX, sideY = nextX - x, nextY - y
		-- How far a is on the inner side, and how that changes along d.
		local far, by = sideX * (ay - y) - sideY * (ax - x), sideX * dy - sideY * dx
		if by == 0 then
			if far < 0 then
				return 0, 0
			end
		elseif by > 0 then
			first = math.max(first, -far / by)
		else
			last = math.min(last, -far / by)
		end
		x, y = nextX, nextY
	end
	return first, math.max(first, last)
end

-- Gives the border around all of them, thickness wide and outside them, as rectangles.
function Union.border(self: Union, thickness: number, show: Show)
	for _, shape in self.shapes do
		if shape.alpha < SOLID then
			continue
		end
		local corners = shape.corners
		local reach = BESIDE * 2
		local others = near(self, shape.left - reach, shape.bottom - reach, shape.right + reach, shape.top + reach)
		local ax, ay = corners[#corners - 1], corners[#corners]
		for n = 1, #corners, 2 do
			local bx, by = corners[n], corners[n + 1]
			local dx, dy = bx - ax, by - ay
			local length = math.sqrt(dx * dx + dy * dy)
			if length >= SHORTEST then
				local outX, outY = dy / length, -dx / length
				local covered = {}
				local function cover(other: Shape, far: number)
					local first, last = through(other, ax + outX * far, ay + outY * far, dx, dy)
					if last > first then
						table.insert(covered, { first, last })
					end
				end
				for _, other in others do
					if other ~= shape then
						cover(other, BESIDE)
						if other.at > shape.at then
							-- Where both have a side in the same place, the later one's is the border.
							cover(other, -BESIDE)
						end
					end
				end
				table.sort(covered, function(a: { number }, b: { number }): boolean
					return a[1] < b[1]
				end)
				table.insert(covered, { 1, 1 })
				local from = 0
				for _, part in covered do
					if (part[1] - from) * length >= SHORTEST then
						local x1, y1 = ax + dx * from, ay + dy * from
						local x2, y2 = ax + dx * part[1], ay + dy * part[1]
						local wideX, wideY = outX * thickness, outY * thickness
						show(x1, y1, x1 + wideX, y1 + wideY, x2 + wideX, y2 + wideY, x2, y2, shape.color, 1)
					end
					from = math.max(from, part[2])
				end
			end
			ax, ay = bx, by
		end
	end
end

return Union
