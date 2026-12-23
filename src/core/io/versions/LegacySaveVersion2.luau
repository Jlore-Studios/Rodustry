--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/LegacySaveVersion2.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- This version did not read/write entity IDs to the save.
local LegacyRegionSaveVersion = require("./LegacyRegionSaveVersion")

local LegacySaveVersion2 = setmetatable({}, LegacyRegionSaveVersion)
LegacySaveVersion2.__index = LegacySaveVersion2

export type LegacySaveVersion2 = any

function LegacySaveVersion2.construct(self: LegacySaveVersion2, version: number)
	LegacyRegionSaveVersion.construct(self, version)
end

function LegacySaveVersion2.readWorldEntities(self: LegacySaveVersion2, stream: any, mapping: any, _saveState: any)
	local amount = stream:readInt()
	for _ = 1, amount do
		self:readLegacyShortChunk(stream, function(in_: any, len: number)
			local typeid = in_:ub()
			if mapping[typeid] == nil then
				in_:skip(len - 1)
				return
			end

			local entity = mapping[typeid]()
			entity:read(in_)
			entity:add()
		end)
	end
end

return LegacySaveVersion2
