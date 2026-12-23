--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/DataManager.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: a client's images and generated sprites wait for DataImagePacker.
--
-- The data assets of the map being played: patches and content, and the images, sounds, music and bundles they use.
-- GameState.data is the game's.
--
-- The patcher and the loaders are made on first use, and their modules required then: Vars makes a GameState, and so one
-- of these, while it loads, and they require Vars. A game without data packs never loads them, nor the classes' data.
--
-- Not yet ported: what draws. Packing images (reloadImages, addTexture, removeTexture, and load's with a client), and
-- regenerateContentSprites once a pack adds content.
local ObjectMap = require("../arc/struct/ObjectMap")
local Seq = require("../arc/struct/Seq")

local DataManager = {}
DataManager.__index = DataManager

export type DataManager = any

local function notPorted(what: string): never
	return error(`DataManager: not yet ported ({what})`, 3)
end

function DataManager.new(): DataManager
	return setmetatable({
		patcher = nil :: any,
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

-- DataImagePacker's unload and pack: nothing to do without an image.
local function packImages(images: any)
	if images.size > 0 then
		notPorted("DataImagePacker")
	end
end

function DataManager.reloadContent(self: DataManager, reloadArrays: boolean)
	getPatcher(self):apply(self:getPatches(), self:getContent(), reloadArrays)

	rebuildOrderedAssets(self)
end

function DataManager.regenerateContentSprites(self: DataManager, forcePack: boolean)
	if getPatcher(self):getAddedContent():isEmpty() then
		if forcePack then
			self:reloadImages()
		end
		return
	end
	notPorted("rendering")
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

	packImages(self:getImages())

	rebuildOrderedAssets(self)
end

-- Adds/replaces a single image pushed by the server at runtime, independent of map/mod data patches.
function DataManager.addTexture(_self: DataManager, _name: string, _pngData: buffer)
	if not headless() then
		notPorted("DataImagePacker")
	end
end

-- Removes a texture previously added with addTexture.
function DataManager.removeTexture(_self: DataManager, _name: string)
	if not headless() then
		notPorted("DataImagePacker")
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
		packImages(self:getImages())
	end

	getPatcher(self):apply(self:getPatches(), self:getContent())

	rebuildOrderedAssets(self)
end

function DataManager.unload(self: DataManager)
	if self.patcher ~= nil then
		self.patcher:unapply()
	end
	if self.bundleLoader ~= nil and not headless() then
		self.bundleLoader:unload()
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
