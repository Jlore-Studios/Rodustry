--!strict
-- Rodustry: derived from Arc arc-core/src/arc/assets/loaders/SynchronousAssetLoader.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Base class for loaders that load an asset in one go. A subclass defines load(assetManager, fileName, file, parameter),
-- which returns the asset.
local AssetLoader = require("./AssetLoader")

local SynchronousAssetLoader: any = setmetatable({}, AssetLoader :: any)
SynchronousAssetLoader.__index = SynchronousAssetLoader

export type SynchronousAssetLoader = any

function SynchronousAssetLoader.instanceOf(x: any): boolean
	return AssetLoader.extends(x, SynchronousAssetLoader)
end

return SynchronousAssetLoader
