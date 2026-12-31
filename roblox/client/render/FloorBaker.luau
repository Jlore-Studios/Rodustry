--!strict
-- Rodustry: original file (GPL-3.0).
-- Bakes the floor: each chunk's draws (draw lists of sprites) become one image on one part. Floors says which chunks,
-- and what they draw.
--
-- A sprite whose pixels can't be read (Sources) leaves its place in the chunk clear.
--
-- A client has 80 MB for all the images and meshes it can edit, and a chunk's image takes 3.5 of them. So a chunk is drawn
-- into one of a few canvases, and shows that only until Roblox has made content of it that can't be edited, which is free. That
-- content has a limit of its own, though: a chunk that is far off is made smaller (Floors says how sharp), and shows a small image.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require("./Assets")
local Breaks = require("../Breaks")
local ChunkGrid = require("./ChunkGrid")
local Editable = require("./Editable")
local Sources = require("./Sources")
local Space = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Space")) :: any
local TopFace = require("./TopFace")

local FloorBaker = {}
FloorBaker.__index = FloorBaker

-- Pixels to a world unit in a baked image: upstream's 32 pixels to a tile. A chunk is 960 pixels across.
local PIXELS_PER_UNIT = 4
local TILE = 8
-- How thick a chunk's part is, in studs (PartBackend's).
local THICKNESS = 0.001
-- A sprite's color if it has its image's own, but for the lowest bit of its alpha, which a color as a float loses.
local WHITE, LOST = 0xffffffff, 0x01000000
-- How many sprites to draw before a frame gets to go by. Where a frame is longer than LONG, in seconds, it has as many of those as go into a
-- part of it (Breaks.shareOf): there are few of them, and the camera moves on over ground that isn't there yet.
local AT_ONCE, LONG = 500, 1 / 40

-- How many canvases there are at most, while each can be given back.
local CANVASES = 6
-- How many frames a chunk's canvas stays under what takes its place, which Roblox may need some to load. After as many seconds
-- so few are enough: where frames are long, others wait for the canvas.
local OVERLAP, OVERLAP_SECONDS, OVERLAP_LEAST = 10, 1 / 6, 3

type Floor = {
	-- The canvas it shows, if it still does. While settling, that isn't the floor's to give back.
	image: EditableImage?,
	settling: boolean,
	gone: boolean,
	part: Part,
	decal: Decal,
	level: number,
}

-- The canvases that no chunk shows, how many there are in all, and how many come back by themselves: they are drawn into, or shown only
-- until what stays has been made of them. small: how many canvases the small images are worth that go by themselves too.
export type Canvases = { free: { EditableImage }, count: number, coming: number, small: number, most: number }

export type FloorBaker = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		folder: Folder,
		sources: Sources.Sources,
		floors: { [ChunkGrid.Chunk]: Floor },
		canvases: Canvases,
	},
	FloorBaker
))

-- most: how many there may be, while each can be given back.
function FloorBaker.canvases(most: number?): Canvases
	return { free = {}, count = 0, coming = 0, small = 0, most = most or CANVASES }
end

-- sources: what others read their pixels with, to share them. canvases: another baker's, to share them too.
function FloorBaker.new(
	assets: Assets.Assets,
	parent: Instance,
	sources: Sources.Sources?,
	canvases: Canvases?
): FloorBaker
	local folder = Instance.new("Folder")
	folder.Name = "Floor"
	folder.Parent = parent
	return setmetatable({
		assets = assets,
		folder = folder,
		sources = sources or Sources.new(assets),
		floors = {},
		canvases = canvases or FloorBaker.canvases(),
	}, FloorBaker)
end

function FloorBaker.newImage(width: number, height: number): EditableImage?
	-- With no memory left for it, Roblox gives none.
	return Editable.new(width, height)
end

