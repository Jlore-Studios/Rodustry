--!strict
-- Rodustry: derived from Arc arc-core/src/arc/assets/loaders/PixmapLoader.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- AssetLoader for Pixmap instances. The Pixmap is loaded asynchronously.
-- @author mzechner
local AssetLoader = require("./AssetLoader")
local AssetLoaderParameters = require("../AssetLoaderParameters")
local AsynchronousAssetLoader = require("./AsynchronousAssetLoader")
local Pixmap = require("../../graphics/Pixmap")

local PixmapLoader: any = setmetatable({}, AsynchronousAssetLoader)
PixmapLoader.__index = PixmapLoader

local PixmapParameter: any = setmetatable({}, AssetLoaderParameters :: any)
PixmapParameter.__index = PixmapParameter
PixmapLoader.PixmapParameter = PixmapParameter

export type PixmapLoader = any
export type PixmapParameter = any

function PixmapParameter.new(): PixmapParameter
	local self = setmetatable({}, PixmapParameter)
	AssetLoaderParameters.construct(self)
	return self
end

function PixmapLoader.new(resolver: AssetLoader.FileHandleResolver): PixmapLoader
	local self = setmetatable({}, PixmapLoader)
	AssetLoader.construct(self, resolver)
	self.pixmap = nil
	return self
end

function PixmapLoader.loadAsync(
	self: PixmapLoader,
	_manager: any,
	_fileName: string,
	file: any,
	_parameter: PixmapParameter?
)
	self.pixmap = nil
	self.pixmap = Pixmap.new(file)
end

function PixmapLoader.loadSync(
	self: PixmapLoader,
	_manager: any,
	_fileName: string,
	_file: any,
	_parameter: PixmapParameter?
): any
	local pixmap = self.pixmap
	self.pixmap = nil
	return pixmap
end

function PixmapLoader.getDependencies(
	_self: PixmapLoader,
	_fileName: string,
	_file: any,
	_parameter: PixmapParameter?
): any
	return nil
end

return PixmapLoader
