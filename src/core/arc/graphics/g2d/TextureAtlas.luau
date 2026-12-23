--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/g2d/TextureAtlas.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: regions by name; no pack files, pixmaps, drawables or nine patches.

-- Images by name. Upstream loads them from a pack file its TexturePacker wrote, several images to a texture; here a
-- host adds each one (addRegion), and tools/sprites' manifest gives each its own texture.
-- @author Nathan Sweet
--
-- The translation:
--   - find(name), find(name, String def) and find(name, TextureRegion def) are one find. A nil default counts as one
--     given, as Java's null does: find(name, nil) is nil where find(name) is the error region.
--   - error is a Luau global but also a field name here, which Luau allows: atlas.error is the error region.
--   - addRegion(name, texture, x, y, width, height) and addRegion(name, region) are one method.
--   - white() keeps its name, and the field it caches in is whiteField (CLAUDE.md, rule 3).
--
-- Partial (port/status.json), each missing path erroring "not yet ported": TextureAtlasData (the pack file), getPixmap,
-- getPixmaps and disposePixmap (Pixmap), drawable, getDrawable and getDrawables (arc.scene.style), and createPatch
-- (NinePatch).
local ObjectMap = require("../../struct/ObjectMap")
local ObjectSet = require("../../struct/ObjectSet")
local Seq = require("../../struct/Seq")
local Texture = require("../Texture")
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

local TextureAtlas = {}
TextureAtlas.__index = TextureAtlas

TextureAtlas.AtlasRegion = AtlasRegion

export type TextureAtlas = any

local function notPorted(what: string): never
	error(`TextureAtlas: not yet ported ({what})`, 3)
end

-- Creates an empty atlas to which regions can be added.
function TextureAtlas.new(): TextureAtlas
	local self: any = setmetatable({}, TextureAtlas)
	self.textures = ObjectSet.new(4)
	self.regions = Seq.new(false)
	self.regionmap = ObjectMap.new()
	-- The port's: regionmap's entries in a Luau table, for find. Hashing a name as Java does on every lookup is slow.
	self.byName = {} :: { [string]: AtlasRegion }
	self.error = nil
	self.whiteField = nil
	self.drawableScale = 1
	return self
end

-- Returns a new texture atlas with only a blank texture region.
function TextureAtlas.blankAtlas(): TextureAtlas
	local a = TextureAtlas.new()
	-- Pixmaps.blankTextureRegion(): one white pixel.
	a.whiteField = AtlasRegion.new(TextureRegion.new(Texture.new("white", 1, 1)))
	return a
end

function TextureAtlas.setDrawableScale(self: TextureAtlas, scale: number)
	self.drawableScale = scale
end

function TextureAtlas.getPixmap(_self: TextureAtlas, _region: any): any
	return notPorted("Pixmap")
end

function TextureAtlas.getPixmaps(_self: TextureAtlas): any
	return notPorted("Pixmap")
end

function TextureAtlas.disposePixmap(_self: TextureAtlas, _texture: any)
	notPorted("Pixmap")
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
	self.regions:add(region)
	self.regionmap:put(name, region)
	self.byName[name] = region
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

function TextureAtlas.getDrawable(_self: TextureAtlas, _name: string): any
	return notPorted("Drawable")
end

-- Creates and caches a new drawable by name.
function TextureAtlas.drawable(_self: TextureAtlas, _name: string): any
	return notPorted("Drawable")
end

function TextureAtlas.getDrawables(_self: TextureAtlas): any
	return notPorted("Drawable")
end

function TextureAtlas.createPatch(_self: TextureAtlas, _name: string): any
	return notPorted("NinePatch")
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
function TextureAtlas.dispose(self: TextureAtlas)
	for _, texture in self.textures do
		texture:dispose()
	end
	self.textures:clear()
end

return TextureAtlas
