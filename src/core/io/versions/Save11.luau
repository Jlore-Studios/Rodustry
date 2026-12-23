--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/Save11.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Adds patches, which this version reads after the content header, where >= 12 reads them before it.
local JavaString = require("../../java/JavaString")
local PatchAsset = require("../../mod/data/PatchAsset")
local SaveVersion = require("../SaveVersion")
local Seq = require("../../arc/struct/Seq")
local Vars = require("../../Vars")

local Save11 = setmetatable({}, SaveVersion)
Save11.__index = Save11

export type Save11 = any

function Save11.new(): Save11
	local self = setmetatable({}, Save11)
	SaveVersion.construct(self, 11)
	return self
end

function Save11.read(self: Save11, stream: any, counter: any, saveState: any)
	self:readRegion("meta", stream, counter, function(in_: any)
		self:readMeta(in_, saveState)
	end)
	self:readRegion("content", stream, counter, function(in_: any)
		self:readContentHeader(in_)
	end)

	local ok, err = pcall(function()
		self:readRegion("patches", stream, counter, function(in_: any)
			self:readDataPatches(in_, saveState)
		end)
		self:readRegion("map", stream, counter, function(in_: any)
			self:readMap(in_, saveState)
		end)
		self:readRegion("entities", stream, counter, function(in_: any)
			self:readEntities(in_, saveState)
		end)
		self:readRegion("markers", stream, counter, function(in_: any)
			self:readMarkers(in_)
		end)
		self:readRegion("custom", stream, counter, function(in_: any)
			self:readCustomChunks(in_)
		end)
	end)
	Vars.content:setTemporaryMapper(nil)
	if not ok then
		error(err, 0)
	end
end

-- old, simplified string-only data patches
function Save11.readDataPatches(_self: Save11, stream: any, _saveState: any)
	local assets = Seq.new()

	local amount = stream:readUnsignedByte()
	for _ = 1, amount do
		local len = stream:readInt()
		local bytes = buffer.create(len)
		stream:readFully(bytes)
		assets:add(PatchAsset.new(JavaString.fromBytes(buffer.tostring(bytes))))
	end

	SaveVersion.loadAssets(assets)
end

return Save11
