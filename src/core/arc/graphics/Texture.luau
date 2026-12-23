--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/Texture.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no GL: an image's name and size, with GLTexture's filters and wraps.

-- An image the renderer draws from. Upstream's wraps an OpenGL texture that it uploads from a TextureData. The pure
-- core has no image data on a GPU, so a Texture here is what the drawing code reads of one: its size, its filters and
-- wraps, and whether it is disposed. name says which image it is, for whatever renders the draw list: a sprite's id
-- (tools/sprites), or the name its maker gave it. page is "environment" for a sprite that upstream's packer puts on the
-- atlas's page for the environment, which FloorRenderer asks for (upstream compares the textures).
--
-- GLTexture's part that isn't GL (minFilter, magFilter, uWrap, vWrap and their setters, dispose) is here too. bind,
-- load, draw(Pixmap) and the texture data are the renderer's (tracker reason gl-rendering).
local JavaEnum = require("../../java/JavaEnum")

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
	page: string?,
}
export type Texture = typeof(setmetatable({} :: Fields, Texture))

function Texture.new(name: string, width: number, height: number): Texture
	return setmetatable(
		{
			name = name,
			width = width,
			height = height,
			minFilter = TextureFilter.nearest,
			magFilter = TextureFilter.nearest,
			uWrap = TextureWrap.clampToEdge,
			vWrap = TextureWrap.clampToEdge,
			disposed = false,
			page = nil,
		} :: Fields,
		Texture
	)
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
