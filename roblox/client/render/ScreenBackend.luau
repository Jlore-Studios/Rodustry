--!strict
-- Rodustry: original file (GPL-3.0).
-- The renderer's backend (Backend.luau) of the interface: sprites on the screen, in pixels from its bottom left corner. An
-- image is an ImageLabel, a plain rectangle a Frame, a triangle an ImageLabel of a white one, and a character a TextLabel,
-- with the border and the shadow its font asks for. An image that repeats is an ImageLabel of whole images in a Frame that
-- clips it. Roblox clips nothing that is turned, so a turned one begins with a whole image, whatever part it is to show.
-- A nine patch is one ImageLabel too, sliced (ScaleType.Slice).
--
-- Everything lies side by side in a ScreenGui, or in that of its layer, placed from its bottom edge, and a ZIndex is a level. Offsets are whole pixels in Roblox, so a sprite
-- that isn't turned has its edges rounded, each by itself: sprites that touch still do.
--
-- Only Roblox Studio can show whether these hold (docs/lanes/ui.md lists them): that an ImageLabel with an ImageRectSize
-- below 0 is mirrored, and that a character stands in the middle of its line.

local Assets = require("./Assets")
local Backend = require("./Backend")
local Editable = require("./Editable")
local Breaks = require("../Breaks")
local Letters = require("./Letters")

local ScreenBackend = {}
ScreenBackend.__index = ScreenBackend

-- The side of the triangle's image, in pixels.
local TRIANGLE = 64

-- Texture coordinates that span less than this, in images, span this.
local NARROWEST = 1 / 1024
-- What the ZIndex of a layer within another begins at: no level is as high.
local FRONT = 1000000
-- How far the ScreenGuis are behind those of whoever builds a place, whose DisplayOrder is 0 or more. No interface has as many layers.
local BEHIND = 1000
-- How far one turns before Roblox is told, in degrees by its longer side in pixels: its edge is a quarter of a pixel off at most.
local TURNS = 0.25 * 360 / math.pi
-- Two sprites that touch, as the pieces of a nine patch do, know the edge between them from their own middles and sizes, a hair apart. Right
-- on a half, where many edges of an interface are, one would be rounded to the left and the other to the right, with a gap of a pixel
-- between them or a pixel that both cover. So what is this near below a half, in pixels, goes the way of the half.
local TIE = 1 / 512
-- No sprite is there.
local NOWHERE = -math.huge

-- The color of an image that isn't there, so that it is seen to be missing.
local MISSING = Color3.new(1, 0, 1)

-- What a color runs from, at the left, and to, and how clear it is there.
-- told: whether Roblox has been.
type Run = { gradient: UIGradient, from: Color3, clear: number, to: Color3, toClear: number, told: boolean }

type ScreenSprite = {
	look: Backend.Look,
	-- What is moved: the image, the rectangle, or the character (its shadow, when it has one, with the character in it).
	object: GuiObject,
	image: ImageLabel?,
	-- An icon's shadow, which holds the icon as a letter's holds the letter.
	shade: ImageLabel?,
	-- An icon's border: the icon again on every side of it, behind it. All are in a frame.
	rim: { ImageLabel }?,
	asset: Assets.Asset?,
	letter: Letters.Letter?,
	-- Of a rectangle whose color runs to another.
	run: Run?,
	-- Of an image that repeats, which is in a frame (object): what it shows, u, v, u2 and v2.
	shows: { number }?,
	-- What a cut character is in, which clips it.
	window: Frame?,
	x: number,
	y: number,
	rotation: number,
	width: number,
	height: number,
	flipX: boolean,
	flipY: boolean,
	cutLeft: number,
	cutBottom: number,
	cutRight: number,
	cutTop: number,
	-- Whether it is to be placed again when the frame ends, and whether the part of its image may be another.
	moved: boolean,
	redrawn: boolean,
	-- Of a character: how high it was when it was fitted into its box last, how far its shadow was below it, and what was cut off an icon's part then.
	-- What is only moved, as in a list that is scrolled, isn't told all of that again.
	fitted: number,
	down: number,
	partBottom: number,
	partTop: number,
	-- What Roblox was told of the object: whether it is seen, its ZIndex, its turn, and its place and its size in pixels.
	seen: boolean,
	level: number,
	turned: number,
	left: number,
	top: number,
	wide: number,
	tall: number,
	-- And its color.
	color: Color3?,
	alpha: number?,
}

