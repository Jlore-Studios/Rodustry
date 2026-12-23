--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/Save4.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- This version only reads entities, no entity ID mappings.
local EntityMapping = require("../../gen/EntityMapping")
local LegacySaveVersion2 = require("./LegacySaveVersion2")

local Save4 = setmetatable({}, LegacySaveVersion2)
Save4.__index = Save4

export type Save4 = any

function Save4.new(): Save4
	local self = setmetatable({}, Save4)
	LegacySaveVersion2.construct(self, 4)
	return self
end

function Save4.readEntities(self: Save4, stream: any, saveState: any)
	self:readTeamBlocks(stream)
	self:readWorldEntities(stream, EntityMapping.idMap, saveState)
end

return Save4
