--!strict
-- Rodustry: original file (GPL-3.0).
-- What upstream's shield.frag shows of a buffer: all the shapes in it as one, however they overlap. A place has the color
-- of the last shape over it, once, and a line goes around them all, on the outside, in the color of the shape it is
-- beside.
--
--   shields:clear()
--   shields:add(x1, y1, ..., x4, y4, color)      a quad of the buffer's: convex, its corners in order around it
--   shields:fill(function(points, color) end)         convex pieces, their corners as x, y, x, y, ...
--   shields:draw(width, function(x, y, length, rotation, color) end)
--
-- A polygon comes as Fill.poly draws it: a quad for every two sides, all from its middle. Once the last of them is there they are one shape
-- again, as it is convex. Three quads for each hexagon would be nine times as many pairs, and have sides of their own between them.
--
-- A shape is filled but for what later ones cover, which leaves up to as many pieces of it as that has sides. The points are the
-- pieces' own only until the function returns. An edge's side is a line just outside its shape, less what other shapes cover.
local Shields = {}
Shields.__index = Shields

type Shape = {
	-- The corners, counterclockwise: x, y, x, y, ...
	at: { number },
	color: number,
	left: number,
	bottom: number,
	right: number,
	top: number,
}

export type Shields = typeof(setmetatable(
	{} :: {
		shapes: { Shape },
		starts: { number },
		ends: { number },
		-- The quads of a polygon that may be on its way: their middle, their color, how many shapes there were before them and the corners around it.
		middleX: number,
		middleY: number,
		color: number,
		before: number,
		around: { number },
	},
	Shields
))

-- Areas and lengths below this are nothing.
local TINY = 1e-4
-- A piece of a shape as small as this isn't filled.
local CRUMB = 0.01
-- How far apart the last corner of a polygon may be from its first.
local CLOSED = 0.01

function Shields.new(): Shields
	return setmetatable({
		shapes = {},
		starts = {},
		ends = {},
		middleX = 0,
		middleY = 0,
		color = 0,
		before = 0,
		around = {},
	}, Shields)
end

function Shields.clear(self: Shields)
	table.clear(self.shapes)
	table.clear(self.around)
end

local function put(self: Shields, at: { number }, color: number)
	local left, right, bottom, top = at[1], at[1], at[2], at[2]
	for i = 3, #at, 2 do
		left, right = math.min(left, at[i]), math.max(right, at[i])
		bottom, top = math.min(bottom, at[i + 1]), math.max(top, at[i + 1])
	end
	table.insert(self.shapes, { at = at, color = color, left = left, bottom = bottom, right = right, top = top })
end

-- Whether a shape turns one way at each corner, and which: 1 for counterclockwise, -1, or 0 if it doesn't.
local function turning(at: { number }): number
	local n, way = #at, 0
	local ax, ay, bx, by = at[n - 3], at[n - 2], at[n - 1], at[n]
	for i = 1, n, 2 do
		local x, y = at[i], at[i + 1]
		local cross = (bx - ax) * (y - by) - (by - ay) * (x - bx)
		if cross * way < 0 then
			return 0
		elseif cross ~= 0 then
			way = math.sign(cross)
		end
		ax, ay, bx, by = bx, by, x, y
	end
	return way
end

-- A quad of a polygon goes on from the last one around the same middle. As the last corner is the first again, all of them are one shape.
local function join(
	self: Shields,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	x4: number,
	y4: number,
	color: number
)
	local around = self.around
	local n = #around
	if
		n == 0
		or x1 ~= self.middleX
		or y1 ~= self.middleY
		or color ~= self.color
		or math.abs(around[n - 1] - x2) > CLOSED
		or math.abs(around[n] - y2) > CLOSED
	then
		table.clear(around)
		around[1], around[2], n = x2, y2, 2
		self.middleX, self.middleY, self.color, self.before = x1, y1, color, #self.shapes - 1
	end
	around[n + 1], around[n + 2] = x3, y3
	if math.abs(around[1] - x4) > CLOSED or math.abs(around[2] - y4) > CLOSED then
		around[n + 3], around[n + 4] = x4, y4
		return
	end
	local way = if n >= 6 then turning(around) else 0
	if way ~= 0 then
		local at = table.create(n + 2)
		for i = 1, n + 2, 2 do
			local from = if way > 0 then i else n + 2 - i
			at[i], at[i + 1] = around[from], around[from + 1]
		end
		for k = #self.shapes, self.before + 1, -1 do
			self.shapes[k] = nil
		end
		put(self, at, color)
	end
	table.clear(around)