export type ScreenBackend = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		-- What the sprites are in: the ScreenGui, or a frame in it (layer).
		gui: ScreenGui | Frame,
		-- The backend that a layer is of.
		whole: any,
		-- Whether a layer is seen, and which it is.
		seen: boolean,
		order: number,
		-- Where slide has it.
		slidX: number,
		slidY: number,
		-- What such a one is seen through, once something was, and that box: left, bottom, width and height.
		frame: Frame?,
		window: { number }?,
		-- The image of a right triangle, once one is asked for: nil if Roblox makes none.
		triangle: Content?,
		triangleMade: boolean,
		-- The sprites to place when the frame ends.
		changed: { ScreenSprite },
	},
	ScreenBackend
))

ScreenBackend.runs = true
ScreenBackend.slices = true
-- The name of a layer's ScreenGui.
ScreenBackend.LAYER = "RodustryLayer"

local function newGui(order: number): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.ResetOnSpawn = false
	-- The game's screen is all of the window: its margins keep clear of Roblox's own buttons (HostGraphics).
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = order
	return gui
end

local function wrap(assets: Assets.Assets, gui: ScreenGui | Frame, whole: any): ScreenBackend
	return setmetatable({
		assets = assets,
		gui = gui,
		whole = whole,
		seen = whole == nil,
		order = 0,
		slidX = 0,
		slidY = 0,
		frame = nil :: Frame?,
		window = nil :: { number }?,
		triangle = nil :: Content?,
		triangleMade = false,
		changed = {},
	}, ScreenBackend)
end

-- order: what the gui is in front of, among other interfaces of the game's.
function ScreenBackend.new(assets: Assets.Assets, parent: Instance, order: number?): ScreenBackend
	local gui = newGui((order or 0) - BEHIND)
	gui.Name = "Rodustry"
	gui.Parent = parent
	return wrap(assets, gui, nil)
end

-- One whose sprites come and go together, before and behind the others. What isn't in a layer is behind them all.
--
-- It is a ScreenGui beside the interface's. Roblox lays out a whole ScreenGui again when anything in it goes, moves or hides, and what is hidden counts as
-- much as what isn't: so each layer has only itself laid out. One that isn't seen is switched off, which costs nothing, and then it isn't laid out
-- at all, while to take it out by its parent takes 0.2 ms for each object in it.
--
-- A layer within a layer is a frame in it, which lies among its sprites (lift) and moves as a whole (slide).
function ScreenBackend.layer(self: ScreenBackend): ScreenBackend
	if self.whole == nil then
		local own = self.gui :: ScreenGui
		local gui = newGui(own.DisplayOrder + 1)
		gui.Name = ScreenBackend.LAYER
		gui.Enabled = false
		gui.Parent = own.Parent
		return wrap(self.assets, gui, self)
	end
	local frame = Instance.new("Frame")
	frame.Name = "Layer"
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromScale(1, 1)
	frame.Visible = false
	frame.Parent = self.gui
	return wrap(self.assets, frame, self)
end

-- Whether a layer is seen, and which of them it is, from the back.
function ScreenBackend.stack(self: ScreenBackend, visible: boolean, order: number)
	local gui, within = self.gui, self.whole.whole ~= nil
	if self.seen ~= visible then
		self.seen = visible
		if within then
			(self.frame or gui :: Frame).Visible = visible
		else
			(gui :: ScreenGui).Enabled = visible
		end
	end
	if self.order ~= order then
		self.order = order
		if within then
			(self.frame or gui :: Frame).ZIndex = FRONT + order
		else
			(gui :: ScreenGui).DisplayOrder = self.whole.gui.DisplayOrder + 1 + order
		end
	end
end

