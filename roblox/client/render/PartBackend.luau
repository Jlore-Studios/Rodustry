--!strict
-- Rodustry: original file (GPL-3.0).
-- The renderer's backend (Backend.luau) of flat parts in the world, seen from straight above. A whole image is a Decal
-- on a clear part, a part of an image or a mirrored one an ImageLabel on it, and a plain shape is a colored part. A
-- character is a TextLabel on a clear part, and an icon an ImageLabel. So is an image that repeats, which sticks out of
-- its canvas to the left and the top by what is off the first of them.
--
-- Only Roblox Studio can show whether these hold (docs/lanes/ui.md lists them): FACE_TURN, that an ImageLabel with an
-- ImageRectSize below 0 is mirrored, and that Space.LEVEL_HEIGHT is enough to keep clear parts in order.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require("./Assets")
local Backend = require("./Backend")
local Breaks = require("../Breaks")
local Letters = require("./Letters")
local Space = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Space")) :: any

local PartBackend = {}
PartBackend.__index = PartBackend

-- How thick a part is, in studs: less than a level is high.
local THICKNESS = 0.05
-- Degrees to turn a part so that the image on its top face has its top toward -Z.
local FACE_TURN = 0
-- Where hidden parts wait: far below, out of the camera's sight. Moving one is cheaper than taking it out of the world.
local AWAY = CFrame.new(0, -10000, 0)
-- The smallest side Roblox lets a part have, in studs.
local SMALLEST = 0.001
-- How high a character's canvas is, in its pixels: sharp enough close up, and Roblox's text has 100 at most.
local LINE = 64
-- The sides of a scene's canvas, in its pixels.
local SCENE = 1024
-- The color of an image that isn't there, so that it is seen to be missing.
local MISSING = Color3.new(1, 0, 1)

type PartSprite = {
	look: Backend.Look,
	part: BasePart,
	decal: Decal?,
	label: ImageLabel?,
	asset: Assets.Asset?,
	-- A character, and what it or an icon is on.
	letter: Letters.Letter?,
	gui: SurfaceGui?,
	flipX: boolean,
	flipY: boolean,
}

export type PartBackend = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		folder: Folder,
		parts: { BasePart },
		frames: { CFrame },
	},
	PartBackend
))

function PartBackend.new(assets: Assets.Assets, parent: Instance): PartBackend
	local folder = Instance.new("Folder")
	folder.Name = "Sprites"
	folder.Parent = parent
	return setmetatable({ assets = assets, folder = folder, parts = {}, frames = {} }, PartBackend)
end

local function newPart(self: PartBackend, class: "Part" | "WedgePart"): BasePart
	local part = Instance.new(class :: any) :: BasePart
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.CFrame = AWAY
	part.Parent = self.folder
	return part
end

-- An image on an ImageLabel: the part of it the look names, mirrored as the sprite is.
local function place(sprite: PartSprite)
	local label, asset, look = sprite.label, sprite.asset, sprite.look
	if label == nil or asset == nil or look.repeats then
		return
	end
	local x, y = (asset.left or 0) + look.u * asset.width, (asset.top or 0) + look.v * asset.height
	local width, height = (look.u2 - look.u) * asset.width, (look.v2 - look.v) * asset.height
	if sprite.flipX then
		x, width = x + width, -width
	end
	if sprite.flipY then
		y, height = y + height, -height
	end
	label.ImageRectOffset = Vector2.new(x, y)
	label.ImageRectSize = Vector2.new(width, height)
end

-- A gui on the side that the camera sees.
local function surface(): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.LightInfluence = 0
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	return gui
end