-- The parts of sprites that lists show.
local function partsOf(lists: { any }, order: { number }?): { Sources.Part }
	local parts: { Sources.Part } = {}
	for _, kept in lists do
		local list = if kept.packed ~= nil then kept:open() else kept
		for n = 1, if order ~= nil then #order else list.count do
			local i = if order ~= nil then order[n] else n - 1
			local texture = if list:kind(i) == list.SPRITE then list:source(i) else nil
			if texture ~= nil then
				local u, v, u2, v2 = list:uv(i)
				local _, _, width, height = list:rect(i)
				if width < 0 then
					u, u2 = u2, u
				end
				if height < 0 then
					v, v2 = v2, v
				end
				table.insert(parts, { name = texture.name, u = u, v = v, u2 = u2, v2 = v2 })
			end
		end
	end
	return parts
end

-- Draws finished draw lists into an image, one over the other, over what it had. Its top left is at (left, top) of the
-- world, and sharp is how many of its pixels go to a unit. Yields when it meets a sprite for the first time, and calls
-- pause now and then, which can say how long that frame was. Returns whether some sprite has an image that can't be read.
function FloorBaker.paint(
	image: EditableImage,
	lists: { any },
	left: number,
	top: number,
	sharp: number,
	assets: Assets.Assets,
	sources: Sources.Sources,
	pause: (() -> number?)?,
	order: { number }?
): boolean
	local lost, drawn = false, 0
	local since, length = os.clock(), 0
	image:DrawRectangle(Vector2.zero, image.Size, Color3.new(), 1, Enum.ImageCombineType.Overwrite)
	-- Upstream's Blending.normal. Roblox's AlphaBlend would leave holes in the floor under each half clear pixel.
	local how = { CombineType = Enum.ImageCombineType.BlendSourceOver, SamplingMode = Enum.ResamplerMode.Pixelated }
	-- The first sprite that was never met has all of them read.
	local others: (() -> { Sources.Part })? = nil
	others = function(): { Sources.Part }
		others = nil
		return partsOf(lists, order)
	end
	for _, kept in lists do
		local list = if kept.packed ~= nil then kept:open() else kept
		for n = 1, if order ~= nil then #order else list.count do
			local i = if order ~= nil then order[n] else n - 1
			local texture = if list:kind(i) == list.SPRITE then list:source(i) else nil
			if texture == nil then
				continue
			end
			if texture.name == "white" then
				-- The one white pixel: a rectangle.
				local x, y, width, height, turn = list:rect(i)
				if turn % 90 ~= 0 then
					continue
				elseif turn % 180 ~= 0 then
					width, height = height, width
				end
				local red, green, blue, alpha = list.components(list:color(i))
				local wide, tall = math.abs(width) * sharp, math.abs(height) * sharp
				image:DrawRectangle(
					Vector2.new((x - left) * sharp - wide / 2, (top - y) * sharp - tall / 2),
					Vector2.new(wide, tall),
					Color3.fromRGB(red, green, blue),
					1 - alpha / 255,
					Enum.ImageCombineType.BlendSourceOver
				)
				continue
			end
			local u, v, u2, v2 = list:uv(i)
			local x, y, width, height, rotation = list:rect(i)
			if width < 0 then
				width, u, u2 = -width, u2, u
			end
			if height < 0 then
				height, v, v2 = -height, v2, v
			end
			local color = list:color(i)
			local source
			if bit32.bor(color, LOST) == WHITE then
				source = sources:get(texture.name, u, v, u2, v2, others)
			else
				local red, green, blue, alpha = list.components(color)
				source = sources:tinted(texture.name, u, v, u2, v2, red, green, blue, alpha, others)
			end
			if source == nil then
				lost = lost or assets:get(texture.name) ~= nil
				continue
			end
			-- The image's y goes down, so a counterclockwise turn is a negative one.
			image:DrawImageTransformed(
				Vector2.new((x - left) * sharp, (top - y) * sharp),
				Vector2.new(width * sharp / source.Size.X, height * sharp / source.Size.Y),
				-rotation,
				source,
				how
			)
			drawn += 1
			if
				pause ~= nil
				and drawn % AT_ONCE == 0
				and os.clock() - since >= (if length > LONG then Breaks.shareOf(0, length) else 0)
			then
				length = pause() or 0
				since = os.clock()
			end
		end
	end
	return lost
