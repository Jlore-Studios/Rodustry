--!strict
-- Rodustry: original file (GPL-3.0).
-- Images on the screen, each baked from draw lists: the map editor's floor (Charts), and lists that are kept (Sheets).
-- What shows one of them asks for it by its key, whatever that is.
--
-- A client has 80 MB for all the images it can edit. So one shows its image only until Roblox has made content of it that
-- can't be edited, which is free, and those that share a room take a part of the 80 together.
local AssetService = game:GetService("AssetService")

local Assets = require("./Assets")
local FloorBaker = require("./FloorBaker")
local Sources = require("./Sources")

local Prints = {}
Prints.__index = Prints

-- How many pixels the images of a room can have, at most, that can still be edited: 20 MB.
local PIXELS = 5000000
-- How many frames an image stays under the content that takes its place, which Roblox may need some to load.
local OVERLAP = 10

-- What is shown (Backend's object): an image, and then content made of it that can't be edited. under is what that covers
-- at first.
export type Picture = { Size: Vector2, content: Content, image: EditableImage?, under: Picture? }

-- What the images have together: their pixels, and how many are about to go.
export type Room = { pixels: number, settling: number }

export type Prints = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		sources: Sources.Sources,
		room: Room,
		wait: (() -> ())?,
		pictures: { [any]: Picture },
		-- Images that another took the place of, which may still be on the screen until the next frame.
		old: { EditableImage },
	},
	Prints
))

function Prints.room(): Room
	return { pixels = 0, settling = 0 }
end

-- wait lets a frame go by (task.wait).
function Prints.new(assets: Assets.Assets, sources: Sources.Sources, room: Room, wait: (() -> ())?): Prints
	return setmetatable({
		assets = assets,
		sources = sources,
		room = room,
		wait = wait,
		pictures = {},
		old = {},
	}, Prints)
end

-- Puts content that can't be edited in the place of an image. Takes some frames, in which it can be baked again, or go.
-- The image is this one's to free, then.
local function settle(self: Prints, key: any, picture: Picture, image: EditableImage)
	local ok, result, content = pcall(function(): (any, any)
		return AssetService:CreateDataModelContentAsync(picture.content)
	end)
	local made = ok and result == Enum.CreateContentResult.Success
	if made and self.pictures[key] == picture then
		local fixed: Picture = { Size = picture.Size, content = content, image = nil, under = picture }
		self.pictures[key] = fixed
		for _ = 1, OVERLAP do
			task.wait()
		end
		fixed.under = nil
	end
	self.room.settling -= 1
	if self.pictures[key] == picture then
		-- Where nothing else can be, it keeps its image.
		picture.image = image
	else
		table.insert(self.old, image)
	end
end

-- Bakes lists into the image of a key, which is so many units wide and high, with fine pixels to a unit, from its top
-- left in the lists. The rest is as FloorBaker.paint has it. Returns whether it could, which takes memory, and whether
-- some sprite has an image that can't be read.
function Prints.bake(
	self: Prints,
	key: any,
	lists: { any },
	left: number,
	top: number,
	units: number,
	fine: number,
	pause: (() -> ())?,
	order: { number }?
): (boolean, boolean)
	local side, room = units * fine, self.room
	while self.wait ~= nil and room.settling > 0 and room.pixels + side * side > PIXELS do
		self.wait()
	end
	local image = FloorBaker.newImage(side, side)
	if image == nil then
		return false, false
	end
	room.pixels += side * side
	local lost = FloorBaker.paint(image, lists, left, top, fine, self.assets, self.sources, pause, order)
	self:drop(key)
	local picture: Picture =
		{ Size = Vector2.new(side, side), content = Content.fromObject(image), image = nil, under = nil }
	self.pictures[key] = picture
	room.settling += 1
	task.spawn(settle :: any, self, key, picture, image)
	return true, lost
end

function Prints.get(self: Prints, key: any): Picture?
	return self.pictures[key]
end

function Prints.drop(self: Prints, key: any)
	local picture: Picture? = self.pictures[key]
	if picture ~= nil then
		self.pictures[key] = nil
		if picture.image ~= nil then
			table.insert(self.old, picture.image)
		end
	end
end

-- Frees what the last frame may still have shown, and this one doesn't.
function Prints.sweep(self: Prints)
	for _, image in self.old do
		self.room.pixels -= image.Size.X * image.Size.Y
		image:Destroy()
	end
	table.clear(self.old)
end

return Prints