local function useLabel(sprite: PartSprite)
	local asset = sprite.asset
	if sprite.label ~= nil or asset == nil then
		return
	end
	local gui = surface()
	gui.CanvasSize = Vector2.new(64, 64)
	local label = Instance.new("ImageLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.ScaleType = if sprite.look.kind == "glyph"
		then Enum.ScaleType.Fit
		elseif sprite.look.repeats then Enum.ScaleType.Tile
		else Enum.ScaleType.Stretch
	if sprite.look.object ~= nil then
		label.ImageContent = Content.fromObject(sprite.look.object)
	else
		label.Image = asset.image
	end
	label.Parent = gui
	local decal = sprite.decal
	if decal ~= nil then
		label.ImageColor3 = decal.Color3
		label.ImageTransparency = decal.Transparency
		decal:Destroy()
		sprite.decal = nil
	end
	gui.Parent = sprite.part
	sprite.label, sprite.gui = label, gui
end

function PartBackend.create(self: PartBackend, look: Backend.Look): PartSprite
	Breaks.rest()
	local image = if look.kind == "glyph" then Letters.image(look) else look.image
	local sprite: PartSprite = {
		look = look,
		part = newPart(self, if look.kind == "triangle" then "WedgePart" else "Part"),
		decal = nil,
		label = nil,
		asset = if look.object ~= nil
			then { image = "", width = look.object.Size.X, height = look.object.Size.Y } :: Assets.Asset
			elseif image ~= nil then self.assets:get(image)
			else nil,
		letter = nil,
		gui = nil,
		flipX = false,
		flipY = false,
	}
	local asset = sprite.asset
	if look.scene ~= nil then
		sprite.part.Transparency = 1
		local gui = surface()
		gui.CanvasSize = Vector2.new(SCENE, SCENE)
		look.scene.Parent = gui
		gui.Parent = sprite.part
	elseif asset ~= nil then
		sprite.part.Transparency = 1
		if
			look.kind ~= "glyph"
			and not look.repeats
			and asset.left == nil
			and look.u == 0
			and look.v == 0
			and look.u2 == 1
			and look.v2 == 1
		then
			local decal = Instance.new("Decal")
			decal.Face = Enum.NormalId.Top
			if look.object ~= nil then
				decal.TextureContent = Content.fromObject(look.object)
			else
				decal.Texture = asset.image
			end
			decal.Parent = sprite.part
			sprite.decal = decal
		else
			useLabel(sprite)
			place(sprite)
		end
	elseif image ~= nil then
		sprite.part.Color = MISSING
	elseif look.kind == "glyph" then
		sprite.part.Transparency = 1
		local gui, letter = surface(), Letters.new(look)
		letter.object.Size = UDim2.fromScale(1, 1)
		letter.object.Visible = true
		letter.object.Parent = gui
		gui.Parent = sprite.part
		sprite.letter, sprite.gui = letter, gui
	end
	return sprite
end

function PartBackend.setSize(_self: PartBackend, sprite: PartSprite, width: number, height: number)
	local x = math.max(SMALLEST, width * Space.STUDS_PER_UNIT)
	local z = math.max(SMALLEST, height * Space.STUDS_PER_UNIT)
	-- A wedge's slope runs over its Y and Z: it lies on its side, its thickness along X.
	sprite.part.Size = if sprite.look.kind == "triangle"
		then Vector3.new(THICKNESS, z, x)
		else Vector3.new(x, THICKNESS, z)
	if sprite.look.kind == "glyph" and sprite.gui ~= nil and height > 0 then
		sprite.gui.CanvasSize = Vector2.new(math.max(1, math.round(LINE * width / height)), LINE)
		if sprite.letter ~= nil then
			sprite.letter.object.Position = UDim2.fromOffset(0, Letters.fit(sprite.letter, sprite.look, LINE))
		end
	end
end

function PartBackend.setFlip(_self: PartBackend, sprite: PartSprite, flipX: boolean, flipY: boolean)
	sprite.flipX, sprite.flipY = flipX, flipY
	if sprite.asset ~= nil then
		useLabel(sprite)
		place(sprite)
	end
end

function PartBackend.setRepeat(
	_self: PartBackend,
	sprite: PartSprite,
	across: number,
	down: number,
	left: number,
	top: number
)
	local label, gui = sprite.label, sprite.gui
	if label == nil or gui == nil then
		return
	end
	gui.ClipsDescendants = true
	label.Position = UDim2.fromScale(-left / across, -top / down)
	label.Size = UDim2.fromScale((across + left) / across, (down + top) / down)
	label.TileSize = UDim2.fromScale(1 / (across + left), 1 / (down + top))
end

function PartBackend.setColor(
	_self: PartBackend,
	sprite: PartSprite,
	red: number,
	green: number,
	blue: number,
	alpha: number
)
	if sprite.look.scene ~= nil then
		return
	end
	local color = Color3.new(red, green, blue)
	if sprite.decal ~= nil then
		sprite.decal.Color3 = color
		sprite.decal.Transparency = 1 - alpha
	elseif sprite.letter ~= nil then
		Letters.color(sprite.letter, sprite.look, color, alpha)
	elseif sprite.label ~= nil then
		sprite.label.ImageColor3 = color
		sprite.label.ImageTransparency = 1 - alpha
	else
		-- One that is missing keeps its color.
		if sprite.look.kind ~= "image" and sprite.look.kind ~= "glyph" then
			sprite.part.Color = color
		end
		sprite.part.Transparency = 1 - alpha
	end
end

-- A wedge's own axes laid flat. Its right angle is at its back (+Z), at the bottom (-Y): the back goes to the right of
-- the screen (+X) and its top up it (-Z), or down it for a flipped one.
local WEDGE = CFrame.fromMatrix(Vector3.zero, Vector3.new(0, -1, 0), Vector3.new(0, 0, -1), Vector3.new(1, 0, 0))
local WEDGE_FLIPPED = CFrame.fromMatrix(Vector3.zero, Vector3.new(0, 1, 0), Vector3.new(0, 0, 1), Vector3.new(1, 0, 0))

local function lying(sprite: PartSprite): CFrame
	if sprite.look.kind ~= "triangle" then
		return CFrame.Angles(0, math.rad(FACE_TURN), 0)
	end
	return if sprite.flipY then WEDGE_FLIPPED else WEDGE
end

function PartBackend.move(self: PartBackend, sprites: { PartSprite }, placements: { number }, count: number)
	local parts, frames = self.parts, self.frames
	table.clear(parts)
	table.clear(frames)
	for i = 1, count do
		local sprite = sprites[i]
		local at = (i - 1) * 4
		local x, z = Space.toStuds(placements[at + 1], placements[at + 2])
		-- Seen from above with north up, turning counterclockwise is turning around +Y.
		parts[i] = sprite.part
		frames[i] = CFrame.new(x, placements[at + 3] * Space.LEVEL_HEIGHT, z)
			* CFrame.Angles(0, math.rad(placements[at + 4]), 0)
			* lying(sprite)
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

function PartBackend.hide(_self: PartBackend, sprite: PartSprite)
	sprite.part.CFrame = AWAY
end

function PartBackend.destroy(_self: PartBackend, sprite: PartSprite)
	local scene = sprite.look.scene
	if scene ~= nil then
		-- It isn't the part's own.
		scene.Parent = nil
	end
	sprite.part:Destroy()
end

return PartBackend
