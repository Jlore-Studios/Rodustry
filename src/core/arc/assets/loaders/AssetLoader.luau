--!strict
-- Rodustry: derived from Arc arc-core/src/arc/assets/loaders/AssetLoader.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau, with FileHandleResolver.

-- Abstract base class for asset loaders. A loader extends SynchronousAssetLoader or AsynchronousAssetLoader, and its
-- constructor calls AssetLoader.construct. It defines getDependencies(fileName, file, parameter), the assets this asset
-- requires to be loaded first: a Seq of AssetDescriptors, or nil if there are none.
-- @author mzechner
local AssetLoader = {}
AssetLoader.__index = AssetLoader

-- Maps a file name to a Fi. Used to allow the AssetManager to load resources from anywhere or implement caching
-- strategies. A function, or an object with a resolve method (Mindustry's FileTree).
export type FileHandleResolver = ((fileName: string) -> any) | { resolve: (any, string) -> any }
export type AssetLoader = any

-- Whether x's class is this one or extends it: a subclass's instanceOf passes its own class. Not upstream's.
function AssetLoader.extends(x: any, class: any): boolean
	local at = if type(x) == "table" then getmetatable(x) else nil
	while type(at) == "table" do
		if rawequal(at, class) then
			return true
		end
		at = getmetatable(at :: any)
	end
	return false
end

-- Sets the FileHandleResolver to use to resolve the file associated with the asset name.
function AssetLoader.construct(self: AssetLoader, resolver: FileHandleResolver)
	self.resolver = resolver
end

-- The handle to the file, as resolved by the FileHandleResolver set on the loader.
function AssetLoader.resolve(self: AssetLoader, fileName: string): any
	local resolver = self.resolver
	if type(resolver) == "function" then
		return resolver(fileName)
	end
	return resolver:resolve(fileName)
end

return AssetLoader
