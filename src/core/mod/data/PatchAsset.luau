--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/data/PatchAsset.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: constructors are construct(); a patch's random name is made from its text.
--
-- Java names a patch made from text "patch-<random UUID>.json", as patches have no path by default. The port has no
-- unseeded randomness, so the UUID is the first 16 bytes of the text's sha256: the same patch gets the same name on
-- every machine.
local DataAsset = require("./DataAsset")
local DataAssetType = require("./DataAssetType")
local JavaString = require("../../java/JavaString")
local JsonValue = require("../../arc/util/serialization/JsonValue")
local JsonWriter = require("../../arc/util/serialization/JsonWriter")
local Jval = require("../../arc/util/serialization/Jval")
local Seq = require("../../arc/struct/Seq")
local Streams = require("../../arc/util/io/Streams")

local PatchAsset = setmetatable({}, DataAsset)
PatchAsset.__index = PatchAsset

export type PatchAsset = any

local emptyValue = JsonValue.newString("error")

local function uuidOf(patch: string): string
	local hash = Streams.sha256(buffer.fromstring(JavaString.getBytes(patch)))
	local hex = {}
	for i = 0, 15 do
		hex[i + 1] = string.format("%02x", buffer.readu8(hash, i))
	end
	local text = table.concat(hex)
	local parts = {}
	for _, range in { { 1, 8 }, { 9, 12 }, { 13, 16 }, { 17, 20 }, { 21, 32 } } do
		table.insert(parts, string.sub(text, range[1], range[2]))
	end
	return table.concat(parts, "-")
end

-- Java's PatchAsset(patch), and PatchAsset() without one.
function PatchAsset.new(patch: string?): PatchAsset
	local self = setmetatable({}, PatchAsset) :: any
	DataAsset.construct(self)
	-- Raw string value, containing original formatting.
	self.patch = ""
	-- Parsed JSON value. Can be an empty error value if parsing failed.
	self.json = emptyValue
	-- True if an error was encountered.
	self.error = false
	-- Warnings encountered during patching.
	self.warnings = Seq.new()
	if patch ~= nil then
		self:setPath(`patch-{uuidOf(patch)}.json`)
		self.patch = patch
	end
	return self
end

function PatchAsset.getData(self: PatchAsset): buffer
	return buffer.fromstring(JavaString.getBytes(self.patch))
end

function PatchAsset.readFromZip(self: PatchAsset, path: string, file: any)
	self:setPath(path)
	self.patch = file:readString()
end

function PatchAsset.readOverride(self: PatchAsset, path: string, file: any)
	self:setPath(path)
	self.patch = Jval.read(file:readString()):toString(Jval.Jformat.plain)
end

function PatchAsset.getType(_self: PatchAsset): any
	return DataAssetType.patch
end

function PatchAsset.read(self: PatchAsset, stream: any)
	local bytes = buffer.create(stream:readInt())
	stream:readFully(bytes)
	self.patch = JavaString.decodeUtf8(buffer.tostring(bytes))
end

function PatchAsset.write(self: PatchAsset, stream: any)
	local bytes = self:getData()
	stream:writeInt(buffer.len(bytes))
	stream:write(bytes)
end

function PatchAsset.toString(self: PatchAsset): string
	-- the json can be a single 'error' value if it failed to parse
	return if not self.json:isObject() then self.patch else self.json:prettyPrint(JsonWriter.OutputType.minimal, 2)
end

return PatchAsset
