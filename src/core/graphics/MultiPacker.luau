--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/MultiPacker.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads that differ in how many arguments they take are one method.

-- Packs the images of mods and generated ones, each kind onto pages of its own.
--
-- The translation:
--   - get(name) and get(region) are one method, has(name) and has(type, name) too, and add takes a Pixmap or a
--     PixmapRegion, with optional splits and pads.
--   - A PageType's width and height are in PageType.sizes, by its ordinal + 1, since an enum's constants have none here.
local Core = require("../arc/Core")
local JavaEnum = require("../java/JavaEnum")
local Log = require("../arc/util/Log")
local Num = require("../java/Num")
local ObjectSet = require("../arc/struct/ObjectSet")
local PixmapPacker = require("../arc/graphics/g2d/PixmapPacker")
local Vars = require("../Vars")

-- There are several pages for sprites.
-- main page (sprites.png) - all sprites for units, weapons, placeable blocks, effects, bullets, etc
-- environment page (sprites2.png) - all sprites for things in the environmental cache layer
-- ui page (sprites3.png) - content icons, white icons, fonts and UI elements
-- rubble page (sprites4.png) - scorch textures for unit deaths & wrecks
-- editor page (sprites5.png) - all sprites needed for rendering in the editor, including block icons and a few minor
-- sprites
local PageType = {
	-- main page can be massive, but 8192 throws GL_OUT_OF_MEMORY on some GPUs and I can't deal with it yet.
	main = JavaEnum.value("main", 0),
	environment = JavaEnum.value("environment", 1),
	ui = JavaEnum.value("ui", 2),
	rubble = JavaEnum.value("rubble", 3),
}

local sizes = { { 4096, 4096 }, { 4096, 4096 }, { 4096, 4096 }, { 4096, 2048 } }

local all = JavaEnum.values(PageType)

local MultiPacker = {}
MultiPacker.__index = MultiPacker

MultiPacker.PageType = table.freeze(PageType)
MultiPacker.pageTypes = table.freeze(all)

export type MultiPacker = any

-- initialize is true without one.
function MultiPacker.new(initialize: boolean?): MultiPacker
	local self: any = setmetatable({}, MultiPacker)
	self.packers = nil
	self.outlined = ObjectSet.new()
	if initialize ~= false then
		self.packers = {}
		for i, size in sizes do
			self.packers[i] = PixmapPacker.new(
				math.min(Vars.maxTextureSize, size[1]),
				math.min(Vars.maxTextureSize, size[2]),
				2,
				true
			)
		end
	end
	return self
end

function MultiPacker.get(_self: MultiPacker, region: any): any
	return Core.atlas:getPixmap(region)
end

function MultiPacker.getPacked(self: MultiPacker, name: string): any
	for _, packer in self.packers do
		local region = packer:getRegion(name)
		if region ~= nil then
			return region
		end
	end
	return nil
end

function MultiPacker.printStats(self: MultiPacker)
	if Log.level ~= Log.LogLevel.debug then
		return
	end

	for index, type_ in all do
		local packer = self.packers[index]
		local pages = packer:getPages()
		Log.debug("[Atlas] [&ly@&fr]", { type_.name })
		Log.debug(
			"[Atlas] - " .. (if pages.size > 1 then "&fb&lr" else "&lg") .. "@ page@&r",
			{ pages.size, if pages.size > 1 then "s" else "" }
		)
		for i, page in pages do
			local totalArea = 0
			for _, region in page:getRects():values() do
				totalArea += region:area()
			end

			local width, height = page:getPixmap().width, page:getPixmap().height
			local used = Num.toInt(Num.f32(Num.f32(totalArea / (width * height)) * 100))
			Log.debug("[Atlas] - [@] @x@ (&lk@% used&fr)", { i, width, height, used })
		end
	end
end

-- Returns whether this image was not already outlined.
function MultiPacker.registerOutlined(self: MultiPacker, named: string): boolean
	return self.outlined:add(named)
end

function MultiPacker.isOutlined(self: MultiPacker, name: string): boolean
	return self.outlined:contains(name)
end

-- has(name): on any page. has(type, name).
function MultiPacker.has(self: MultiPacker, a: any, name: string?): boolean
	if name ~= nil then
		return self.packers[a.ordinal + 1]:getRect(name) ~= nil
	end
	for _, packer in self.packers do
		if packer:getRect(a) ~= nil then
			return true
		end
	end
	return false
end

-- Adds a PixmapRegion, or a Pixmap.
function MultiPacker.add(
	self: MultiPacker,
	type_: any,
	name: string,
	region: any,
	splits: { number }?,
	pads: { number }?
)
	self.packers[type_.ordinal + 1]:pack(name, region, splits, pads)
end

function MultiPacker.flush(self: MultiPacker, filter: any, atlas: any): any
	for _, p in self.packers do
		p:updateTextureAtlas(atlas, filter, filter, false, false)
	end
	return atlas
end

function MultiPacker.dispose(self: MultiPacker)
	if self.packers == nil then
		return
	end
	for i, packer in self.packers do
		-- the UI packer's image is later used when merging with the font, don't dispose it
		if i ~= PageType.ui.ordinal + 1 then
			packer:forceDispose()
		end
	end
end

-- Disposable's default.
function MultiPacker.isDisposed(_self: MultiPacker): boolean
	return false
end

return MultiPacker
