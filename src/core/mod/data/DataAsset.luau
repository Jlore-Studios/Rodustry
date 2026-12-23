--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/data/DataAsset.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a byte[] is a buffer, and files are MemoryFi's; constructors are construct().
--
-- Abstract class for a kind of asset used in a data asset modification. A subclass's construct calls this one's, and
-- new(...) makes one, as content's do (src/core/ctype/Content.luau).
local ArcRuntimeException = "arc.util.ArcRuntimeException"
local Class = require("../../java/Class")
local DataAssetCache = require("../DataAssetCache")
local Log = require("../../arc/util/Log")
local Obj = require("../../java/Obj")
local Strings = require("../../arc/util/Strings")
local Throwable = require("../../java/Throwable")
local Vars = require("../../Vars")

local DataAsset = {}
DataAsset.__index = DataAsset

export type DataAsset = any

function DataAsset.construct(self: DataAsset)
	-- set by the server to force content files to point to a specific folder
	self.overrideCacheFile = nil
	-- File path, including name and extension, but excluding base folder prefix.
	self.path = ""
	-- File name, excluding extension. This is taken from the path.
	self.name = ""
	-- sha256 of the internal data. this is nil for non-external assets.
	self.byteHash = nil
	self.stringHash = nil
end

-- Whether x is an asset, or one of a class.
function DataAsset.instanceOf(x: any, class: any?): boolean
	local at = if type(x) == "table" then getmetatable(x) else nil
	while type(at) == "table" do
		if at == (class or DataAsset) then
			return true
		end
		at = getmetatable(at :: any)
	end
	return false
end

-- Caches this asset in the asset folder, and updates its hash to correspond to the appropriate cache file.
function DataAsset.updateData(self: DataAsset, data: buffer)
	self:setHash(Vars.assetCache:add(data))
end

function DataAsset.setHash(self: DataAsset, value: buffer)
	if buffer.len(value) ~= 32 then
		error(`IllegalArgumentException: hash must be 32 bytes long: {buffer.len(value)}`, 0)
	end
	self.byteHash = value
	self.stringHash = DataAssetCache.encodeHash(value)
end

function DataAsset.setPath(self: DataAsset, path: string)
	self.path = string.gsub(path, "\\", "/")
	self.name = Strings.getFileNameWithoutExtension(path)
end

function DataAsset.getType(_self: DataAsset): any
	error("DataAsset.getType is abstract", 2)
end

function DataAsset.getFullPath(self: DataAsset): string
	return `{self:getType().folder}/{self.path}`
end

-- For embedded assets, the data. Not implemented for non-embedded assets (use the cache file).
function DataAsset.getData(_self: DataAsset): buffer
	return error("UnsupportedOperationException: Not implemented", 0)
end

function DataAsset.isAlwaysEmbedded(self: DataAsset): boolean
	return self:getType().embedded
end

function DataAsset.isCached(self: DataAsset): boolean
	return self.overrideCacheFile ~= nil or (self.stringHash ~= nil and Vars.assetCache:has(self.stringHash))
end

function DataAsset.getCacheFileNoNull(self: DataAsset): any
	local file = self:getCacheFile()
	if file == nil then
		error(`RuntimeException: Cache file for asset {self.path} not found!`, 0)
	end
	return file
end

function DataAsset.getCacheFile(self: DataAsset): any
	return if self.overrideCacheFile ~= nil then self.overrideCacheFile else Vars.assetCache:get(self.stringHash)
end

function DataAsset.readFromZip(self: DataAsset, path: string, file: any)
	if self:isAlwaysEmbedded() then
		error("UnsupportedOperationException: Always-embedded assets need custom implementations for reading.", 0)
	end
	self:setPath(path)
	self:updateData(file:readBytes())
end

-- Reads this asset in from a file on disk, and makes its hash point to the specified file, instead of a new one in the
-- cache folder. Only used on the server.
function DataAsset.readOverride(self: DataAsset, path: string, file: any)
	self:setPath(path)
	self:setHash(file:sha256())
	self.overrideCacheFile = file
	-- manually make this asset's hash refer to its file in the folder instead of using a folder
	Vars.assetCache:addOverride(self.stringHash, file)
end

function DataAsset.read(self: DataAsset, stream: any)
	local length = stream:readInt()
	if length == 0 then
		Log.err("Empty asset in save: @", { self.path })
		return
	end

	local data = buffer.create(length)
	stream:readFully(data)
	self:updateData(data)
end

function DataAsset.write(self: DataAsset, stream: any)
	local file = self:getCacheFile()
	if file == nil or not file:exists() then
		Log.err(`Failed to embed asset in save: missing cache file: {self.path}`)
		stream:writeInt(0)
		return
	end

	local ok, thrown = pcall(function()
		local bytes = file:readBytes()
		stream:writeInt(buffer.len(bytes))
		stream:write(bytes)
	end)
	if not ok then
		local e = Throwable.ofQualified(thrown)
		if e.className ~= ArcRuntimeException then
			error(thrown, 0)
		end
		Log.errThrowable(`Failed to write asset to save: {self.path}`, e)
		stream:writeInt(0)
	end
end

function DataAsset.validPath(path: string): boolean
	for part in string.gmatch(path, "[^/\\]+") do
		if part == ".." or part == "." then
			return false
		end
	end
	return true
end

function DataAsset.toString(self: DataAsset): string
	return `{(Class.of(self) :: any):getSimpleName()}\{{self.path}}`
end

function DataAsset.compareTo(self: DataAsset, asset: DataAsset): number
	local cmp = self:getType().ordinal - asset:getType().ordinal
	if cmp ~= 0 then
		return cmp
	end
	return Obj.compareTo(self.path, asset.path)
end

return DataAsset
