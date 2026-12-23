--!strict
-- Rodustry: derived from Arc arc-core/src/arc/assets/AssetLoaderParameters.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: LoadedCallback is a function.

-- Parameters for loading an asset. A loader's own (SoundLoader.SoundParameter) extends it, and its constructor calls
-- AssetLoaderParameters.construct.
local AssetLoaderParameters = {}
AssetLoaderParameters.__index = AssetLoaderParameters

-- Called when the AssetManager loaded an asset, with the manager, the asset's file name and its class.
export type LoadedCallback = (assetManager: any, fileName: string, type: any) -> ()
export type AssetLoaderParameters = any

function AssetLoaderParameters.construct(self: AssetLoaderParameters, loadedCallback: LoadedCallback?)
	self.loadedCallback = loadedCallback
end

function AssetLoaderParameters.new(loadedCallback: LoadedCallback?): AssetLoaderParameters
	local self: any = setmetatable({}, AssetLoaderParameters)
	AssetLoaderParameters.construct(self, loadedCallback)
	return self
end

return AssetLoaderParameters