end

function Shields.add(
	self: Shields,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	x4: number,
	y4: number,
	color: number
)
	local area = (x3 - x1) * (y4 - y2) - (x4 - x2) * (y3 - y1)
	if math.abs(area) < TINY then
		table.clear(self.around)
		return
	end
	put(self, if area > 0 then { x1, y1, x2, y2, x3, y3, x4, y4 } else { x4, y4, x3, y3, x2, y2, x1, y1 }, color)
	join(self, x1, y1, x2, y2, x3, y3, x4, y4, color)
end

-- From where to where, along a line from x, y in the direction dx, dy, a shape covers it. Nothing if the first is larger.
local function covered(at: { number }, x: number, y: number, dx: number, dy: number, long: number): (number, number)
	local from, to = 0, long
	local n = #at
	local ax, ay = at[n - 1], at[n]
	for i = 1, n, 2 do
		local bx, by = at[i], at[i + 1]
		local sideX, sideY = bx - ax, by - ay
		-- How far inside this side the line starts, and how much farther each step takes it.
		local inside, more = sideX * (y - ay) - sideY * (x - ax), sideX * dy - sideY * dx
		ax, ay = bx, by
		if math.abs(more) < 1e-9 then
			if inside < 0 then
				return 1, 0
			end
		elseif more > 0 then
			from = math.max(from, -inside / more)
		else
			to = math.min(to, -inside / more)
		end
	end
	return from, to
end

-- Takes a piece out of the spans.
local function cut(starts: { number }, ends: { number }, from: number, to: number)
	for n = #starts, 1, -1 do
		local first, last = starts[n], ends[n]
		if from >= last or to <= first then
			continue
		elseif from <= first and to >= last then
			table.remove(starts, n)
			table.remove(ends, n)
		elseif from <= first then
			starts[n] = to
		elseif to >= last then
			ends[n] = from
		else
			ends[n] = from
			table.insert(starts, n + 1, to)
			table.insert(ends, n + 1, last)
		end
	end
end

-- How far inside a line each corner of a shape is.
local depths: { number } = {}

-- The parts of a convex shape on either side of a line from ax, ay in the direction dx, dy: to its right, which is outside of what the line is a
-- side of, and to its left. nil for a side that has nothing of it: then the other part is the shape itself.
local function split(points: { number }, ax: number, ay: number, dx: number, dy: number): ({ number }?, { number }?)
	local n, least, most = #points, math.huge, -math.huge
	for i = 1, n, 2 do
		local inside = dx * (points[i + 1] - ay) - dy * (points[i] - ax)
		depths[i] = inside
		if inside < least then
			least = inside
		end
		if inside > most then
			most = inside
		end
	end
	if least >= 0 then
		return nil, points
	elseif most <= 0 then
		return points, nil
	end
	local outer: { number }, inner: { number }, o, k = {}, {}, 0, 0
	local x, y, inside = points[n - 1], points[n], depths[n - 1]
	for i = 1, n, 2 do
		local x2, y2, inside2 = points[i], points[i + 1], depths[i]
		if inside * inside2 < 0 then
			local t = inside / (inside - inside2)
			local cx, cy = x + (x2 - x) * t, y + (y2 - y) * t
			outer[o + 1], outer[o + 2] = cx, cy
			inner[k + 1], inner[k + 2] = cx, cy
			o += 2
			k += 2
		end
		if inside2 <= 0 then
			outer[o + 1], outer[o + 2] = x2, y2
			o += 2
		end
		if inside2 >= 0 then
			inner[k + 1], inner[k + 2] = x2, y2
			k += 2
		end
		x, y, inside = x2, y2, inside2
	end
	return outer, inner
