--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/Texture.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no GL: an image's name, size and pixels, with GLTexture's filters and wraps.

-- An image the renderer draws from. Upstream's wraps an OpenGL texture that it uploads from a TextureData. The pure
-- core has no GPU, so a Texture here is what the drawing code reads of one: its size, its filters and wraps, and whether
-- it is disposed. name says which image it is, for whatever renders the draw list: a sprite's id (tools/sprites), or the
-- name its maker gave it. page is "environment" for a sprite that upstream's packer puts on the atlas's page for the
-- environment, which FloorRenderer asks for, and "ui" for one on the interface's, which Fonts asks for (upstream compares
-- the textures).
--
-- One made from a Pixmap or a file has image too, a Pixmap of what upstream has uploaded. No one draws into it: load and
-- draw put a new one in its place, so a host can tell what it has by that, and a draw list keeps the one each draw saw.
--
-- new(name, width, height) is the port's: a texture without pixels. The rest of new is upstream's: new(pixmap),
-- new(width, height), new(file), new(path) and new(data). A TextureData is any table with getPixmap(self) (see load).
--
-- GLTexture's part that isn't GL (minFilter, magFilter, uWrap, vWrap and their setters, dispose) is here too. bind is the
-- renderer's (tracker reason gl-rendering), and so are mip maps.
local Core = require("../Core")
local JavaEnum = require("../../java/JavaEnum")
local Pixmap = require("./Pixmap")

local TextureFilter = {
	-- Fetch the nearest texel that best maps to the pixel on screen.
	nearest = JavaEnum.value("nearest", 0),
	-- Fetch four nearest texels that best maps to the pixel on screen.
	linear = JavaEnum.value("linear", 1),
	mipMap = JavaEnum.value("mipMap", 2),
	mipMapNearestNearest = JavaEnum.value("mipMapNearestNearest", 3),
	mipMapLinearNearest = JavaEnum.value("mipMapLinearNearest", 4),
	mipMapNearestLinear = JavaEnum.value("mipMapNearestLinear", 5),
	mipMapLinearLinear = JavaEnum.value("mipMapLinearLinear", 6),
}
table.freeze(TextureFilter)

local TextureWrap = {
	mirroredRepeat = JavaEnum.value("mirroredRepeat", 0),
	clampToEdge = JavaEnum.value("clampToEdge", 1),
	["repeat"] = JavaEnum.value("repeat", 2),
}
table.freeze(TextureWrap)

local Texture = {}
Texture.__index = Texture

-- TextureFilter.isMipMap(): whether a filter reads mip maps, which nearest and linear don't.
function Texture.isMipMap(filter: any): boolean
	return filter ~= TextureFilter.nearest and filter ~= TextureFilter.linear
end

Texture.TextureFilter = TextureFilter
Texture.TextureWrap = TextureWrap

type Fields = {
	name: string,
	width: number,
	height: number,
	minFilter: any,
	magFilter: any,
	uWrap: any,
	vWrap: any,
	disposed: boolean,
	image: any,
	data: any,
	page: string?,
}
export type Texture = typeof(setmetatable({} :: Fields, Texture))

-- PixmapTextureData: a pixmap, which stays its owner's.
local PixmapTextureData = {}
PixmapTextureData.__index = PixmapTextureData

function PixmapTextureData.getPixmap(self: any): any
	return self.pixmap
end

-- FileTextureData: reads its file each time it is asked, once the first has been taken.
local FileTextureData = {}
FileTextureData.__index = FileTextureData

function FileTextureData.getPixmap(self: any): any
	local pixmap = self.pixmap
	self.pixmap = nil
	return pixmap or Pixmap.new(self.file)
end

-- TextureData.load(file, useMipMaps), which here reads nothing before getPixmap, unless it is given what the file has.
function Texture.fileData(file: any, preloadedPixmap: any?): any
	return setmetatable({ file = file, pixmap = preloadedPixmap }, FileTextureData)
end

function Texture.new(from: any, width: number?, height: number?): Texture
	local self = setmetatable(
		{
			name = "pixmap",
			width = 0,
			height = 0,
			minFilter = TextureFilter.nearest,
			magFilter = TextureFilter.nearest,
			uWrap = TextureWrap.clampToEdge,
			vWrap = TextureWrap.clampToEdge,
			disposed = false,
			image = nil :: any,
			data = nil :: any,
			page = nil,
		} :: Fields,
		Texture
	)
	if type(from) == "string" and width ~= nil then
		self.name = from
		self.width = width
		self.height = height :: number
		return self
	end
	if type(from) == "number" then
		self:load(setmetatable({ pixmap = Pixmap.new(from, width) }, PixmapTextureData))
	elseif Pixmap.instanceOf(from) then
		self:load(setmetatable({ pixmap = from }, PixmapTextureData))
	elseif type(from) == "table" and from.getPixmap ~= nil then
		if from.file ~= nil then
			self.name = from.file:name()
		end
		self:load(from)
	else
		local file = if type(from) == "string" then Core.files:internal(from) else from
		self.name = file:name()
		self:load(Texture.fileData(file))
	end
	return self
end

-- Takes the image of a TextureData, whose size this takes too.
function Texture.load(self: Texture, data: any)
	self.data = data
	local pixmap = data:getPixmap()
	self.width = pixmap.width
	self.height = pixmap.height
	self.image = pixmap:copy()
end

-- Draws the given Pixmap to the texture at position x, y, or at 0, 0, without blending. No clipping is performed so you
-- have to make sure that you draw only inside the texture region: what isn't, OpenGL refuses whole.
function Texture.draw(self: Texture, pixmap: any, x: number?, y: number?)
	local left, top = x or 0, y or 0
	if left < 0 or top < 0 or left + pixmap.width > self.width or top + pixmap.height > self.height then
		return
	end
	-- One the host has under its name has no pixels here: what is drawn into is clear.
	local image = if self.image ~= nil then self.image:copy() else Pixmap.new(self.width, self.height)
	image:draw(pixmap, left, top)
	self.image = image
end

function Texture.getTextureData(self: Texture): any
	return self.data
end

function Texture.getDepth(_self: Texture): number
	return 0
end

function Texture.isDisposed(self: Texture): boolean
	return self.disposed
end

function Texture.dispose(self: Texture)
	self.disposed = true
end

-- setFilter(filter) or setFilter(minFilter, magFilter).
function Texture.setFilter(self: Texture, minFilter: any, magFilter: any?)
	self.minFilter = minFilter
	self.magFilter = if magFilter == nil then minFilter else magFilter
end

-- setWrap(wrap) or setWrap(u, v).
function Texture.setWrap(self: Texture, u: any, v: any?)
	self.uWrap = u
	self.vWrap = if v == nil then u else v
end

function Texture.getMinFilter(self: Texture): any
	return self.minFilter
end

function Texture.getMagFilter(self: Texture): any
	return self.magFilter
end

function Texture.getUWrap(self: Texture): any
	return self.uWrap
end

function Texture.getVWrap(self: Texture): any
	return self.vWrap
end

function Texture.toString(self: Texture): string
	return self.name
end

-- Whether x is a Texture: its class, or a superclass of its class, is Texture.
function Texture.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Texture then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Texture
