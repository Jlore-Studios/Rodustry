--!strict
-- Rodustry: original file (GPL-3.0).
-- The renderer's backend (Backend.luau) of flat parts in the world, seen from straight above. An image is a Decal on a
-- clear part, whose UVScale and UVOffset say which part of it shows, and whether it is mirrored. A plain shape is a colored
-- part. A character is a TextLabel on a clear part, and an icon an ImageLabel. An image that repeats is a Texture.
--
-- Studio showed that OFFSET holds, that a Decal with a UVScale below 0 is mirrored, and how an image lies on a part
-- (TopFace). A thousand Decals of one image cost Roblox nothing that can be measured there, and a thousand ImageLabels,
-- each on a SurfaceGui of its own, 3.7 ms a frame (docs/lanes/objects.md).
--
-- Moving a part costs by whether it gets into another cell of Roblox's, not by how far it goes, and one in the camera's view costs in each
-- frame, also if it shows nothing. So an image that is hidden waits in its cell, turned over so that its picture looks down, at the nearest place that the
-- camera doesn't see. If nobody has shown it for LIES frames, it goes away, no more than LEAVE in a frame. What has one color or a gui
-- is seen from both sides, and goes away at once.
--
--   backend:watch(left, bottom, right, top)   what the camera sees from now on, in the world's units. Without it they turn over where they are
--
-- Making a sprite's Instances is what costs most. So those that are done with wait for the next ones that are made of the
-- same: a camera that flies over a base takes the parts of what left the screen for
-- what comes into it. No more than SPARES wait, and fewer with each frame that needs none. But where `ready` says so, that many
-- images' parts always wait, a few made in each frame: a row of blocks that comes into view needs 60 at once.
--
--   backend:fill(stock, wait)   has that many images' parts there are at all, used or not, made at once: for a world that isn't shown yet.
--                               wait is called now and then. None of so many ever goes, until clear()
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require("./Assets")
local Backend = require("./Backend")
local Breaks = require("../Breaks")
local Groups = require("./Groups")
local Letters = require("./Letters")
local Space = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Space")) :: any
local TopFace = require("./TopFace")

local PartBackend = {}
PartBackend.__index = PartBackend

-- How thick a part is, in studs: as thin as Roblox lets it be, for zoomed out the camera sees the sides of what is thick.
local THICKNESS = 0.001
-- What an offset does to a Texture, whose first image starts at the top left of its face: 1 if OffsetStudsU and V count from
-- there into the image, so that a larger one moves the picture left and up, and -1 if it moves it right and down.
-- Roblox's docs say that an offset of half an image makes "the tiling to start in the center of the texture".
local OFFSET = 1
-- Texture coordinates that span less than this, in images, span this: a Texture's images can't be without end.
local NARROWEST = 1 / 1024
-- Where hidden parts wait: far below, and so far aside (Space.ASIDE) that they aren't in the camera's view either. Straight below they would be, wherever
-- it is, behind the floor and all else. Moving one is cheaper than taking it out of the world.
local AWAY = CFrame.new(Space.ASIDE, -10000, 0)
-- Half a turn around X, in its place.
local OVER = CFrame.new(0, 0, 0, 1, 0, 0, 0, -1, 0, 0, 0, -1)
local STUDS, LEVEL_HEIGHT = Space.STUDS_PER_UNIT, Space.LEVEL_HEIGHT
-- How many studs a cell of Roblox's is wide, as Studio's measurements have it, and how far from what the camera sees an image waits: no belt's
-- line reaches back into it, and the camera can move by as much before they are put elsewhere.
local CELL, BESIDE = 128, 8
-- For how many frames an image waits in its cell, and how many go away from there in a frame.
local LIES, LEAVE = 300, 40
-- The smallest side Roblox lets a part have, in studs.
local SMALLEST = 0.001
-- How high a character's canvas is, in its pixels: sharp enough close up, and Roblox's text has 100 at most.
local LINE = 64
-- The sides of a scene's canvas, in its pixels.
local SCENE = 1024
-- The color of an image that isn't there, so that it is seen to be missing.
local MISSING = Color3.new(1, 0, 1)
-- How many sprites that are done with may wait to be others.
local SPARES = 1024
-- How many are made in a frame for those that are ready, less those that it made for what it shows.
local MAKES = 20
-- After how many `fill` can wait.
local STRETCH = 50