-- Has a layer that lies within another be on a level among that one's sprites.
function ScreenBackend.lift(self: ScreenBackend, level: number)
	if self.order ~= level then
		self.order = level;
		(self.frame or self.gui :: Frame).ZIndex = level
	end
end

local function slid(self: ScreenBackend)
	local window = self.window
	-- The frame's bottom left corner is the window's.
	local left, bottom = if window ~= nil then window[1] else 0, if window ~= nil then window[2] else 0
	(self.gui :: Frame).Position = UDim2.fromOffset(self.slidX - left, bottom - self.slidY)
end

-- Has such a one be seen only in a box of the screen, in whole pixels from its bottom left, or all of it without one. What is in it stays where it is.
function ScreenBackend.look(self: ScreenBackend, window: { x: number, y: number, width: number, height: number }?)
	local before = self.window
	if window == nil then
		if before == nil then
			return
		end
		self.window = nil
		local frame = self.frame :: Frame
		frame.ClipsDescendants = false
		frame.Position, frame.Size = UDim2.new(), UDim2.fromScale(1, 1)
	else
		local x, y, width, height = window.x, window.y, window.width, window.height
		if before ~= nil and before[1] == x and before[2] == y and before[3] == width and before[4] == height then
			return
		end
		self.window = { x, y, width, height }
		local gui, frame = self.gui :: Frame, self.frame
		if frame == nil then
			local made = Instance.new("Frame")
			made.Name = "Layer"
			made.BackgroundTransparency = 1
			made.BorderSizePixel = 0
			made.Visible, made.ZIndex = gui.Visible, gui.ZIndex
			made.Parent = gui.Parent
			gui.Visible = true
			gui.Parent = made
			self.frame, frame = made, made
		end
		if before == nil then
			(frame :: Frame).ClipsDescendants = true
		end
		(frame :: Frame).Position = UDim2.new(0, x, 1, -y - height);
		(frame :: Frame).Size = UDim2.fromOffset(width, height)
		if before ~= nil and before[1] == x and before[2] == y then
			return
		end
	end
	slid(self)
end

-- Moves such a one with all that is in it, in whole pixels to the right and up.
function ScreenBackend.slide(self: ScreenBackend, x: number, y: number)
	if self.slidX ~= x or self.slidY ~= y then
		self.slidX, self.slidY = x, y
		slid(self)
	end
end

-- Of a layer whose sprites are destroyed: with 9,700 of them in it this took Roblox 1.1 seconds.
function ScreenBackend.destroyLayer(self: ScreenBackend)
	(self.frame or self.gui :: any):Destroy()
end

-- A right triangle: white below its diagonal, from the bottom left to the top right, and clear above. Roblox makes images
-- only where the game may use EditableImages. Elsewhere there is none, and a triangle isn't seen.
local function triangle(self: ScreenBackend): Content?
	if self.whole ~= nil then
		return triangle(self.whole)
	end
	if not self.triangleMade then
		self.triangleMade = true
		local pixels = buffer.create(TRIANGLE * TRIANGLE * 4)
		for y = 0, TRIANGLE - 1 do
			for x = 0, TRIANGLE - 1 do
				local white = if x + y >= TRIANGLE - 1 then 0xFFFFFFFF else 0x00FFFFFF
				buffer.writeu32(pixels, (y * TRIANGLE + x) * 4, white)
			end
		end
		local ok, made = pcall(function(): Content
			local size = Vector2.new(TRIANGLE, TRIANGLE)
			local image = assert(Editable.new(TRIANGLE, TRIANGLE), "there is no image for them")
			image:WritePixelsBuffer(Vector2.zero, size, pixels)
			return Content.fromObject(image)
		end)
		if ok then
			self.triangle = made
		else
			warn(`Rodustry: no triangles in the interface: {made}`)
		end
	end
	return self.triangle
end

-- Whether what triangles have in common is to be covered (SpriteFrame.join): each is rounded to whole pixels by itself, so
-- that two that touch leave gaps. Not where no triangle is seen.
function ScreenBackend.joins(self: ScreenBackend): boolean
	return triangle(self) ~= nil
end

local plain = Letters.plain

