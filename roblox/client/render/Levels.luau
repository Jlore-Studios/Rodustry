--!strict
-- Rodustry: original file (GPL-3.0).
-- Gives the sprites of a frame heights that keep them in the order they are drawn, with as few heights as there are
-- sprites on top of each other. A sprite goes one level above the highest it may touch, so what is drawn on one side of
-- the screen doesn't move what stands still on the other.
--
-- Whether two sprites touch is asked of a grid: each covers the cells its bounds do. A large one covers blocks of cells
-- instead, of which it takes fewer, so what comes after it anywhere in such a block counts as touching it.
--
-- A frame is given the box that it shows (within()), and has the cells of that in an array. What lies beyond it counts to
-- the cells at its edge. Nothing is emptied for the next frame: a cell has its level with `under` added, which is as many as
-- all frames before had, so whatever they left is below the first level of this one.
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
-- Blocks are keyed by x and y in one number, and so are the cells of a frame without a box. This is more than any map has
-- across.
local ACROSS = 65536
-- The cells of a box that are kept at most: of a larger one, as if it had none.
local MOST_KEPT = 262144
-- How many levels to leave free under what had to move up, and how many may be free before it comes down.
local ROOM, MOST_ROOM = 8, 32

export type Levels = typeof(setmetatable(
	{} :: {
		cell: number,
		shift: number,
		-- The highest level of the small sprites in each cell, and of the large ones in each block, with `under` added.
		cells: { [number]: number },
		large: { [number]: number },
		under: number,
		-- The first and the last cell of the box each way, how many cells one row is from the next, and the key of cell 0, 0.
		-- known: how many cells the array has, or 0 without a box.
		left: number,
		bottom: number,
		right: number,
		up: number,
		across: number,
		first: number,
		known: number,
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
		large = {},
		under = 0,
		left = -math.huge,
		bottom = -math.huge,
		right = math.huge,
		up = math.huge,
		across = ACROSS,
		first = 0,
		known = 0,
		larges = false,
		base = 0,
		top = 0,
		held = {},
		covers = 0,
	}, Levels)
end

-- What the frames from now on show, in the units of the sprites. Before clear().
function Levels.within(self: Levels, left: number, bottom: number, right: number, top: number)
	local cell, shift = self.cell, self.shift
	left, right = (left + shift) // cell, (right + shift) // cell
	bottom, top = (bottom + shift) // cell, (top + shift) // cell
	local across = right - left + 1
	local count = across * (top - bottom + 1)
	-- Not so for a box without an end, or none at all.
	if count > 0 and count <= MOST_KEPT then
		if self.known < count then
			self.cells, self.known = table.create(count, 0), count
		end
		self.left, self.bottom, self.right, self.up = left, bottom, right, top
		self.across, self.first = across, 1 - left - bottom * across
	else
		if self.known > 0 then
			self.cells, self.known = {}, 0
		end
		self.left, self.bottom, self.right, self.up = -math.huge, -math.huge, math.huge, math.huge
		self.across, self.first = ACROSS, 0
	end
end

-- Starts a frame. Its levels are above base, or from 1.
function Levels.clear(self: Levels, base: number?)
	self.under += self.top
	if self.known == 0 then
		table.clear(self.cells)
	end
	if self.larges then
		table.clear(self.large)
		self.larges = false
	end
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

	local under = self.under
	local level = self.base + under
	local large = self.large
	if self.larges then
		local blockLeft, blockRight = left // BLOCK, right // BLOCK
		for cy = bottom // BLOCK * ACROSS, up // BLOCK * ACROSS, ACROSS do
			for key = cy + blockLeft, cy + blockRight do
				local there = large[key]
				if there ~= nil and there > level then
					level = there
				end
			end
		end
	end

	local first, last, low, high = left, right, bottom, up
	if left < self.left or right > self.right or bottom < self.bottom or up > self.up then
		if first < self.left then
			first = self.left
		elseif first > self.right then
			first = self.right
		end
		if last > self.right then
			last = self.right
		elseif last < self.left then
			last = self.left
		end
		if low < self.bottom then
			low = self.bottom
		elseif low > self.up then
			low = self.up
		end
		if high > self.up then
			high = self.up
		elseif high < self.bottom then
			high = self.bottom
		end
	end
	local cells, across = self.cells, self.across
	local from = self.first + low * across + first
	local wide, rows = last - first, (high - low) * across
	if count > FEW_CELLS then
		for start = from, from + rows, across do
			for key = start, start + wide do
				local there = cells[key]
				if there ~= nil and there > level then
					level = there
				end
			end
		end
		level += rise
		self.larges = true
		local blockLeft, blockRight = left // BLOCK, right // BLOCK
		for cy = bottom // BLOCK * ACROSS, up // BLOCK * ACROSS, ACROSS do
			for key = cy + blockLeft, cy + blockRight do
				large[key] = level
			end
		end
	elseif count == 1 then
		local there = cells[from]
		if there ~= nil and there > level then
			level = there
		end
		level += rise
		cells[from] = level
	elseif wide < 2 and rows <= across then
		-- Most others: an item on a belt lies on two cells, or four. A cell may be here twice.
		local to = from + wide
		local over, overTo = from + rows, to + rows
		level = math.max(level, cells[from] or 0, cells[to] or 0, cells[over] or 0, cells[overTo] or 0) + rise
		cells[from], cells[to], cells[over], cells[overTo] = level, level, level, level
	else
		for start = from, from + rows, across do
			for key = start, start + wide do
				local there = cells[key]
				if there ~= nil and there > level then
					level = there
				end
			end
		end
		level += rise
		for start = from, from + rows, across do
			for key = start, start + wide do
				cells[key] = level
			end
		end
	end
	level -= under
	if level > self.top then
		self.top = level
	end
	return level - rise + 1
end

return Levels