type PartSprite = {
	look: Backend.Look,
	part: BasePart,
	decal: Decal?,
	-- The same, if it repeats, and what it shows: u, v, u2 and v2.
	texture: Texture?,
	shows: { number },
	-- What part of its image a decal was last told to show: how large, and where.
	wide: number?,
	tall: number?,
	left: number?,
	top: number?,
	label: ImageLabel?,
	asset: Assets.Asset?,
	-- A character, and what it, an icon or a scene is on.
	letter: Letters.Letter?,
	gui: SurfaceGui?,
	flipX: boolean,
	flipY: boolean,
	-- What color it was told.
	color: Color3?,
	alpha: number?,
	-- What it is, which the calls of each frame go by, and how far it is turned for what is on it to have its top up.
	form: number,
	turn: number,
	-- The frame in which it was last hidden, if it is among those that lie in their cells (`lying`).
	hid: number?,
}

export type PartBackend = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		folder: Folder,
		parts: { BasePart },
		frames: { CFrame },
		-- How many of them the last move had.
		count: number,
		-- Those that wait to be others, by form, and how many.
		spares: { { PartSprite } },
		waiting: number,
		ready: number,
		-- Whether none is to wait any more: nothing will be shown again (WorldView.release).
		over: boolean,
		-- How many images' parts there are, and how many of them stay.
		images: number,
		stock: number,
		-- What an image has to be out of to wait, in studs, along X and Z, and how often that was another so far.
		box: { number }?,
		boxes: number,
		-- Those that were hidden, from `first` on, the frame in which each was put there, and the number of this frame.
		lying: { [number]: PartSprite },
		since: { [number]: number },
		first: number,
		last: number,
		frame: number,
		-- How many parts were made since the last frame.
		fresh: number,
		groups: Groups.Groups,
		-- Whether the camera is where it sees what stands (Stage.turnAway).
		seen: boolean,
	},
	PartBackend
))

-- A part of one color, a wedge of one, a decal's, a repeating one's (Texture), and what has a gui.
local PLAIN, WEDGE, DECAL, TEXTURE, GUI = 1, 2, 3, 4, 5
-- Up to this one, a sprite can be another of its form.
local ALIKE = DECAL
-- What a part shows that waits and was nothing yet.
local BLANK: Backend.Look = table.freeze({ kind = "image", u = 0, v = 0, u2 = 1, v2 = 1 }) :: any
-- TopFace's turns, around +Y.
local IMAGE_TURN, GUI_TURN = TopFace.IMAGE_TURN, TopFace.GUI_TURN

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
	self.fresh += 1
	return part
end

-- Has a decal show a part of its image. Most that change keep one of the two: a sheet's cells are all as large.
local function show(sprite: PartSprite, left: number, top: number, wide: number, tall: number)
	local decal = sprite.decal :: Decal
	if wide ~= sprite.wide or tall ~= sprite.tall then
		sprite.wide, sprite.tall = wide, tall
		decal.UVScale = Vector2.new(wide, tall)
	end
	if left ~= sprite.left or top ~= sprite.top then
		sprite.left, sprite.top = left, top
		decal.UVOffset = Vector2.new(left, top)
	end
end

