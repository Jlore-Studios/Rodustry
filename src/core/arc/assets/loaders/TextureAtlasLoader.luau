--!strict
-- Rodustry: derived from Arc arc-core/src/arc/assets/loaders/TextureAtlasLoader.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: constructors that differ by type are one.

-- AssetLoader to load TextureAtlas instances. Passing a TextureAtlasParameter to AssetManager.load allows to specify whether
-- the atlas regions should be flipped on the y-axis or not.
-- @author mzechner
local AssetDescriptor = require("../AssetDescriptor")
local AssetLoader = require("./AssetLoader")
local AssetLoaderParameters = require("../AssetLoaderParameters")
local Seq = require("../../struct/Seq")
local SynchronousAssetLoader = require("./SynchronousAssetLoader")
local Texture = require("../../graphics/Texture")
local TextureAtlas = require("../../graphics/g2d/TextureAtlas")
local TextureLoader = require("./TextureLoader")

local TextureAtlasLoader: any = setmetatable({}, SynchronousAssetLoader)
TextureAtlasLoader.__index = TextureAtlasLoader

local TextureAtlasParameter: any = setmetatable({}, AssetLoaderParameters :: any)
TextureAtlasParameter.__index = TextureAtlasParameter
TextureAtlasLoader.TextureAtlasParameter = TextureAtlasParameter

export type TextureAtlasLoader = any
export type TextureAtlasParameter = any

-- new(flip?), whether to flip the texture atlas vertically, or new(loadedCallback).
function TextureAtlasParameter.new(a: any?): TextureAtlasParameter
	local self = setmetatable({ flip = a == true }, TextureAtlasParameter)
	AssetLoaderParameters.construct(self, if type(a) == "function" then a else nil)
	return self
end

function TextureAtlasLoader.new(resolver: AssetLoader.FileHandleResolver): TextureAtlasLoader
	local self = setmetatable({}, TextureAtlasLoader)
	AssetLoader.construct(self, resolver)
	self.data = nil
	return self
end

function TextureAtlasLoader.load(
	self: TextureAtlasLoader,
	assetManager: any,
	_fileName: string,
	_file: any,
	_parameter: TextureAtlasParameter?
): any
	for _, page in self.data:getPages() do
		page.texture = assetManager:get(page.textureFile:path(), Texture)
	end

	local atlas = TextureAtlas.new(self.data)
	self.data = nil
	return atlas
end

function TextureAtlasLoader.getDependencies(
	self: TextureAtlasLoader,
	_fileName: string,
	atlasFile: any,
	parameter: TextureAtlasParameter?
): any
	local imgDir = atlasFile:parent()

	self.data = TextureAtlas.TextureAtlasData.new(atlasFile, imgDir, parameter ~= nil and parameter.flip)

	local dependencies = Seq.new()
	for _, page in self.data:getPages() do
		local params = TextureLoader.TextureParameter.new()
		params.genMipMaps = page.useMipMaps
		params.minFilter = page.minFilter
		params.magFilter = page.magFilter
		dependencies:add(AssetDescriptor.new(page.textureFile, Texture, params))
	end
	return dependencies
end

return TextureAtlasLoader
