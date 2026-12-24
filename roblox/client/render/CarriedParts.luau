--!strict
-- Rodustry: original file (GPL-3.0).
-- Shows the items on belts (the step "carried" of src/view/Board.luau). Each belt keeps a part for each of its items, so one that
-- stands still costs nothing but a look, and all that have moved go in one call. Which lies over which is Levels', as it is for sprites.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Backend = require("./Backend")
local Board = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("view"):WaitForChild("Board")) :: any
local Levels = require("./Levels")
local Pieces = require("./Pieces")
local Space = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Space")) :: any

local CarriedParts = {}
CarriedParts.__index = CarriedParts

-- What a region looks like: the look, how far its middle is from the item's, its size and whether it is mirrored.
type Form = {
	look: Backend.Look,
	x: number,
	y: number,
	width: number,
	height: number,
	flipX: boolean,
	flipY: boolean,
}

-- What an item of a load keeps here, besides its region and where it is now (at): whose it is, the region that it was shown with, its
-- piece and that one's part, how far its middle is from the item's, by the matrix of a sprite that isn't turned (c and s, as
-- PartBackend.frameOf has them), where and on which level it was put, and in which turn it was last seen.
type Item = {
	region: any,
	at: vector,
	by: any,
	shown: any,
	piece: Pieces.Piece,
	part: any,
	x: number,
	y: number,
	c: number,
	s: number,
	was: vector,
	level: number,
	seen: number,
}

export type CarriedParts = typeof(setmetatable(
	{} :: {
		backend: any,
		pieces: Pieces.Pieces,
		resolve: any,
		forms: { [any]: Form },
		size: number,
		turn: number,
		-- What was on the screen after the last frame, and what is in this one.
		before: { Item },
		now: { Item },
		-- What moves, and what goes away.
		parts: { any },
		frames: { any },
		gone: { any },
		goneTo: { any },
	},
	CarriedParts
))

local MANY = Board.MANY
local ACROSS, BLOCK = Levels.ACROSS, Levels.BLOCK
local STUDS, LEVEL_HEIGHT = Space.STUDS_PER_UNIT, Space.LEVEL_HEIGHT

function CarriedParts.new(backend: any, pieces: Pieces.Pieces, resolve: any): CarriedParts
	return setmetatable({
		backend = backend,
		pieces = pieces,
		resolve = resolve,
		forms = {},
		size = 0,
		turn = 1,
		before = {},
		now = {},
		parts = {},
		frames = {},
		gone = {},
		goneTo = {},
	}, CarriedParts)
end

local function formOf(self: CarriedParts, region: any): Form
	local form = self.forms[region]
	if form == nil then
		local look, x, y, width, height, _, flipX, flipY = self.resolve(region, 0, 0, self.size, self.size, 0)
		form = { look = look, x = x, y = y, width = width, height = height, flipX = flipX, flipY = flipY }
		self.forms[region] = form
	end
	return form
end

-- Gives an item's piece back.
local function drop(self: CarriedParts, item: Item)
	table.insert(self.gone, item.part)
	table.insert(self.goneTo, self.backend.AWAY)
	self.pieces:give(item.piece)
	item.by = nil
end

-- Has an item look like its region.
local function dress(self: CarriedParts, item: Item)
	if item.by == self then
		drop(self, item)
	end
	local form = formOf(self, item.region)
	local piece = self.pieces:take(form.look, form.width, form.height, form.flipX, form.flipY)
	local sprite: any = piece.sprite
	item.by, item.shown, item.piece, item.part = self, item.region, piece, sprite.part
	item.x, item.y, item.c, item.s = form.x, form.y, math.cos(sprite.turn), math.sin(sprite.turn)
	item.level = -1
end

-- Shows a step. still: what goes less far than this stays where it is.
function CarriedParts.see(self: CarriedParts, step: any, levels: Levels.Levels, still: number)
	local all, turn, now = step.all, self.turn, self.now
	if self.size ~= all.size then
		self.size = all.size
		table.clear(self.forms)
		for _, item in self.before do
			item.shown = nil
		end
	end
	local parts, frames, moves, seen = self.parts, self.frames, #self.parts, #now
	local order, items, newFrame = all.order, all.items, CFrame.new
	-- As Levels.put has it, of a box that is on four cells at most, with all it looks up at hand: a frame shows thousands.
	local cell, base, cells, small, top = levels.cell, levels.base, levels.cells, levels.small, levels.top
	local half = all.size / 2
	local low, high = levels.shift - half, levels.shift + half
	local few = all.size <= cell and not levels.larges
	for k = step.from, step.to do
		local item: Item = items[order[k] % MANY]
		seen += 1
		now[seen] = item
		item.seen = turn
		if item.shown ~= item.region or item.by ~= self then
			dress(self, item)
		end
		local at = item.at
		local x, y = at.x, at.y
		local level: number
		if few then
			local left, bottom = (x + low) // cell, (y + low) // cell
			local right, up = -(-(x + high) // cell) - 1, -(-(y + high) // cell) - 1
			local from, to = bottom * ACROSS + left, bottom * ACROSS + right
			local block = bottom // BLOCK * ACROSS + left // BLOCK
			if from == to and bottom == up then
				level = (cells[from] or base) + 1
				cells[from] = level
			else
				local rows = (up - bottom) * ACROSS
				local over, overTo = from + rows, to + rows
				level = math.max(cells[from] or base, cells[to] or base, cells[over] or base, cells[overTo] or base) + 1
				cells[from], cells[to], cells[over], cells[overTo] = level, level, level, level
				if up // BLOCK * ACROSS + right // BLOCK ~= block then
					for by = bottom // BLOCK * ACROSS, up // BLOCK * ACROSS, ACROSS do
						for key = by + left // BLOCK, by + right // BLOCK do
							small[key] = math.max(small[key] or 0, level)
						end
					end
				end
			end
			if level > (small[block] or 0) then
				small[block] = level
			end
			if level > top then
				top = level
			end
		else
			level = levels:put(x, y, half, half)
		end
		if item.level == level then
			local far = at - item.was
			local dx, dy = far.x, far.y
			if dx <= still and dx >= -still and dy <= still and dy >= -still then
				continue
			end
		end
		item.was, item.level = at, level
		local c, s = item.c, item.s
		moves += 1
		parts[moves] = item.part
		frames[moves] =
			newFrame((x + item.x) * STUDS, level * LEVEL_HEIGHT, -(y + item.y) * STUDS, c, 0, s, 0, 1, 0, -s, 0, c)
	end
	levels:reached(top)
end

-- The frame has been told: what it had no more goes. That is sent before what comes, which may be the same part.
function CarriedParts.finish(self: CarriedParts)
	local before, now, turn = self.before, self.now, self.turn
	for _, item in before do
		if item.seen ~= turn and item.by == self then
			drop(self, item)
		end
	end
	table.clear(before)
	self.before, self.now, self.turn = now, before, turn + 1
	for _, list in { { self.gone, self.goneTo }, { self.parts, self.frames } } do
		if #list[1] > 0 then
			self.backend:send(list[1], list[2])
			table.clear(list[1])
			table.clear(list[2])
		end
	end
end

-- What it has goes back to the pieces.
function CarriedParts.destroy(self: CarriedParts)
	self:finish()
	self:finish()
	table.clear(self.forms)
end

return CarriedParts
