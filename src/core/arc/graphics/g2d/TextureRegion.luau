--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/g2d/TextureRegion.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads dispatch on arguments; the int forms take an Int suffix.

-- Defines a rectangular area of a texture. The coordinate system used has its origin in the upper left corner with the
-- x-axis pointing to the right and the y axis pointing downwards.
-- @author mzechner
-- @author Nathan Sweet
--
-- The translation:
--   - The float forms keep upstream's names, and the int ones with as many arguments take Int (CLAUDE.md, rule 3):
--     set(u, v, u2, v2) and setInt(x, y, width, height), new(texture, u, v, u2, v2) and newInt(texture, x, y, width,
--     height). new(), new(texture), new(texture, width, height), new(region) and new(region, x, y, width, height)
--     are new, and set(texture), set(region), set(region, x, y, width, height) and set(texture, x, y, width, height)
--     are set: only the last takes ints, and no float form has as many arguments.
--   - setX, setY, setWidth and setHeight take an int or a float: both divide by the texture's size as floats.
--   - split(texture, tileWidth, tileHeight) is the static splitTexture. Both return Java's tiles[x][y] as tables from 1.
--   - The tile sizes of a region that was never given a texture are 0, as a Java field's default is.
local Core = require("../../Core")
local Num = require("../../../java/Num")

local f32 = Num.f32
local idiv = Num.idiv
local abs, floor = math.abs, math.floor

local TextureRegion = {}
TextureRegion.__index = TextureRegion

export type TextureRegion = any

-- Math.round(float).
local function round(x: number): number
	return floor(x + 0.5)
end

function TextureRegion.construct(self: TextureRegion, from: any?, a: number?, b: number?, c: number?, d: number?)
	self.texture = nil
	-- Read-only. Use setters to change.
	self.u, self.v, self.u2, self.v2 = 0, 0, 0, 0
	self.width, self.height = 0, 0
	self.scale = 1
	if from == nil then
		if a ~= nil then
			error("NullPointerException: a region of a null texture", 3)
		end
		return
	end
	if TextureRegion.instanceOf(from) then
		if a == nil then
			self:set(from)
		else
			self:set(from, a, b, c, d)
		end
	elseif a == nil then
		self:set(from)
	elseif c == nil then
		self.texture = from
		self:setInt(0, 0, a, b)
	else
		self.texture = from
		self:set(a, b, c, d)
	end
end

-- new(): a region with no texture and no coordinates defined. new(texture): one the size of the texture.
-- new(texture, width, height): from its corner. new(texture, u, v, u2, v2): by texture coordinates. new(region): the
-- same as another. new(region, x, y, width, height): relative to another. A negative width or height flips the sprite
-- when drawn.
function TextureRegion.new(from: any?, a: number?, b: number?, c: number?, d: number?): TextureRegion
	local self = setmetatable({}, TextureRegion)
	TextureRegion.construct(self, from, a, b, c, d)
	return self
end

-- Java's TextureRegion(Texture, int x, int y, int width, int height).
function TextureRegion.newInt(texture: any, x: number, y: number, width: number, height: number): TextureRegion
	local self = setmetatable({}, TextureRegion)
	TextureRegion.construct(self)
	self.texture = texture
	self:setInt(x, y, width, height)
	return self
end

-- Whether this is an atlas' region, which is what Java's cast checks.
function TextureRegion.asAtlas(self: TextureRegion): any
	if (self :: any).name == nil and (self :: any).originalWidth == nil then
		error("ClassCastException: this region isn't an AtlasRegion", 2)
	end
	return self
end

function TextureRegion.found(self: TextureRegion): boolean
	return Core.atlas ~= nil and Core.atlas.error ~= self
end

-- set(texture): the whole texture. set(region): the same as another. set(region or texture, x, y, width, height): ints,
-- relative to the region or the texture. set(u, v, u2, v2): texture coordinates.
function TextureRegion.set(self: TextureRegion, a: any, b: number?, c: number?, d: number?, e: number?): any
	if type(a) == "number" then
		local u, v, u2, v2 = a :: number, b :: number, c :: number, d :: number
		local texWidth, texHeight = self.texture.width, self.texture.height
		self.width = round(f32(abs(f32(u2 - u)) * texWidth))
		self.height = round(f32(abs(f32(v2 - v)) * texHeight))

		-- For a 1x1 region, adjust UVs toward pixel center to avoid filtering artifacts on AMD GPUs when drawing very
		-- stretched.
		if self.width == 1 and self.height == 1 then
			local adjustX = f32(0.25 / texWidth)
			u = f32(u + adjustX)
			u2 = f32(u2 - adjustX)
			local adjustY = f32(0.25 / texHeight)
			v = f32(v + adjustY)
			v2 = f32(v2 - adjustY)
		end

		self.u = u
		self.v = v
		self.u2 = u2
		self.v2 = v2
		return nil
	end
	if TextureRegion.instanceOf(a) then
		self.texture = a.texture
		self.scale = a.scale
		if b == nil then
			self.u = a.u
			self.v = a.v
			self.u2 = a.u2
			self.v2 = a.v2
			self.width = a.width
			self.height = a.height
		else
			self:setInt(a:getX() + b, a:getY() + c :: number, d, e)
		end
		return nil
	end
	self.texture = a
	if b == nil then
		self:setInt(0, 0, a.width, a.height)
	else
		self:setInt(b, c, d, e)
	end
	return nil
end

