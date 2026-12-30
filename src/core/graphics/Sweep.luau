--!strict
-- Rodustry: original file (GPL-3.0).
-- The order in which the darkness of a world is drawn anew when the area that can be played changes, for a host that spreads it over frames
-- (Spread). What was light before stays as it is, and the new ground comes out of the dark around it, band by band, from the old edge
-- outward. What the camera sees comes first, then all the rest, and at last what lay within both areas. Every tile has its turn once.
--
--   Sweep.new(width, height, from, seen)   the world's size, the area that is as it should be already, and what the camera sees, each a
--                                          { left, bottom, right, top } in tiles, all within it. from can be empty
--   sweep:step(draw)                       draw(x, x2, y) for a part of a row, x to x2, and maybe more of them, some STEP tiles in all.
--                                          Returns whether there is more
local Sweep = {}
Sweep.__index = Sweep

export type Box = { number }

-- How many tiles wide a band is, and how many tiles a step has at least.
local BAND, STEP = 4, 96

export type Sweep = typeof(setmetatable(
	{} :: {
		width: number,
		height: number,
		from: Box,
		seen: Box,
		rows: thread,
	},
	Sweep
))

local function empty(box: Box): boolean
	return box[1] > box[3] or box[2] > box[4]
end

-- The parts of a row that are outside of a box, or inside of it.
local function outside(box: Box, x: number, x2: number, y: number, draw: (number, number, number) -> ())
	if y < box[2] or y > box[4] or x > box[3] or x2 < box[1] then
		draw(x, x2, y)
		return
	end
	if x < box[1] then
		draw(x, box[1] - 1, y)
	end
	if x2 > box[3] then
		draw(box[3] + 1, x2, y)
	end
end
local function inside(box: Box, x: number, x2: number, y: number, draw: (number, number, number) -> ())
	x, x2 = math.max(x, box[1]), math.min(x2, box[3])
	if y >= box[2] and y <= box[4] and x <= x2 then
		draw(x, x2, y)
	end
end

-- Goes band by band around `from`, and gives each row of a band, within `within`, to draw.
local function bands(self: Sweep, within: Box, draw: (number, number, number) -> ())
	if empty(within) then
		return
	end
	local from = self.from
	local inner = table.clone(from)
	while inner[1] > within[1] or inner[2] > within[2] or inner[3] < within[3] or inner[4] < within[4] do
		local left, bottom = math.max(inner[1] - BAND, within[1]), math.max(inner[2] - BAND, within[2])
		local right, top = math.min(inner[3] + BAND, within[3]), math.min(inner[4] + BAND, within[4])
		for y = bottom, top do
			if left <= right then
				outside(inner, left, right, y, draw)
			end
		end
		inner[1] -= BAND
		inner[2] -= BAND
		inner[3] += BAND
		inner[4] += BAND
	end
end

function Sweep.new(width: number, height: number, from: Box, seen: Box): Sweep
	local self: Sweep = setmetatable({
		width = width,
		height = height,
		from = from,
		seen = seen,
		rows = nil :: any,
	}, Sweep)
	if empty(from) then
		-- From the middle of what is seen, or of the world.
		local around = if empty(seen) then { 0, 0, width - 1, height - 1 } else seen
		local x, y = (around[1] + around[3]) // 2, (around[2] + around[4]) // 2
		self.from = { x + 1, y + 1, x, y }
	end
	self.rows = coroutine.create(function(draw: (number, number, number) -> ())
		local left = STEP
		local function give(x: number, x2: number, y: number)
			draw(x, x2, y)
			left -= x2 - x + 1
			if left <= 0 then
				draw = coroutine.yield()
				left = STEP
			end
		end
		bands(self, seen, give)
		bands(self, { 0, 0, width - 1, height - 1 }, function(x, x2, y)
			outside(seen, x, x2, y, give)
		end)
		for y = self.from[2], self.from[4] do
			inside({ 0, 0, width - 1, height - 1 }, self.from[1], self.from[3], y, give)
		end
	end)
	return self
end

function Sweep.step(self: Sweep, draw: (x: number, x2: number, y: number) -> ()): boolean
	local ok, fault = coroutine.resume(self.rows, draw)
	if not ok then
		error(fault, 0)
	end
	return coroutine.status(self.rows) ~= "dead"
end

return Sweep
