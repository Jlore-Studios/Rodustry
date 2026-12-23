--!strict
-- Rodustry: original file (GPL-3.0).
-- The floor on the screen, as the map editor shows it: each of its chunks as baked images, one of the floor and one of
-- the walls, where one by one its tiles would be tens of thousands of sprites. Floors says which chunks to bake, and
-- when, as in the world. SpriteFrame shows the images, cut to the editor's view.
--
-- An image is as sharp as the zoom has use for: from half a pixel to a unit up to upstream's four, 32 to a tile. So all
-- of a large map has no more pixels than a small part of it.
local AssetService = game:GetService("AssetService")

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

-- How many pixels the images can have, at most, that can still be edited. A client has 80 MB for all it can edit, and
-- these take 20 of them.
local PIXELS = 5000000
-- How many frames an image stays under the content that takes its place, which Roblox may need some to load.
local OVERLAP = 10

-- What a chunk shows (Backend's object): an image, and then content made of it that can't be edited, which is free. under
-- is what that covers at first.
type Picture = { Size: Vector2, content: Content, image: EditableImage?, under: Picture? }

-- What the images of the floor and the walls have together: their pixels, and how many are about to go.
type Room = { pixels: number, settling: number }

-- Holds the images of the floor or of the walls, and notes which one a step is to show.
local Baker = {}
Baker.__index = Baker

type Baker = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		sources: Sources.Sources,
		room: Room,
		wait: (() -> ())?,
		pictures: { [ChunkGrid.Chunk]: Picture },
		-- Images that another took the place of, which may still be on the screen until the next frame.
		old: { EditableImage },
		placed: Picture?,
	},
	Baker
))

local function newBaker(assets: Assets.Assets, sources: Sources.Sources, room: Room, wait: (() -> ())?): Baker
	return setmetatable({
		assets = assets,
		sources = sources,
		room = room,
		wait = wait,
		pictures = {},
		old = {},
		placed = nil :: Picture?,
	}, Baker)
end

-- Puts content that can't be edited in the place of a chunk's image. Takes some frames, in which the chunk can be baked
-- again, or go. The image is this one's to free, then.
local function settle(self: Baker, chunk: ChunkGrid.Chunk, picture: Picture, image: EditableImage)
	local ok, result, content = pcall(function(): (any, any)
		return AssetService:CreateDataModelContentAsync(picture.content)
	end)
	local made = ok and result == Enum.CreateContentResult.Success
	if made and self.pictures[chunk] == picture then
		local fixed: Picture = { Size = picture.Size, content = content, image = nil, under = picture }
		self.pictures[chunk] = fixed
		for _ = 1, OVERLAP do
			task.wait()
		end
		fixed.under = nil
	end
	self.room.settling -= 1
	if self.pictures[chunk] == picture then
		-- Where nothing else can be, the chunk keeps its image.
		picture.image = image
	else
		table.insert(self.old, image)
	end
end

function Baker.bake(
	self: Baker,
	chunk: ChunkGrid.Chunk,
	lists: { any },
	pause: (() -> ())?,
	sharp: number?
): (boolean, boolean)
	local fine = sharp or SHARPEST
	local side, room = UNITS * fine, self.room
	while self.wait ~= nil and room.settling > 0 and room.pixels + side * side > PIXELS do
		self.wait()
	end
	local image = FloorBaker.newImage(side, side)
	if image == nil then
		return false, false
	end
	room.pixels += side * side
	local x, y = ChunkGrid.center(chunk)
	local lost = FloorBaker.paint(image, lists, x - UNITS / 2, y + UNITS / 2, fine, self.assets, self.sources, pause)
	self:drop(chunk)
	local picture: Picture =
		{ Size = Vector2.new(side, side), content = Content.fromObject(image), image = nil, under = nil }
	self.pictures[chunk] = picture
	room.settling += 1
	task.spawn(settle :: any, self, chunk, picture, image)
	return true, lost
end

function Baker.place(self: Baker, chunk: ChunkGrid.Chunk, _level: number)
	self.placed = self.pictures[chunk]
end

function Baker.drop(self: Baker, chunk: ChunkGrid.Chunk)
	local picture: Picture? = self.pictures[chunk]
	if picture ~= nil then
		self.pictures[chunk] = nil
		if picture.image ~= nil then
			table.insert(self.old, picture.image)
		end
	end
end

-- Floors' word for having no chunks left: there is nothing here to keep for the next.
function Baker.rest(_self: Baker) end

function Baker.sweep(self: Baker)
	for _, image in self.old do
		self.room.pixels -= image.Size.X * image.Size.Y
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
	local room: Room = { pixels = 0, settling = 0 }
	local ground, wall = newBaker(assets, sources, room, pause), newBaker(assets, sources, room, pause)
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
): (boolean, any?, number, number, number, number, any?)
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
	local placed = self.ground.placed or self.walls.placed
	return true,
		placed,
		x * across + transform[7],
		y * up + transform[8],
		UNITS * across,
		UNITS * up,
		if placed ~= nil then placed.under else nil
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
