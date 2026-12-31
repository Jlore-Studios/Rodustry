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
-- under it is a level higher or lower, it keeps the level it had in the last frame while that is high enough and not far too high.
-- A camera that flies over a base has more on top of each other in one place than in the next, and each time all of the picture
-- moves at once, which makes a frame that a player feels. So the world's are steady: they stay up for longer, and leave room by how
-- much is under each alone.
--
-- Room isn't free: the camera is a perspective one, so what lies higher is drawn further out from the middle of the screen. All the room of
-- a frame together is bounded: one that goes up has at most NEW_ROOM levels with those before it, and one that stays where it is ALL_ROOM, or
-- what is free up to CEILING, if that is more. For what will lie above it, each takes what did in the last frame.
--
-- Images that lie on the ground take a small part of a level each (FINE). Burn marks pile up by the hundred where enemies die, and each
-- item on a full belt lies on the next. With a level each, the walls of a picture stood clear of the floor they stand on, and
-- the turrets went up and down with each gap in the row of items.
--
-- Steady ones also give each sprite the level that one of its size had in its place in the last frame, if that isn't much too high: else one
-- more thing that comes into view has all that is over it in a row go up by one, and down again after it. That is asked of
-- each, so only while what the frames show moves, and for AFTER more. And they don't once a frame reaches above CEILING: it could add up too.
--
-- In a list that is scrolled, rows come and go, and each row touches the next one by a cell. So a sprite of one is at least as high as it is far down the
-- list (deep): more than the rows over it can add up to, whichever of them are there.
local Levels = {}
Levels.__index = Levels

-- A cell's size, without another: a tile, in world units.
local CELL = 8
-- A sprite over more cells than the first takes blocks, of so many cells a side. One over more than the second is over
-- everything.
local FEW_CELLS, BLOCK, MOST_CELLS = 64, 8, 1024
Levels.MOST = MOST_CELLS
-- Blocks are keyed by x and y in one number, and so are the cells of a frame without a box. This is more than any map has
-- across.
local ACROSS = 65536
-- The cells of a box that are kept at most: of a larger one, as if it had none.
local MOST_KEPT = 262144
-- How many levels to leave free under what had to move up, and how many may be free before it comes down.
local ROOM, MOST_ROOM = 8, 32
-- For steady ones: at least so many, or a share of those between it and what covers everything before it.
local LEAST_ROOM, SHARE = 2, 1 / 4
-- The room of all of them together in a frame, for one that goes up and for one that stays, and up to which level there may be more than that.
local NEW_ROOM, ALL_ROOM, CEILING = 24, 64, 160
-- In every so many frames, one comes down that was more than so many too high in all of them, or at all if there is more room than a new one has.
local LONG, SPARE = 120, 8
-- How many levels too high a steady sprite may stay, and for how many frames after the camera stood still.
local LOOSE, AFTER = 8, 30
-- The part of a level that an image on the ground is over the next, for put(): 0.001 studs. Decals keep to their order at a third of that
-- (docs/lanes/ui.md). Something else needs a whole level to be seen over an image.
Levels.FINE = 1 / 32

-- The levels that over() gave for one key, in turn: how many in this frame, and for each the most that was needed since when.
-- before: how many there were in the frame before this one.
type Held = { turn: number, count: number, before: number, levels: { number }, most: { number } }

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
		-- What over() gave, by its key, and by that of what it comes after. Counts the frames.
		held: { [any]: Held },
		after: { [any]: Held },
		turn: number,
		steady: boolean,
		-- Of steady ones, the room that over() left in this frame so far, and the highest level of the last frame.
		room: number,
		last: number,
		-- How many levels too high a sprite may stay in this one. went: the last frame that showed
		-- something a cell or more from what was seen before, and what that was.
		loose: number,
		seenLeft: number,
		seenBottom: number,
		seenRight: number,
		went: number,
		-- Of steady ones, the level of each sprite in the last frame and in this one, by its place and its size.
		were: { [number]: number },
		are: { [number]: number },
		-- Of a list that is scrolled: where it begins at the top, in the units of the sprites. Its owner sets it.
		deep: number?,
	},
	Levels
))

