--!strict
-- Rodustry: original file (GPL-3.0).
-- Gives the sprites of a frame heights that keep them in the order they are drawn, with as few heights as there are
-- sprites on top of each other. A sprite goes one level above the highest it may touch, so what is drawn on one side of
-- the screen doesn't move what stands still on the other.
--
-- Whether two sprites touch is asked of a grid: each covers the cells its bounds do. A large one covers blocks of cells
-- instead, of which it takes fewer, so what is in a block counts as touching it.
--
-- What covers everything (over(): a map's shadow, a chunk of the floor or of kept blocks) goes above all that came
-- before it, and all that comes after goes above that. So as not to move it, and all that is on it, each time something
-- under it is a level higher or lower, it keeps the level it had in the last frame while that is high enough.
local Levels = {}
Levels.__index = Levels

-- A cell's size, without another: a tile, in world units.
local CELL = 8
-- A sprite over more cells than the first takes blocks, of so many cells a side. One over more than the second is over
-- everything.
local FEW_CELLS, BLOCK, MOST_CELLS = 64, 8, 1024
-- Cells are keyed by x and y in one number. This is more cells than any map has across.
local ACROSS = 65536
-- How many levels to leave free under what had to move up, and how many may be free before it comes down.
local ROOM, MOST_ROOM = 8, 32

export type Levels = typeof(setmetatable(
	{} :: {
		cell: number,
		shift: number,
		-- The highest level of the small sprites in each cell and in each block, and of the large ones in each block.
		cells: { [number]: number },
		small: { [number]: number },
		large: { [number]: number },
		-- Whether there is one in this frame.
		larges: boolean,
		-- What everything is above, and the highest level so far.
		base: number,
		top: number,
		-- The levels over() gave, in turn, in this frame or the last one, and how many of them in this one.
		held: { number },
		covers: number,
	},
	Levels
))

-- cell: how wide the cells are, in the units of the sprites. shift: how far before 0 one of them starts. A tile's sprites
-- start half a tile before it, so with that shift a block touches no more cells than it has tiles.
function Levels.new(cell: number?, shift: number?): Levels
	return setmetatable({
		cell = cell or CELL,
		shift = shift or 0,
		cells = {},
		small = {},
		large = {},
		larges = false,
		base = 0,
		top = 0,
		held = {},
		covers = 0,
	}, Levels)
end

-- Starts a frame. Its levels are above base, or from 1.
function Levels.clear(self: Levels, base: number?)
	table.clear(self.cells)
	table.clear(self.small)
	table.clear(self.large)
	self.larges = false
	self.base = base or 0
	self.top = self.base
	self.covers = 0
end

-- A level over everything so far, and under everything to come. tall: of so many levels, this is the lowest.
function Levels.over(self: Levels, tall: number?): number
	local needed = self.top + 1
	local n = self.covers + 1
	self.covers = n
	local level = self.held[n]
	if level == nil then
		level = needed
	elseif level < needed or level > needed + MOST_ROOM then
		level = needed + ROOM
	end
	self.held[n] = level
	self.top = if tall ~= nil then level + tall - 1 else level
	self.base = self.top
	return level
end

-- Everything to come is over a level, which something kept reaches.
function Levels.reach(self: Levels, level: number)
	self.top = math.max(self.top, level)
	self.base = self.top
end

-- The level, from 1, of the next sprite: a box centered at x, y, of width by height, turned by rotation degrees.
function Levels.place(self: Levels, x: number, y: number, width: number, height: number, rotation: number): number
	local halfX, halfY = math.abs(width) / 2, math.abs(height) / 2
	if rotation ~= 0 then
		local cos, sin = math.abs(math.cos(math.rad(rotation))), math.abs(math.sin(math.rad(rotation)))
		halfX, halfY = cos * halfX + sin * halfY, sin * halfX + cos * halfY
	end
	return Levels.put(self, x, y, halfX, halfY)
end

-- place, of the box that a sprite is within, however it is turned: halfX to either side of x, and halfY of y. tall: so many levels
-- on top of each other, for several sprites that are placed as one, of which it gives the lowest.
function Levels.put(self: Levels, x: number, y: number, halfX: number, halfY: number, tall: number?): number
	local rise = tall or 1
	local cell, shift = self.cell, self.shift
	x += shift
	y += shift
	-- A sprite that ends on a cell's edge doesn't touch the next cell. -(-a // b) is a / b, rounded up.
	local left, bottom = (x - halfX) // cell, (y - halfY) // cell
	local right, up = -(-(x + halfX) // cell) - 1, -(-(y + halfY) // cell) - 1
	if right < left then
		right = left
	end
	if up < bottom then
		up = bottom
	end

	local count = (right - left + 1) * (up - bottom + 1)
	if count > MOST_CELLS then
		return self:over(rise)
	end

	local small, large = self.small, self.large
	local blockLeft, blockBottom, blockRight, blockUp = left // BLOCK, bottom // BLOCK, right // BLOCK, up // BLOCK
	local level = self.base
	if self.larges then
		for cy = blockBottom * ACROSS, blockUp * ACROSS, ACROSS do
			for key = cy + blockLeft, cy + blockRight do
				local under = large[key]
				if under ~= nil and under > level then
					level = under
				end
			end
		end
	end
	if count > FEW_CELLS then
		for cy = blockBottom * ACROSS, blockUp * ACROSS, ACROSS do
			for key = cy + blockLeft, cy + blockRight do
				local under = small[key]
				if under ~= nil and under > level then
					level = under
				end
			end
		end
		level += rise
		self.larges = true
		for cy = blockBottom * ACROSS, blockUp * ACROSS, ACROSS do
			for key = cy + blockLeft, cy + blockRight do
				large[key] = level
			end
		end
	else
		local cells = self.cells
		local from, to = bottom * ACROSS + left, bottom * ACROSS + right
		if count == 1 then
			local under = cells[from]
			if under ~= nil and under > level then
				level = under
			end
			level += rise
			cells[from] = level
		elseif right - left < 2 and up - bottom < 2 then
			-- Most others: an item on a belt lies on two cells, or four. A cell may be here twice.
			local rows = (up - bottom) * ACROSS
			local over, overTo = from + rows, to + rows
			level = math.max(
				level,
				cells[from] or level,
				cells[to] or level,
				cells[over] or level,
				cells[overTo] or level
			) + rise
			cells[from], cells[to], cells[over], cells[overTo] = level, level, level, level
		else
			local rows = (up - bottom) * ACROSS
			for row = 0, rows, ACROSS do
				for key = from + row, to + row do
					local under = cells[key]
					if under ~= nil and under > level then
						level = under
					end
				end
			end
			level += rise
			for row = 0, rows, ACROSS do
				for key = from + row, to + row do
					cells[key] = level
				end
			end
		end
		if blockLeft == blockRight and blockBottom == blockUp then
			local key = blockBottom * ACROSS + blockLeft
			local highest = small[key]
			if highest == nil or highest < level then
				small[key] = level
			end
		else
			for cy = blockBottom * ACROSS, blockUp * ACROSS, ACROSS do
				for key = cy + blockLeft, cy + blockRight do
					local highest = small[key]
					if highest == nil or highest < level then
						small[key] = level
					end
				end
			end
		end
	end
	if level > self.top then
		self.top = level
	end
	return level - rise + 1
end

return Levels
