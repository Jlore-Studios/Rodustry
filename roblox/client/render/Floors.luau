--!strict
-- Rodustry: original file (GPL-3.0).
-- Shows the floor's chunks, which the frame's draw list names as kept lists (FloorRenderer), as baked images: one of all
-- a chunk's layers of floor, and one of its walls, which the blocks' shadow lies between. A chunk is baked again when
-- one of its layers was drawn anew, one chunk a frame, the ones nearest the camera first (ChunkGrid).
--
-- Where the camera was put to another place, the chunk in its middle was never baked. Then all of those that it sees are, in one
-- frame as far as `jump` seconds go, so that the floor isn't black for longer than it must be.
--
-- What the camera sees from far above are many chunks, each small on the screen. Their images have half as many pixels to a side then, or a
-- quarter: all of a map of 330 by 330 tiles would take 850 MB, which no client has, and what there was no room for came as thousands of
-- sprites, high above the rest. One that is sharper than it need be stays while there is room for it.
--
-- A chunk that can't be baked, for lack of memory or of the right to read an image, is left to SpriteFrame, which shows
-- its sprites one by one. For lack of memory it is tried again now and then, and an image that is only not as sharp as it should be stays. What upstream draws between two layers of liquid (drawUnderwater's) shows over all of the
-- chunk's floor.
--
-- All the images of a frame's floor lie at one level, its lowest layer's, whether a chunk has that layer or not. The camera
-- sees neighbors at two levels a little from the side, and through the gap between them, a black line now and then.
local ChunkGrid = require("./ChunkGrid")

-- How many frames, or seconds, a chunk that there was no memory for waits until it is tried again: frames may be long then.
local AGAIN, AGAIN_SECONDS = 300, 5
-- How many pixels to a unit a chunk's image has, and at least. It has fewer only while it has as many as the screen, and all that are seen
-- would be more than the limit: sharper ones come back once they would fit with so much more of them.
local SHARP, LEAST, MORE = 4, 1, 1.2
-- A chunk's side, in world units.
local UNITS = ChunkGrid.CHUNK * 8
-- The level of what isn't shown: far below the ground.
local AWAY = -300000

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
	-- The last frame that it was seen in.
	at: number,
	-- Whether it is baked now. What changes meanwhile is seen afterwards, so that the older image can't come last.
	baking: boolean,
	-- Whether it can't be baked and has no image, and the frame and the time to try again, if that may help.
	failed: boolean,
	again: number?,
	againAt: number,
	-- What of the steps its images show.
	shown: { any },
	-- How sharp it is to be, whether whoever shows it has said so, and how sharp it was when it was baked.
	sharp: number?,
	said: boolean,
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
	-- How many chunks to keep the images of, at most, when some are off the screen. Less sharp ones count for less.
	limit: number,
	-- Lets a frame go by.
	pause: (() -> ())?,
	-- How many seconds of a frame to begin more chunks in, where the camera jumped to. One chunk a frame without it.
	jump: number?,
	-- Whether an image waits for the next frame before anything is drawn into it, for whom this one has enough to do.
	later: boolean?,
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
		-- Whether chunks are being baked, which can take frames, and how many.
		busy: boolean,
		bakes: number,
		-- Whether the camera jumped, and not all that it sees is begun yet.
		jumped: boolean,
		-- How sharp the images are to be that nobody says it of, whether that is by what is seen (finish), and whether a chunk was drawn
		-- (ChunkGrid.update).
		sharp: number,
		measured: boolean,
		drawn: (chunk: ChunkGrid.Chunk) -> boolean,
	},
	Floors
))

function Floors.new(ground: Baker, walls: Baker, options: Options): Floors
	local self: any = {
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
		busy = false,
		bakes = 0,
		jumped = false,
		sharp = SHARP,
		measured = false,
	}
	self.drawn = function(chunk: ChunkGrid.Chunk): boolean
		return self.records[chunk] ~= nil
	end
	return setmetatable(self, Floors) :: any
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

-- Keeps the images of so many chunks from now on.
function Floors.keeps(self: Floors, limit: number)
	self.options.limit, self.grid.limit = limit, limit
end

-- A step of the frame's list draws a chunk's layer, at a level. False if it isn't shown by an image. sharp is for a baker
-- whose images aren't always as sharp: another one than before has the chunk baked again.
function Floors.see(self: Floors, step: any, level: number, sharp: number?): boolean
	resize(self)
	local chunk = self.grid:at(step.x, step.y)
	local record, said = self.records[chunk], sharp ~= nil
	if not said then
		sharp = self.sharp
		local before = if record ~= nil then record.bakedSharp else nil
		if before ~= nil and before > self.sharp and self.grid.weight <= self.options.limit then
			sharp = before
		end
	end
	if record == nil then
		record = {
			steps = step.chunk,
			baked = {},
			begun = false,
			baking = false,
			failed = false,
			again = nil,
			againAt = 0,
			shown = {},
			sharp = sharp,
			said = said,
			bakedSharp = sharp,
			ground = level,
			walls = level,
			seen = -1,
			at = -1,
		}
		self.records[chunk] = record
	end
	record.steps, record.sharp, record.at = step.chunk, sharp, self.frame
	local again = record.again ~= nil and (self.frame >= record.again or os.clock() >= record.againAt)
	if record.baked[step.layer.id + 1] ~= step or record.bakedSharp ~= sharp or again then
		self.grid:mark(step.x, step.y)
	end
	if step.layer == self.options.walls then
		record.walls = level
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

