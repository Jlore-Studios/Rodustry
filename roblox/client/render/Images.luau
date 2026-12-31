--!strict
-- Rodustry: original file (GPL-3.0).
-- The images made as the game runs, as EditableImages: what is drawn into frame buffers (FrameBuffer's steps in the draw
-- list) and the pixels of textures that have some of their own (a canvas's picture, the minimap).
--
-- There are three kinds of buffer:
--   - A mask, which about() names: it has a pixel to a tile of the map, and says how much of what is drawn over the map
--     shows there: nothing where it is white, all where it is black. The shadows, the darkness and the fog are masks.
--     Upstream's shaders turn that into alpha as they draw it; here the image holds it. Its pixels are kept in a buffer,
--     which takes a row of them at once, and only the rows that changed are uploaded.
--   - One as large as the screen. What is drawn into it shows as it is drawn (SpriteFrame).
--   - Any other, a logic display's: shapes and images are drawn into it one by one. An image that has to be read first is
--     drawn when it has been, over what came after it. A tint colors it, and a mix color doesn't.
--
-- An image has at most 1024 pixels to a side, so a map with more tiles than that has no shadows, darkness or fog.

local Editable = require("./Editable")
local Shapes = require("./Shapes")
local Sources = require("./Sources")

local Images = {}
Images.__index = Images

local LARGEST = 1024
-- How many frames go by between two looks for textures that were disposed of.
local SWEEP = 120

export type Mask = {
	-- Whether what it shows is black whatever color it is drawn in, as upstream's darkness shader has it.
	black: boolean,
	-- How many frames to let pass before it is drawn into again, if it starts over each time.
	every: number,
}

type Target = {
	texture: any,
	width: number,
	height: number,
	image: EditableImage,
	mask: Mask?,
	-- A mask's pixels, four bytes each: all four are its alpha. Its color is the tint's.
	pixels: buffer,
	-- The rows to upload, from the top.
	first: number,
	last: number,
	drawn: number,
}

type Picture = { pixmap: any, image: EditableImage? }

export type Images = typeof(setmetatable(
	{} :: {
		about: (buffer: any) -> Mask?,
		screen: () -> (number, number),
		sources: Sources.Sources?,
		targets: { [any]: Target },
		-- The textures there was no image for.
		refused: { [any]: boolean },
		pictures: { [any]: Picture },
		-- Counts the frames: next() adds one.
		frame: number,
		-- What is drawn into now.
		target: Target?,
		projection: { number },
		transform: { number }?,
		clipped: boolean,
		clip: { number },
		-- A rectangle that waits for one to go on from it: left, top, right and bottom in pixels, its color and its alpha.
		rect: { number },
		waiting: boolean,
	},
	Images
))

local WHOLE = table.freeze({ 1, 0, 0, 0, 1, 0, 0, 0, 1 }) :: { number }

-- about says which buffers are masks. screen gives the screen's size in pixels. Without sources, no image is drawn into a
-- buffer but another buffer's.
function Images.new(about: (buffer: any) -> Mask?, screen: () -> (number, number), sources: Sources.Sources?): Images
	return setmetatable({
		about = about,
		screen = screen,
		sources = sources,
		targets = (setmetatable({}, { __mode = "k" }) :: any) :: { [any]: Target },
		refused = (setmetatable({}, { __mode = "k" }) :: any) :: { [any]: boolean },
		pictures = (setmetatable({}, { __mode = "k" }) :: any) :: { [any]: Picture },
		frame = 0,
		target = nil :: Target?,
		projection = WHOLE,
		transform = nil :: { number }?,
		clipped = false,
		clip = { 0, 0, 0, 0 },
		rect = { 0, 0, 0, 0, 0, 0 },
		waiting = false,
	}, Images)
end

-- An empty image, or nil if it is too large, or there is no memory left for it.
local function newImage(width: number, height: number): EditableImage?
	if width > LARGEST or height > LARGEST then
		return nil
	end
	return Editable.new(width, height)
end

-- Starts a frame.
function Images.next(self: Images)
	self.frame += 1
	if self.frame % SWEEP ~= 0 then
		return
	end
	-- The images of textures that are gone.
	for texture, target in self.targets do
		if texture:isDisposed() then
			self.targets[texture] = nil
			target.image:Destroy()
		end
	end
	for texture, picture in self.pictures do
		if texture:isDisposed() then
			self.pictures[texture] = nil
			if picture.image ~= nil then
				picture.image:Destroy()
			end
		end
	end
end

-- Fills pixels of a row or more, from 0 at the top left, to right and bottom but not with them.
local function fill(target: Target, left: number, top: number, right: number, bottom: number, value: number)
	local width = target.width
	local pixels = target.pixels
	for y = top, bottom - 1 do
		buffer.fill(pixels, (y * width + left) * 4, value, (right - left) * 4)
	end
	target.first = math.min(target.first, top)
	target.last = math.max(target.last, bottom - 1)
end

local function clear(target: Target, color: any)
	if target.mask ~= nil then
		fill(target, 0, 0, target.width, target.height, 255 - math.round(color.r * 255))
	else
		target.image:DrawRectangle(
			Vector2.zero,
			Vector2.new(target.width, target.height),
			Color3.new(color.r, color.g, color.b),
			1 - color.a,
			Enum.ImageCombineType.Overwrite
		)
	end
end

-- Whether a mask's image stays in the next frame whatever is drawn into its buffer (Mask.every), which then needn't be drawn.
function Images.stands(self: Images, frameBuffer: any): boolean
	local target = self.targets[frameBuffer:getTexture()]
	return target ~= nil and target.mask ~= nil and self.frame + 1 - target.drawn < target.mask.every
end

-- Has each mask drawn anew by the next that draws into it, however late the last was.
function Images.anew(self: Images)
	for _, target in self.targets do
		-- In no order: all of them are told the same.
		target.drawn = -math.huge
	end
end

-- Whether a buffer is as large as the screen, so that what is drawn into it shows at once.
function Images.isScreen(self: Images, frameBuffer: any): boolean
	local width, height = self.screen()
	return frameBuffer:getWidth() == width and frameBuffer:getHeight() == height
end

function Images.begin(self: Images, frameBuffer: any, color: any?, projection: { number }?): "draw" | "screen" | "skip"
	local width, height = frameBuffer:getWidth(), frameBuffer:getHeight()
	local screenWidth, screenHeight = self.screen()
	if width == screenWidth and height == screenHeight then
		return "screen"
	end
	local texture = frameBuffer:getTexture()
	local target = self.targets[texture]
	if self.refused[texture] then
		return "skip"
	elseif target == nil then
		local image = newImage(width, height)
		if image == nil then
			warn(`Rodustry: no image for a buffer of {width} by {height}`)
			self.refused[texture] = true
			return "skip"
		end
		local mask = self.about(frameBuffer)
		local new: Target = {
			texture = texture,
			width = width,
			height = height,
			image = image,
			mask = mask,
			pixels = buffer.create(if mask ~= nil then width * height * 4 else 0),
			first = math.huge,
			last = -1,
			drawn = -math.huge,
		}
		self.targets[texture] = new
		target = new
	end
	local mask = target.mask
	if mask ~= nil and color ~= nil and self.frame - target.drawn < mask.every then
		return "skip"
	end
	target.drawn = self.frame
	if color ~= nil then
		clear(target, color)
	end
	self.target = target
	self.projection = projection or WHOLE
	self.transform = nil
	self.clipped = false
	return "draw"
end

-- Draws the rectangle that waits.
local function flush(self: Images)
	local target = self.target
	if not self.waiting or target == nil then
		return
	end
	self.waiting = false
	local rect = self.rect
	local left, top, right, bottom, color, alpha = table.unpack(rect)
	if target.mask ~= nil then
		fill(target, left, top, right, bottom, 255 - bit32.band(color, 255))
	else
		target.image:DrawRectangle(
			Vector2.new(left, top),
			Vector2.new(right - left, bottom - top),
			Color3.fromRGB(
				bit32.band(color, 255),
				bit32.band(bit32.rshift(color, 8), 255),
				bit32.band(bit32.rshift(color, 16), 255)
			),
			1 - alpha,
			if alpha >= 1 then Enum.ImageCombineType.Overwrite else Enum.ImageCombineType.BlendSourceOver
		)
	end
end

-- The first pixel whose middle is at an edge or after it, as OpenGL fills shapes.
local function from(edge: number): number
	return math.ceil(edge - 0.5 - 1e-4)
end

local function rectangle(self: Images, x1: number, y1: number, x2: number, y2: number, color: number, alpha: number)
	local clip = self.clip
	local left, right = math.max(from(math.min(x1, x2)), clip[1]), math.min(from(math.max(x1, x2)), clip[3])
	local top, bottom = math.max(from(math.min(y1, y2)), clip[2]), math.min(from(math.max(y1, y2)), clip[4])
	if left >= right or top >= bottom then
		return
	end
	local rect = self.rect
	if self.waiting and rect[5] == color and rect[6] == alpha then
		-- One that goes on from the last one makes it longer. A map's tiles come in rows or in columns.
		if rect[1] == left and rect[3] == right and (rect[4] == top or rect[2] == bottom) then
			rect[2], rect[4] = math.min(rect[2], top), math.max(rect[4], bottom)
			return
		elseif rect[2] == top and rect[4] == bottom and (rect[3] == left or rect[1] == right) then
			rect[1], rect[3] = math.min(rect[1], left), math.max(rect[3], right)
			return
		end
	end
	flush(self)
	rect[1], rect[2], rect[3], rect[4], rect[5], rect[6] = left, top, right, bottom, color, alpha
	self.waiting = true
end

-- Fills a mask's pixels in a convex shape of four corners, row by row.
local function maskQuad(
	self: Images,
	target: Target,
	value: number,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	x4: number,
	y4: number
)
	local clip = self.clip
	local top = math.max(from(math.min(y1, y2, y3, y4)), clip[2])
	local bottom = math.min(from(math.max(y1, y2, y3, y4)), clip[4])
	if top >= bottom then
		return
	end
	local width, pixels = target.width, target.pixels
	for y = top, bottom - 1 do
		local middle = y + 0.5
		local low, high = math.huge, -math.huge
		-- Where the row's middle crosses each side.
		if (y1 <= middle) ~= (y2 <= middle) then
			local x = x1 + (middle - y1) / (y2 - y1) * (x2 - x1)
			low, high = math.min(low, x), math.max(high, x)
		end
		if (y2 <= middle) ~= (y3 <= middle) then
			local x = x2 + (middle - y2) / (y3 - y2) * (x3 - x2)
			low, high = math.min(low, x), math.max(high, x)
		end
		if (y3 <= middle) ~= (y4 <= middle) then
			local x = x3 + (middle - y3) / (y4 - y3) * (x4 - x3)
			low, high = math.min(low, x), math.max(high, x)
		end
		if (y4 <= middle) ~= (y1 <= middle) then
			local x = x4 + (middle - y4) / (y1 - y4) * (x1 - x4)
			low, high = math.min(low, x), math.max(high, x)
		end
		local left, right = math.max(from(low), clip[1]), math.min(from(high), clip[3])
		if left < right then
			buffer.fill(pixels, (y * width + left) * 4, value, (right - left) * 4)
		end
	end
	target.first = math.min(target.first, top)
	target.last = math.max(target.last, bottom - 1)
end

-- Colors an image: each of its pixels times a color, as upstream's shader does it.
local function tint(image: EditableImage, r: number, g: number, b: number, a: number)
	local size = image.Size
	local data = image:ReadPixelsBuffer(Vector2.zero, size)
	for at = 0, buffer.len(data) - 4, 4 do
		buffer.writeu8(data, at, math.round(buffer.readu8(data, at) * r / 255))
		buffer.writeu8(data, at + 1, math.round(buffer.readu8(data, at + 1) * g / 255))
		buffer.writeu8(data, at + 2, math.round(buffer.readu8(data, at + 2) * b / 255))
		buffer.writeu8(data, at + 3, math.round(buffer.readu8(data, at + 3) * a / 255))
	end
	image:WritePixelsBuffer(Vector2.zero, size, data)
end

-- Draws a part of an image into the buffer, in a color, whose corners are at these pixels: its bottom left, its top left and its
-- top right.
local function drawImage(
	self: Images,
	target: Target,
	list: any,
	texture: any,
	packed: number,
	u: number,
	v: number,
	u2: number,
	v2: number,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number
)
	if target.mask ~= nil or (x1 + y1 + x2 + y2 + x3 + y3) * 0 ~= 0 then
		return
	end
	local middle = Vector2.new((x1 + x3) / 2, (y1 + y3) / 2)
	local width, height = math.sqrt((x3 - x2) ^ 2 + (y3 - y2) ^ 2), math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
	if width == 0 or height == 0 then
		return
	end
	local rotation = math.deg(math.atan2(y3 - y2, x3 - x2))
	-- Its up is a quarter to the left of its right, in rows that go down, unless it is mirrored.
	if (x3 - x2) * (y1 - y2) - (y3 - y2) * (x1 - x2) < 0 then
		v, v2 = v2, v
	end
	local r, g, b, a = list.components(packed)
	-- A packed color's alpha is 254 at most.
	local plain = r == 255 and g == 255 and b == 255 and a >= 254
	if a == 0 then
		return
	end
	local function draw(pixels: EditableImage)
		target.image:DrawImageTransformed(
			middle,
			Vector2.new(width / pixels.Size.X, height / pixels.Size.Y),
			rotation,
			pixels,
			{ CombineType = Enum.ImageCombineType.BlendSourceOver }
		)
	end
	local other = self.targets[texture]
	if other ~= nil then
		-- Another buffer, or a part of it. Its own coordinates go up.
		if other == target or other.mask ~= nil then
			return
		end
		local size = other.image.Size
		local left, right = math.round(math.min(u, u2) * size.X), math.round(math.max(u, u2) * size.X)
		local top, bottom = math.round((1 - math.max(v, v2)) * size.Y), math.round((1 - math.min(v, v2)) * size.Y)
		left, top = math.clamp(left, 0, size.X - 1), math.clamp(top, 0, size.Y - 1)
		right, bottom = math.clamp(right, left + 1, size.X), math.clamp(bottom, top + 1, size.Y)
		local part = Vector2.new(right - left, bottom - top)
		if plain and part == size and u <= u2 and v2 <= v then
			draw(other.image)
			return
		end
		local copy = Sources.copy(other.image, Vector2.new(left, top), part, u2 < u, v < v2)
		if copy ~= nil then
			if not plain then
				tint(copy, r, g, b, a)
			end
			draw(copy)
			copy:Destroy()
		end
	elseif self.sources ~= nil and texture.name ~= "framebuffer" then
		(self.sources :: Sources.Sources):ask(texture.name, u, v, u2, v2, function(pixels: EditableImage?)
			if pixels == nil or self.targets[target.texture] ~= target then
				return
			elseif plain then
				draw(pixels)
				return
			end
			local copy = Sources.copy(pixels, Vector2.zero, pixels.Size, false, false)
			if copy ~= nil then
				tint(copy, r, g, b, a)
				draw(copy)
				copy:Destroy()
			end
		end)
	end
end

function Images.draw(self: Images, list: any, i: number)
	local target = self.target
	if target == nil then
		return
	end
	local kind = list:kind(i)
	if not self.clipped then
		local clip = self.clip
		clip[1], clip[2], clip[3], clip[4] = 0, 0, target.width, target.height
	end
	if kind == list.PROJECTION then
		self.projection = list:source(i).val
		return
	elseif kind == list.TRANSFORM then
		self.transform = list:source(i).val
		return
	elseif kind == list.CALL then
		local source = list:source(i)
		if source.name == "scissor" then
			self.clipped = source.x ~= nil
			if self.clipped then
				-- From the bottom left, where an image's rows start at the top.
				local clip = self.clip
				clip[1], clip[3] = math.max(0, source.x), math.min(target.width, source.x + source.width)
				clip[2] = math.max(0, target.height - source.y - source.height)
				clip[4] = math.min(target.height, target.height - source.y)
			end
		elseif source.name == "clear" then
			flush(self)
			clear(target, source.clear)
		end
		return
	elseif kind ~= list.SPRITE and kind ~= list.QUAD then
		return
	end

	local m, t = self.projection, self.transform
	local width, height = target.width, target.height
	-- To pixels, from the top left.
	local function place(x: number, y: number): (number, number)
		if t ~= nil then
			x, y = t[1] * x + t[4] * y + t[7], t[2] * x + t[5] * y + t[8]
		end
		return (m[1] * x + m[4] * y + m[7] + 1) / 2 * width, (1 - m[2] * x - m[5] * y - m[8]) / 2 * height
	end
	local x1: number, y1: number, x2: number, y2: number, x3: number, y3: number, x4: number, y4: number
	local packed: number
	local texture = list:source(i)
	if kind == list.SPRITE then
		local u, v, u2, v2 = list:uv(i)
		local whole = texture ~= nil and texture.name ~= "white" and u ~= u2 and v ~= v2
		local x, y, w, h, rotation = list:rect(i)
		local cos, sin = math.cos(math.rad(rotation)), math.sin(math.rad(rotation))
		if rotation == 0 then
			cos, sin = 1, 0
		end
		local ax, ay, bx, by = cos * w / 2, sin * w / 2, -sin * h / 2, cos * h / 2
		x1, y1 = place(x - ax - bx, y - ay - by)
		x2, y2 = place(x - ax + bx, y - ay + by)
		x3, y3 = place(x + ax + bx, y + ay + by)
		x4, y4 = place(x + ax - bx, y + ay - by)
		packed = list:color(i)
		if whole then
			flush(self)
			drawImage(self, target, list, texture, packed, u, v, u2, v2, x1, y1, x2, y2, x3, y3)
			return
		end
	else
		local a, b, c, u1, v1 = list:corner(i, 0)
		x1, y1 = place(a, b)
		packed = c
		a, b = list:corner(i, 1)
		x2, y2 = place(a, b)
		local a3, b3, _, u3, v3 = list:corner(i, 2)
		x3, y3 = place(a3, b3)
		a, b = list:corner(i, 3)
		x4, y4 = place(a, b)
		if
			target.mask == nil
			and texture ~= nil
			and texture.name ~= "white"
			and u1 ~= u3
			and v1 ~= v3
			and Shapes.near(x1, y1, x2, y2, x3, y3, x4, y4) ~= nil
		then
			-- A line of an image, as a laser is. One that is far from a rectangle is a plain shape.
			flush(self)
			drawImage(self, target, list, texture, packed, u1, v3, u3, v1, x1, y1, x2, y2, x3, y3)
			return
		end
	end
	local r, g, b, a = list.components(packed)
	local color, alpha = r + g * 256 + b * 65536, a / 255
	if alpha <= 0 or (x1 + y1 + x2 + y2 + x3 + y3 + x4 + y4) * 0 ~= 0 then
		return
	end

	local SQUARE = 1e-3
	if
		(
			math.abs(x1 - x2) < SQUARE
			and math.abs(x3 - x4) < SQUARE
			and math.abs(y1 - y4) < SQUARE
			and math.abs(y2 - y3) < SQUARE
		)
		or (
			math.abs(y1 - y2) < SQUARE
			and math.abs(y3 - y4) < SQUARE
			and math.abs(x1 - x4) < SQUARE
			and math.abs(x2 - x3) < SQUARE
		)
	then
		rectangle(self, x1, y1, x3, y3, color, alpha)
		return
	end
	flush(self)
	if target.mask ~= nil then
		maskQuad(self, target, 255 - r, x1, y1, x2, y2, x3, y3, x4, y4)
		return
	end
	local shade = Color3.fromRGB(r, g, b)
	local first, third = Vector2.new(x1, y1), Vector2.new(x3, y3)
	target.image:DrawTriangle(first, Vector2.new(x2, y2), third, shade, 1 - alpha)
	if x4 ~= x3 or y4 ~= y3 then
		target.image:DrawTriangle(third, Vector2.new(x4, y4), first, shade, 1 - alpha)
	end
end

function Images.finish(self: Images, _frameBuffer: any)
	flush(self)
	local target = self.target
	self.target = nil
	if target == nil or target.mask == nil or target.last < target.first then
		return
	end
	local width, rows = target.width, target.last - target.first + 1
	local part = target.pixels
	if rows < target.height then
		part = buffer.create(width * rows * 4)
		buffer.copy(part, 0, target.pixels, target.first * width * 4, width * rows * 4)
	end
	target.image:WritePixelsBuffer(Vector2.new(0, target.first), Vector2.new(width, rows), part)
	target.first, target.last = math.huge, -1
end

-- What is in a buffer, as Core.graphics:readPixels gives it: width by height pixels of four bytes, red first, the bottom
-- row first, from (x, y), its bottom left. What lies outside is 0. Errors where there is nothing to read: a buffer that no
-- frame has shown yet, one that is a mask, is as large as the screen or was too large for an image, and the screen.
function Images.read(self: Images, frameBuffer: any?, x: number, y: number, width: number, height: number): buffer
	if frameBuffer == nil then
		error("Images: Roblox doesn't give the screen's pixels")
	end
	local target = self.targets[frameBuffer:getTexture()]
	if target == nil or target.mask ~= nil then
		error(`Images: no pixels of a buffer of {frameBuffer:getWidth()} by {frameBuffer:getHeight()}`)
	end
	local out = buffer.create(width * height * 4)
	local left, right = math.max(x, 0), math.min(x + width, target.width)
	local bottom, top = math.max(y, 0), math.min(y + height, target.height)
	if left >= right or bottom >= top then
		return out
	end
	local row = right - left
	-- The image's rows go down from the top.
	local data = target.image:ReadPixelsBuffer(Vector2.new(left, target.height - top), Vector2.new(row, top - bottom))
	for line = bottom, top - 1 do
		buffer.copy(out, ((line - y) * width + left - x) * 4, data, (top - 1 - line) * row * 4, row * 4)
	end
	return out
end

-- The image of a texture, whether it is a mask, and whether a mask is black.
function Images.find(self: Images, texture: any, pixmap: any?): (any?, boolean?, boolean?)
	local target = self.targets[texture]
	if target ~= nil then
		local mask = target.mask
		return target.image, mask ~= nil, mask ~= nil and mask.black
	elseif pixmap == nil then
		return nil
	end
	local picture = self.pictures[texture]
	-- A texture's pixmap isn't drawn into: another one takes its place (Texture's header).
	if picture ~= nil and picture.pixmap == pixmap then
		return picture.image
	end
	local size = Vector2.new(pixmap:getWidth(), pixmap:getHeight())
	local image = if picture ~= nil then picture.image else nil
	if image == nil or image.Size ~= size then
		if image ~= nil then
			image:Destroy()
		end
		image = newImage(size.X, size.Y)
	end
	if image ~= nil then
		image:WritePixelsBuffer(Vector2.zero, size, pixmap:getPixels())
	end
	self.pictures[texture] = { pixmap = pixmap, image = image }
	return image
end

return Images
