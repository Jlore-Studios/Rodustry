--!strict
-- Rodustry: derived from Arc arc-core/src/arc/assets/loaders/FontLoader.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- AssetLoader for Font instances. Loads the font description file (.fnt) asynchronously, loads the Texture containing the
-- glyphs as a dependency. The FontParameter allows you to set things like texture filters or whether to flip the glyphs
-- vertically.
-- @author mzechner
local AssetDescriptor = require("../AssetDescriptor")
local AssetLoader = require("./AssetLoader")
local AssetLoaderParameters = require("../AssetLoaderParameters")
local AsynchronousAssetLoader = require("./AsynchronousAssetLoader")
local Font = require("../../graphics/g2d/Font")
local Seq = require("../../struct/Seq")
local Texture = require("../../graphics/Texture")
local TextureAtlas = require("../../graphics/g2d/TextureAtlas")
local TextureLoader = require("./TextureLoader")
local TextureRegion = require("../../graphics/g2d/TextureRegion")

local FontLoader: any = setmetatable({}, AsynchronousAssetLoader)
FontLoader.__index = FontLoader

-- Parameter to be passed to AssetManager.load if additional configuration is necessary for the Font.
-- @author mzechner
local FontParameter: any = setmetatable({}, AssetLoaderParameters :: any)
FontParameter.__index = FontParameter
FontLoader.FontParameter = FontParameter

export type FontLoader = any
export type FontParameter = any

function FontParameter.new(): FontParameter
	local self = setmetatable({
		-- Flips the font vertically if true. Defaults to false.
		flip = false,
		-- Generates mipmaps for the font if true. Defaults to false.
		genMipMaps = false,
		-- The TextureFilter to use when scaling down the Font. Defaults to nearest.
		minFilter = Texture.TextureFilter.nearest,
		-- The TextureFilter to use when scaling up the Font. Defaults to nearest.
		magFilter = Texture.TextureFilter.nearest,
		-- Optional FontData to be used instead of loading the Texture directly.
		fontData = nil,
		-- The name of the TextureAtlas to load the Font itself from. Optional; if nil, will look for a separate image.
		atlasName = nil,
	}, FontParameter)
	AssetLoaderParameters.construct(self)
	return self
end

function FontLoader.new(resolver: AssetLoader.FileHandleResolver): FontLoader
	local self = setmetatable({}, FontLoader)
	AssetLoader.construct(self, resolver)
	self.data = nil
	return self
end

function FontLoader.getDependencies(self: FontLoader, _fileName: string, file: any, parameter: FontParameter?): any
	local deps = Seq.new()
	if parameter ~= nil and parameter.fontData ~= nil then
		self.data = parameter.fontData
		return deps
	end

	self.data = Font.FontData.new(file, parameter ~= nil and parameter.flip)
	if parameter ~= nil and parameter.atlasName ~= nil then
		deps:add(AssetDescriptor.new(parameter.atlasName, TextureAtlas))
	else
		for _, path in self.data:getImagePaths() do
			local resolved = self:resolve(path)

			local textureParams = TextureLoader.TextureParameter.new()

			if parameter ~= nil then
				textureParams.genMipMaps = parameter.genMipMaps
				textureParams.minFilter = parameter.minFilter
				textureParams.magFilter = parameter.magFilter
			end

			deps:add(AssetDescriptor.new(resolved, Texture, textureParams))
		end
	end

	return deps
end

function FontLoader.loadAsync(
	_self: FontLoader,
	_manager: any,
	_fileName: string,
	_file: any,
	_parameter: FontParameter?
)
end

function FontLoader.loadSync(
	self: FontLoader,
	manager: any,
	_fileName: string,
	file: any,
	parameter: FontParameter?
): any
	if parameter ~= nil and parameter.atlasName ~= nil then
		local atlas = manager:get(parameter.atlasName, TextureAtlas)
		local name = file:sibling(self.data.imagePaths[1]):nameWithoutExtension()
		local region = atlas:find(name)

		if region == nil then
			error(`ArcRuntimeException: Could not find font region {name} in atlas {parameter.atlasName}`, 0)
		end
		return Font.new(file, region)
	else
		local regs = Seq.new(#self.data:getImagePaths())
		for _, path in self.data:getImagePaths() do
			regs:add(TextureRegion.new(manager:get(path, Texture)))
		end
		return Font.new(self.data, regs, true)
	end
end

return FontLoader
