--!strict
-- Rodustry: derived from Arc arc-core/src/arc/assets/loaders/TextureLoader.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no GL: a TextureData is a table with getPixmap, and mip maps are the renderer's.

-- AssetLoader for Texture instances. The pixel data is loaded asynchronously. The texture is then created on the rendering
-- thread, synchronously. Passing a TextureParameter to AssetManager.load allows one to specify parameters as can be passed
-- to the various Texture constructors, e.g. filtering, whether to generate mipmaps and so on.
-- @author mzechner
local AssetLoader = require("./AssetLoader")
local AssetLoaderParameters = require("../AssetLoaderParameters")
local AsynchronousAssetLoader = require("./AsynchronousAssetLoader")
local Pixmap = require("../../graphics/Pixmap")
local Texture = require("../../graphics/Texture")

local TextureLoader: any = setmetatable({}, AsynchronousAssetLoader)
TextureLoader.__index = TextureLoader

local TextureParameter: any = setmetatable({}, AssetLoaderParameters :: any)
TextureParameter.__index = TextureParameter
TextureLoader.TextureParameter = TextureParameter

export type TextureLoader = any
export type TextureParameter = any

function TextureParameter.new(): TextureParameter
	local self = setmetatable({
		-- Whether to generate mipmaps.
		genMipMaps = false,
		-- The texture to put the TextureData in, optional.
		texture = nil,
		-- TextureData for textures created on the fly, optional. When set, genMipMaps is ignored.
		textureData = nil,
		minFilter = Texture.TextureFilter.nearest,
		magFilter = Texture.TextureFilter.nearest,
		wrapU = Texture.TextureWrap.clampToEdge,
		wrapV = Texture.TextureWrap.clampToEdge,
	}, TextureParameter)
	AssetLoaderParameters.construct(self)
	return self
end

function TextureLoader.new(resolver: AssetLoader.FileHandleResolver): TextureLoader
	local self = setmetatable({}, TextureLoader)
	AssetLoader.construct(self, resolver)
	-- TextureLoaderInfo: { filename, data, texture }
	self.info = {} :: any
	return self
end

function TextureLoader.loadAsync(
	self: TextureLoader,
	_manager: any,
	fileName: string,
	file: any,
	parameter: TextureParameter?
)
	local info = self.info
	info.filename = fileName
	if parameter == nil or parameter.textureData == nil then
		info.texture = if parameter ~= nil then parameter.texture else nil
		info.data = Texture.fileData(file, Pixmap.new(file))
	else
		info.data = parameter.textureData
		info.texture = parameter.texture
	end
end

function TextureLoader.loadSync(
	self: TextureLoader,
	_manager: any,
	_fileName: string,
	_file: any,
	parameter: TextureParameter?
): any
	local info = self.info
	local texture = info.texture
	if texture ~= nil then
		texture:load(info.data)
	else
		texture = Texture.new(info.data)
	end
	if parameter ~= nil then
		texture:setFilter(parameter.minFilter, parameter.magFilter)
		texture:setWrap(parameter.wrapU, parameter.wrapV)
	end
	return texture
end

function TextureLoader.getDependencies(
	_self: TextureLoader,
	_fileName: string,
	_file: any,
	_parameter: TextureParameter?
): any
	return nil
end

return TextureLoader