-- cell: how wide the cells are, in the units of the sprites. shift: how far before 0 one of them starts. A tile's sprites
-- start half a tile before it, so with that shift a block touches no more cells than it has tiles.
function Levels.new(cell: number?, shift: number?, steady: boolean?): Levels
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
		held = (setmetatable({}, { __mode = "k" }) :: any) :: { [any]: Held },
		after = (setmetatable({}, { __mode = "k" }) :: any) :: { [any]: Held },
		turn = 0,
		steady = steady == true,
		room = 0,
		last = 0,
		loose = 0,
		seenLeft = 0,
		seenBottom = 0,
		seenRight = 0,
		went = -math.huge,
		were = {},
		are = {},
		deep = nil :: number?,
	}, Levels)
end

-- What the frames from now on show, in the units of the sprites. Before clear().
function Levels.within(self: Levels, left: number, bottom: number, right: number, top: number)
	local cell, shift = self.cell, self.shift
	-- An explosion shakes it by less, and nothing new comes into view.
	if
		math.abs(left - self.seenLeft) > cell
		or math.abs(bottom - self.seenBottom) > cell
		or math.abs(right - self.seenRight) > cell
	then
		self.seenLeft, self.seenBottom, self.seenRight, self.went = left, bottom, right, self.turn
	end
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
	self.last = self.top
	self.base = base or 0
	self.top = self.base
	self.turn += 1
	self.room = 0
	if self.steady then
		local loose = if self.last <= CEILING and self.turn - self.went <= AFTER then LOOSE else 0
		if loose > 0 or self.loose > 0 then
			self.were, self.are = self.are, self.were
			table.clear(self.are)
		end
		self.loose = loose
	end
end

