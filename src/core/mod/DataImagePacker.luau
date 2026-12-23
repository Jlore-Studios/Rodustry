--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/DataImagePacker.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: nothing runs on another thread.
--
-- Manages data patch images.
--
-- The translation:
--   - Upstream reads, decodes and packs each image on whichever thread is free, so the order in which they reach the packer,
--     and so where each lands, differs from run to run. Here they go in the order of the list.
--   - addTexture decodes at once, where upstream has a thread that decodes one image after another. What it then does to the
--     atlas is posted to the application, as upstream's is, so textures still come and go in the order they were asked for.
--
-- As upstream: unload takes the textures of a map's images out of Core.atlas, but leaves their regions, which it removes
-- only from the images' own atlas.
local Core = require("../arc/Core")
local Drawf = require("../graphics/Drawf")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local DataInputStream = require("../java/DataInputStream")
local Log = require("../arc/util/Log")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local ObjectMap = require("../arc/struct/ObjectMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local Pixmap = require("../arc/graphics/Pixmap")
local PixmapPacker = require("../arc/graphics/g2d/PixmapPacker")
local Pixmaps = require("../arc/graphics/Pixmaps")
local Seq = require("../arc/struct/Seq")
local Texture = require("../arc/graphics/Texture") :: any
local TextureAtlas = require("../arc/graphics/g2d/TextureAtlas")
local Throwable = require("../java/Throwable")
local Time = require("../arc/util/Time")
local Vars = require("../Vars") :: any

local f32 = Num.f32
local AtlasRegion = TextureAtlas.AtlasRegion
local TextureFilter = Texture.TextureFilter

local DataImagePacker = {}
DataImagePacker.__index = DataImagePacker

DataImagePacker.regionPrefix = "dp-"
-- Prefix for images pushed dynamically by the server via addTexture, as opposed to map/mod data patches.
DataImagePacker.serverRegionPrefix = "net-"

local regionPrefix, serverRegionPrefix = DataImagePacker.regionPrefix, DataImagePacker.serverRegionPrefix

type Fields = {
	patchAtlas: any,
	serverImages: ObjectMap.ObjectMap,
}

export type DataImagePacker = typeof(setmetatable({} :: Fields, DataImagePacker))

function DataImagePacker.new(): DataImagePacker
	return setmetatable({
		patchAtlas = nil :: any,
		-- Textures added at runtime via addTexture(), keyed by their unprefixed name. Tracked separately from patchAtlas
		-- so they can be added/removed individually.
		serverImages = ObjectMap.new(),
	}, DataImagePacker)
end

-- The width and height a PNG's header gives, or nil for what isn't one, or has none.
local function sizeOf(image: any): (number?, number?)
	local ok, width, height = pcall(function(): (number?, number?)
		local input = DataInputStream.new(image:getCacheFile():read())
		local hi, lo = input:readLong()
		if hi ~= 0x89504e47 or lo ~= 0x0d0a1a0a then
			return nil, nil --not a PNG
		end
		input:readInt() --length
		if input:readInt() ~= 0x49484452 then
			return nil, nil --no HDR
		end
		return input:readInt(), input:readInt()
	end)
	if not ok or width == nil or height == nil or width <= 0 or height <= 0 then
		return nil, nil
	end
	return width, height
end

local function isEnvironment(image: any): boolean
	return string.find(image.path, "blocks/environment/", 1, true) ~= nil
end

-- Packs a new set of images. If images are already packed, disposes of the old ones.
function DataImagePacker.pack(self: DataImagePacker, images: any)
	if self.patchAtlas ~= nil then
		self:unload()
	end
	if images:isEmpty() then
		return
	end

	Time.mark()

	local totalSumArea, maxSize = 0, 0
	for _, image in images do
		local width, height = sizeOf(image)
		if width ~= nil and height ~= nil then
			totalSumArea = Num.int32(totalSumArea + Num.imul(width, height))
			maxSize = math.max(maxSize, width, height)
		end
	end

	local targetPower = Mathf.nextPowerOfTwo(Num.toInt(f32(Mathf.sqrt(totalSumArea) * f32(1.35))))
	local targetSize = Mathf.clamp(math.max(targetPower, maxSize), 128, math.min(4096, Vars.maxTextureSize))

	local packer = PixmapPacker.new(targetSize, targetSize, 2, true)

	--env regions are packed onto a special reserved region
	local anyEnv = images:containsBoolf(isEnvironment)
	local envReserveRegion = Core.atlas:find("data-patch-reserved-env")
	local envPacker: any = if anyEnv
		then PixmapPacker.new(envReserveRegion.width, envReserveRegion.height, 2, true)
		else nil

	local toPack, pending = Seq.new(), Seq.new()
	local generatedNames = ObjectSet.new()

	--this makes sure that generated images are prioritized
	for _, image in images do
		if image:isGenerated() then
			generatedNames:add(image.name)
			toPack:add(image)
		else
			pending:add(image)
		end
	end

	for _, image in pending do
		if not generatedNames:contains(image.name) then
			toPack:add(image)
		end
	end

	local failedEnv = false
	for _, image in toPack do
		local cacheFile = image:getCacheFile()
		--logged elsewhere
		if cacheFile == nil then
			continue
		end

		local ok, thrown = pcall(function()
			local pixmap = Pixmap.new(cacheFile)
			Pixmaps.antialias(pixmap)
			Drawf.checkBleed(pixmap)
			--don't add the double dp prefix, only add it if it's not already present
			local prefixed = image:isGenerated() and string.find(image.name, "-dp-", 1, true) ~= nil
			local name = (if prefixed then "" else regionPrefix) .. image.name

			if anyEnv and isEnvironment(image) then
				if not failedEnv then
					envPacker:pack(name, pixmap)
				end
			else
				packer:pack(name, pixmap)
			end

			pixmap:dispose()
		end)
		if not ok then
			local e = Throwable.of(thrown)
			if
				e.className == "arc.util.ArcRuntimeException"
				and string.find(e:getMessage() or "", "one page", 1, true) ~= nil
			then
				--never so upstream either: a second page takes what doesn't fit, and its images are lost
				failedEnv = true
			else
				Log.errThrowable("Invalid patch image: " .. image.path, e)
			end
		end
	end

	if envPacker ~= nil and failedEnv then
		Log.warn(
			`[Patch Atlas] Unable to fit all environment images into a {envPacker:getPageWidth()}x{envPacker:getPageHeight()} page. Reduce the size or number of images.`
		)
	end

	local filter = if Core.settings:getBool("linear", not Vars.mobile)
		then TextureFilter.linear
		else TextureFilter.nearest
	local patchAtlas = packer:generateTextureAtlas(filter, filter, false)
	self.patchAtlas = patchAtlas

	if envPacker ~= nil and envPacker:getPages().size > 0 then
		--directly update existing atlas page's reserved region
		local page = envPacker:getPages():first()
		local left, top = envReserveRegion:getX(), envReserveRegion:getY()
		envReserveRegion.texture:draw(page:getPixmap(), left, top)

		--manually add rects to the patch atlas with texture and offsets based on env atlas
		for _, name in page.addedRects do
			local rect = page.rects:get(name)
			local region = AtlasRegion.new(
				envReserveRegion.texture,
				Num.toInt(rect.x) + left,
				Num.toInt(rect.y) + top,
				Num.toInt(rect.width),
				Num.toInt(rect.height)
			)

			if rect.splits ~= nil then
				region.splits = rect.splits
				region.pads = rect.pads
			end

			region.name = name
			region.offsetX = rect.offsetX
			region.offsetY = Num.toInt(rect.originalHeight - rect.height - rect.offsetY)
			region.originalWidth = rect.originalWidth
			region.originalHeight = rect.originalHeight

			patchAtlas:getRegions():add(region)
			patchAtlas:getRegionMap():put(name, region)
		end
	end

	self:printStats(packer, envPacker)

	packer:forceDispose()
	--textures are never updated, so force disposal
	if envPacker ~= nil then
		envPacker:forceDispose()
	end

	Core.atlas:getTextures():addAll(patchAtlas:getTextures())
	Core.atlas:getRegionMap():putAll(patchAtlas:getRegionMap())
	--getRegions is intentionally not modified, it's a hassle to manage, O(n) to unapply, and not used anywhere important.
	--there's no point.

	Log.debug("[Patch Atlas] Time to pack: @ms", { Time.elapsed() })
end

-- Takes one of the server's images out of the atlas.
local function forget(name: string, texture: any)
	Core.atlas:getRegionMap():remove(serverRegionPrefix .. name)
	Core.atlas:getTextures():remove(texture)
	texture:dispose()
	Core.atlas:getDrawables():remove(serverRegionPrefix .. name)
end

function DataImagePacker.unload(self: DataImagePacker)
	local patchAtlas = self.patchAtlas
	if patchAtlas ~= nil then
		for _, texture in patchAtlas:getTextures() do
			if texture ~= nil then
				Core.atlas:getTextures():remove(texture)
			end
		end
		for _, region in patchAtlas:getRegions() do
			if region ~= nil then
				patchAtlas:getRegionMap():remove(region.name)
				patchAtlas:getDrawables():remove(region.name)
			end
		end

		patchAtlas:dispose()
		self.patchAtlas = nil
	end

	self.serverImages:each(forget)
	self.serverImages:clear()
end

-- Removes a texture previously added with addTexture.
local function removeTexture(self: DataImagePacker, name: string)
	local texture = self.serverImages:remove(name)
	if texture ~= nil then
		forget(name, texture)
	end
end

-- Decodes PNG bytes and registers them into the atlas under "netRegionPrefix + name", replacing any existing image with
-- the same name.
function DataImagePacker.addTexture(self: DataImagePacker, name: string, pngData: buffer)
	local ok, decoded: any = pcall(Pixmap.new, pngData)
	if not ok then
		Log.errThrowable(`Invalid server-provided image data for '{name}'`, Throwable.of(decoded))
		return
	end
	local pixmap = decoded

	local maxImageSize = (require :: any)("./DataPatcher").maxImageSize
	if pixmap.width > maxImageSize or pixmap.height > maxImageSize then
		Log.err(`Server-provided image '{name}' exceeds max size of {maxImageSize}`)
		pixmap:dispose()
		return
	end

	Core.app:post(function()
		removeTexture(self, name)

		local texture = Texture.new(pixmap)
		pixmap:dispose()

		local region = AtlasRegion.new(texture, 0, 0, texture.width, texture.height)
		region.name = serverRegionPrefix .. name

		self.serverImages:put(name, texture)
		Core.atlas:getTextures():add(texture)
		Core.atlas:getRegionMap():put(serverRegionPrefix .. name, region)

		--fired with the full atlas region name
		Events.fire(EventType.TextureStreamEvent.new(serverRegionPrefix .. name))
	end)
end

-- Queues a texture for removal. Will run after any pending addTexture calls so that races do not occur.
function DataImagePacker.removeTextureQueued(self: DataImagePacker, name: string)
	Core.app:post(function()
		removeTexture(self, name)
	end)
end

function DataImagePacker.printStats(_self: DataImagePacker, mainPacker: any, envPacker: any)
	if Log.level ~= Log.LogLevel.debug then
		return
	end
	local function stats(packer: any)
		local pages = packer:getPages()
		local total = pages:sum(function(p: any): number
			return p.rects.size
		end)
		local several = pages.size > 1
		Log.debug(
			"[Patch Atlas] "
				.. (if packer == mainPacker then "Main: " else "Env: ")
				.. (if several then "&fb&lr" else "&lg")
				.. `@ page@&lc ({total} sprites)`,
			{ pages.size, if several then "s" else "" }
		)
		local i = 0
		for _, page in pages do
			local totalArea = 0
			for _, region in page:getRects():values() do
				totalArea = f32(totalArea + region:area())
			end

			local width, height = page:getPixmap().width, page:getPixmap().height
			local used = Num.toInt(f32(f32(totalArea / (width * height)) * 100))
			Log.debug("[Patch Atlas] - [@] @x@ (&lk@% used&fr)", { i, width, height, used })

			i += 1
		end
	end
	stats(mainPacker)
	if envPacker ~= nil then
		stats(envPacker)
	end
end

return DataImagePacker
