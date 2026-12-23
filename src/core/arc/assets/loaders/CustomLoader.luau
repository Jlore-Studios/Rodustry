--!strict
-- Rodustry: derived from Arc arc-core/src/arc/assets/loaders/CustomLoader.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- A loader that is its own asset. A subclass, or an instance, defines loadAsync(manager, fileName, file, parameter).
local AssetLoader = require("./AssetLoader")
local AsynchronousAssetLoader = require("./AsynchronousAssetLoader")
local Core = require("../../Core")

local CustomLoader: any = setmetatable({}, AsynchronousAssetLoader)
CustomLoader.__index = CustomLoader

export type CustomLoader = any

function CustomLoader.construct(self: CustomLoader)
	local files = Core.files
	AssetLoader.construct(self, function(fileName: string): any
		return files:internal(fileName)
	end)
	self.loaded = function() end
end

function CustomLoader.new(): CustomLoader
	local self = setmetatable({}, CustomLoader)
	CustomLoader.construct(self)
	return self
end

function CustomLoader.loadSync(self: CustomLoader, _manager: any, _fileName: string, _file: any, _parameter: any): any
	self.loaded()
	return self
end

function CustomLoader.getDependencies(_self: CustomLoader, _fileName: string, _file: any, _parameter: any): any
	return nil
end

return CustomLoader
