--!strict
-- Rodustry: original file (GPL-3.0).
-- Gives the sprites of a frame heights that keep them in the order they are drawn, with as few heights as there are
-- sprites on top of each other. A sprite goes one level above the highest it may touch, so what is drawn on one side of
-- the screen doesn't move what stands still on the other.
--
-- Whether two sprites touch is asked of a grid: each covers the cells its bounds do.
local Levels = {}
Levels.__index = Levels

-- A cell's size, without another: a tile, in world units.
local CELL = 8
-- A sprite over more cells than this is over everything.
local MOST_CELLS = 1024
-- Cells are keyed by x and y in one number. This is more cells than any map has across.
local ACROSS = 65536

export type Levels = typeof(setmetatable(
	{} :: {
		cell: number,
		cells: { [number]: number },
		-- What everything is above, and the highest level so far.
		base: number,
		top: number,
	},
	Levels
))

-- cell: how wide the cells are, in the units of the sprites.
function Levels.new(cell: number?): Levels
	return setmetatable({ cell = cell or CELL, cells = {}, base = 0, top = 0 }, Levels)
end

-- Starts a frame.
function Levels.clear(self: Levels)
	table.clear(self.cells)
	self.base = 0
	self.top = 0
end

-- The level, from 1, of the next sprite: a box centered at x, y, of width by height, turned by rotation degrees.
function Levels.place(self: Levels, x: number, y: number, width: number, height: number, rotation: number): number
	local halfX, halfY = math.abs(width) / 2, math.abs(height) / 2
	if rotation ~= 0 then
		local cos, sin = math.abs(math.cos(math.rad(rotation))), math.abs(math.sin(math.rad(rotation)))
		halfX, halfY = cos * halfX + sin * halfY, sin * halfX + cos * halfY
	end
	local cell = self.cell
	-- A sprite that ends on a cell's edge doesn't touch the next cell.
	local left, bottom = (x - halfX) // cell, (y - halfY) // cell
	local right = math.max(left, math.ceil((x + halfX) / cell) - 1)
	local up = math.max(bottom, math.ceil((y + halfY) / cell) - 1)

	if (right - left + 1) * (up - bottom + 1) > MOST_CELLS then
		local level = self.top + 1
		self.top = level
		self.base = level
		return level
	end

	local cells = self.cells
	local level = self.base
	for cy = bottom, up do
		for cx = left, right do
			local under = cells[cy * ACROSS + cx]
			if under ~= nil and under > level then
				level = under
			end
		end
	end
	level += 1
	for cy = bottom, up do
		for cx = left, right do
			cells[cy * ACROSS + cx] = level
		end
	end
	if level > self.top then
		self.top = level
	end
	return level
end

return Levels