local NONE: { ImageLabel } = {}
-- Where an icon's border has it again, in border widths.
local SIDES = { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 }, { -0.7, -0.7 }, { 0.7, -0.7 }, { -0.7, 0.7 }, { 0.7, 0.7 } }

local function glyph(self: ScreenBackend, sprite: ScreenSprite)
	local look = sprite.look
	-- An icon is a sprite of its own.
	local name = Letters.image(look)
	if name ~= nil then
		sprite.asset = self.assets:get(name)
		local image = Instance.new("ImageLabel")
		plain(image)
		image.ScaleType = Enum.ScaleType.Fit
		if sprite.asset ~= nil then
			image.Image = sprite.asset.image
		else
			image.BackgroundTransparency = 0
			image.BackgroundColor3 = MISSING
		end
		sprite.image, sprite.object = image, image
		if sprite.asset ~= nil and look.font.parameter.borderWidth > 0 then
			local frame = Instance.new("Frame")
			plain(frame)
			local rim = {}
			image.Visible, image.ZIndex = true, 2
			image.Size = UDim2.fromScale(1, 1)
			for i = 1, #SIDES do
				rim[i] = image:Clone()
				rim[i].ZIndex = 1
				rim[i].Parent = frame
			end
			image.Parent = frame
			sprite.rim, sprite.object = rim, frame
		elseif sprite.asset ~= nil and look.font.parameter.shadowOffsetY ~= 0 then
			local shade = image:Clone()
			image.Visible = true
			image.Size = UDim2.fromScale(1, 1)
			image.Parent = shade
			sprite.shade, sprite.object = shade, shade
		end
		return
	end

	local letter = Letters.new(look)
	sprite.letter, sprite.object = letter, letter.object
end

function ScreenBackend.create(self: ScreenBackend, look: Backend.Look): ScreenSprite
	Breaks.rest()
	local sprite: ScreenSprite = {
		look = look,
		object = nil :: any,
		image = nil,
		shade = nil,
		rim = nil,
		asset = nil,
		letter = nil,
		run = nil,
		shows = nil,
		window = nil,
		x = 0,
		y = 0,
		rotation = 0,
		width = 0,
		height = 0,
		flipX = false,
		flipY = false,
		cutLeft = 0,
		cutBottom = 0,
		cutRight = 0,
		cutTop = 0,
		moved = false,
		redrawn = true,
		fitted = -1,
		down = 0,
		partBottom = 0,
		partTop = 0,
		seen = false,
		level = -1,
		turned = 0,
		left = NOWHERE,
		top = NOWHERE,
		wide = NOWHERE,
		tall = NOWHERE,
		color = nil,
		alpha = nil,
	}
	if look.scene ~= nil then
		sprite.object = look.scene
	elseif look.kind == "glyph" then
		glyph(self, sprite)
	elseif look.kind == "triangle" then
		local image = Instance.new("ImageLabel")
		plain(image)
		local content = triangle(self)
		if content ~= nil then
			image.ImageContent = content
			sprite.asset = { image = "", width = TRIANGLE, height = TRIANGLE }
		end
		sprite.image, sprite.object = image, image
	else
		local object = look.object
		local asset = if object ~= nil
			then { image = "", width = object.Size.X, height = object.Size.Y }
			elseif look.image ~= nil then self.assets:get(look.image)
			else nil
		if asset ~= nil then
			local image = Instance.new("ImageLabel")
			plain(image)
			image.ScaleType = Enum.ScaleType.Stretch
			if object ~= nil then
				local fixed = if type(object) == "table" then object.content else nil
				image.ImageContent = fixed or Content.fromObject(object)
			else
				image.Image = asset.image
			end
			sprite.image, sprite.object, sprite.asset = image, image, asset
			local slice = look.slice
			if slice ~= nil then
				image.ScaleType = Enum.ScaleType.Slice
				image.SliceCenter = Rect.new(
					math.round(slice[1] * asset.width),
					math.round(slice[2] * asset.height),
					math.round((look.u2 - look.u - slice[3]) * asset.width),
					math.round((look.v2 - look.v - slice[4]) * asset.height)
				)
			end
			if look.repeats and (asset :: Assets.Asset).left == nil then
				local frame = Instance.new("Frame")
				plain(frame)
				frame.ClipsDescendants = true
				image.ScaleType = Enum.ScaleType.Tile
				image.Visible = true
				image.Parent = frame
				sprite.object, sprite.shows = frame, { 0, 0, 1, 1 }
			end
		else
			local frame = Instance.new("Frame")
			plain(frame)
			if look.kind == "image" then
				frame.BackgroundColor3 = MISSING
			elseif look.runs then
				local gradient = Instance.new("UIGradient")
				frame.BackgroundColor3 = Color3.new(1, 1, 1)
				frame.BackgroundTransparency = 0
				gradient.Parent = frame
				sprite.run = {
					gradient = gradient,
					from = Color3.new(),
					clear = 0,
					to = Color3.new(),
					toClear = 0,
					told = false,
				}
			end
			sprite.object = frame
		end
	end
	sprite.object.Parent = self.gui
	return sprite
