--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/data/BundleAsset.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: constructors are construct() (DataAsset's header).
local DataAsset = require("./DataAsset")
local DataAssetType = require("./DataAssetType")
local Log = require("../../arc/util/Log")
local OrderedMap = require("../../arc/struct/OrderedMap")
local PropertiesUtils = require("../../arc/util/io/PropertiesUtils")
local Throwable = require("../../java/Throwable")

local BundleAsset = setmetatable({}, DataAsset)
BundleAsset.__index = BundleAsset

export type BundleAsset = any

function BundleAsset.new(): BundleAsset
	local self = setmetatable({}, BundleAsset) :: any
	DataAsset.construct(self)
	self.cachedBundle = nil
	return self
end

function BundleAsset.tryLoadCache(self: BundleAsset)
	if self.cachedBundle ~= nil then
		return
	end
	self.cachedBundle = OrderedMap.new()
	local ok, thrown = pcall(function()
		local file = self:getCacheFile()
		if file ~= nil then
			PropertiesUtils.load(self.cachedBundle, file:reader())
		end
	end)
	if not ok then
		Log.errThrowable(Throwable.ofQualified(thrown))
	end
end

function BundleAsset.updateData(self: BundleAsset, data: buffer)
	DataAsset.updateData(self, data)
	self.cachedBundle = nil
end

function BundleAsset.getType(_self: BundleAsset): any
	return DataAssetType.bundle
end

return BundleAsset