-- The part of an image that the look names, mirrored as the sprite is. One that repeats hears it in `tile`.
local function place(sprite: PartSprite)
	local asset, look = sprite.asset, sprite.look
	if asset == nil or sprite.form == TEXTURE then
		return
	end
	local u, v, u2, v2 = look.u, look.v, look.u2, look.v2
	if look.cuts then
		local shows = sprite.shows
		u, v, u2, v2 = shows[1], shows[2], shows[3], shows[4]
	end
	local x, y = u * asset.width, v * asset.height
	local width, height = (u2 - u) * asset.width, (v2 - v) * asset.height
	if asset.left ~= nil then
		x, y = x + asset.left, y + (asset.top or 0)
	end
	if sprite.flipX then
		x, width = x + width, -width
	end
	if sprite.flipY then
		y, height = y + height, -height
	end
	local label, decal = sprite.label, sprite.decal
	if label ~= nil then
		label.ImageRectOffset = Vector2.new(x, y)
		label.ImageRectSize = Vector2.new(width, height)
	elseif decal ~= nil then
		-- In images: a page is larger than its sprites.
		local wide, tall = asset.width, asset.height
		if asset.left ~= nil then
			wide, tall = asset.pageWidth or Assets.PAGE, asset.pageHeight or Assets.PAGE
		end
		show(sprite, x / wide, y / tall, width / wide, height / tall)
	end
end

-- A gui on the side that the camera sees.
local function surface(): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.LightInfluence = 0
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	return gui
end

function PartBackend.new(assets: Assets.Assets, parent: Instance): PartBackend
	local folder = Instance.new("Folder")
	folder.Name = "Sprites"
	folder.Parent = parent
	local self: any = setmetatable({
		assets = assets,
		folder = folder,
		parts = {},
		frames = {},
		count = 0,
		spares = { {}, {}, {} },
		waiting = 0,
		ready = 0,
		over = false,
		images = 0,
		stock = 0,
		box = nil,
		boxes = 0,
		lying = {},
		since = {},
		first = 1,
		last = 0,
		frame = 0,
		fresh = 0,
		seen = true,
	}, PartBackend)
	self.groups = Groups.new(assets, {
		part = function(): BasePart
			return newPart(self, "Part")
		end,
		surface = surface,
		size = function(part: BasePart, width: number, height: number)
			-- As setSize has it for what has a gui.
			part.Size = Vector3.new(math.max(SMALLEST, height * STUDS), THICKNESS, math.max(SMALLEST, width * STUDS))
		end,
		form = GUI,
		away = AWAY,
	})
	return self
end

