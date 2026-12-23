--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/DataBundleLoader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Adds the keys of a map's bundle assets to the game's bundles, and takes them away again.
local Core = require("../arc/Core")
local Log = require("../arc/util/Log")
local ObjectMap = require("../arc/struct/ObjectMap")
local PropertiesUtils = require("../arc/util/io/PropertiesUtils")
local Seq = require("../arc/struct/Seq")
local Throwable = require("../java/Throwable")

local DataBundleLoader = {}
DataBundleLoader.__index = DataBundleLoader

export type DataBundleLoader = any

function DataBundleLoader.new(): DataBundleLoader
	return setmetatable({
		originalProperties = ObjectMap.new(), -- of an I18NBundle to its properties
	}, DataBundleLoader)
end

-- assets: a Seq of BundleAssets.
function DataBundleLoader.load(self: DataBundleLoader, assets: any)
	if assets:isEmpty() then
		return
	end

	local localeToBundles = ObjectMap.new()
	for _, asset in assets do
		if asset:getCacheFile() ~= nil then
			localeToBundles:getProv(asset.name, Seq.new):add(asset)
		end
	end

	-- add new keys to each bundle
	local bundle: any = Core.bundle
	while bundle ~= nil do
		local localeName = bundle:getLocale():toString()
		local targetFileName = "bundle" .. (if localeName == "" then "" else "_" .. localeName)

		local replacements = localeToBundles:get(targetFileName)
		if replacements ~= nil then
			self.originalProperties:put(bundle, bundle:getProperties():copy())

			for _, asset in replacements do
				local ok, thrown = pcall(function()
					PropertiesUtils.load(bundle:getProperties(), asset:getCacheFileNoNull():reader())
				end)
				if not ok then
					Log.errThrowable("Error loading bundles", Throwable.of(thrown))
				end
			end
		end

		bundle = bundle:getParent()
	end
end

function DataBundleLoader.unload(self: DataBundleLoader)
	self.originalProperties:each(function(bundle: any, properties: any)
		bundle:getProperties():set(properties)
	end)
	self.originalProperties:clear()
end

return DataBundleLoader
