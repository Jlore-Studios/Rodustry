--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/Save1.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- The first version: a map and entities, which are skipped.
local LegacySaveVersion = require("./LegacySaveVersion")

local Save1 = setmetatable({}, LegacySaveVersion)
Save1.__index = Save1

export type Save1 = any

function Save1.new(): Save1
	local self = setmetatable({}, Save1)
	LegacySaveVersion.construct(self, 1)
	return self
end

function Save1.readEntities(self: Save1, stream: any, _saveState: any)
	self:readLegacyEntities(stream)
end

return Save1
