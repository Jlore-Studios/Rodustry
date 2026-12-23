--!strict
-- Rodustry: original file (GPL-3.0).
-- Bakes the floor: each chunk's draws (draw lists of sprites) become one image on one part. Floors says which chunks,
-- and what they draw.
--
-- A sprite whose pixels can't be read (Sources) leaves its place in the chunk clear.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require("./Assets")
local ChunkGrid = require("./ChunkGrid")
local Sources = require("./Sources")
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
		sources: Sources.Sources,
		floors: { [ChunkGrid.Chunk]: Floor },
		-- An image that no chunk shows, to draw the next one into.
		spare: EditableImage?,
	},
	FloorBaker
))

-- sources: what others read their pixels with, to share them.
function FloorBaker.new(assets: Assets.Assets, parent: Instance, sources: Sources.Sources?): FloorBaker
	local folder = Instance.new("Folder")
	folder.Name = "Floor"
	folder.Parent = parent
	return setmetatable({
		assets = assets,
		folder = folder,
		sources = sources or Sources.new(assets),
		floors = {},
		spare = nil :: EditableImage?,
	}, FloorBaker)
end

function FloorBaker.newImage(width: number, height: number): EditableImage?
	-- With no memory left for it, Roblox gives none.
	local ok, image = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(width, height) })
	end)
	return if ok then image else nil
end

-- Draws finished draw lists into an image, one over the other, over what it had. Its top left is at (left, top) of the
-- world, and sharp is how many of its pixels go to a unit. Yields when it meets a sprite for the first time, and calls
-- pause now and then. Returns whether some sprite has an image that can't be read.
function FloorBaker.paint(
	image: EditableImage,
	lists: { any },
	left: number,
	top: number,
	sharp: number,
	assets: Assets.Assets,
	sources: Sources.Sources,
	pause: (() -> ())?
): boolean
	local lost, drawn = false, 0
	image:DrawRectangle(Vector2.zero, image.Size, Color3.new(), 1, Enum.ImageCombineType.Overwrite)
	local how = { CombineType = Enum.ImageCombineType.AlphaBlend, SamplingMode = Enum.ResamplerMode.Pixelated }
	for _, list in lists do
		for i = 0, list.count - 1 do
			local texture = if list:kind(i) == list.SPRITE then list:source(i) else nil
			if texture == nil then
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
			local source = sources:get(texture.name, u, v, u2, v2)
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
			if pause ~= nil and drawn % AT_ONCE == 0 then
				pause()
			end
		end
	end
	return lost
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

	local image = self.spare or FloorBaker.newImage(pixels, pixels)
	if image == nil then
		return false, false
	end
	self.spare = nil
	local lost = FloorBaker.paint(image, lists, left, top, PIXELS_PER_UNIT, self.assets, self.sources, pause)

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
