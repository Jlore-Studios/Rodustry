--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/DataAssetCache.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: files are data/MemoryFi's; get(byte[]) is getBytes.
--
-- The assets data packs bring, by the base32 of their contents' sha256: an asset two packs share is held once.
--
-- Java's methods are synchronized, for the threads that load assets. The port has one.
local ObjectMap = require("../arc/struct/ObjectMap")
local Streams = require("../arc/util/io/Streams")
local Vars = require("../Vars")

local DataAssetCache = {}
DataAssetCache.__index = DataAssetCache

export type DataAssetCache = typeof(setmetatable({} :: { hashToFile: ObjectMap.ObjectMap }, DataAssetCache))

local base32Alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"

function DataAssetCache.new(): DataAssetCache
	return setmetatable({ hashToFile = ObjectMap.new() }, DataAssetCache)
end

-- Finds the files the cache directory already holds.
function DataAssetCache.load(self: DataAssetCache)
	for _, file in Vars.assetCacheDirectory:list() do
		self.hashToFile:put(file:name(), file)
	end
end

function DataAssetCache.addOverride(self: DataAssetCache, hash: string, source: any)
	self.hashToFile:put(hash, source)
end

-- Holds the bytes and returns their hash.
function DataAssetCache.add(self: DataAssetCache, bytes: buffer): buffer
	local hash = Streams.sha256(bytes)
	local name = DataAssetCache.encodeHash(hash)
	local file = Vars.assetCacheDirectory:child(name)
	-- avoid unnecessary disk writes when adding an asset that already exists
	if file:length() ~= buffer.len(bytes) then
		file:writeBytes(bytes)
	end
	self.hashToFile:put(name, file)
	return hash
end

function DataAssetCache.has(self: DataAssetCache, hash: string?): boolean
	return self:get(hash) ~= nil
end

function DataAssetCache.get(self: DataAssetCache, shaHash: string?): any
	if shaHash == nil then
		return nil
	end
	return self.hashToFile:get(shaHash)
end

function DataAssetCache.getBytes(self: DataAssetCache, shaHash: buffer): any
	return self:get(DataAssetCache.encodeHash(shaHash))
end

-- base32 without padding; data must be exactly 32 bytes
function DataAssetCache.encodeHash(data: buffer): string
	local length = buffer.len(data)
	if length ~= 32 then
		error(`IllegalArgumentException: Data must be exactly 32 bytes (length: {length})`, 0)
	end
	-- Java goes 5 bytes at a time, then the last 2, padded with zero bits: 5 bits a char, high bits first.
	local out = table.create(52)
	for i = 0, 51 do
		local first = i * 5
		local at = first // 8
		local pair = buffer.readu8(data, at) * 256 + (if at < 31 then buffer.readu8(data, at + 1) else 0)
		local bits = bit32.extract(pair, 11 - first % 8, 5)
		out[i + 1] = string.sub(base32Alphabet, bits + 1, bits + 1)
	end
	return table.concat(out)
end

return table.freeze(DataAssetCache)