-- Whether a chunk's images show just these steps: those of the walls, or all others.
local function shows(record: Record, steps: { any }, walls: number, ofWalls: boolean): boolean
	for i, step in steps do
		if (i == walls) == ofWalls and record.shown[i] ~= step then
			return false
		end
	end
	return true
end

local function show(record: Record, steps: { any }, walls: number, ofWalls: boolean)
	for i, step in steps do
		if (i == walls) == ofWalls then
			record.shown[i] = step
		end
	end
end

local function bake(self: Floors, chunk: ChunkGrid.Chunk, record: Record)
	local walls = self.options.walls.id + 1
	local steps = table.clone(record.steps)
	-- Whatever becomes of it, these aren't tried again.
	local sharp = record.sharp
	record.baked, record.bakedSharp = steps, sharp
	local weight = chunk.weight
	if self.measured then
		self.grid:weigh(chunk, ((sharp or SHARP) / SHARP) ^ 2)
	end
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
		show(record, steps, walls, false)
		if steps[walls] and steps[walls].list.count ~= 0 then
			ok, lost = self.walls:bake(chunk, { steps[walls].list }, pause, sharp)
		else
			self.walls:drop(chunk)
		end
		if ok and not lost then
			show(record, steps, walls, true)
		end
	end
	if self.records[chunk] ~= record then
		-- Another map was loaded meanwhile.
		self.ground:drop(chunk)
		self.walls:drop(chunk)
		return
	end
	if not ok then
		self.grid:weigh(chunk, weight)
	end
	-- Without memory for new images the old ones stay, unless they show what isn't there any more.
	record.failed = lost or (not ok and not (shows(record, steps, walls, false) and shows(record, steps, walls, true)))
	record.again = if ok then nil else self.frame + AGAIN
	record.againAt = os.clock() + AGAIN_SECONDS
	if record.failed then
		table.clear(record.shown)
		self.ground:drop(chunk)
		self.walls:drop(chunk)
	else
		self.ground:place(chunk, record.ground)
		self.walls:place(chunk, record.walls)
	end
end

-- How sharp the images are to be of a view so many chunks wide and high, with so many of the screen's pixels to a unit. more: of so many times
-- as much of it.
local function sharpness(self: Floors, wide: number, high: number, pixels: number, more: number): number
	-- On average it touches one more each way than fit into it.
	local seen = math.min(wide + 1, self.grid.width) * math.min(high + 1, self.grid.height) * more
	local sharp = SHARP
	while sharp > LEAST and sharp / 2 >= pixels and seen * (sharp / SHARP) ^ 2 > self.options.limit do
		sharp /= 2
	end
	return sharp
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
	if not record.begun and not record.said then
		-- How much is seen is only known since the frame's end.
		record.sharp = self.sharp
	end
	record.begun, record.baking = true, true
	self.busy = true
	self.bakes += 1
	coroutine.wrap(function()
		local ok, why: any = pcall(function()
			if self.options.later and self.options.pause ~= nil then
				self.options.pause()
			end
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

-- Hides the chunks that the last frame didn't show, though the camera sees where they are (Camera.detail). They are back as they are seen
-- again.
function Floors.hide(self: Floors)
	for chunk, record in self.records do
		if record.at ~= self.frame then
			self.ground:place(chunk, AWAY)
			self.walls:place(chunk, AWAY)
		end
	end
	self.frame += 1
end

-- Ends a frame that showed the box from (left, bottom) to (right, top), in world units: bakes a chunk, if one is due, or all
-- that have no image yet where the camera jumped to, unless calm: something is there without them. pixels: how many of the
-- screen's go to a unit, without which all are as sharp as can be. Returns whether one was, and none is on the way.
function Floors.finish(
	self: Floors,
	left: number,
	bottom: number,
	right: number,
	top: number,
	pixels: number?,
	calm: boolean?
): boolean
	self.frame += 1
	resize(self)
	if pixels ~= nil then
		local wide, high = (right - left) / UNITS, (top - bottom) / UNITS
		self.measured = true
		local least = sharpness(self, wide, high, pixels, 1)
		self.sharp = math.min(least, math.max(self.sharp, sharpness(self, wide, high, pixels, MORE)))
	end
	local jump = self.options.jump
	if calm then
		self.jumped = false
	elseif jump ~= nil then
		local x, y = (left + right) / 2, (bottom + top) / 2
		self.jumped = bare(self, left, bottom, right, top) and (self.jumped or bare(self, x, y, x, y))
	end
	if self.busy and not self.jumped then
		return false
	end
	local began, baked = os.clock(), false
	repeat
		local due, gone = self.grid:update(left, bottom, right, top, 1, self.drawn)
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