-- Java's set(int x, int y, int width, int height), in the texture's pixels. A negative width or height flips the
-- sprite when drawn.
function TextureRegion.setInt(self: TextureRegion, x: number, y: number, width: number, height: number): TextureRegion
	local invTexWidth = f32(1 / self.texture.width)
	local invTexHeight = f32(1 / self.texture.height)
	self:set(
		f32(x * invTexWidth),
		f32(y * invTexHeight),
		f32((x + width) * invTexWidth),
		f32((y + height) * invTexHeight)
	)
	self.width = abs(width)
	self.height = abs(height)
	return self
end

function TextureRegion.setU(self: TextureRegion, u: number)
	self.u = u
	self.width = round(f32(abs(f32(self.u2 - u)) * self.texture.width))
end

function TextureRegion.setV(self: TextureRegion, v: number)
	self.v = v
	self.height = round(f32(abs(f32(self.v2 - v)) * self.texture.height))
end

function TextureRegion.setU2(self: TextureRegion, u2: number)
	self.u2 = u2
	self.width = round(f32(abs(f32(u2 - self.u)) * self.texture.width))
end

function TextureRegion.setV2(self: TextureRegion, v2: number)
	self.v2 = v2
	self.height = round(f32(abs(f32(v2 - self.v)) * self.texture.height))
end

function TextureRegion.getX(self: TextureRegion): number
	return round(f32(self.u * self.texture.width))
end

function TextureRegion.setX(self: TextureRegion, x: number)
	self:setU(f32(x / self.texture.width))
end

function TextureRegion.getY(self: TextureRegion): number
	return round(f32(self.v * self.texture.height))
end

function TextureRegion.setY(self: TextureRegion, y: number)
	self:setV(f32(y / self.texture.height))
end

function TextureRegion.setWidth(self: TextureRegion, width: number)
	if self:isFlipX() then
		self:setU(f32(self.u2 + f32(width / self.texture.width)))
	else
		self:setU2(f32(self.u + f32(width / self.texture.width)))
	end
end

function TextureRegion.setHeight(self: TextureRegion, height: number)
	if self:isFlipY() then
		self:setV(f32(self.v2 + f32(height / self.texture.height)))
	else
		self:setV2(f32(self.v + f32(height / self.texture.height)))
	end
end

function TextureRegion.flip(self: TextureRegion, x: boolean, y: boolean)
	if x then
		self.u, self.u2 = self.u2, self.u
	end
	if y then
		self.v, self.v2 = self.v2, self.v
	end
end

-- x/y aspect ratio.
function TextureRegion.ratio(self: TextureRegion): number
	return f32(self.width / self.height)
end

function TextureRegion.isFlipX(self: TextureRegion): boolean
	return self.u > self.u2
end

function TextureRegion.isFlipY(self: TextureRegion): boolean
	return self.v > self.v2
end

-- Offsets the region relative to the current region. Generally the region's size should be the entire size of the
-- texture in the direction(s) it is scrolled. xAmount and yAmount are parts of the texture, and this is done in texture
-- space, so up is negative.
function TextureRegion.scroll(self: TextureRegion, xAmount: number, yAmount: number)
	if xAmount ~= 0 then
		local width = f32(f32(self.u2 - self.u) * self.texture.width)
		self.u = math.fmod(f32(self.u + xAmount), 1)
		self.u2 = f32(self.u + f32(width / self.texture.width))
	end
	if yAmount ~= 0 then
		local height = f32(f32(self.v2 - self.v) * self.texture.height)
		self.v = math.fmod(f32(self.v + yAmount), 1)
		self.v2 = f32(self.v + f32(height / self.texture.height))
	end
end

-- Helper function to create tiles out of this TextureRegion starting from the top left corner going to the right and
-- ending at the bottom right corner. Only complete tiles will be returned so if the region's width or height are not a
-- multiple of the tile width and height not all of the region will be used.
function TextureRegion.split(self: TextureRegion, tileWidth: number, tileHeight: number): any
	if self.texture == nil then
		return nil
	end
	local x0, y0 = self:getX(), self:getY()
	local sw = idiv(self.width, tileWidth)
	local sh = idiv(self.height, tileHeight)
	local tiles: { { TextureRegion } } = table.create(sw)
	for cx = 0, sw - 1 do
		local column: { TextureRegion } = table.create(sh)
		for cy = 0, sh - 1 do
			column[cy + 1] =
				TextureRegion.newInt(self.texture, x0 + cx * tileWidth, y0 + cy * tileHeight, tileWidth, tileHeight)
		end
		tiles[cx + 1] = column
	end
	return tiles
end

-- The static split(Texture, int, int): the whole texture's tiles.
function TextureRegion.splitTexture(texture: any, tileWidth: number, tileHeight: number): any
	return TextureRegion.new(texture):split(tileWidth, tileHeight)
end

local drawModule: any = nil

function TextureRegion.scl(self: TextureRegion): number
	if drawModule == nil then
		drawModule = (require :: any)("./Draw")
	end
	local Draw = drawModule
	return self.scale * Draw.sclField
end

function TextureRegion.toString(self: TextureRegion): string
	local texture = if self.texture == nil then "null" else self.texture:toString()
	return `TextureRegion\{texture={texture}, width={self.width}, height={self.height}\}`
end

-- Whether x is a TextureRegion: its class, or a superclass of its class, is TextureRegion.
function TextureRegion.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == TextureRegion then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return TextureRegion
