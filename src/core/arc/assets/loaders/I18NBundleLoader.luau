--!strict
-- Rodustry: derived from Arc arc-core/src/arc/assets/loaders/I18NBundleLoader.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- AssetLoader for I18NBundle instances.
--
-- Notice that you can't load two bundles with the same base name and different locale or encoding using the same
-- AssetManager. For example, if you try to load the 2 bundles below
--
--   manager:load("i18n/message", I18NBundle, I18NBundleParameter.new(ITALIAN))
--   manager:load("i18n/message", I18NBundle, I18NBundleParameter.new(ENGLISH))
--
-- the English bundle won't be loaded because the asset manager thinks they are the same bundle since they have the same
-- name. There are 2 use cases:
-- - If you want to load the English bundle so to replace the Italian bundle you have to unload the Italian bundle first.
-- - If you want to load the English bundle without replacing the Italian bundle you should use another asset manager.
-- @author davebaol
local AssetLoader = require("./AssetLoader")
local AssetLoaderParameters = require("../AssetLoaderParameters")
local AsynchronousAssetLoader = require("./AsynchronousAssetLoader")
local I18NBundle = require("../../util/I18NBundle")
local Locale = require("../../../java/Locale")

local I18NBundleLoader: any = setmetatable({}, AsynchronousAssetLoader)
I18NBundleLoader.__index = I18NBundleLoader

local I18NBundleParameter: any = setmetatable({}, AssetLoaderParameters :: any)
I18NBundleParameter.__index = I18NBundleParameter
I18NBundleLoader.I18NBundleParameter = I18NBundleParameter

export type I18NBundleLoader = any
export type I18NBundleParameter = any

function I18NBundleParameter.new(locale: Locale.Locale?, encoding: string?): I18NBundleParameter
	local self = setmetatable({ locale = locale, encoding = encoding }, I18NBundleParameter)
	AssetLoaderParameters.construct(self)
	return self
end

function I18NBundleLoader.new(resolver: AssetLoader.FileHandleResolver): I18NBundleLoader
	local self = setmetatable({ bundle = nil }, I18NBundleLoader)
	AssetLoader.construct(self, resolver)
	return self
end

function I18NBundleLoader.loadAsync(
	self: I18NBundleLoader,
	_manager: any,
	_fileName: string,
	file: any,
	parameter: I18NBundleParameter?
)
	self.bundle = nil
	local locale: Locale.Locale
	local encoding: string?
	if parameter == nil then
		locale = Locale.getDefault()
		encoding = nil
	else
		locale = parameter.locale or Locale.getDefault()
		encoding = parameter.encoding
	end
	self.bundle = I18NBundle.createBundle(file, locale, encoding)
end

function I18NBundleLoader.loadSync(
	self: I18NBundleLoader,
	_manager: any,
	_fileName: string,
	_file: any,
	_parameter: I18NBundleParameter?
): any
	local bundle = self.bundle
	self.bundle = nil
	return bundle
end

function I18NBundleLoader.getDependencies(
	_self: I18NBundleLoader,
	_fileName: string,
	_file: any,
	_parameter: I18NBundleParameter?
): any
	return nil
end

return I18NBundleLoader
