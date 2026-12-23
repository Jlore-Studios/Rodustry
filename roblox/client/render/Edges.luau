--!strict
-- Rodustry: original file (GPL-3.0).
-- The edge that upstream's shield.frag draws around what a buffer holds: a line around all the shapes together, not each
-- of them, on the outside, in the color of the shape it is beside.
--
--   edges:clear()
--   edges:add(x1, y1, ..., x4, y4, color)      a quad of the buffer's: convex, its corners in order around it
--   edges:draw(width, function(x, y, length, rotation, color) end)
--
-- Each side is a line just outside its quad, less what other quads cover. The sides between a shape's own quads go that
-- way too.
local Edges = {}
Edges.__index = Edges

type Quad = {
	-- The corners, counterclockwise: x, y, x, y, ...
	at: { number },
	color: number,
	left: number,
	bottom: number,
	right: number,
	top: number,
}

export type Edges = typeof(setmetatable({} :: { quads: { Quad }, starts: { number }, ends: { number } }, Edges))

-- Areas and lengths below this are nothing.
local TINY = 1e-4

function Edges.new(): Edges
	return setmetatable({ quads = {}, starts = {}, ends = {} }, Edges)
end

function Edges.clear(self: Edges)
	table.clear(self.quads)
end

function Edges.add(
	self: Edges,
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

function Edges.draw(
	self: Edges,
	width: number,
	line: (x: number, y: number, length: number, rotation: number, color: number) -> ()
)
	local half, starts, ends = width / 2, self.starts, self.ends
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
			local x, y = at[i] + dy * half - dx * width, at[i + 1] - dx * half - dy * width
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

return Edges