end

local function change(self: ScreenBackend, sprite: ScreenSprite)
	if not sprite.moved then
		sprite.moved = true
		table.insert(self.changed, sprite)
	end
end

function ScreenBackend.setSize(self: ScreenBackend, sprite: ScreenSprite, width: number, height: number)
	sprite.width, sprite.height = width, height
	change(self, sprite)
end

function ScreenBackend.setText(_self: ScreenBackend, sprite: ScreenSprite, text: string)
	if sprite.letter ~= nil then
		Letters.say(sprite.letter, text)
	end
end

function ScreenBackend.setPart(self: ScreenBackend, sprite: ScreenSprite, u: number, v: number, u2: number, v2: number)
	local run = sprite.run
	if run ~= nil then
		run.to = Color3.fromRGB(bit32.extract(u, 0, 8), bit32.extract(u, 8, 8), bit32.extract(u, 16, 8))
		run.toClear, run.told = 1 - v, false
		change(self, sprite)
		return
	end
	if sprite.look.slice ~= nil then
		local image, asset = sprite.image, sprite.asset
		if image ~= nil and asset ~= nil then
			image.SliceScale = u / asset.width
		end
		return
	end
	local shows = sprite.shows
	if shows ~= nil then
		shows[1], shows[2], shows[3], shows[4] = u, v, u2, v2
		change(self, sprite)
	end
end

function ScreenBackend.setFlip(self: ScreenBackend, sprite: ScreenSprite, flipX: boolean, flipY: boolean)
	sprite.flipX, sprite.flipY, sprite.redrawn = flipX, flipY, true
	change(self, sprite)
end

function ScreenBackend.setCut(
	self: ScreenBackend,
	sprite: ScreenSprite,
	left: number,
	bottom: number,
	right: number,
	top: number
)
	sprite.cutLeft, sprite.cutBottom, sprite.cutRight, sprite.cutTop = left, bottom, right, top
	sprite.redrawn = true
	change(self, sprite)
end

function ScreenBackend.setColor(
	self: ScreenBackend,
	sprite: ScreenSprite,
	red: number,
	green: number,
	blue: number,
	alpha: number
)
	local color, clear = Color3.new(red, green, blue), 1 - alpha
	local letter, image = sprite.letter, sprite.image
	local run = sprite.run
	if sprite.look.scene ~= nil then
		return
	elseif run ~= nil then
		run.from, run.clear, run.told = color, clear, false
		change(self, sprite)
		return
	elseif letter ~= nil then
		Letters.color(letter, sprite.look, color, alpha)
		return
	end
	-- Of what fades or flashes only one of the two is another.
	local other, clearer = color ~= sprite.color, alpha ~= sprite.alpha
	sprite.color, sprite.alpha = color, alpha
	if image ~= nil and sprite.asset ~= nil then
		if other then
			image.ImageColor3 = color
		end
		if clearer then
			image.ImageTransparency = clear
		end
		local shade = sprite.shade
		if shade ~= nil then
			local around = sprite.look.font.parameter.shadowColor
			if other then
				shade.ImageColor3 = Letters.tinted(around, color)
			end
			if clearer then
				shade.ImageTransparency = 1 - alpha * around.a
			end
		end
		for _, side in ipairs(sprite.rim or NONE) do
			if other then
				side.ImageColor3 = Letters.tinted(sprite.look.font.parameter.borderColor, color)
			end
			if clearer then
				side.ImageTransparency = clear
			end
		end
	elseif sprite.look.kind ~= "triangle" then
		if other and sprite.look.kind == "rect" then
			sprite.object.BackgroundColor3 = color
		end
		if clearer then
			sprite.object.BackgroundTransparency = clear
		end
	end
