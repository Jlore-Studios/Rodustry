--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/g2d/TextureAtlas.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads are told apart by their arguments, and a host adds the images.

-- Images by name. Upstream loads them from a pack file its TexturePacker wrote, several images to a texture; here a
-- host adds each one (addRegion), and tools/sprites' manifest gives each its own texture.
-- @author Nathan Sweet
--
-- The translation:
--   - find(name), find(name, String def) and find(name, TextureRegion def) are one find. A nil default counts as one
--     given, as Java's null does: find(name, nil) is nil where find(name) is the error region.
--   - error is a Luau global but also a field name here, which Luau allows: atlas.error is the error region.
--   - TextureAtlas(), TextureAtlas(TextureAtlasData) and TextureAtlas(packFile, imagesDir, flip) are one new, whose
--     packFile can be the name of an internal file. A page's
--     Texture is named by its image file, and is as large as the page says. The file is read when getPixmap needs it.
--   - TextureAtlasData.new(packFile, imagesDir, flip) reads a pack file, whose Fi has reads(); without one it is empty,
--     to fill (src/view/Sprites does).
--   - addRegion(name, texture, x, y, width, height) and addRegion(name, region) are one method.
--   - getPixmap(name) and getPixmap(region) are one method. A texture without pixels, as Sprites' are, has none to give,
--     and errors, unless its host sets its data (Texture's header).
--   - putRegion(region) is the port's, for PixmapPacker, which upstream has add to getRegions() and getRegionMap().
--   - mapRegion(name, region?) is the port's, for what upstream does to getRegionMap() itself.
--   - white() keeps its name, and the field it caches in is whiteField (CLAUDE.md, rule 3).
local Core = require("../../Core")
local Disposable = require("../../util/Disposable")
local JavaEnum = require("../../../java/JavaEnum")
local NinePatch = require("./NinePatch")
local ObjectMap = require("../../struct/ObjectMap")
local ObjectSet = require("../../struct/ObjectSet")
local PixmapRegion = require("./PixmapRegion")
local Pixmaps = require("../Pixmaps")
local Seq = require("../../struct/Seq")
local Texture = require("../Texture")
local Threads = require("../../util/Threads")
local TextureRegion = require("./TextureRegion")

-- Describes the region of a packed image and provides information about the original image before it was packed.
local AtlasRegion = setmetatable({}, TextureRegion)
AtlasRegion.__index = AtlasRegion

export type AtlasRegion = any

-- AtlasRegion(): empty. AtlasRegion(texture, x, y, width, height): ints. AtlasRegion(region): a copy of an atlas'
-- region, or of any other, which it names "unknown".
function AtlasRegion.new(from: any?, x: number?, y: number?, width: number?, height: number?): AtlasRegion
	local self: any = setmetatable({}, AtlasRegion)
	TextureRegion.construct(self)
	-- The name of the original image file, up to the first underscore. Underscores denote special instructions to the
	-- texture packer.
	self.name = nil
	-- The offset from the left of the original image to the left of the packed image, after whitespace was removed for
	-- packing.
	self.offsetX = 0
	-- The offset from the bottom of the original image to the bottom of the packed image, after whitespace was removed
	-- for packing.
	self.offsetY = 0
	-- The size of the image, after whitespace was removed for packing.
	self.packedWidth, self.packedHeight = 0, 0
	-- The size of the image, before whitespace was removed (and rotation was applied, for the width) for packing.
	self.originalWidth, self.originalHeight = 0, 0
	-- If true, the region has been rotated 90 degrees counter clockwise.
	self.rotate = false
	-- The ninepatch splits, or null if not a ninepatch. Has 4 elements: left, right, top, bottom.
	self.splits = nil
	-- The ninepatch pads, or null if not a ninepatch or the has no padding. Has 4 elements: left, right, top, bottom.
	self.pads = nil
	-- The part of its texture's image this is, once getPixmap was asked for it.
	self.pixmapRegion = nil
	if from == nil then
		return self
	end
	if TextureRegion.instanceOf(from) then
		self:set(from)
		if AtlasRegion.instanceOf(from) then
			self.name = from.name
			self.offsetX = from.offsetX
			self.offsetY = from.offsetY
			self.packedWidth = from.packedWidth
			self.packedHeight = from.packedHeight
			self.originalWidth = from.originalWidth
			self.originalHeight = from.originalHeight
			self.rotate = from.rotate
			self.splits = from.splits
		else
			self.name = "unknown"
		end
		return self
	end
	self.texture = from
	self:setInt(x, y, width, height)
	self.originalWidth = width
	self.originalHeight = height
	self.packedWidth = width
	self.packedHeight = height
	return self
end

-- Flips the region, adjusting the offset so the image appears to be flip as if no whitespace has been removed for
-- packing.
function AtlasRegion.flip(self: AtlasRegion, x: boolean, y: boolean)
	TextureRegion.flip(self, x, y)
	if x then
		self.offsetX = self.originalWidth - self.offsetX - self:getRotatedPackedWidth()
	end
	if y then
		self.offsetY = self.originalHeight - self.offsetY - self:getRotatedPackedHeight()
	end
end

-- Returns the packed width considering the rotate value, if it is true then it returns the packedHeight, otherwise it
-- returns the packedWidth.
function AtlasRegion.getRotatedPackedWidth(self: AtlasRegion): number
	return if self.rotate then self.packedHeight else self.packedWidth
end

-- Returns the packed height considering the rotate value, if it is true then it returns the packedWidth, otherwise it
-- returns the packedHeight.
function AtlasRegion.getRotatedPackedHeight(self: AtlasRegion): number
	return if self.rotate then self.packedWidth else self.packedHeight
end

function AtlasRegion.toString(self: AtlasRegion): string
	return self.name
end

-- Whether x is an AtlasRegion: its class, or a superclass of its class, is AtlasRegion.
function AtlasRegion.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == AtlasRegion then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- What a pack file lists: its pages, and the regions on them.
--   AtlasPage: { textureFile, width, height, useMipMaps, minFilter, magFilter, uWrap, vWrap, texture? }
--   Region: { page, name, offsetX, offsetY, originalWidth, originalHeight, rotate, left, top, width, height, flip,
--     splits?, pads? }
local TextureAtlasData = {}
TextureAtlasData.__index = TextureAtlasData

TextureAtlasData.formatVersion = 0
TextureAtlasData.formatHeader = table.freeze({ 65, 65, 84, 76, 83 }) -- AATLS

export type TextureAtlasData = any

local FILTERS = JavaEnum.values(Texture.TextureFilter)
local WRAPS = JavaEnum.values(Texture.TextureWrap)

local function readPack(self: any, packFile: any, imagesDir: any, flip: boolean)
	local read = packFile:reads()
	for _, b in TextureAtlasData.formatHeader do
		if read:b() ~= b then
			error("IOException: Invalid binary header. Have you re-packed sprites?", 0)
		end
	end
	-- discard version
	read:b()

	while read:checkEOF() ~= -1 do
		local image = read:str()
		local file = imagesDir:child(image)

		local pageWidth, pageHeight = read:s(), read:s()

		local min, mag = FILTERS[read:b() + 1], FILTERS[read:b() + 1]
		local wrapX, wrapY = WRAPS[read:b() + 1], WRAPS[read:b() + 1]

		local rects = read:i()

		local page = {
			textureFile = file,
			width = pageWidth,
			height = pageHeight,
			useMipMaps = Texture.isMipMap(min),
			minFilter = min,
			magFilter = mag,
			uWrap = wrapX,
			vWrap = wrapY,
		}
		self.pages:add(page)

		for _ = 1, rects do
			local region: any = {
				page = page,
				name = read:str(),
				left = read:s(),
				top = read:s(),
				width = read:s(),
				height = read:s(),
				offsetX = 0,
				offsetY = 0,
				originalWidth = 0,
				originalHeight = 0,
				rotate = false,
				flip = flip,
			}

			-- offsets
			if read:bool() then
				region.offsetX = read:s()
				region.offsetY = read:s()
				region.originalWidth = read:s()
				region.originalHeight = read:s()
			end

			-- splits
			if read:bool() then
				region.splits = { read:s(), read:s(), read:s(), read:s() } :: { number }
			end

			-- pads
			if read:bool() then
				region.pads = { read:s(), read:s(), read:s(), read:s() } :: { number }
			end

			self.regions:add(region)
		end
	end
	read:close()
end

function TextureAtlasData.new(packFile: any?, imagesDir: any?, flip: boolean?): TextureAtlasData
	local self: any = setmetatable({}, TextureAtlasData)
	self.pages = Seq.new()
	self.regions = Seq.new()
	if packFile == nil then
		return self
	end
	local ok = pcall(readPack, self, packFile, imagesDir, flip == true)
	if not ok then
		error(`ArcRuntimeException: Error reading pack file: {(packFile :: any):toString()}`, 0)
	end
	return self
end

function TextureAtlasData.getPages(self: TextureAtlasData): any
	return self.pages
end

function TextureAtlasData.getRegions(self: TextureAtlasData): any
	return self.regions
end

local TextureAtlas = {}
TextureAtlas.__index = TextureAtlas

TextureAtlas.AtlasRegion = AtlasRegion
TextureAtlas.TextureAtlasData = TextureAtlasData

export type TextureAtlas = any

local function load(self: TextureAtlas, data: TextureAtlasData)
	local pageToTexture: { [any]: any } = {}
	for _, page in data.pages do
		local texture = page.texture
		if texture == nil then
			texture = Texture.new(page.textureFile:name(), page.width, page.height)
			texture.data = Texture.fileData(page.textureFile)
		end
		texture:setFilter(page.minFilter, page.magFilter)
		texture:setWrap(page.uWrap, page.vWrap)
		self.textures:add(texture)
		pageToTexture[page] = texture
		Threads.rest()
	end

	for _, region in data.regions do
		Threads.rest()
		local width, height = region.width, region.height
		local atlasRegion = AtlasRegion.new(
			pageToTexture[region.page],
			region.left,
			region.top,
			if region.rotate then height else width,
			if region.rotate then width else height
		)
		atlasRegion.name = region.name
		atlasRegion.offsetX = region.offsetX
		atlasRegion.offsetY = region.offsetY
		atlasRegion.originalHeight = region.originalHeight
		atlasRegion.originalWidth = region.originalWidth
		atlasRegion.rotate = region.rotate
		atlasRegion.splits = region.splits
		atlasRegion.pads = region.pads
		if region.flip then
			atlasRegion:flip(false, true)
		end
		self:putRegion(atlasRegion)
	end

	self.error = self:find("error")
end

-- The regionmap: it keeps byName, a Luau table for find, the same as itself, whoever changes it (DataImagePacker does,
-- through getRegionMap()). Hashing a name as Java does on every lookup is slow.
local RegionMap = setmetatable({}, ObjectMap)
RegionMap.__index = RegionMap
RegionMap.__iter = ObjectMap.__iter

local function newRegionMap(byName: { [string]: AtlasRegion }): any
	local self: any = ObjectMap.new()
	self.byName = byName
	return setmetatable(self, RegionMap)
end

-- putAll puts each.
function RegionMap.put(self: any, name: string, region: AtlasRegion): any
	self.byName[name] = region
	return ObjectMap.put(self, name, region)
end

function RegionMap.remove(self: any, name: string): any
	self.byName[name] = nil
	return ObjectMap.remove(self, name)
end

function RegionMap.clear(self: any, maximumCapacity: number?)
	table.clear(self.byName)
	ObjectMap.clear(self, maximumCapacity)
end

-- What an iterator over it removes is gone from byName too.
local function removeNamed(iterator: any)
	local index = iterator.currentIndex
	local name = if index >= 0 then iterator.map.keyTable[index + 1] else nil
	getmetatable(iterator).remove(iterator)
	iterator.map.byName[name :: string] = nil
end

for _, name in { "entries", "values", "keys" } do
	local get = (ObjectMap :: any)[name]
	RegionMap[name] = function(self: any): any
		local iterator = get(self)
		iterator.remove = removeNamed
		return iterator
	end
end

-- new(): an empty atlas to which regions can be added. new(data): what a TextureAtlasData, or nil, lists. new(packFile,
-- imagesDir?, flip?): the pack file's; if flip is true, all regions loaded will be flipped for use with a perspective
-- where 0,0 is the upper left corner.
function TextureAtlas.new(from: any?, imagesDir: any?, flip: boolean?): TextureAtlas
	local self: any = setmetatable({}, TextureAtlas)
	self.textures = ObjectSet.new(4)
	self.regions = Seq.new(false)
	self.drawables = ObjectMap.new()
	self.byName = {} :: { [string]: AtlasRegion }
	self.regionmap = newRegionMap(self.byName)
	-- By texture, its image.
	self.pixmaps = ObjectMap.new()
	self.error = nil
	self.whiteField = nil
	self.drawableScale = 1
	if type(from) == "string" then
		from = Core.files:internal(from)
	end
	if from ~= nil then
		if getmetatable(from) == TextureAtlasData then
			load(self, from)
		else
			if type(imagesDir) == "boolean" then
				imagesDir, flip = nil, imagesDir
			end
			load(self, TextureAtlasData.new(from, if imagesDir == nil then from:parent() else imagesDir, flip))
		end
	end
	return self
end

-- Returns a new texture atlas with only a blank texture region.
function TextureAtlas.blankAtlas(): TextureAtlas
	local a = TextureAtlas.new()
	local white = Pixmaps.blankTextureRegion()
	-- The host knows it by this name.
	white.texture.name = "white"
	a.whiteField = AtlasRegion.new(white)
	return a
end

function TextureAtlas.setDrawableScale(self: TextureAtlas, scale: number)
	self.drawableScale = scale
end

-- The part of the texture's image that is a region, by its name or itself.
function TextureAtlas.getPixmap(self: TextureAtlas, from: any): any
	local region = if type(from) == "string" then self:find(from) else from:asAtlas()
	if region.pixmapRegion == nil then
		local texture = region.texture
		local pix = self.pixmaps:getProv(texture, function(): any
			if texture:getTextureData() == nil then
				error(`TextureAtlas: the texture {texture} has no pixels`, 0)
			end
			return texture:getTextureData():getPixmap()
		end)
		region.pixmapRegion = PixmapRegion.new(pix, region:getX(), region:getY(), region.width, region.height)
	end

	return region.pixmapRegion
end

function TextureAtlas.getPixmaps(self: TextureAtlas): any
	return self.pixmaps
end

function TextureAtlas.disposePixmap(self: TextureAtlas, texture: any)
	local pixmap = self.pixmaps:get(texture)
	if pixmap ~= nil and not pixmap:isDisposed() then
		pixmap:dispose()
	end
	self.pixmaps:remove(texture)
end

-- Adds a region that has its name and its texture.
function TextureAtlas.putRegion(self: TextureAtlas, region: AtlasRegion)
	self.regions:add(region)
	self.regionmap:put(region.name, region)
end

-- Adds a region to the atlas. The specified texture will be disposed when the atlas is disposed.
function TextureAtlas.addRegion(
	self: TextureAtlas,
	name: string,
	from: any,
	x: number?,
	y: number?,
	width: number?,
	height: number?
): AtlasRegion
	if TextureRegion.instanceOf(from) then
		return self:addRegion(name, from.texture, from:getX(), from:getY(), from.width, from.height)
	end
	self.textures:add(from)
	local region = AtlasRegion.new(from, x, y, width, height)
	region.name = name
	region.originalWidth = width
	region.originalHeight = height
	self:putRegion(region)
	return region
end

-- Returns all regions in the atlas.
function TextureAtlas.getRegions(self: TextureAtlas): any
	return self.regions
end

-- Returns the region map in the atlas.
function TextureAtlas.getRegionMap(self: TextureAtlas): any
	return self.regionmap
end

-- The port's: getRegionMap().put(name, region), or getRegionMap().remove(name) without a region, for find to see.
function TextureAtlas.mapRegion(self: TextureAtlas, name: string, region: AtlasRegion?)
	if region == nil then
		self.regionmap:remove(name)
	else
		self.regionmap:put(name, region)
	end
	self.byName[name] = region
end

-- Returns the blank 1x1 texture region, if it exists.
function TextureAtlas.white(self: TextureAtlas): AtlasRegion
	if self.whiteField == nil then
		self.whiteField = self:find("white")
	end
	return self.whiteField
end

-- Finds and sets error region as name.
function TextureAtlas.setErrorRegion(self: TextureAtlas, name: string): boolean
	if self.error ~= nil or not self:has(name) then
		return false
	end
	self.error = self:find(name)
	return true
end

function TextureAtlas.isFound(self: TextureAtlas, region: any): boolean
	return region ~= self.error
end

-- find(name): the first region found with the specified name, or the error region (if it is defined); it throws if
-- there is neither. find(name, def): def, a region or the name of one, if there is no such region.
function TextureAtlas.find(self: TextureAtlas, name: string, ...: any): any
	if select("#", ...) == 0 then
		local r = self.byName[name]
		if r == nil then
			r = self.error
		end
		if r == nil and name ~= "error" then
			error(`IllegalArgumentException: The region "{name}" does not exist!`, 2)
		end
		return r
	end
	local def = (...)
	if type(def) == "string" then
		def = self:find(def)
	end
	local region = self.byName[name]
	return if region == nil or region == self.error then def else region
end

function TextureAtlas.has(self: TextureAtlas, s: string): boolean
	return self.byName[s] ~= nil
end

function TextureAtlas.getDrawable(self: TextureAtlas, name: string): any
	return self:drawable(name)
end

-- Creates and caches a new drawable by name. If nothing is found, returns an 'error' texture region drawable.
function TextureAtlas.drawable(self: TextureAtlas, name: string): any
	if self.drawables:containsKey(name) then
		return self.drawables:get(name)
	end

	-- These need Core, which a host may be loading this for.
	local ScaledNinePatchDrawable = require("../../scene/style/ScaledNinePatchDrawable")
	local TextureRegionDrawable = require("../../scene/style/TextureRegionDrawable")
	local out: any = nil

	if self:has(name) then
		local region = self:find(name)

		local splits, pads = region.splits, region.pads
		if splits ~= nil then
			local patch = NinePatch.new(region, splits[1], splits[2], splits[3], splits[4])
			if pads ~= nil then
				patch:setPadding(pads[1], pads[2], pads[3], pads[4])
			end
			out = ScaledNinePatchDrawable.new(patch, self.drawableScale)
		else
			out = TextureRegionDrawable.new(region, self.drawableScale)
		end
	end

	if self.error == nil and out == nil then
		error(`IllegalArgumentException: No drawable '{name}' found.`, 2)
	end
	if out == nil then
		out = TextureRegionDrawable.new(self.error)
	end
	self.drawables:put(name, out)

	return out
end

-- The drawables made so far, by name: an ObjectMap.
function TextureAtlas.getDrawables(self: TextureAtlas): any
	return self.drawables
end

-- Returns the first region found with the specified name as a NinePatch. The region must have been packed with ninepatch
-- splits. Nil if there is none.
function TextureAtlas.createPatch(self: TextureAtlas, name: string): any
	for _, region in self.regions do
		if region.name == name then
			local splits = region.splits
			if splits == nil then
				error(`IllegalArgumentException: Region does not have ninepatch splits: {name}`, 2)
			end
			local patch = NinePatch.new(region, splits[1], splits[2], splits[3], splits[4])
			if region.pads ~= nil then
				patch:setPadding(region.pads[1], region.pads[2], region.pads[3], region.pads[4])
			end
			return patch
		end
	end
	return nil
end

-- The textures of the pages, unordered.
function TextureAtlas.getTextures(self: TextureAtlas): any
	return self.textures
end

-- The first texture of the pages.
function TextureAtlas.texture(self: TextureAtlas): any
	return self.textures:first()
end

-- Releases all resources associated with this TextureAtlas instance. This releases all the textures backing all
-- TextureRegions and Sprites, which should no longer be used after calling dispose.
TextureAtlas.isDisposed = Disposable.isDisposed

function TextureAtlas.dispose(self: TextureAtlas)
	for _, texture in self.textures do
		texture:dispose()
	end
	for _, pixmap in self.pixmaps:values() do
		if not pixmap:isDisposed() then
			pixmap:dispose()
		end
	end
	self.textures:clear()
	self.pixmaps:clear()
end

return TextureAtlas