-- A level over everything so far, and under everything to come. tall: of so many levels, this is the lowest. key: what asks,
-- so that it has its own level again when something else that covers everything comes or goes. after: it is for what comes on
-- top of that.
function Levels.over(self: Levels, tall: number?, key: any?, after: boolean?): number
	local needed, turn = self.top + 1, self.turn
	local all, by = if after then self.after else self.held, key or "any"
	local held = all[by]
	if held == nil then
		held = { turn = turn, count = 0, before = 0, levels = {}, most = {} }
		all[by] = held
	elseif held.turn ~= turn then
		held.before = if held.turn == turn - 1 then held.count else 0
		held.turn, held.count = turn, 0
	end
	local n = held.count + 1
	held.count = n
	local level = held.levels[n]
	if not self.steady then
		level = if level == nil
			then needed
			elseif level < needed or level > needed + MOST_ROOM then needed + ROOM
			else level
	else
		-- What it needs is higher by the room of those before it. That may come down with it.
		local own = needed - self.room
		local most = if level == nil then own else math.max(held.most[n], own)
		if level == nil then
			level = needed
		else
			local above = if n <= held.before then self.last - level else 0
			local under = math.max(CEILING - above - needed, 0)
			local free = math.max(NEW_ROOM - self.room, under)
			if level < needed or level > needed + math.max(ALL_ROOM - self.room, under) then
				level = needed + math.min(math.max(LEAST_ROOM, (needed - self.base) * SHARE // 1), free)
			elseif turn % LONG == 0 then
				local high = most + self.room
				local room = math.max(LEAST_ROOM, (high - self.base) * SHARE // 1)
				local spare = if self.room + level - high > NEW_ROOM then 0 else SPARE
				if level > high + room + spare then
					level = math.min(high + room, needed + free)
				end
			end
		end
		held.most[n] = if turn % LONG == 0 then own else most
		self.room += level - needed
	end
	held.levels[n] = level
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

-- The level that a sprite had in its place, if it may have it, or the one it is given.
local function kept(self: Levels, x: number, y: number, halfX: number, halfY: number, level: number): number
	local are = self.are
	local key = (x * 8192 + y) * 512 + halfX * 8 + halfY
	while are[key] ~= nil do
		-- Several lie in one place.
		key += 1 / 8
	end
	local was, under = self.were[key], self.under
	if was ~= nil and was >= level - under and was <= level - under + self.loose then
		level = was + under
	end
	are[key] = level - under
	return level
end

-- place, of the box that a sprite is within, however it is turned: halfX to either side of x, and halfY of y. tall: so many levels
-- on top of each other, for several sprites that are placed as one, of which it gives the lowest. Or FINE, for a part of one.
function Levels.put(self: Levels, x: number, y: number, halfX: number, halfY: number, tall: number?): number
	local rise = tall or 1
	local cell, shift = self.cell, self.shift
	local least = self.base
	if self.deep ~= nil then
		least = math.max(least, (self.deep :: number - y - halfY) // 1)
	end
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
		return self:over(math.max(rise, 1))
	end

	local under = self.under
	local level = least + under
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
		if self.loose > 0 then
			level = kept(self, x, y, halfX, halfY, level)
		end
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
		if self.loose > 0 then
			level = kept(self, x, y, halfX, halfY, level)
		end
		cells[from] = level
	elseif wide < 2 and rows <= across then
		-- Most others: an item on a belt lies on two cells, or four. A cell may be here twice.
		local to = from + wide
		local over, overTo = from + rows, to + rows
		level = math.max(level, cells[from] or 0, cells[to] or 0, cells[over] or 0, cells[overTo] or 0) + rise
		if self.loose > 0 then
			level = kept(self, x, y, halfX, halfY, level)
		end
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
		if self.loose > 0 then
			level = kept(self, x, y, halfX, halfY, level)
		end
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
	return if rise < 1 then level else level - rise + 1
end

-- The cells of a box: its first and last column and row, and those of them that the frame has.
local function cellsOf(
	self: Levels,
	x: number,
	y: number,
	halfX: number,
	halfY: number
): (number, number, number, number, number, number, number, number)
	local cell, shift = self.cell, self.shift
	x += shift
	y += shift
	local left, bottom = (x - halfX) // cell, (y - halfY) // cell
	local right = math.max(left, -(-(x + halfX) // cell) - 1)
	local up = math.max(bottom, -(-(y + halfY) // cell) - 1)
	return left,
		bottom,
		right,
		up,
		math.clamp(left, self.left, self.right),
		math.clamp(right, self.left, self.right),
		math.clamp(bottom, self.bottom, self.up),
		math.clamp(up, self.bottom, self.up)
end

-- For several sprites that are to be on one level, or on the same few: what the next one in a box would be over, without putting it there.
-- Nil for one that covers so much that it is over everything, as put() has it.
function Levels.beneath(self: Levels, x: number, y: number, halfX: number, halfY: number): number?
	local left, bottom, right, up, first, last, low, high = cellsOf(self, x, y, halfX, halfY)
	if (right - left + 1) * (up - bottom + 1) > MOST_CELLS then
		return nil
	end
	local level = self.base + self.under
	if self.larges then
		local large = self.large
		for cy = bottom // BLOCK * ACROSS, up // BLOCK * ACROSS, ACROSS do
			for key = cy + left // BLOCK, cy + right // BLOCK do
				level = math.max(level, large[key] or 0)
			end
		end
	end
	local cells = self.cells
	for start = self.first + low * self.across, self.first + high * self.across, self.across do
		for key = start + first, start + last do
			level = math.max(level, cells[key] or 0)
		end
	end
	return level - self.under
end

-- Puts one there, on a level that is above that.
function Levels.lay(self: Levels, x: number, y: number, halfX: number, halfY: number, level: number)
	local left, bottom, right, up, first, last, low, high = cellsOf(self, x, y, halfX, halfY)
	local at = level + self.under
	if (right - left + 1) * (up - bottom + 1) > FEW_CELLS then
		self.larges = true
		local large = self.large
		for cy = bottom // BLOCK * ACROSS, up // BLOCK * ACROSS, ACROSS do
			for key = cy + left // BLOCK, cy + right // BLOCK do
				large[key] = math.max(at, large[key] or 0)
			end
		end
	else
		local cells = self.cells
		for start = self.first + low * self.across, self.first + high * self.across, self.across do
			for key = start + first, start + last do
				cells[key] = math.max(at, cells[key] or 0)
			end
		end
	end
	self.top = math.max(self.top, level)
end

-- The level that such ones had in the last frame, as put() has it for one: x, y, halfX and halfY are of all of them.
function Levels.stay(self: Levels, x: number, y: number, halfX: number, halfY: number, level: number): number
	return if self.loose > 0 then kept(self, x, y, halfX, halfY, level + self.under) - self.under else level
end

return Levels
