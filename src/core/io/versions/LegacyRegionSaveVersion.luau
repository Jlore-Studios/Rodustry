--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/LegacyRegionSaveVersion.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- This version does not read custom chunk data (<= 6).
local ShortChunkSaveVersion = require("./ShortChunkSaveVersion")
local Vars = require("../../Vars")

local LegacyRegionSaveVersion = setmetatable({}, ShortChunkSaveVersion)
LegacyRegionSaveVersion.__index = LegacyRegionSaveVersion

export type LegacyRegionSaveVersion = any

function LegacyRegionSaveVersion.construct(self: LegacyRegionSaveVersion, version: number)
	ShortChunkSaveVersion.construct(self, version)
end

function LegacyRegionSaveVersion.read(self: LegacyRegionSaveVersion, stream: any, counter: any, saveState: any)
	self:readRegion("meta", stream, counter, function(in_: any)
		self:readMeta(in_, saveState)
	end)
	self:readRegion("content", stream, counter, function(in_: any)
		self:readContentHeader(in_)
	end)

	local ok, err = pcall(function()
		self:readRegion("map", stream, counter, function(in_: any)
			self:readMap(in_, saveState)
		end)
		self:readRegion("entities", stream, counter, function(in_: any)
			self:readEntities(in_, saveState)
		end)
	end)
	Vars.content:setTemporaryMapper(nil)
	if not ok then
		error(err, 0)
	end
end

return LegacyRegionSaveVersion
