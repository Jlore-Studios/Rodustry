--!strict
-- Rodustry: original file (GPL-3.0).
-- Shows the floor's chunks, which the frame's draw list names as kept lists (FloorRenderer), as baked images: one of all
-- a chunk's layers of floor, and one of its walls, which the blocks' shadow lies between. A chunk is baked again when
-- one of its layers was drawn anew, one chunk a frame, the ones nearest the camera first (ChunkGrid).
--
-- Where the camera was put to another place, the chunk in its middle was never baked. Then all of those that it sees are, in one
-- frame as far as `jump` seconds go, so that the floor isn't black for longer than it must be.
--
-- A chunk that can't be baked, for lack of memory or of the right to read an image, is left to SpriteFrame, which shows
-- its sprites one by one. For lack of memory it is tried again now and then. What upstream draws between two layers of liquid (drawUnderwater's) shows over all of the
-- chunk's floor.
--
-- All the images of a frame's floor lie at one level, its lowest layer's, whether a chunk has that layer or not. The camera
-- sees neighbors at two levels a little from the side, and through the gap between them, a black line now and then.
local ChunkGrid = require("./ChunkGrid")

-- How many frames a chunk that there was no memory for waits until it is tried again.
local AGAIN = 300

local Floors = {}
Floors.__index = Floors

-- A FloorBaker.
export type Baker = {
	-- sharp is how many pixels to give a unit, as see was told.
	bake: (
		self: any,
		chunk: ChunkGrid.Chunk,
		lists: { any },
		pause: (() -> ())?,
		sharp: number?
	) -> (boolean, boolean),
	place: (self: any, chunk: ChunkGrid.Chunk, level: number) -> (),
	drop: (self: any, chunk: ChunkGrid.Chunk) -> (),
	rest: (self: any) -> (),
}

type Record = {
	-- The chunk's steps by their layer's id from 1, or false, and what they were when it was baked.
	steps: { any },
	baked: { any },
	-- Whether it was baked before, or is being.
	begun: boolean,
	-- Whether it is baked now. What changes meanwhile is seen afterwards, so that the older image can't come last.
	baking: boolean,
	-- Whether it can't be baked, and the frame to try again, if that may help.
	failed: boolean,
	again: number?,
	-- How sharp it is to be, and how sharp it was when it was baked.
	sharp: number?,
	bakedSharp: number?,
	-- The levels its images are to be at, and the last frame that said so.
	ground: number,
	walls: number,
	seen: number,
}

export type Options = {
	-- The layer of the walls (CacheLayer.walls).
	walls: any,
	-- The map's size, in tiles.
	size: () -> (number, number),
	-- How many chunks to keep the images of, at most, when some are off the screen.
	limit: number,
	-- Lets a frame go by.
	pause: (() -> ())?,
	-- How many seconds of a frame to begin more chunks in, where the camera jumped to. One chunk a frame without it.
	jump: number?,
}

export type Floors = typeof(setmetatable(
	{} :: {
		ground: Baker,
		walls: Baker,
		options: Options,
		grid: ChunkGrid.ChunkGrid,
		wide: number,
		high: number,
		records: { [ChunkGrid.Chunk]: Record },
		frame: number,
		-- The level of the lowest layer of floor in a frame, and which frame's.
		lowest: number,
		lowestAt: number,
		-- The level of the last walls.
		highest: number,
		-- Whether chunks are being baked, which can take frames, and how many.
		busy: boolean,
		bakes: number,
		-- Whether the camera jumped, and not all that it sees is begun yet.
		jumped: boolean,
	},
	Floors
))

function Floors.new(ground: Baker, walls: Baker, options: Options): Floors
	return setmetatable({
		ground = ground,
		walls = walls,
		options = options,
		grid = ChunkGrid.new(0, 0, options.limit),
		wide = 0,
		high = 0,
		records = {},
		frame = 0,
		lowest = 0,
		lowestAt = -1,
		highest = 0,
		busy = false,
		bakes = 0,
		jumped = false,
	}, Floors)
end

local function drop(self: Floors, chunk: ChunkGrid.Chunk)
	self.ground:drop(chunk)
	self.walls:drop(chunk)
	self.records[chunk] = nil
end

-- Another map has other chunks.
local function resize(self: any)
	local wide, high = self.options.size()
	if wide == self.wide and high == self.high then
		return
	end
	self.wide, self.high = wide, high
	self:forget()
end

-- Drops every chunk's images: they are baked again as they are seen.
function Floors.forget(self: Floors)
	local old = self.records
	self.records = {}
	for chunk in old do
		drop(self, chunk)
	end
	self.ground:rest()
	self.walls:rest()
	self.grid = ChunkGrid.new(self.wide, self.high, self.options.limit)
end

local function newRecord(steps: { any }, ground: number, walls: number, sharp: number?): Record
	return {
		steps = steps,
		baked = {},
		begun = false,
		baking = false,
		failed = false,
		again = nil,
		sharp = sharp,
		bakedSharp = sharp,
		ground = ground,
		walls = walls,
		seen = -1,
	}
end

-- A step of the frame's list draws a chunk's layer, at a level. False if it isn't shown by an image. sharp is for a baker
-- whose images aren't always as sharp: another one than before has the chunk baked again.
function Floors.see(self: Floors, step: any, level: number, sharp: number?): boolean
	resize(self)
	local chunk = self.grid:at(step.x, step.y)
	local record = self.records[chunk]
	if record == nil then
		record = newRecord(step.chunk, level, level, sharp)
		self.records[chunk] = record
	end
	record.steps, record.sharp = step.chunk, sharp
	local again = record.again ~= nil and self.frame >= record.again
	if record.baked[step.layer.id + 1] ~= step or record.bakedSharp ~= sharp or again then
		self.grid:mark(step.x, step.y)
	end
	if step.layer == self.options.walls then
		record.walls, self.highest = level, level
		self.walls:place(chunk, level)
	elseif record.seen ~= self.frame then
		-- The layers come from the lowest up, each with all of its chunks.
		if self.lowestAt ~= self.frame then
			self.lowestAt, self.lowest = self.frame, level
		end
		record.seen = self.frame
		record.ground = self.lowest
		self.ground:place(chunk, self.lowest)
	end
	return not record.failed
end

local function bake(self: Floors, chunk: ChunkGrid.Chunk, record: Record)
	local walls = self.options.walls.id + 1
	local steps = table.clone(record.steps)
	-- Whatever becomes of it, these aren't tried again.
	local sharp = record.sharp
	record.baked, record.bakedSharp = steps, sharp
	local ground = {}
	for i, step in steps do
		if step and i ~= walls and step.list.count ~= 0 then
			table.insert(ground, step.list)
		end
	end
	local pause = self.options.pause
	local ok, lost = true, false
	if #ground > 0 then
		ok, lost = self.ground:bake(chunk, ground, pause, sharp)
	else
		self.ground:drop(chunk)
	end
	if ok and not lost then
		if steps[walls] and steps[walls].list.count ~= 0 then
			ok, lost = self.walls:bake(chunk, { steps[walls].list }, pause, sharp)
		else
			self.walls:drop(chunk)
		end
	end
	if self.records[chunk] ~= record then
		-- Another map was loaded meanwhile.
		self.ground:drop(chunk)
		self.walls:drop(chunk)
		return
	end
	record.failed = not ok or lost
	record.again = if ok then nil else self.frame + AGAIN
	if record.failed then
		self.ground:drop(chunk)
		self.walls:drop(chunk)
	else
		self.ground:place(chunk, record.ground)
		self.walls:place(chunk, record.walls)
	end
end

-- Whether there is a chunk in a box that was never baked, and could be.
local function bare(self: Floors, left: number, bottom: number, right: number, top: number): boolean
	local x1, y1, x2, y2 = self.grid:box(left, bottom, right, top)
	for y = y1, y2 do
		for x = x1, x2 do
			local record = self.records[self.grid:at(x, y)]
			if record ~= nil and not record.begun then
				return true
			end
		end
	end
	return false
end

local function start(self: Floors, chunk: ChunkGrid.Chunk, record: Record)
	record.begun, record.baking = true, true
	self.busy = true
	self.bakes += 1
	coroutine.wrap(function()
		local ok, why: any = pcall(function()
			bake(self, chunk, record)
		end)
		record.baking = false
		self.bakes -= 1
		self.busy = self.bakes > 0
		if not ok then
			record.failed = true
			error(why, 0)
		end
	end)()
end

-- A chunk's steps are there, though the frame that is to show them isn't over: its images are baked from now on, as if that frame was. They lie
-- where the last frame had others, until one shows them.
function Floors.early(self: Floors, steps: { any })
	resize(self)
	for _, step in steps do
		if step then
			local chunk = self.grid:at(step.x, step.y)
			if self.records[chunk] == nil then
				local record = newRecord(steps, self.lowest, self.highest, nil)
				self.records[chunk] = record
				self.grid:take(chunk)
				start(self, chunk, record)
			end
			return
		end
	end
end

-- Ends a frame that showed the box from (left, bottom) to (right, top), in world units: bakes a chunk, if one is due, or all
-- that have no image yet where the camera jumped to. Returns whether one was, and none is on the way.
function Floors.finish(self: Floors, left: number, bottom: number, right: number, top: number): boolean
	self.frame += 1
	resize(self)
	local jump = self.options.jump
	if jump ~= nil then
		local x, y = (left + right) / 2, (bottom + top) / 2
		self.jumped = bare(self, left, bottom, right, top) and (self.jumped or bare(self, x, y, x, y))
	end
	if self.busy and not self.jumped then
		return false
	end
	local began, baked = os.clock(), false
	repeat
		local due, gone = self.grid:update(left, bottom, right, top, 1)
		for _, chunk in gone do
			drop(self, chunk)
		end
		local chunk = due[1]
		if chunk == nil then
			break
		end
		baked = true
		local record = self.records[chunk]
		if record ~= nil and not record.baking then
			start(self, chunk, record)
		end
		self.jumped = self.jumped and bare(self, left, bottom, right, top)
	until not self.jumped or os.clock() - began > (jump :: number)
	return baked and not self.busy
end

return Floors