-- An icon among characters keeps its own shape in the character's box.
local function useLabel(sprite: PartSprite, asset: Assets.Asset)
	local gui = surface()
	gui.CanvasSize = Vector2.new(64, 64)
	local label = Instance.new("ImageLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.ScaleType = Enum.ScaleType.Fit
	label.Image = asset.image
	label.Parent = gui
	gui.Parent = sprite.part
	sprite.label, sprite.gui, sprite.form, sprite.turn = label, gui, GUI, GUI_TURN
end

-- Whether a look is an image that repeats. One that is on a page with others can't.
local function repeating(look: Backend.Look, asset: Assets.Asset): boolean
	return look.repeats == true and asset.left == nil
end

-- Lets go of an image that was made as the game runs. In Roblox the two are one, whichever was set last.
local function undress(decal: Decal)
	decal.TextureContent = Content.fromUri("")
	decal.Texture = ""
end

-- A decal's sprite shows a look, as it is mirrored.
local function dress(sprite: PartSprite, look: Backend.Look, asset: Assets.Asset)
	local before, object, decal = sprite.asset, look.object, sprite.decal :: Decal
	local other = before == nil or before.image ~= asset.image
	if object ~= nil then
		decal.TextureContent = Groups.contentOf(object)
	elseif sprite.look.object ~= nil then
		undress(decal)
		decal.Texture = asset.image
	elseif other then
		decal.Texture = asset.image
	end
	sprite.look, sprite.asset = look, asset
	place(sprite)
end

-- What an image made as the game runs is among the assets.
local function assetOf(object: any): Assets.Asset
	return { image = "", width = object.Size.X, height = object.Size.Y } :: Assets.Asset
end

-- One that waits and can be of a look, made so, or nil.
local function another(self: PartBackend, look: Backend.Look): PartSprite?
	if self.waiting == 0 or look.kind == "glyph" or look.scene ~= nil then
		return nil
	end
	local asset = if look.object ~= nil
		then assetOf(look.object)
		elseif look.image ~= nil then self.assets:get(look.image)
		else nil
	local form = if look.kind == "triangle"
		then WEDGE
		elseif asset == nil then PLAIN
		elseif repeating(look, asset) then TEXTURE
		else DECAL
	local spares = self.spares[form]
	local sprite = if spares ~= nil then table.remove(spares) else nil
	if sprite == nil then
		return nil
	end
	self.waiting -= 1
	sprite.flipX, sprite.flipY = false, false
	if asset == nil then
		-- It may have been one that was missing, which was told no other color.
		sprite.look, sprite.asset, sprite.color = look, nil, nil
		if look.image ~= nil then
			sprite.part.Color = MISSING
		end
		return sprite
	end
	dress(sprite, look, asset)
	return sprite
end

function PartBackend.create(self: PartBackend, look: Backend.Look): PartSprite
	local spare = another(self, look)
	if spare ~= nil then
		return spare
	end
	Breaks.rest()
	local image = if look.kind == "glyph" then Letters.image(look) else look.image
	local sprite: PartSprite = {
		look = look,
		part = newPart(self, if look.kind == "triangle" then "WedgePart" else "Part"),
		decal = nil,
		texture = nil,
		shows = { 0, 0, 1, 1 },
		wide = nil,
		tall = nil,
		left = nil,
		top = nil,
		label = nil,
		asset = if look.object ~= nil then assetOf(look.object) elseif image ~= nil then self.assets:get(image) else nil,
		letter = nil,
		gui = nil,
		color = nil,
		alpha = nil,
		flipX = false,
		flipY = false,
		form = if look.kind == "triangle" then WEDGE elseif look.kind == "glyph" then GUI else PLAIN,
		turn = 0,
	}
	local asset = sprite.asset
	if look.scene ~= nil then
		sprite.part.Transparency = 1
		local gui = surface()
		gui.CanvasSize = Vector2.new(SCENE, SCENE)
		look.scene.Parent = gui
		gui.Parent = sprite.part
		sprite.gui, sprite.form, sprite.turn = gui, GUI, GUI_TURN
	elseif asset ~= nil then
		sprite.part.Transparency = 1
		if look.kind == "glyph" then
			useLabel(sprite, asset)
		else
			local texture = if repeating(look, asset) then Instance.new("Texture") else nil
			local decal: Decal = texture or Instance.new("Decal")
			decal.Face = Enum.NormalId.Top
			if look.object ~= nil then
				decal.TextureContent = Groups.contentOf(look.object)
			else
				decal.Texture = asset.image
			end
			decal.Parent = sprite.part
			sprite.decal, sprite.texture = decal, texture
			sprite.form, sprite.turn = if texture ~= nil then TEXTURE else DECAL, IMAGE_TURN
			self.images += if texture ~= nil then 0 else 1
		end
		place(sprite)
	elseif image ~= nil then
		sprite.part.Color, sprite.form = MISSING, PLAIN
	elseif look.kind == "glyph" then
		sprite.part.Transparency = 1
		local gui, letter = surface(), Letters.new(look)
		letter.object.Size = UDim2.fromScale(1, 1)
		letter.object.Visible = true
		letter.object.Parent = gui
		gui.Parent = sprite.part
		sprite.letter, sprite.gui, sprite.turn = letter, gui, GUI_TURN
	end
	return sprite
end

-- Lays the images of one that repeats, by what it shows and how large it is.
local function tile(sprite: PartSprite)
	local texture, shows, size = sprite.texture, sprite.shows, sprite.part.Size
	if texture == nil then
		return
	end
	local wide = size.X / math.max(NARROWEST, shows[3] - shows[1])
	local tall = size.Z / math.max(NARROWEST, shows[4] - shows[2])
	texture.StudsPerTileU, texture.StudsPerTileV = wide, tall
	texture.OffsetStudsU, texture.OffsetStudsV = OFFSET * shows[1] * wide, OFFSET * shows[2] * tall
end

-- The image that a sprite is to show for a look, or nil if it can't.
local function wears(self: PartBackend, sprite: PartSprite, look: Backend.Look): Assets.Asset?
	local asset = if look.object ~= nil
		then assetOf(look.object)
		elseif look.image ~= nil then self.assets:get(look.image)
		else nil
	if sprite.form ~= DECAL or look.scene ~= nil or asset == nil or repeating(look, asset) then
		return nil
	end
	return asset
end

function PartBackend.mayLook(self: PartBackend, sprite: PartSprite, look: Backend.Look): boolean
	return wears(self, sprite, look) ~= nil
end

function PartBackend.setLook(self: PartBackend, sprite: PartSprite, look: Backend.Look): boolean
	local asset = wears(self, sprite, look)
	if asset == nil then
		return false
	end
	dress(sprite, look, asset)
	return true
end

function PartBackend.setPart(_self: PartBackend, sprite: PartSprite, u: number, v: number, u2: number, v2: number)
	local shows = sprite.shows
	if sprite.look.cuts then
		shows[1], shows[2], shows[3], shows[4] = u, v, u2, v2
		place(sprite)
		return
	elseif sprite.form == DECAL then
		-- A cell of a sheet, which is an image of its own.
		show(sprite, u, v, u2 - u, v2 - v)
		return
	end
	shows[1], shows[2], shows[3], shows[4] = u, v, u2, v2
	tile(sprite)
end

function PartBackend.setSize(_self: PartBackend, sprite: PartSprite, width: number, height: number)
	local x, z = width * STUDS, height * STUDS
	x = if x < SMALLEST then SMALLEST else x
	z = if z < SMALLEST then SMALLEST else z
	local form = sprite.form
	if form == WEDGE then
		-- A wedge's slope runs over its Y and Z: it lies on its side, its thickness along X.
		sprite.part.Size = Vector3.new(THICKNESS, z, x)
		return
	end
	-- Turned a quarter, a gui's part has the picture's width along its Z.
	sprite.part.Size = if sprite.gui ~= nil then Vector3.new(z, THICKNESS, x) else Vector3.new(x, THICKNESS, z)
	if form == TEXTURE then
		tile(sprite)
	elseif form == GUI and sprite.look.kind == "glyph" and height > 0 then
		local gui = sprite.gui :: SurfaceGui
		gui.CanvasSize = Vector2.new(math.max(1, math.round(LINE * width / height)), LINE)
		if sprite.letter ~= nil then
			sprite.letter.object.Position = UDim2.fromOffset(0, Letters.fit(sprite.letter, sprite.look, LINE))
		end
	end
end

function PartBackend.setFlip(_self: PartBackend, sprite: PartSprite, flipX: boolean, flipY: boolean)
	sprite.flipX, sprite.flipY = flipX, flipY
	place(sprite)
end

function PartBackend.setColor(
	_self: PartBackend,
	sprite: PartSprite,
	red: number,
	green: number,
	blue: number,
	alpha: number
)
	local color, form = Color3.new(red, green, blue), sprite.form
	if sprite.letter ~= nil then
		Letters.color(sprite.letter, sprite.look, color, alpha)
		return
	end
	-- Most that take another's place are as that one was, and of what fades or flashes only one of the two is another.
	local other, clearer = color ~= sprite.color, alpha ~= sprite.alpha
	sprite.color, sprite.alpha = color, alpha
	if form == DECAL or form == TEXTURE then
		local decal = sprite.decal :: Decal
		if other then
			decal.Color3 = color
		end
		if clearer then
			decal.Transparency = 1 - alpha
		end
	elseif form == PLAIN or form == WEDGE then
		-- One that is missing keeps its color.
		if other and sprite.look.kind ~= "image" and sprite.look.kind ~= "glyph" then
			sprite.part.Color = color
		end
		if clearer then
			sprite.part.Transparency = 1 - alpha
		end
	elseif sprite.label ~= nil then
		if other then
			sprite.label.ImageColor3 = color
		end
		if clearer then
			sprite.label.ImageTransparency = 1 - alpha
		end
	end
end

function PartBackend.watch(self: PartBackend, left: number, bottom: number, right: number, top: number)
	local low, high, near, far = left * STUDS, right * STUDS, -top * STUDS, -bottom * STUDS
	local box = self.box
	if box == nil or low < box[1] or high > box[2] or near < box[3] or far > box[4] then
		self.box = { low - BESIDE, high + BESIDE, near - BESIDE, far + BESIDE }
		self.boxes += 1
	end
end

-- Where a sprite waits that was at a place and comes back soon: nobody sees it there.
function PartBackend.backOf(self: PartBackend, sprite: PartSprite, frame: CFrame): CFrame
	if sprite.form ~= DECAL and sprite.form ~= TEXTURE then
		return AWAY
	end
	local box, x, z = self.box, frame.X, frame.Z
	if box == nil or x < box[1] or x > box[2] or z < box[3] or z > box[4] then
		return frame * OVER
	end
	local left, top = x // CELL * CELL, z // CELL * CELL
	-- The nearest of the box's four sides that is in this cell. If none is, it turns over where it is.
	local least, dx, dz = math.huge, 0, 0
	if box[1] > left and x - box[1] < least then
		least, dx = x - box[1], box[1] - x
	end
	if box[2] < left + CELL and box[2] - x < least then
		least, dx = box[2] - x, box[2] - x
	end
	if box[3] > top and z - box[3] < least then
		least, dx, dz = z - box[3], 0, box[3] - z
	end
	if box[4] < top + CELL and box[4] - z < least then
		dx, dz = 0, box[4] - z
	end
	return frame * OVER + Vector3.new(dx, 0, dz)
end

local function lie(self: PartBackend, sprite: PartSprite)
	self.last += 1
	self.lying[self.last], self.since[self.last] = sprite, self.frame
end

-- Where one goes that is hidden, which is written down.
local function rest(self: PartBackend, sprite: PartSprite): CFrame
	local at = self:backOf(sprite, sprite.part.CFrame)
	if at ~= AWAY then
		if sprite.hid == nil then
			lie(self, sprite)
		end
		sprite.hid = self.frame
	end
	return at
end

-- Those that lie in their cells for too long go away.
local function leave(self: PartBackend)
	self.frame += 1
	local lying, since, left = self.lying, self.since, 0
	while self.first <= self.last and self.frame - since[self.first] >= LIES and left < LEAVE do
		local sprite = lying[self.first]
		lying[self.first], since[self.first] = nil, nil
		self.first += 1
		-- Whoever shows one doesn't say so.
		if sprite.part.CFrame.UpVector.Y > 0 then
			sprite.hid = nil
		elseif self.frame - (sprite.hid :: number) < LIES then
			-- It was shown meanwhile, and hidden again.
			lie(self, sprite)
		else
			sprite.hid = nil
			sprite.part.CFrame = AWAY
			left += 1
		end
	end
end

-- Moves the first count of `parts` to `frames`.
local function send(self: PartBackend, count: number)
	local parts, frames = self.parts, self.frames
	for i = count + 1, self.count do
		parts[i], frames[i] = nil, nil
	end
	self.count = count
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- For BoardParts, which keeps what `move` makes anew each time: where a sprite that isn't a triangle goes, how it lies there unseen, and sending parts there.
PartBackend.AWAY = AWAY
function PartBackend.frameOf(
	_self: PartBackend,
	sprite: PartSprite,
	x: number,
	y: number,
	level: number,
	rotation: number
): CFrame
	local angle = math.rad(rotation) + sprite.turn
	local c, s = math.cos(angle), math.sin(angle)
	return CFrame.new(x * STUDS, level * LEVEL_HEIGHT, -y * STUDS, c, 0, s, 0, 1, 0, -s, 0, c)
end

-- A place so many levels higher.
function PartBackend.lifted(_self: PartBackend, frame: CFrame, levels: number): CFrame
	return if frame == AWAY then AWAY else frame + Vector3.new(0, levels * LEVEL_HEIGHT, 0)
end

function PartBackend.send(_self: PartBackend, parts: { BasePart }, frames: { CFrame })
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Seen from above with north up, turning counterclockwise is turning around +Y. Each frame is one call with the numbers of
-- its matrix, by rows: it costs less than making it of three.
function PartBackend.move(
	self: PartBackend,
	sprites: { PartSprite },
	placements: { number },
	count: number,
	hidden: { PartSprite }?,
	hides: number?
)
	local parts, frames = self.parts, self.frames
	local newFrame, cos, sin, rad = CFrame.new, math.cos, math.sin, math.rad
	local at = 0
	-- Most are turned as the one before.
	local rotation, turn, c, s = 0, 0, 1, 0
	for i = 1, count do
		local sprite = sprites[i]
		local x, y, z = placements[at + 1] * STUDS, placements[at + 3] * LEVEL_HEIGHT, -placements[at + 2] * STUDS
		if placements[at + 4] ~= rotation or sprite.turn ~= turn then
			rotation, turn = placements[at + 4], sprite.turn
			local angle = rad(rotation) + turn
			c, s = cos(angle), sin(angle)
		end
		at += 4
		parts[i] = sprite.part
		if sprite.form == WEDGE then
			-- A wedge lies on its side. Its right angle is at its back (+Z), at the bottom (-Y): the back goes to the right
			-- of the screen (+X) and its top up it (-Z), or down it for a flipped one.
			frames[i] = if sprite.flipY
				then newFrame(x, y, z, 0, s, c, 1, 0, 0, 0, c, -s)
				else newFrame(x, y, z, 0, -s, c, -1, 0, 0, 0, -c, -s)
		else
			frames[i] = newFrame(x, y, z, c, 0, s, 0, 1, 0, -s, 0, c)
		end
	end
	if hidden ~= nil and hides ~= nil then
		for i = 1, hides do
			parts[count + i], frames[count + i] = hidden[i].part, rest(self, hidden[i])
		end
		count += hides
	end
	send(self, count)
end

function PartBackend.hide(self: PartBackend, sprite: PartSprite)
	sprite.part.CFrame = rest(self, sprite)
end

function PartBackend.hideAll(self: PartBackend, sprites: { PartSprite }, count: number)
	local parts, frames = self.parts, self.frames
	for i = 1, count do
		parts[i], frames[i] = sprites[i].part, rest(self, sprites[i])
	end
	send(self, count)
end

function PartBackend.destroy(self: PartBackend, sprite: PartSprite)
	if sprite.form == DECAL then
		self.images -= 1
	end
	local scene = sprite.look.scene
	if scene ~= nil then
		-- It isn't the part's own.
		scene.Parent = nil
	end
	sprite.part:Destroy()
end

-- An image made as the game runs doesn't wait with its part: its memory is to go.
function PartBackend.spare(self: PartBackend, sprite: PartSprite)
	local stays = sprite.form == DECAL and self.images <= self.stock
	if self.over or not stays and (sprite.form > ALIKE or sprite.look.object ~= nil or self.waiting >= SPARES) then
		self:destroy(sprite)
		return
	elseif sprite.look.object ~= nil then
		undress(sprite.decal :: Decal)
		sprite.look, sprite.asset = BLANK, nil
	end
	self.waiting += 1
	sprite.part.CFrame = AWAY
	table.insert(self.spares[sprite.form], sprite)
end

-- A part for an image that nobody has asked for yet.
local function blank(self: PartBackend)
	local part, decal = newPart(self, "Part"), Instance.new("Decal")
	part.Transparency = 1
	decal.Face = Enum.NormalId.Top
	decal.Texture = ""
	decal.Parent = part
	self.images += 1
	self.waiting += 1
	table.insert(self.spares[DECAL], {
		look = BLANK,
		part = part,
		decal = decal,
		texture = nil,
		shows = { 0, 0, 1, 1 },
		wide = nil,
		tall = nil,
		left = nil,
		top = nil,
		label = nil,
		asset = nil,
		letter = nil,
		gui = nil,
		color = nil,
		alpha = nil,
		flipX = false,
		flipY = false,
		form = DECAL,
		turn = IMAGE_TURN,
	})
end

-- Whether more images' parts wait than are always to be there: create can take one, and none has to be made in its place.
function PartBackend.waits(self: PartBackend): boolean
	return #self.spares[DECAL] > self.ready
end

-- How many images' parts show something, or are kept by who had them.
function PartBackend.used(self: PartBackend): number
	return self.images - #self.spares[DECAL]
end

function PartBackend.fill(self: PartBackend, stock: number, wait: (() -> ())?)
	self.stock = stock
	for n = 1, stock - self.images do
		blank(self)
		if wait ~= nil and n % STRETCH == 0 then
			wait()
		end
	end
	-- They were made for no frame.
	self.fresh = 0
end

-- After each frame, one of each form that waits goes, or some come, if there are to be more.
function PartBackend.finish(self: PartBackend)
	leave(self)
	local fresh, decals = self.fresh, self.spares[DECAL]
	for _ = 1, math.min(self.ready - #decals, MAKES - fresh) do
		blank(self)
	end
	self.fresh = 0
	if self.waiting == 0 then
		return
	end
	for form, spares in self.spares do
		local stays = form == DECAL and (#spares <= self.ready or self.images <= self.stock)
		local sprite = if stays then nil else table.remove(spares)
		if sprite ~= nil then
			self.waiting -= 1
			self:destroy(sprite)
		end
	end
end

-- Backend's groups: Groups.luau.
function PartBackend.createGroup(self: PartBackend): Groups.Group
	return self.groups:create()
end

function PartBackend.sizeGroup(self: PartBackend, group: Groups.Group, width: number, height: number, count: number)
	self.groups:size(group, width, height, count)
end

function PartBackend.setInGroup(self: PartBackend, group: Groups.Group, ...: any)
	(self.groups :: any):set(group, ...)
end

function PartBackend.colorInGroup(self: PartBackend, group: Groups.Group, n: number, color: number, alpha: number)
	self.groups:color(group, n, color, alpha)
end

function PartBackend.dropGroup(self: PartBackend, group: Groups.Group)
	self.groups:drop(group)
end

-- The world is gone: so is all that waits.
-- Destroys at most so many of those that wait to be others. Gives how many more it could have: above 0 none is left.
function PartBackend.release(self: PartBackend, most: number): number
	for _, spares in self.spares do
		while #spares > 0 do
			if most <= 0 then
				return 0
			end
			self:destroy(table.remove(spares) :: PartSprite)
			self.waiting -= 1
			most -= 1
		end
	end
	return most
end

function PartBackend.clear(self: PartBackend)
	for _, spares in self.spares do
		for _, sprite in spares do
			self:destroy(sprite)
		end
		table.clear(spares)
	end
	self.groups:clear()
	self.waiting, self.count, self.stock = 0, 0, 0
	table.clear(self.lying)
	table.clear(self.since)
	self.first, self.last, self.box = 1, 0, nil
	table.clear(self.parts)
	table.clear(self.frames)
end

return PartBackend
