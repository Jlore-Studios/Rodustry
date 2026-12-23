--!strict
-- Rodustry: original file (GPL-3.0).
-- Data packs' assets (src/core/mod/data, DataAssetCache, ClassMap) and the properties files bundles come in
-- (src/core/arc/util/io/PropertiesUtils.luau), against Java's (data/upstream/vectors/mod-assets.json, from
-- tools/extract/VectorsMod.java), and the files in memory that stand in for a disk (MemoryFi).

local fs = require("@lune/fs")

local assert = require("../../assert")
local json = require("../../../tools/json")

local BundleAsset = require("../../../src/core/mod/data/BundleAsset")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local Character = require("../../../src/core/java/Character")
local ClassMap = require("../../../src/core/mod/ClassMap")
local ContentAsset = require("../../../src/core/mod/data/ContentAsset")
local ContentType = require("../../../src/core/ctype/ContentType")
local DataAsset = require("../../../src/core/mod/data/DataAsset")
local DataAssetCache = require("../../../src/core/mod/DataAssetCache")
local DataAssetType = require("../../../src/core/mod/data/DataAssetType")
local DataInputStream = require("../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local ImageAsset = require("../../../src/core/mod/data/ImageAsset")
local JavaString = require("../../../src/core/java/JavaString")
local JsonReader = require("../../../src/core/arc/util/serialization/JsonReader")
local Log = require("../../../src/core/arc/util/Log")
local MemoryFi = require("../../../src/core/mod/data/MemoryFi")
local MusicAsset = require("../../../src/core/mod/data/MusicAsset")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local PatchAsset = require("../../../src/core/mod/data/PatchAsset")
local PropertiesUtils = require("../../../src/core/arc/util/io/PropertiesUtils")
local Seq = require("../../../src/core/arc/struct/Seq")
local SoundAsset = require("../../../src/core/mod/data/SoundAsset")
local Streams = require("../../../src/core/arc/util/io/Streams")
local StringReader = require("../../../src/core/java/StringReader")
local StringWriter = require("../../../src/core/java/StringWriter")
local Throwable = require("../../../src/core/java/Throwable")
local Vars = require("../../../src/core/Vars")

local NULL = {}
local vectors = json.decode(fs.readFile("data/upstream/vectors/mod-assets.json"), { null = NULL })

local function bytesOf(...: number): buffer
	return buffer.fromstring(string.char(...))
end

-- A lone surrogate reads as U+FFFD from the vector's JSON or not at all, so those texts are written here.
local function hash(text: string): buffer
	return Streams.sha256(buffer.fromstring(JavaString.getBytes(text)))
end

local function hex(bytes: buffer): string
	local out = {}
	for i = 0, buffer.len(bytes) - 1 do
		out[i + 1] = string.format("%02x", buffer.readu8(bytes, i))
	end
	return table.concat(out)
end

-- Runs a test with a cache of its own.
local function withCache(test: () -> ()): () -> ()
	return function()
		local directory, cache = Vars.assetCacheDirectory, Vars.assetCache
		Vars.assetCacheDirectory = MemoryFi.new("cache")
		Vars.assetCache = DataAssetCache.new()
		local ok, thrown = pcall(test)
		Vars.assetCacheDirectory, Vars.assetCache = directory, cache
		if not ok then
			error(thrown, 0)
		end
	end
end

-- The assets the vectors' assets() makes, in its order, and the one with no file.
local function made(): ({ any }, any)
	local patch = PatchAsset.new("{a: 1}")
	patch:setPath("b\\patch.one.json")
	local parsed = PatchAsset.new("x")
	parsed:setPath("a.json")
	parsed.json = JsonReader.new():parse("{b: {c: 1, d: [1, 2]}, e: text}")
	local block = ContentAsset.new("dir/wall.json", ContentType.block, "health: é")
	local item = ContentAsset.new("zinc.hjson", ContentType.item, "{}")
	local bundle = BundleAsset.new()
	bundle:setPath("bundle_fr.properties")
	bundle:updateData(buffer.fromstring("a=b\nc=d"))
	local image = ImageAsset.new()
	image:setPath("generated/x/wall.png")
	image:updateData(bytesOf(1, 2, 253))
	local sound = SoundAsset.new()
	sound:setPath("noext")
	sound:updateData(bytesOf(1, 2, 253))
	local music = MusicAsset.new()
	music:setPath("a/b/c.ogg")
	music:updateData(buffer.create(300))
	return { music, sound, image, bundle, item, block, patch, parsed }, ImageAsset.new("other.png", hash("nothing"))
end

local function written(asset: any): buffer
	local out = ByteArrayOutputStream.new()
	asset:write(DataOutputStream.new(out))
	return out:toByteArray()
end

-- What Log writes while a function runs.
local function logged(run: () -> ()): { string }
	local lines = {}
	local logger = Log.logger
	Log.logger = function(_, text: string)
		table.insert(lines, Log.removeColors(text))
	end
	local ok, thrown = pcall(run)
	Log.logger = logger
	if not ok then
		error(thrown, 0)
	end
	return lines
end

return {
	["ClassMap has Java's classes, in its map's order"] = function()
		local i = 0
		for _, entry in ClassMap.classes:entries() do
			i += 1
			assert.equal(entry.key, vectors.classMap[i][1])
			assert.equal(entry.value.name, vectors.classMap[i][2])
		end
		assert.equal(i, #vectors.classMap)
	end,

	["Character.isWhitespace takes the chars Java's does"] = function()
		local got = {}
		for c = 0, 0xffff do
			if Character.isWhitespace(c) then
				table.insert(got, c)
			end
		end
		assert.equal(table.concat(got, " "), table.concat(vectors.whitespace, " "))
	end,

	["encodeHash writes a sha256 as Java's base32"] = function()
		for i, case in vectors.hashes do
			-- The fifth holds a lone surrogate, which Java writes as "?".
			local bytes = if i == 5
				then buffer.fromstring(JavaString.getBytes("x\237\160\128y"))
				else buffer.fromstring(JavaString.getBytes(case[1]))
			assert.equal(DataAssetCache.encodeHash(Streams.sha256(bytes)), case[2])
		end
		assert.errors(function()
			DataAssetCache.encodeHash(buffer.create(31))
		end, "IllegalArgumentException: Data must be exactly 32 bytes (length: 31)")
	end,

	["properties load as Java loads them"] = function()
		for _, case in vectors.load do
			local text, expected = case[1], case[2]
			local into = ObjectMap.new()
			local ok, thrown = pcall(PropertiesUtils.load, into, StringReader.new(text))
			if type(expected) == "string" then
				assert.equal(ok, false, text)
				assert.equal(Throwable.ofQualified(thrown):toString(), expected, text)
				continue
			end
			assert.truthy(ok, `{text}: {thrown}`)
			assert.equal(into.size, #expected, text)
			for _, pair in expected do
				assert.equal(into:get(pair[1]), pair[2], text)
			end
		end
	end,

	["properties store as Java stores them"] = function()
		for _, case in vectors.store do
			local comment, escape, pair, expected = case[1], case[2], case[3], case[4]
			local out = StringWriter.new()
			PropertiesUtils.store(ObjectMap.of(pair[1], pair[2]), out, if comment == NULL then nil else comment, escape)
			assert.equal(out:toString(), expected)
		end
	end,

	["assets name themselves, write and read back as Java's do"] = withCache(function()
		local all = made()
		assert.equal(#all, #vectors.assets)
		for i, asset in all do
			local expected = vectors.assets[i]
			assert.equal(tostring(asset.path), expected[2])
			assert.equal(asset.name, expected[3])
			assert.equal(asset:getFullPath(), expected[4])
			assert.equal(asset:toString(), expected[5])
			assert.equal(if asset.stringHash == nil then NULL else asset.stringHash, expected[6])
			assert.equal(asset:isCached(), expected[7])
			assert.equal(asset:isAlwaysEmbedded(), expected[8])
			local bytes = written(asset)
			assert.equal(hex(bytes), expected[9])

			local back = asset:getType():create()
			assert.equal(getmetatable(back), getmetatable(asset))
			back:read(DataInputStream.new(ByteArrayInputStream.new(bytes)))
			assert.equal(hex(written(back)), expected[9])
		end
	end),

	["assets sort by kind, content's by type, then path"] = withCache(function()
		local all, missing = made()
		local seq = Seq.with(table.unpack(all))
		seq:add(missing)
		seq:sort()
		local paths = {}
		for _, asset in seq do
			table.insert(paths, asset.path)
		end
		assert.equal(table.concat(paths, " "), table.concat(vectors.sorted, " "))
	end),

	["hashes, bundles, missing files and paths are Java's"] = withCache(function()
		local all, missing = made()
		assert.equal(all[6]:hashData(), vectors.hashData[1])
		assert.equal(all[5]:hashData(), vectors.hashData[2])
		all[4]:tryLoadCache()
		assert.equal(all[4].cachedBundle:toString(), vectors.bundle)
		all[4]:updateData(buffer.fromstring("e=f"))
		assert.equal(all[4].cachedBundle, nil)

		assert.equal(missing:isCached(), vectors.missing[1])
		assert.equal(missing.stringHash, vectors.missing[2])
		assert.errors(function()
			missing:getCacheFileNoNull()
		end, "RuntimeException: Cache file for asset other.png not found!")
		for i, path in { "a/b.png", "a/../b", "a\\.\\b", "a..b/" } do
			assert.equal(DataAsset.validPath(path), vectors.paths[i], path)
		end
	end),

	["an asset with no file writes and reads as empty, and says so"] = withCache(function()
		local _, missing = made()
		local bytes
		local lines = logged(function()
			bytes = written(missing)
			local back = ImageAsset.new()
			back:setPath("other.png")
			back:read(DataInputStream.new(ByteArrayInputStream.new(bytes)))
			assert.equal(back.stringHash, nil)
		end)
		assert.equal(hex(bytes), "00000000")
		assert.truthy(string.find(lines[1], "Failed to embed asset in save: missing cache file: other.png", 1, true))
		assert.truthy(string.find(lines[2], "Empty asset in save: other.png", 1, true))
	end),

	["the cache holds equal contents once and finds them again"] = withCache(function()
		local all = made()
		assert.equal(all[2]:getCacheFile(), all[3]:getCacheFile())
		assert.equal(Vars.assetCacheDirectory:list().size, 3)
		local again = DataAssetCache.new()
		assert.equal(again:has(all[1].stringHash), false)
		again:load()
		assert.equal(hex(again:getBytes(all[2].byteHash):readBytes()), "0102fd")
		assert.equal(again:get(nil), nil)
	end),

	["a server's override reads from its own file"] = withCache(function()
		local file = MemoryFi.of("server/assets/a.png", "bytes")
		local image = ImageAsset.new()
		image:readOverride("a.png", file)
		assert.equal(image:getCacheFile(), file)
		assert.equal(image.stringHash, DataAssetCache.encodeHash(hash("bytes")))
		assert.equal(Vars.assetCache:get(image.stringHash), file)
		assert.equal(Vars.assetCacheDirectory:list().size, 0)

		local patch = PatchAsset.new("")
		patch:readOverride("p.hjson", MemoryFi.of("p.hjson", "a: b"))
		assert.equal(patch.patch, '{"a":"b"}')
		local content = ContentAsset.new()
		content:readOverride("i.json", MemoryFi.of("i.json", "x"), ContentType.item)
		assert.equal(content.data .. content.type.name, "xitem")
	end),

	["a patch's random name comes from its text"] = function()
		local a, b = PatchAsset.new("a"), PatchAsset.new("a")
		assert.equal(a.path, b.path)
		assert.truthy(string.match(a.path, "^patch%-%x+%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x+%.json$"))
		assert.truthy(PatchAsset.new("b").path ~= a.path)
	end,

	["asset types keep upstream's folders and extensions"] = function()
		assert.equal(#DataAssetType.all, 6)
		assert.equal(DataAssetType.image.folder, "sprites")
		assert.equal(DataAssetType.patch.extensions:toString(), "[json, hjson, json5]")
	end,

	["files in memory share a tree"] = function()
		local root = MemoryFi.new("")
		local file = root:child("a"):child("b.tar.gz")
		assert.equal(file:exists(), false)
		file:writeString("x")
		assert.equal(root:child("a"):exists(), true)
		assert.equal(file:extension() .. file:name() .. file:nameWithoutExtension(), "gzb.tar.gzb.tar")
		assert.equal(file:parent():path(), "a")
		assert.equal(root:list():toString(), "[a]")
		assert.equal(file:length(), 1)
		assert.equal(file:delete(), true)
		assert.errors(function()
			file:readBytes()
		end, "ArcRuntimeException: File not found: a/b.tar.gz")
	end,
}