end

-- Texture coordinates are floats: an image's pixel comes back from them a hair off.
local function exact(pixels: number): number
	return math.round(pixels * 256) / 256
end

-- The part of its image a sprite shows: what its look names, less what is cut, mirrored as the sprite is.
local function region(sprite: ScreenSprite, image: ImageLabel?, cutBottom: number, cutTop: number)
	local asset, look = sprite.asset, sprite.look
	if image == nil or asset == nil or sprite.shows ~= nil then
		return
	end
	local left, right = sprite.cutLeft, sprite.cutRight
	local top, bottom = cutTop, cutBottom
	if sprite.flipX then
		left, right = right, left
	end
	if sprite.flipY then
		top, bottom = bottom, top
	end
	local whole = asset.left == nil and look.u == 0 and look.v == 0 and look.u2 == 1 and look.v2 == 1
	if whole and left == 0 and right == 0 and top == 0 and bottom == 0 and not sprite.flipX and not sprite.flipY then
		image.ImageRectOffset, image.ImageRectSize = Vector2.zero, Vector2.zero
		return
	end
	local wide, tall = (look.u2 - look.u) * asset.width, (look.v2 - look.v) * asset.height
	local x = (asset.left or 0) + look.u * asset.width + left * wide
	local y = (asset.top or 0) + look.v * asset.height + top * tall
	local width, height = wide * (1 - left - right), tall * (1 - top - bottom)
	if sprite.flipX then
		x, width = x + width, -width
	end
	if sprite.flipY then
		y, height = y + height, -height
	end
	image.ImageRectOffset = Vector2.new(exact(x), exact(y))
	image.ImageRectSize = Vector2.new(exact(width), exact(height))
end

-- What is on the screen of a sprite, as a whole.
local function shownOf(sprite: ScreenSprite): GuiObject
	local window = sprite.window
	return if window ~= nil then window :: GuiObject else sprite.object
end

-- A cut character is in a frame as large as what is left of it.
local function window(self: ScreenBackend, sprite: ScreenSprite): Frame?
	local cut = sprite.cutLeft > 0 or sprite.cutBottom > 0 or sprite.cutRight > 0 or sprite.cutTop > 0
	local frame, object = sprite.window, sprite.object
	if frame == nil then
		if not cut then
			return nil
		end
		local made = Instance.new("Frame")
		plain(made)
		made.ClipsDescendants = true
		made.Visible = object.Visible
		made.ZIndex = object.ZIndex
		made.Parent = self.gui
		object.Visible = true
		object.Parent = made
		sprite.window = made
		return made
	elseif not cut then
		object.Visible = frame.Visible
		object.ZIndex = frame.ZIndex
		object.Parent = self.gui
		frame:Destroy()
		sprite.window = nil
		return nil
	end
	return frame
end

-- Lays the images of one that repeats: as many whole ones as reach over its frame. left and top are how far to the right
-- and down of the frame the sprite itself begins, but for the rounding: the frame's edges are whole pixels.
local function tile(sprite: ScreenSprite, left: number, top: number)
	local image, shows = sprite.image, sprite.shows
	if image == nil or shows == nil then
		return
	end
	local across, down = math.max(NARROWEST, shows[3] - shows[1]), math.max(NARROWEST, shows[4] - shows[2])
	if sprite.rotation ~= 0 then
		image.Position, image.Size = UDim2.new(), UDim2.fromScale(1, 1)
		image.TileSize = UDim2.fromScale(1 / across, 1 / down)
		return
	end
	local wide, tall = sprite.width / across, sprite.height / down
	-- Two pixels over: the frame's edges, the label's place and its size are rounded, each by itself.
	local columns, rows = math.ceil(shows[1] + across + 2 / wide), math.ceil(shows[2] + down + 2 / tall)
	local x, y = math.round(left - shows[1] * wide), math.round(top - shows[2] * tall)
	image.Position = UDim2.fromOffset(math.min(0, x), math.min(0, y))
	image.Size = UDim2.fromOffset(math.round(columns * wide), math.round(rows * tall))
	-- Of the label's size, since an image needn't be a whole number of pixels.
	image.TileSize = UDim2.fromScale(1 / columns, 1 / rows)
