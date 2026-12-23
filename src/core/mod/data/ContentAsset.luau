--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/data/ContentAsset.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: constructors are construct() (DataAsset's header).
local ContentType = require("../../ctype/ContentType")
local DataAsset = require("./DataAsset")
local DataAssetCache = require("../DataAssetCache")
local DataAssetType = require("./DataAssetType")
local JavaString = require("../../java/JavaString")
local Seq = require("../../arc/struct/Seq")
local Streams = require("../../arc/util/io/Streams")

local ContentAsset = setmetatable({}, DataAsset)
ContentAsset.__index = ContentAsset

export type ContentAsset = any

-- Note: sectors and planets can't be loaded at the moment, as custom campaigns aren't functional to begin with, and
-- adding them would cause confusion
ContentAsset.loadableContent = table.freeze({
	ContentType.item,
	ContentType.block,
	ContentType.liquid,
	ContentType.status,
	ContentType.unit,
	ContentType.weather,
})

-- Java's ContentAsset() and ContentAsset(path, type, data).
function ContentAsset.new(path: string?, type: any?, data: string?): ContentAsset
	local self = setmetatable({}, ContentAsset) :: any
	DataAsset.construct(self)
	-- Content type to be parsed as.
	self.type = ContentType.unit
	-- Raw string data to be parsed into JSON.
	self.data = ""
	-- Warnings encountered during deserialization.
	self.warnings = Seq.new()
	-- Content that was loaded, if successful.
	self.content = nil
	-- If true, this asset failed to completely, and cannot be used.
	self.errored = false
	if path ~= nil then
		self:setPath(path)
		self.type = type
		self.data = data
	end
	return self
end

function ContentAsset.hashData(self: ContentAsset): string
	return `{self.type.name}_{DataAssetCache.encodeHash(Streams.sha256(self:getData()))}`
end

-- Java's readOverride(path, file, type).
function ContentAsset.readOverride(self: ContentAsset, path: string, file: any, type: any?)
	if type == nil then
		DataAsset.readOverride(self, path, file)
		return
	end
	self.type = type
	self:setPath(path)
	self.data = file:readString()
end

function ContentAsset.getFullPath(self: ContentAsset): string
	return `{self:getType().folder}/{self.type.folderName}/{self.path}`
end

function ContentAsset.getData(self: ContentAsset): buffer
	return buffer.fromstring(JavaString.getBytes(self.data))
end

function ContentAsset.getType(_self: ContentAsset): any
	return DataAssetType.content
end

function ContentAsset.read(self: ContentAsset, stream: any)
	local ordinal = stream:readShort()
	self.type = ContentType.all[ordinal + 1]
	if self.type == nil then
		error(`ArrayIndexOutOfBoundsException: Index {ordinal} out of bounds for length {#ContentType.all}`, 0)
	end
	local bytes = buffer.create(stream:readInt())
	stream:readFully(bytes)
	self.data = JavaString.decodeUtf8(buffer.tostring(bytes))
end

function ContentAsset.write(self: ContentAsset, stream: any)
	stream:writeShort(self.type.ordinal)
	local bytes = self:getData()
	stream:writeInt(buffer.len(bytes))
	stream:write(bytes)
end

function ContentAsset.compareTo(self: ContentAsset, asset: any): number
	if DataAsset.instanceOf(asset, ContentAsset) then
		local cmp = self.type.ordinal - asset.type.ordinal
		if cmp ~= 0 then
			return cmp
		end
	end
	return DataAsset.compareTo(self, asset)
end

return ContentAsset
