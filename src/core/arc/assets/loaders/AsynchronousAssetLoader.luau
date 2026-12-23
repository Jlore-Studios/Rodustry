--!strict
-- Rodustry: derived from Arc arc-core/src/arc/assets/loaders/AsynchronousAssetLoader.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau; loadAsync runs in the one thread.

-- Base class for asynchronous AssetLoader instances. Upstream's load parts of a resource on a separate thread, then the
-- rest on the main one. Here both run in the simulation's thread, loadAsync first.
--
-- A subclass defines loadAsync(manager, fileName, file, parameter), which loads the part that needs no graphics, and
-- loadSync(manager, fileName, file, parameter), which returns the asset. Both get the resolved file.
-- @author mzechner
local AssetLoader = require("./AssetLoader")

local AsynchronousAssetLoader: any = setmetatable({}, AssetLoader :: any)
AsynchronousAssetLoader.__index = AsynchronousAssetLoader

export type AsynchronousAssetLoader = any

return AsynchronousAssetLoader
