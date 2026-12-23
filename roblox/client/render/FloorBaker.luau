--!strict
-- Rodustry: original file (GPL-3.0).
-- Bakes the floor: each chunk's draws (draw lists of sprites) become one image on one part. Floors says which chunks,
-- and what they draw.
--
-- An EditableImage can only load images whose owner owns the experience too. A sprite whose pixels can't be read leaves
-- its place in the chunk clear, and is told once in the output.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require("./Assets")
local ChunkGrid = require("./ChunkGrid")
local Space = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Space")) :: any

local FloorBaker = {}
FloorBaker.__index = FloorBaker

-- Pixels to a world unit in a baked image: upstream's 32 pixels to a tile. A chunk is 960 pixels across.
local PIXELS_PER_UNIT = 4
local TILE = 8
-- How many sprites to draw before a frame gets to go by.
local AT_ONCE = 500

type Floor = { image: EditableImage, part: Part, decal: Decal, level: number }

export type FloorBaker = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		folder: Folder,
		-- The pixels of each sprite region, by its name and coordinates, or false when they can't be had.
		sources: { [string]: EditableImage | false },
		-- The page of sprites it read last: the floor's sprites are on a few, and a page's pixels take megabytes.
		page: { image: string, pixels: EditableImage }?,
		floors: { [ChunkGrid.Chunk]: Floor },
		-- An image that no chunk shows, to draw the next one into.
		spare: EditableImage?,
	},
	FloorBaker
))

-- sources is another baker's, to share the pixels it has read.
function FloorBaker.new(
	assets: Assets.Assets,
	parent: Instance,
	sources: { [string]: EditableImage | false }?
): FloorBaker
	local folder = Instance.new("Folder")
	folder.Name = "Floor"
	folder.Parent = parent
	return setmetatable({
		assets = assets,
		folder = folder,
		sources = sources or {} :: { [string]: EditableImage | false },
		page = nil :: { image: string, pixels: EditableImage }?,
		floors = {},
		spare = nil :: EditableImage?,
	}, FloorBaker)
end

local function newImage(width: number, height: number): EditableImage?
	-- With no memory left for it, Roblox gives none.
	local ok, image = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(width, height) })
	end)
	return if ok then image else nil
end

-- The pixels of a region, loaded the first time. Yields then.
local function sourceOf(self: FloorBaker, name: string, u: number, v: number, u2: number, v2: number): EditableImage?
	local key = `{name}\0{u}\0{v}\0{u2}\0{v2}`
	local known = self.sources[key]
	if known ~= nil then
		return if known == false then nil else known :: EditableImage
	end
	self.sources[key] = false
	local asset = self.assets:get(name)
	if asset == nil then
		return nil
	end
	local paged = asset.left ~= nil
	local whole: EditableImage? = nil
	if self.page ~= nil and self.page.image == asset.image then
		whole = self.page.pixels
	else
		local ok, read = pcall(function()
			return AssetService:CreateEditableImageAsync(Content.fromUri(asset.image))
		end)
		if not ok or read == nil then
			warn(`Rodustry: the floor can't read the image of {name}: {read}`)
			return nil
		end
		whole = read
		if paged then
			-- Another chunk can have read a page while this one waited.
			if self.page ~= nil then
				self.page.pixels:Destroy()
			end
			self.page = { image = asset.image, pixels = read }
		end
	end
	assert(whole ~= nil, "FloorBaker: no pixels")
	local image: EditableImage = whole
	local size = if paged then Vector2.new(asset.width, asset.height) else whole.Size
	local from = Vector2.new(asset.left or 0, asset.top or 0)
	local corner = from + Vector2.new(math.round(u * size.X), math.round(v * size.Y))
	local far = from + Vector2.new(math.round(u2 * size.X), math.round(v2 * size.Y))
	if paged or corner ~= Vector2.zero or far ~= size then
		local part = newImage(far.X - corner.X, far.Y - corner.Y)
		if part == nil then
			if not paged then
				whole:Destroy()
			end
			self.sources[key] = nil
			return nil
		end
		part:WritePixelsBuffer(Vector2.zero, part.Size, whole:ReadPixelsBuffer(corner, part.Size))
		if not paged then
			whole:Destroy()
		end
		image = part
	end
	self.sources[key] = image
	return image
