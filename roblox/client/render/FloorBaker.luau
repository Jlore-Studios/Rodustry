--!strict
-- Rodustry: original file (GPL-3.0).
-- Bakes the floor: each chunk's draws (a draw list of sprites) become one image on one part. ChunkGrid says which
-- chunks, and the draw list for a chunk comes from the caller.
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
-- The floor's height: under every sprite, whose levels start at 1.
local HEIGHT = 0

type Floor = { image: EditableImage, part: Part }

export type FloorBaker = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		folder: Folder,
		-- The pixels of each sprite region, by its name and coordinates, or false when they can't be had.
		sources: { [string]: EditableImage | false },
		floors: { [ChunkGrid.Chunk]: Floor },
	},
	FloorBaker
))

function FloorBaker.new(assets: Assets.Assets, parent: Instance): FloorBaker
	local folder = Instance.new("Folder")
	folder.Name = "Floor"
	folder.Parent = parent
	return setmetatable({ assets = assets, folder = folder, sources = {}, floors = {} }, FloorBaker)
end

local function newImage(width: number, height: number): EditableImage?
	-- With no memory left for it, Roblox gives none.
	local ok, image = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(width, height) })
	end)
	return if ok then image else nil
end

-- The pixels of a region, loaded the first time. Yields then.
local function sourceOf(self: FloorBaker, region: any): EditableImage?
	local name = region.texture.name
	local key = `{name}\0{region.u}\0{region.v}\0{region.u2}\0{region.v2}`
	local known = self.sources[key]
	if known ~= nil then
		return if known == false then nil else known :: EditableImage
	end
	self.sources[key] = false
	local asset = self.assets:get(name)
	if asset == nil then
		return nil
	end
	local ok, whole = pcall(function()
		return AssetService:CreateEditableImageAsync(Content.fromUri(asset.image))
	end)
	if not ok or whole == nil then
		warn(`Rodustry: the floor can't read the image of {name}: {whole}`)
		return nil
	end
	local image: EditableImage = whole
	local size = whole.Size
	local corner = Vector2.new(math.round(region.u * size.X), math.round(region.v * size.Y))
	local far = Vector2.new(math.round(region.u2 * size.X), math.round(region.v2 * size.Y))
	if corner ~= Vector2.zero or far ~= size then
		local part = newImage(far.X - corner.X, far.Y - corner.Y)
		if part == nil then
			whole:Destroy()
			self.sources[key] = nil
			return nil
		end
		part:WritePixelsBuffer(Vector2.zero, part.Size, whole:ReadPixelsBuffer(corner, part.Size))
		whole:Destroy()
		image = part
	end
	self.sources[key] = image
	return image
end

-- Bakes a chunk from a finished draw list, whose sprites are at world positions. Yields when it meets a sprite for the
-- first time. Returns whether it could: with no memory for the image it leaves the chunk as it was.
function FloorBaker.bake(self: FloorBaker, chunk: ChunkGrid.Chunk, list: any): boolean
	local units = ChunkGrid.CHUNK * TILE
	local pixels = units * PIXELS_PER_UNIT
	local centerX, centerY = ChunkGrid.center(chunk)
	local left, top = centerX - units / 2, centerY + units / 2

	local floor = self.floors[chunk]
	local image = if floor ~= nil then floor.image else newImage(pixels, pixels)
	if image == nil then
		return false
	end
	image:DrawRectangle(Vector2.zero, Vector2.new(pixels, pixels), Color3.new(), 1, Enum.ImageCombineType.Overwrite)
	for i = 0, list.count - 1 do
		if list:kind(i) ~= list.SPRITE then
			continue
		end
		local source = sourceOf(self, list:source(i))
		if source == nil then
			continue
		end
		local x, y, width, height, rotation = list:rect(i)
		-- The image's y goes down, so a counterclockwise turn is a negative one.
		image:DrawImageTransformed(
			Vector2.new((x - left) * PIXELS_PER_UNIT, (top - y) * PIXELS_PER_UNIT),
			Vector2.new(width * PIXELS_PER_UNIT / source.Size.X, height * PIXELS_PER_UNIT / source.Size.Y),
			-rotation,
			source,
			{ CombineType = Enum.ImageCombineType.AlphaBlend, SamplingMode = Enum.ResamplerMode.Pixelated }
		)
	end

	if floor == nil then
		local part = Instance.new("Part")
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(units * Space.STUDS_PER_UNIT, 0.05, units * Space.STUDS_PER_UNIT)
		local x, z = Space.toStuds(centerX, centerY)
		part.CFrame = CFrame.new(x, HEIGHT, z)
		local decal = Instance.new("Decal")
		decal.Face = Enum.NormalId.Top
		decal.TextureContent = Content.fromObject(image)
		decal.Parent = part
		part.Parent = self.folder
		self.floors[chunk] = { image = image, part = part }
	end
	return true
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