end

-- A canvas to draw into, or nil if there is no memory for one. Waits for one that comes back, if there are many or no more can be: where
-- the camera jumps, more chunks begin in a frame than there are canvases. Where none comes, each chunk keeps its own. It waits for small
-- images to go too, if they take half as much as all canvases may.
local function take(self: FloorBaker, pixels: number, pause: (() -> ())?): EditableImage?
	local canvases = self.canvases
	while true do
		local crowded = pause ~= nil and canvases.small >= canvases.most / 2
		local image = if crowded then nil else table.remove(canvases.free)
		local waits = pause ~= nil and canvases.coming > 0
		if image == nil and not crowded and (not waits or canvases.count < canvases.most) then
			image = FloorBaker.newImage(pixels, pixels)
			if image ~= nil then
				canvases.count += 1
			elseif not waits then
				return nil
			end
		end
		if image ~= nil then
			canvases.coming += 1
			return image
		end
		(pause :: () -> ())()
	end
end

-- How much of a canvas an image takes, and whether it is one.
local function worth(image: EditableImage): number
	return (image.Size.X / (ChunkGrid.CHUNK * TILE * PIXELS_PER_UNIT)) ^ 2
end

local function isCanvas(image: EditableImage): boolean
	return worth(image) == 1
end

local function free(self: FloorBaker, image: EditableImage)
	if isCanvas(image) then
		self.canvases.count -= 1
	end
	image:Destroy()
end

-- Gives back an image that no chunk shows any more: a canvas is another chunk's next.
local function giveBack(self: FloorBaker, image: EditableImage)
	if isCanvas(image) then
		table.insert(self.canvases.free, image)
	else
		image:Destroy()
	end
end

-- What a canvas has, with so many pixels to a side, or nil if there is no memory for it. By halves: each pixel is the mean of four then,
-- as in the smaller pictures that Roblox makes of any image to show it from afar.
local function shrunk(self: FloorBaker, canvas: EditableImage, pixels: number): EditableImage?
	local how = { CombineType = Enum.ImageCombineType.Overwrite, SamplingMode = Enum.ResamplerMode.Default }
	local from, side = canvas, canvas.Size.X
	while side > pixels do
		side /= 2
		local image = FloorBaker.newImage(side, side)
		while image == nil and #self.canvases.free > 0 do
			-- A canvas that nobody needs now takes the room of four of these or more.
			free(self, table.remove(self.canvases.free) :: EditableImage)
			image = FloorBaker.newImage(side, side)
		end
		if image ~= nil then
			image:DrawImageTransformed(Vector2.new(side / 2, side / 2), Vector2.new(0.5, 0.5), 0, from, how)
		end
		if from ~= canvas then
			from:Destroy()
		end
		if image == nil then
			return nil
		end
		from = image
	end
	return from
end

local function decalOf(part: Part, content: Content): Decal
	local decal = Instance.new("Decal")
	decal.Face = Enum.NormalId.Top
	decal.TextureContent = content
	decal.Parent = part
	return decal
end

-- Puts content that can't be edited in the place of a chunk's canvas, and gives the canvas back. Takes some frames, in
-- which the chunk can be baked again, or go.
local function settle(self: FloorBaker, floor: Floor, image: EditableImage)
	floor.settling = true
	if not isCanvas(image) then
		self.canvases.small += worth(image)
	end
	local ok, result, content = pcall(function(): (any, any)
		return AssetService:CreateDataModelContentAsync(Content.fromObject(image))
	end)
	local made = ok and result == Enum.CreateContentResult.Success
	if made and floor.image == image and not floor.gone then
		local before = floor.decal
		floor.decal = decalOf(floor.part, content)
		local since = os.clock()
		for i = 1, OVERLAP do
			task.wait()
			if i >= OVERLAP_LEAST and os.clock() - since >= OVERLAP_SECONDS then
				break
			end
		end
		before:Destroy()
	end
	if isCanvas(image) then
		self.canvases.coming -= 1
	else
		self.canvases.small -= worth(image)
	end
	if floor.gone then
		free(self, image)
	elseif floor.image ~= image then
		giveBack(self, image)
	else
		floor.settling = false
		if made then
			floor.image = nil
			giveBack(self, image)
		end
	end