end

-- Bakes a chunk from finished draw lists, one over the other, whose sprites are at world positions. Yields when it meets
-- a sprite for the first time, and calls pause now and then. The chunk shows what it did until all is drawn. Returns
-- whether it could (with no memory for the image it leaves the chunk as it was), and whether some sprite has an image
-- that can't be read.
function FloorBaker.bake(
	self: FloorBaker,
	chunk: ChunkGrid.Chunk,
	lists: { any },
	pause: (() -> ())?
): (boolean, boolean)
	local units = ChunkGrid.CHUNK * TILE
	local pixels = units * PIXELS_PER_UNIT
	local centerX, centerY = ChunkGrid.center(chunk)
	local left, top = centerX - units / 2, centerY + units / 2

	local image = self.spare or newImage(pixels, pixels)
	if image == nil then
		return false, false
	end
	self.spare = nil
	local lost, drawn = false, 0
	image:DrawRectangle(Vector2.zero, Vector2.new(pixels, pixels), Color3.new(), 1, Enum.ImageCombineType.Overwrite)
	local how = { CombineType = Enum.ImageCombineType.AlphaBlend, SamplingMode = Enum.ResamplerMode.Pixelated }
	for _, list in lists do
		for i = 0, list.count - 1 do
			local texture = if list:kind(i) == list.SPRITE then list:source(i) else nil
			if texture == nil then
				continue
			end
			local u, v, u2, v2 = list:uv(i)
			local source =
				sourceOf(self, texture.name, math.min(u, u2), math.min(v, v2), math.max(u, u2), math.max(v, v2))
			if source == nil then
				lost = lost or self.assets:get(texture.name) ~= nil
				continue
			end
			local x, y, width, height, rotation = list:rect(i)
			-- The image's y goes down, so a counterclockwise turn is a negative one.
			image:DrawImageTransformed(
				Vector2.new((x - left) * PIXELS_PER_UNIT, (top - y) * PIXELS_PER_UNIT),
				Vector2.new(width * PIXELS_PER_UNIT / source.Size.X, height * PIXELS_PER_UNIT / source.Size.Y),
				-rotation,
				source,
				how
			)
			drawn += 1
			if pause ~= nil and drawn % AT_ONCE == 0 then
				pause()
			end
		end
	end

	local floor = self.floors[chunk]
	if floor ~= nil then
		self.spare = floor.image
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
		part.Size = Vector3.new(units * Space.STUDS_PER_UNIT, 0.05, units * Space.STUDS_PER_UNIT)
		local x, z = Space.toStuds(centerX, centerY)
		part.CFrame = CFrame.new(x, 0, z)
		local decal = Instance.new("Decal")
		decal.Face = Enum.NormalId.Top
		decal.TextureContent = Content.fromObject(image)
		decal.Parent = part
		part.Parent = self.folder
		self.floors[chunk] = { image = image, part = part, decal = decal, level = 0 }
	end
	return true, lost
end

-- Puts a chunk's image at a level (Levels), if there is one.
function FloorBaker.place(self: FloorBaker, chunk: ChunkGrid.Chunk, level: number)
	local floor = self.floors[chunk]
	if floor ~= nil and floor.level ~= level then
		floor.level = level
		local x, z = Space.toStuds(ChunkGrid.center(chunk))
		floor.part.CFrame = CFrame.new(x, level * Space.LEVEL_HEIGHT, z)
	end
end

-- Frees a chunk's image.
function FloorBaker.drop(self: FloorBaker, chunk: ChunkGrid.Chunk)
	local floor = self.floors[chunk]
	if floor ~= nil then
		self.floors[chunk] = nil
		floor.part:Destroy()
		floor.image:Destroy()
	end
end

return FloorBaker