end

-- Tells an object where it is, from the left and down from the bottom edge, and how large, if that is news.
local function lay(sprite: ScreenSprite, object: GuiObject, left: number, top: number, wide: number, tall: number)
	if sprite.left ~= left or sprite.top ~= top then
		sprite.left, sprite.top = left, top
		object.Position = UDim2.new(0, left, 1, top)
	end
	if sprite.wide ~= wide or sprite.tall ~= tall then
		sprite.wide, sprite.tall = wide, tall
		object.Size = UDim2.fromOffset(wide, tall)
	end
end

local function place(self: ScreenBackend, sprite: ScreenSprite)
	local object, width, height = sprite.object, sprite.width, sprite.height
	local bottomCut, topCut = sprite.cutBottom, sprite.cutTop
	local letter, down, run = sprite.letter, 0, sprite.run
	if run ~= nil and not run.told then
		run.told = true
		run.gradient.Color = ColorSequence.new(run.from, run.to)
		run.gradient.Transparency = NumberSequence.new(run.clear, run.toClear)
	end
	if letter ~= nil then
		if sprite.fitted ~= height then
			sprite.fitted, sprite.down = height, Letters.fit(letter, sprite.look, height)
		end
		down = sprite.down
	elseif sprite.look.kind == "glyph" then
		if sprite.shade ~= nil then
			-- At the lower edge of a scissor it is behind the icon, or it would lie beyond.
			down = if bottomCut > 0 then 0 else Letters.down(sprite.look, height)
			if sprite.down ~= down then
				sprite.down = down;
				(sprite.image :: ImageLabel).Position = UDim2.fromOffset(0, -down)
			end
		end
		if sprite.rim ~= nil and (sprite.redrawn or sprite.fitted ~= height) then
			sprite.fitted = height
			-- A border isn't cut with its icon, so there is none where a scissor cuts.
			local cut = sprite.cutLeft > 0 or bottomCut > 0 or sprite.cutRight > 0 or topCut > 0
			local far = if cut then 0 else Letters.border(sprite.look, height)
			for i, side in sprite.rim do
				side.Position = UDim2.fromOffset(math.round(SIDES[i][1] * far), math.round(SIDES[i][2] * far))
			end
		end
	end
	if letter == nil and sprite.look.kind == "glyph" and height > width and width > 0 then
		-- An icon among a text's letters is as high as it is wide, in the middle of the line.
		local above = (height - width) / 2
		bottomCut = math.clamp((bottomCut * height - above) / width, 0, 0.999)
		topCut = math.clamp((topCut * height - above) / width, 0, 0.999)
		height = width
	end
	-- An icon's part goes by its size too.
	if sprite.redrawn or sprite.partBottom ~= bottomCut or sprite.partTop ~= topCut then
		sprite.redrawn, sprite.partBottom, sprite.partTop = false, bottomCut, topCut
		region(sprite, sprite.image, bottomCut, topCut)
		region(sprite, sprite.shade, bottomCut, topCut)
		for _, side in ipairs(sprite.rim or NONE) do
			region(sprite, side, bottomCut, topCut)
		end
	end
	-- Down from the bottom edge.
	local x, y = sprite.x, -sprite.y
	if sprite.rotation ~= 0 then
		if letter ~= nil then
			window(self, sprite)
		end
		-- It turns around its middle, clockwise.
		local w, h = math.max(1, math.round(width)), math.max(1, math.round(height))
		lay(sprite, object, math.round(x - w / 2), math.round(y - h / 2) + down, w, h)
		if sprite.turned == 0 or math.abs(sprite.rotation - sprite.turned) * math.max(w, h) > TURNS then
			sprite.turned = sprite.rotation
			object.Rotation = -sprite.rotation
		end
		tile(sprite, 0, 0)
		return
	end
	if sprite.turned ~= 0 then
		sprite.turned = 0
		object.Rotation = 0
	end
	local x1, x2, y1, y2 = x - width / 2 + TIE, x + width / 2 + TIE, y - height / 2 - TIE, y + height / 2 - TIE
	local left, top, right, bottom = math.round(x1), math.round(y1), math.round(x2), math.round(y2)
	local cutLeft = math.round(x1 + sprite.cutLeft * width)
	local cutTop = math.round(y1 + topCut * height)
	local cutRight = math.round(x2 - sprite.cutRight * width)
	local cutBottom = math.round(y2 - bottomCut * height)
	if letter ~= nil then
		local frame = window(self, sprite)
		if frame ~= nil then
			sprite.left, sprite.wide = NOWHERE, NOWHERE
			object.Size = UDim2.fromOffset(right - left, bottom - top)
			frame.Position = UDim2.new(0, cutLeft, 1, cutTop)
			frame.Size = UDim2.fromOffset(cutRight - cutLeft, cutBottom - cutTop)
			object.Position = UDim2.fromOffset(left - cutLeft, top - cutTop + down)
		else
			lay(sprite, object, left, top + down, right - left, bottom - top)
		end
		return
	end
	-- Something thinner than a pixel is still seen.
	lay(sprite, object, cutLeft, cutTop + down, math.max(1, cutRight - cutLeft), math.max(1, cutBottom - cutTop))
	tile(sprite, x - width / 2 - cutLeft, y - height / 2 - cutTop)