end

-- Bakes a chunk from finished draw lists, one over the other, whose sprites are at world positions. Yields when it meets
-- a sprite for the first time, and calls pause now and then. The chunk shows what it did until all is drawn. Returns
-- whether it could (with no memory for the image it leaves the chunk as it was), and whether some sprite has an image
-- that can't be read. sharp: how many pixels the chunk is to have to a unit, PIXELS_PER_UNIT without it.
function FloorBaker.bake(
	self: FloorBaker,
	chunk: ChunkGrid.Chunk,
	lists: { any },
	pause: (() -> ())?,
	sharp: number?
): (boolean, boolean)
	local units = ChunkGrid.CHUNK * TILE
	local pixels = units * PIXELS_PER_UNIT
	local centerX, centerY = ChunkGrid.center(chunk)
	local left, top = centerX - units / 2, centerY + units / 2

	local canvas = take(self, pixels, pause)
	if canvas == nil then
		return false, false
	end
	local ok, lost: any =
		pcall(FloorBaker.paint, canvas, lists, left, top, PIXELS_PER_UNIT, self.assets, self.sources, pause)
	local image = if ok then shrunk(self, canvas, units * (sharp or PIXELS_PER_UNIT)) else nil
	if image ~= canvas then
		self.canvases.coming -= 1
		giveBack(self, canvas)
	end
	if not ok then
		error(lost, 0)
	end
	if image == nil then
		return false, false
	end

	local floor = self.floors[chunk]
	if floor ~= nil then
		if floor.image ~= nil and not floor.settling then
			giveBack(self, floor.image)
		end
		floor.image = image
		floor.decal.TextureContent = Content.fromObject(image)
	else
		local part = Instance.new("Part")
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(units * Space.STUDS_PER_UNIT, THICKNESS, units * Space.STUDS_PER_UNIT)
		local x, z = Space.toStuds(centerX, centerY)
		part.CFrame = CFrame.new(x, 0, z) * TopFace.IMAGE
		local new: Floor = {
			image = image,
			settling = false,
			gone = false,
			part = part,
			decal = decalOf(part, Content.fromObject(image)),
			level = 0,
		}
		part.Parent = self.folder
		self.floors[chunk] = new
		floor = new
	end
	task.spawn(settle :: any, self, floor, image)
	return true, lost
end

-- Puts a chunk's image at a level (Levels), if there is one.
function FloorBaker.place(self: FloorBaker, chunk: ChunkGrid.Chunk, level: number)
	local floor = self.floors[chunk]
	if floor ~= nil and floor.level ~= level then
		floor.level = level
		local x, z = Space.toStuds(ChunkGrid.center(chunk))
		if level * Space.LEVEL_HEIGHT < -Space.HIGHEST then
			-- One that waits, out of the camera's view.
			x += Space.ASIDE
		end
		floor.part.CFrame = CFrame.new(x, level * Space.LEVEL_HEIGHT, z) * TopFace.IMAGE
	end
end

-- Frees a chunk's image.
function FloorBaker.drop(self: FloorBaker, chunk: ChunkGrid.Chunk)
	local floor = self.floors[chunk]
	if floor ~= nil then
		self.floors[chunk] = nil
		floor.gone = true
		floor.part:Destroy()
		if floor.image ~= nil and not floor.settling then
			free(self, floor.image)
		end
	end
end

-- Frees the canvases that no chunk shows.
function FloorBaker.rest(self: FloorBaker)
	for _, image in self.canvases.free do
		free(self, image)
	end
	table.clear(self.canvases.free)
end

return FloorBaker
