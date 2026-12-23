--!strict
-- Rodustry: original file (GPL-3.0).
-- The floor on the screen, as the map editor shows it: each of its chunks as baked images, one of the floor and one of
-- the walls, where one by one its tiles would be tens of thousands of sprites. Floors says which chunks to bake, and
-- when, as in the world. SpriteFrame shows the images, cut to the editor's view.
--
-- An image is as sharp as the zoom has use for: from half a pixel to a unit up to upstream's four, 32 to a tile. So all
-- of a large map has no more pixels than a small part of it.
local Assets = require("./Assets")
local ChunkGrid = require("./ChunkGrid")
local FloorBaker = require("./FloorBaker")
local Floors = require("./Floors")
local Sources = require("./Sources")

local Charts = {}
Charts.__index = Charts

local UNITS = ChunkGrid.CHUNK * 8
-- How sharp an image can be, in pixels to a unit.
local BLUNTEST, SHARPEST = 0.5, 4
-- How many chunks to keep the images of, at most, when some are out of the view.
local CHUNKS = 16
-- How long a frame may go on making them, in seconds. A large map has hundreds.
local BUDGET = 0.01
-- How many frames after the floor was last seen its images go.
local KEEP = 120

-- Holds the images of the floor or of the walls, and notes which one a step is to show.
local Baker = {}
Baker.__index = Baker

type Baker = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		sources: Sources.Sources,
		images: { [ChunkGrid.Chunk]: EditableImage },
		-- Images that another took the place of, which may still be on the screen until the next frame.
		old: { EditableImage },
		placed: EditableImage?,
	},
	Baker
))

local function newBaker(assets: Assets.Assets, sources: Sources.Sources): Baker
	return setmetatable({
		assets = assets,
		sources = sources,
		images = {},
		old = {},
		placed = nil :: EditableImage?,
	}, Baker)
end

function Baker.bake(
	self: Baker,
	chunk: ChunkGrid.Chunk,
	lists: { any },
	pause: (() -> ())?,
	sharp: number?
): (boolean, boolean)
	local fine = sharp or SHARPEST
	local image = FloorBaker.newImage(UNITS * fine, UNITS * fine)
	if image == nil then
		return false, false
	end
	local x, y = ChunkGrid.center(chunk)
	local lost = FloorBaker.paint(image, lists, x - UNITS / 2, y + UNITS / 2, fine, self.assets, self.sources, pause)
	self:drop(chunk)
	self.images[chunk] = image
	return true, lost
end

function Baker.place(self: Baker, chunk: ChunkGrid.Chunk, _level: number)
	self.placed = self.images[chunk]
end

function Baker.drop(self: Baker, chunk: ChunkGrid.Chunk)
	local image: EditableImage? = self.images[chunk]
	if image then
		self.images[chunk] = nil
		table.insert(self.old, image)
	end
end

function Baker.sweep(self: Baker)
	for _, image in self.old do
		image:Destroy()
	end
	table.clear(self.old)
end

export type Charts = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		sources: Sources.Sources,
		version: number,
		ground: Baker,
		walls: Baker,
		-- None until the floor is first seen.
		floors: Floors.Floors?,
		make: () -> Floors.Floors,
		-- What the view shows of the world since the last frame's end: left, bottom, right and top. Whether it does.
		view: { number },
		seen: boolean,
		-- How many frames ago it last did, or KEEP if there are no images.
		idle: number,
		-- When the making of images began, or went on in another frame.
		began: number,
	},
	Charts
))

-- walls: the layer of the walls (CacheLayer.walls), which the game makes as it loads. size: the map's, in tiles. pause
-- lets a frame go by (task.wait).
function Charts.new(
	assets: Assets.Assets,
	sources: Sources.Sources,
	walls: () -> any,
	size: () -> (number, number),
	pause: (() -> ())?
): Charts
	local ground, wall = newBaker(assets, sources), newBaker(assets, sources)
	local self: any
	self = {
		assets = assets,
		sources = sources,
		version = assets.version,
		ground = ground,
		walls = wall,
		floors = nil :: Floors.Floors?,
		make = function(): Floors.Floors
			return Floors.new(ground :: any, wall :: any, {
				walls = walls(),
				size = size,
				limit = CHUNKS,
				pause = function()
					if pause ~= nil and os.clock() - self.began > BUDGET then
						pause()
						self.began = os.clock()
					end
				end,
			})
		end,
		view = { 0, 0, 0, 0 },
		seen = false,
		idle = KEEP,
		began = 0,
	}
	return setmetatable(self, Charts) :: any
end

-- SpriteFrame's Charts.see. A transform that turns or mirrors the floor, which nothing upstream does, gets its sprites.
function Charts.see(
	self: Charts,
	step: any,
	transform: { number },
	box: { number }
): (boolean, any?, number, number, number, number)
	local across, up = transform[1], transform[5]
	if transform[2] ~= 0 or transform[4] ~= 0 or not (across > 0 and up > 0) then
		return false, nil, 0, 0, 0, 0
	end
	local view = self.view
	view[1], view[2] = (box[1] - transform[7]) / across, (box[2] - transform[8]) / up
	view[3], view[4] = (box[3] - transform[7]) / across, (box[4] - transform[8]) / up
	self.seen = true

	local sharp = BLUNTEST
	while sharp < math.max(across, up) and sharp < SHARPEST do
		sharp *= 2
	end
	self.ground.placed, self.walls.placed = nil, nil
	local floors = self.floors or self.make()
	self.floors = floors
	if not floors:see(step, 0, sharp) then
		return false, nil, 0, 0, 0, 0
	end
	local x, y = ChunkGrid.center(step)
	return true,
		self.ground.placed or self.walls.placed,
		x * across + transform[7],
		y * up + transform[8],
		UNITS * across,
		UNITS * up
end

-- Ends a frame of the screen's.
function Charts.finish(self: Charts)
	self.ground:sweep()
	self.walls:sweep()
	local floors = self.floors
	if floors == nil then
		return
	end
	if self.version ~= self.assets.version then
		-- What was made without an image may have one now.
		self.version = self.assets.version
		self.sources:retry()
		floors:forget()
	end
	if self.seen then
		self.seen, self.idle = false, 0
		local view = self.view
		if not floors.busy then
			self.began = os.clock()
		end
		while floors:finish(view[1], view[2], view[3], view[4]) do
			if os.clock() - self.began > BUDGET then
				break
			end
		end
	elseif self.idle < KEEP then
		self.idle += 1
		if self.idle == KEEP then
			floors:forget()
		end
	end
end

return Charts
