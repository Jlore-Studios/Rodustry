--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/DataManager.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: makes its patcher, packer and loaders on first use.
--
-- The data assets of the map being played: patches and content, and the images, sounds, music and bundles they use.
-- GameState.data is the game's.
--
-- The patcher, the packer and the loaders are made on first use, and their modules required then: Vars makes a GameState, and so one
-- of these, while it loads, and they require Vars. A game without data packs never loads them, nor the classes' data.
local Class = require("../java/Class") :: any
local Log = require("../arc/util/Log")
local Obj = require("../java/Obj")
local ObjectMap = require("../arc/struct/ObjectMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local Seq = require("../arc/struct/Seq")
local Throwable = require("../java/Throwable")

local DataManager = {}
DataManager.__index = DataManager

export type DataManager = any

function DataManager.new(): DataManager
	return setmetatable({
		patcher = nil :: any,
		packer = nil :: any,
		soundLoader = nil :: any,
		bundleLoader = nil :: any,
		assets = ObjectMap.new(),
		orderedAssets = Seq.new(),
		orderedExternalAssets = Seq.new(),
	}, DataManager)
end

local function assetTypes(): any
	return (require :: any)("./data/DataAssetType")
end

local function headless(): boolean
	return (require :: any)("../Vars").headless
end

local function getPatcher(self: DataManager): any
	if self.patcher == nil then
		self.patcher = (require :: any)("./DataPatcher").new()
	end
	return self.patcher
end

local function getPacker(self: DataManager): any
	if self.packer == nil then
		self.packer = (require :: any)("./DataImagePacker").new()
	end
	return self.packer
end

local function getSoundLoader(self: DataManager): any
	if self.soundLoader == nil then
		self.soundLoader = (require :: any)("./DataAudioLoader").new()
	end
	return self.soundLoader
end

local function getBundleLoader(self: DataManager): any
	if self.bundleLoader == nil then
		self.bundleLoader = (require :: any)("./DataBundleLoader").new()
	end
	return self.bundleLoader
end

function DataManager.getAudioName(self: DataManager, file: any): string?
	return if file == nil then nil else getSoundLoader(self):getName(file)
end

local function rebuildOrderedAssets(self: DataManager)
	self.orderedAssets:clear()
	self.orderedExternalAssets:clear()
	for _, type in assetTypes().all do
		local seq = self.assets:get(type)
		if seq ~= nil then
			self.orderedAssets:addAll(seq)
			if not type.embedded then
				self.orderedExternalAssets:addAll(seq)
			end
		end
	end
end

function DataManager.reloadContent(self: DataManager, reloadArrays: boolean)
	getPatcher(self):apply(self:getPatches(), self:getContent(), reloadArrays)

	rebuildOrderedAssets(self)
end

-- The packer that content gives its icons to: each becomes an image of the pack's, under the content's hash. imageMap has
-- the pack's images by region name, and packed is told of each new one.
local function newSaver(images: any, imageMap: any, error_: any, hash: () -> string, packed: () -> ()): (any, any)
	local Vars = (require :: any)("../Vars")
	local ImageAsset = (require :: any)("./data/ImageAsset")
	local MultiPacker = (require :: any)("../graphics/MultiPacker")
	local Pixmap = (require :: any)("../arc/graphics/Pixmap")
	local PixmapIO = (require :: any)("../arc/graphics/PixmapIO")
	local PixmapRegion = (require :: any)("../arc/graphics/g2d/PixmapRegion")
	local regionPrefix = (require :: any)("./DataImagePacker").regionPrefix

	local imagePixmaps = ObjectMap.new()
	local serverGeneratedDir = if headless() then Vars.dataDirectory:child("assets/sprites/generated") else nil
	local saver = MultiPacker.new(false)

	function saver.add(_: any, _type: any, name: string, given: any)
		-- MultiPacker.add(type, name, Pixmap) hands its region on.
		local region = if Pixmap.instanceOf(given) then PixmapRegion.new(given) else given
		local ok, thrown = pcall(function()
			if region.pixmap.width > 2000 then
				error("IllegalArgumentException: Max image size exceeded", 0)
			end

			--strip duplicate prefix
			if string.sub(name, 1, #regionPrefix) == regionPrefix then
				name = string.sub(name, #regionPrefix + 1)
			end
			local path = `generated/{hash()}/{name}.png`
			local newImage = ImageAsset.new()

			local bytes = PixmapIO.writePngBytes(region.pixmap)
			if headless() then --TODO: doesn't actually work on the server yet
				local file = serverGeneratedDir:child(name .. ".png")
				file:writeBytes(bytes)
				newImage:readOverride(path, file)
			else
				newImage:setPath(path)
				newImage:updateData(bytes)
			end

			images:add(newImage)
			packed()
		end)
		if not ok then
			Log.errThrowable("Failed to pack image " .. name, Throwable.of(thrown))
		end
	end

	-- has(name) and has(type, name).
	function saver.has(_: any, a: any, name: string?): boolean
		return imageMap:containsKey(if name ~= nil then name else a)
	end

	-- get(region) and get(name).
	function saver.get(_: any, a: any): any
		local name = if type(a) == "string" then a else a.name
		local pix = imagePixmaps:get(name)
		if pix ~= nil then
			return pix
		end

		local image = imageMap:get(name)
		if image == nil then
			return error_
		end

		local ok, result = pcall(function(): any
			return PixmapRegion.new(Pixmap.new(image:getCacheFileNoNull()))
		end)
		if not ok then
			Log.errThrowable("Failed loading image: " .. image.path, Throwable.of(result))
			result = error_
		end
		imagePixmaps:put(name, result)
		return result
	end

	return saver, imagePixmaps
end

function DataManager.regenerateContentSprites(self: DataManager, forcePack: boolean)
	local allContent = getPatcher(self):getAddedContent()

	--TODO: what to do when headless (server?)
	if allContent:isEmpty() then
		if forcePack then
			self:reloadImages()
		end
		return
	end

	local Fi = (require :: any)("../arc/files/Fi")
	local unlockable = Class.forName("mindustry.ctype.UnlockableContent")

	local contentToPack = allContent:select(function(c: any): boolean
		return unlockable:isInstance(c) and c.minfo.asset ~= nil
	end)
	local existingContentHashes, imagesWithHashes = ObjectSet.new(), ObjectSet.new()
	local hashes = ObjectMap.new()

	--store hashes based on JSON contents
	for _, content in contentToPack do
		local hash = content.minfo.asset:hashData()
		hashes:put(content, hash)
		existingContentHashes:add(hash)
	end

	local images = self:getImages()
	images:removeAll(function(i: any): boolean
		if i:isGenerated() then
			local imageToContentHash = Fi.new(i.path):parent():name()
			imagesWithHashes:add(imageToContentHash)
			--don't remove images that correspond to content that exists with that hash
			return not existingContentHashes:contains(imageToContentHash)
		end
		return false
	end)

	--remove content that doesn't need to be packed
	contentToPack:removeAll(function(u: any): boolean
		return imagesWithHashes:contains(hashes:get(u))
	end)

	local regionPrefix = (require :: any)("./DataImagePacker").regionPrefix
	local imageMap = ObjectMap.new()
	for _, image in images do
		imageMap:put(regionPrefix .. image.name, image)
	end
	local packed = 0
	local PixmapRegion = (require :: any)("../arc/graphics/g2d/PixmapRegion")
	local error_ = PixmapRegion.new((require :: any)("../arc/graphics/Pixmaps").blankPixmap())
	local currentHash = ""

	local saver, imagePixmaps = newSaver(images, imageMap, error_, function(): string
		return currentHash
	end, function()
		packed += 1
	end)

	for _, content in contentToPack do
		currentHash = hashes:get(content)

		local ok, thrown = pcall(content.createIcons, content, saver)
		if not ok then
			Log.errThrowable(Throwable.of(thrown))
		end
	end

	imagePixmaps:each(function(_, val: any)
		val.pixmap:dispose()
	end)
	error_.pixmap:dispose()

	if not headless() and (packed > 0 or forcePack) then
		self:reloadImages()

		for _, cont in contentToPack do
			local ok, thrown = pcall(function()
				cont:loadIcon()
				cont:load()
			end)
			if not ok then
				Log.errThrowable("Failed to load icons for " .. Obj.toString(cont), Throwable.of(thrown))
			end
		end
	end
end

function DataManager.reloadPatches(self: DataManager, patches: any)
	if patches ~= self:getPatches() then
		self:getPatches():set(patches)
	end

	getPatcher(self):unapply()
	getPatcher(self):apply(patches, self:getContent())

	rebuildOrderedAssets(self)
end

-- Java's reloadImages() and reloadImages(Seq).
function DataManager.reloadImages(self: DataManager, images: any?)
	if images ~= nil and images ~= self:getImages() then
		self:getImages():set(images)
	end

	local packer = getPacker(self)
	packer:unload()
	packer:pack(self:getImages())

	rebuildOrderedAssets(self)
end

-- Adds/replaces a single image pushed by the server at runtime, independent of map/mod data patches.
-- Use NetServer.sendTexture to send a texture to connected clients.
function DataManager.addTexture(self: DataManager, name: string, pngData: buffer)
	if not headless() then
		getPacker(self):addTexture(name, pngData)
	end
end

-- Removes a texture previously added with addTexture.
-- Use NetServer.removeTexture to remove a texture from connected clients.
function DataManager.removeTexture(self: DataManager, name: string)
	if not headless() then
		getPacker(self):removeTextureQueued(name)
	end
end

function DataManager.reloadAudio(self: DataManager)
	getSoundLoader(self):unload()
	getSoundLoader(self):load(self:getSounds(), self:getMusic())

	rebuildOrderedAssets(self)
end

function DataManager.load(self: DataManager, newAssets: any)
	self:unload() -- if already loaded

	if newAssets:isEmpty() then
		return
	end

	for _, asset in newAssets do
		self:getAssets(asset:getType()):add(asset)
	end

	getSoundLoader(self):load(self:getSounds(), self:getMusic())

	if not headless() then
		getBundleLoader(self):load(self:getBundles())
		getPacker(self):pack(self:getImages())
	end

	getPatcher(self):apply(self:getPatches(), self:getContent())

	rebuildOrderedAssets(self)
end

function DataManager.unload(self: DataManager)
	if self.patcher ~= nil then
		self.patcher:unapply()
	end
	if not headless() then
		if self.bundleLoader ~= nil then
			self.bundleLoader:unload()
		end
		if self.packer ~= nil then
			self.packer:unload()
		end
	end
	if self.soundLoader ~= nil then
		self.soundLoader:unload()
	end

	self.assets:clear()
	self.orderedAssets:clear()
	self.orderedExternalAssets:clear()
end

-- Broken assets with no cache file.
function DataManager.getMissingAssets(self: DataManager): any
	return self.orderedExternalAssets:select(function(d: any): boolean
		return not d:isCached()
	end)
end

function DataManager.getAllAssets(self: DataManager): any
	return self.orderedAssets
end

function DataManager.hasAssetPath(self: DataManager, type: any, path: string): boolean
	return self:getAssets(type):containsBoolf(function(a: any): boolean
		return a.path == path
	end)
end

function DataManager.hasAssetName(self: DataManager, type: any, name: string): boolean
	return self:getAssets(type):containsBoolf(function(a: any): boolean
		return a.name == name
	end)
end

function DataManager.hasAssetNameOrPath(self: DataManager, type: any, name: string, path: string): boolean
	return self:getAssets(type):containsBoolf(function(a: any): boolean
		return a.name == name or a.path == path
	end)
end

-- Whether any assets like audio/images (external to saves) are loaded, requiring separate network transmission.
function DataManager.hasExternalAssets(self: DataManager): boolean
	return self.orderedExternalAssets.size > 0
end

-- All assets that can be external to a save (for network sync).
function DataManager.getAllExternalAssets(self: DataManager): any
	return self.orderedExternalAssets
end

function DataManager.isPatched(self: DataManager, content: any): boolean
	return self.patcher ~= nil and self.patcher:isPatched(content)
end

function DataManager.getAssets(self: DataManager, type: any): any
	return self.assets:getProv(type, Seq.new)
end

function DataManager.clearGeneratedImages(self: DataManager)
	self:getImages():removeAll(function(image: any): boolean
		return image:isGenerated()
	end)
end

function DataManager.getImages(self: DataManager): any
	return self:getAssets(assetTypes().image)
end

function DataManager.getPatches(self: DataManager): any
	return self:getAssets(assetTypes().patch)
end

function DataManager.getMusic(self: DataManager): any
	return self:getAssets(assetTypes().music)
end

function DataManager.getSounds(self: DataManager): any
	return self:getAssets(assetTypes().sound)
end

function DataManager.getBundles(self: DataManager): any
	return self:getAssets(assetTypes().bundle)
end

function DataManager.getContent(self: DataManager): any
	return self:getAssets(assetTypes().content)
end

return DataManager
