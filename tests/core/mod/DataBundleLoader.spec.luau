--!strict
-- Rodustry: original file (GPL-3.0).
-- DataBundleLoader and DataAssetType.localized against Java's (data/upstream/vectors/mod-locales.json,
-- tools/extract/VectorsMod.java).
local assert = require("../../assert")
local json = require("../../../tools/json")
local fs = require("@lune/fs")
local BundleAsset = require("../../../src/core/mod/data/BundleAsset")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local Core = require("../../../src/core/arc/Core")
local DataAssetCache = require("../../../src/core/mod/DataAssetCache")
local DataAssetType = require("../../../src/core/mod/data/DataAssetType")
local DataBundleLoader = require("../../../src/core/mod/DataBundleLoader")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local InputStreamReader = require("../../../src/core/java/InputStreamReader")
local Locale = require("../../../src/core/java/Locale")
local Log = require("../../../src/core/arc/util/Log")
local Fi = require("../../../src/core/arc/files/Fi")
local FileSystem = require("../../../src/core/java/FileSystem")
local Seq = require("../../../src/core/arc/struct/Seq")
local Vars = require("../../../src/core/Vars")

local vectors = json.decode(fs.readFile("data/upstream/vectors/mod-locales.json"))

-- The game's files, and the assets', as the vectors' BUNDLES.
local GAME: { [string]: string } = {
	["bundle.properties"] = "a=root a\nb=root b",
	["bundle_fr.properties"] = "a=fr a",
}
local ASSETS = {
	{ "bundle.properties", "a=new a\nd=new d" },
	{ "bundle_fr.properties", "b=nouveau" },
	{ "bundle_fr.properties", "b=plus nouveau\ne=é" },
	{ "bundle_de.properties", "a=neu" },
	{ "bundle_fr.properties", "f=1\ng=\\u00zz" },
}

local function file(name: string): any
	local self = {}
	function self.name(_: any): string
		return name
	end
	function self.sibling(_: any, other: string): any
		return file(other)
	end
	function self.read(_: any): any
		return ByteArrayInputStream.new(buffer.fromstring(GAME[name] or error(`File not found: {name}`, 0)))
	end
	function self.reader(_: any, charset: string): any
		return InputStreamReader.new(self:read(), charset)
	end
	return self
end

-- A bundle and its parents: each one's locale, and its keys, sorted, with their values.
local function chain(): any
	local all = {}
	local bundle: any = Core.bundle
	while bundle ~= nil do
		local pairs = {}
		for _, entry in bundle:getProperties() do
			table.insert(pairs, { entry.key, entry.value })
		end
		table.sort(pairs, function(a, b): boolean
			return a[1] < b[1]
		end)
		table.insert(all, { bundle:getLocale():toString(), pairs } :: { any })
		bundle = bundle:getParent()
	end
	return all
end

return {
	["a map's bundles add to the game's, and unloading takes them away"] = function()
		local old =
			{ Core.bundle, Log.logger, Vars.assetCacheDirectory, Vars.assetCache, FileSystem.current } :: { any }
		local lines = {}
		Log.logger = function(_, text: string)
			table.insert(lines, string.split(Log.removeColors(text), "\n")[1])
		end
		FileSystem.current = FileSystem.memory()
		Vars.assetCacheDirectory = Fi.new("cache")
		Vars.assetCache = DataAssetCache.new()
		local ok, thrown = pcall(function()
			Core.bundle = I18NBundle.createBundle(file("bundle"), Locale.new("fr"))
			local assets = Seq.new()
			for _, entry in ASSETS do
				local asset = BundleAsset.new()
				asset:setPath(entry[1])
				asset:updateData(buffer.fromstring(entry[2]))
				assets:add(asset)
			end
			-- One whose file isn't in the cache.
			local missing = BundleAsset.new()
			missing:setPath("bundle.properties")
			missing:setHash(buffer.create(32))
			assets:add(missing)

			local loader = DataBundleLoader.new()
			loader:load(Seq.new())
			assert.equal(chain(), vectors.before)
			loader:load(assets)
			assert.equal(chain(), vectors.after)
			loader:unload()
			assert.equal(chain(), vectors.unloaded)
			assert.equal(lines, vectors.log)
		end)
		Core.bundle, Log.logger, Vars.assetCacheDirectory, Vars.assetCache, FileSystem.current = table.unpack(old, 1, 5)
		if not ok then
			error(thrown, 0)
		end
	end,

	["an asset type's name comes from the bundle"] = function()
		local bundle = Core.bundle
		Core.bundle = I18NBundle.createEmptyBundle()
		Core.bundle:getProperties():put("asset.image", "Image")
		local names = {}
		for i, type in DataAssetType.all do
			names[i] = type:localized()
		end
		Core.bundle = bundle
		assert.equal(names, vectors.localized)
	end,
}