end

function ScreenBackend.move(self: ScreenBackend, sprites: { ScreenSprite }, placements: { number }, count: number)
	for i = 1, count do
		local sprite, at = sprites[i], (i - 1) * 4
		sprite.x, sprite.y = placements[at + 1], placements[at + 2]
		sprite.rotation = placements[at + 4]
		local level = placements[at + 3]
		if sprite.level ~= level then
			sprite.level = level
			shownOf(sprite).ZIndex = level
		end
		if not sprite.seen then
			sprite.seen = true
			shownOf(sprite).Visible = true
		end
		change(self, sprite)
	end
end

-- What setSize, move and finish do of an image that is turned, in one pass over them in place of three. False if it isn't on the
-- screen yet or repeats: then they are to do it. finish comes after it all the same, for one that is cut anew.
function ScreenBackend.turn(
	_self: ScreenBackend,
	sprite: ScreenSprite,
	x: number,
	y: number,
	level: number,
	rotation: number,
	width: number,
	height: number
): boolean
	if not sprite.seen or sprite.shows ~= nil then
		return false
	end
	sprite.x, sprite.y, sprite.rotation, sprite.width, sprite.height = x, y, rotation, width, height
	local object = sprite.object
	if sprite.level ~= level then
		sprite.level = level
		object.ZIndex = level
	end
	local w, h = math.max(1, math.round(width)), math.max(1, math.round(height))
	local left, top = math.round(x - w / 2), math.round(-y - h / 2)
	lay(sprite, object, left, top, w, h)
	if math.abs(rotation - sprite.turned) * math.max(w, h) > TURNS then
		sprite.turned = rotation
		object.Rotation = -rotation
	end
	return true
end

function ScreenBackend.finish(self: ScreenBackend)
	for _, sprite in self.changed do
		sprite.moved = false
		place(self, sprite)
	end
	table.clear(self.changed)
end

function ScreenBackend.hide(_self: ScreenBackend, sprite: ScreenSprite)
	sprite.seen = false
	shownOf(sprite).Visible = false
end

function ScreenBackend.destroy(_self: ScreenBackend, sprite: ScreenSprite)
	if sprite.look.scene ~= nil then
		sprite.object.Parent = nil
		return
	end
	shownOf(sprite):Destroy()
end

return ScreenBackend
