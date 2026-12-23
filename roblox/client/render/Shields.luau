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
-- For ten hexagons in a heap both take 1 ms in Lune, for twenty 3 ms.
--
-- A quad is filled but for what later ones cover, which leaves up to four pieces of it for each. The points are the
-- pieces' own only until the function returns. An edge's side is a line just outside its quad, less what other quads cover. The sides between a shape's own quads go that
-- way too.
local Shields = {}
Shields.__index = Shields

type Quad = {
	-- The corners, counterclockwise: x, y, x, y, ...
	at: { number },
	color: number,
	left: number,
	bottom: number,
	right: number,
	top: number,
}

export type Shields = typeof(setmetatable({} :: { quads: { Quad }, starts: { number }, ends: { number } }, Shields))

-- Areas and lengths below this are nothing.
local TINY = 1e-4
-- A piece of a quad as small as this isn't filled.
local CRUMB = 0.01

function Shields.new(): Shields
	return setmetatable({ quads = {}, starts = {}, ends = {} }, Shields)
end

function Shields.clear(self: Shields)
	table.clear(self.quads)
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
		return
	end
	table.insert(self.quads, {
		at = if area > 0 then { x1, y1, x2, y2, x3, y3, x4, y4 } else { x4, y4, x3, y3, x2, y2, x1, y1 },
		color = color,
		left = math.min(x1, x2, x3, x4),
		bottom = math.min(y1, y2, y3, y4),
		right = math.max(x1, x2, x3, x4),
		top = math.max(y1, y2, y3, y4),
	})
end

-- From where to where, along a line from x, y in the direction dx, dy, a quad covers it. Nothing if the first is larger.
local function covered(at: { number }, x: number, y: number, dx: number, dy: number, long: number): (number, number)
	local from, to = 0, long
	for i = 1, 8, 2 do
		local ax, ay = at[i], at[i + 1]
		local sideX, sideY = at[(i + 1) % 8 + 1] - ax, at[(i + 1) % 8 + 2] - ay
		-- How far inside this side the line starts, and how much farther each step takes it.
		local inside, more = sideX * (y - ay) - sideY * (x - ax), sideX * dy - sideY * dx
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

-- The part of a convex shape that is on one side of a line from ax, ay in the direction dx, dy: its left, or its right.
local function half(points: { number }, ax: number, ay: number, dx: number, dy: number, sign: number): { number }
	local out: { number } = {}
	local n = #points
	local x, y = points[n - 1], points[n]
	local inside = (dx * (y - ay) - dy * (x - ax)) * sign
	for i = 1, n, 2 do
		local x2, y2 = points[i], points[i + 1]
		local inside2 = (dx * (y2 - ay) - dy * (x2 - ax)) * sign
		if (inside < 0) ~= (inside2 < 0) then
			local t = inside / (inside - inside2)
			table.insert(out, x + (x2 - x) * t)
			table.insert(out, y + (y2 - y) * t)
		end
		if inside2 >= 0 then
			table.insert(out, x2)
			table.insert(out, y2)
		end
		x, y, inside = x2, y2, inside2
	end
	return out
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

-- Adds what a quad leaves of a convex shape. The shape itself, if that is all of it.
local function without(out: { { number } }, points: { number }, quad: { number })
	local pieces, rest = {}, points
	for i = 1, 8, 2 do
		local ax, ay = quad[i], quad[i + 1]
		local dx, dy = quad[(i + 1) % 8 + 1] - ax, quad[(i + 1) % 8 + 2] - ay
		local long = math.sqrt(dx * dx + dy * dy)
		if long >= TINY then
			local piece = half(rest, ax, ay, dx, dy, -1)
			if #piece >= 6 and areaOf(piece) > CRUMB then
				table.insert(pieces, piece)
			end
			rest = half(rest, ax, ay, dx, dy, 1)
			if #rest < 6 or areaOf(rest) <= CRUMB then
				-- They don't meet.
				table.insert(out, points)
				return
			end
		end
	end
	table.move(pieces, 1, #pieces, #out + 1, out)
end

function Shields.fill(self: Shields, shape: (points: { number }, color: number) -> ())
	local quads = self.quads
	for n, quad in quads do
		local pieces = { quad.at }
		for m = n + 1, #quads do
			local other = quads[m]
			if
				other.left < quad.right
				and other.right > quad.left
				and other.bottom < quad.top
				and other.top > quad.bottom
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
			shape(piece, quad.color)
		end
	end
end

function Shields.draw(
	self: Shields,
	width: number,
	line: (x: number, y: number, length: number, rotation: number, color: number) -> ()
)
	local out, starts, ends = width / 2, self.starts, self.ends
	for n, quad in self.quads do
		local at = quad.at
		for i = 1, 8, 2 do
			local dx, dy = at[(i + 1) % 8 + 1] - at[i], at[(i + 1) % 8 + 2] - at[i + 1]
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
			for m, other in self.quads do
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
				-- What sticks out where quads meet is no side.
				if to - from > width * 2 then
					local middle = (from + to) / 2
					line(x + dx * middle, y + dy * middle, to - from, math.deg(math.atan2(dy, dx)), quad.color)
				end
			end
		end
	end
end

return Shields