end

local function areaOf(points: { number }): number
	local sum, n = 0, #points
	local x, y = points[n - 1], points[n]
	for i = 1, n, 2 do
		sum += x * points[i + 1] - points[i] * y
		x, y = points[i], points[i + 1]
	end
	return sum / 2
end

-- Adds what another convex shape leaves of one. The shape itself, if that is all of it.
local function without(out: { { number } }, points: { number }, other: { number })
	local first, rest, n = #out, points, #other
	for i = 1, n, 2 do
		local ax, ay = other[i], other[i + 1]
		local dx, dy = other[(i + 1) % n + 1] - ax, other[(i + 1) % n + 2] - ay
		if math.abs(dx) + math.abs(dy) >= TINY then
			local outer, inner = split(rest, ax, ay, dx, dy)
			if outer == nil then
				continue
			end
			if inner == nil or #inner < 6 or areaOf(inner) <= CRUMB then
				-- They don't meet.
				for k = #out, first + 1, -1 do
					out[k] = nil
				end
				table.insert(out, points)
				return
			end
			if #outer >= 6 and areaOf(outer) > CRUMB then
				table.insert(out, outer)
			end
			rest = inner
		end
	end
end

function Shields.fill(self: Shields, fillOne: (points: { number }, color: number) -> ())
	local shapes = self.shapes
	for n, one in shapes do
		local pieces = { one.at }
		for m = n + 1, #shapes do
			local other = shapes[m]
			if
				other.left < one.right
				and other.right > one.left
				and other.bottom < one.top
				and other.top > one.bottom
			then
				local left: { { number } } = {}
				for _, piece in pieces do
					without(left, piece, other.at)
				end
				pieces = left
				if #pieces == 0 then
					break
				end
			end
		end
		for _, piece in pieces do
			fillOne(piece, one.color)
		end
	end
end

function Shields.draw(
	self: Shields,
	width: number,
	line: (x: number, y: number, length: number, rotation: number, color: number) -> ()
)
	local out, starts, ends = width / 2, self.starts, self.ends
	for n, one in self.shapes do
		local at = one.at
		local corners = #at
		for i = 1, corners, 2 do
			local dx, dy = at[(i + 1) % corners + 1] - at[i], at[(i + 1) % corners + 2] - at[i + 1]
			local long = math.sqrt(dx * dx + dy * dy)
			if long < TINY then
				continue
			end
			dx /= long
			dy /= long
			-- Longer at both ends, by what a right angle's corner takes.
			local x, y = at[i] + dy * out - dx * width, at[i + 1] - dx * out - dy * width
			long += width * 2
			local x2, y2 = x + dx * long, y + dy * long
			local left, right, bottom, top = math.min(x, x2), math.max(x, x2), math.min(y, y2), math.max(y, y2)
			table.clear(starts)
			table.clear(ends)
			starts[1], ends[1] = 0, long
			for m, other in self.shapes do
				if
					m ~= n
					and other.left < right
					and other.right > left
					and other.bottom < top
					and other.top > bottom
				then
					local from, to = covered(other.at, x, y, dx, dy, long)
					if from < to then
						cut(starts, ends, from, to)
						if #starts == 0 then
							break
						end
					end
				end
			end
			for k, from in starts do
				local to = ends[k]
				-- What sticks out where shapes meet is no side.
				if to - from > width * 2 then
					local middle = (from + to) / 2
					line(x + dx * middle, y + dy * middle, to - from, math.deg(math.atan2(dy, dx)), one.color)
				end
			end
		end
	end
end

return Shields
