--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/Save2.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Reads as version 1 does.
local LegacySaveVersion = require("./LegacySaveVersion")

local Save2 = setmetatable({}, LegacySaveVersion)
Save2.__index = Save2

export type Save2 = any

function Save2.new(): Save2
	local self = setmetatable({}, Save2)
	LegacySaveVersion.construct(self, 2)
	return self
end

function Save2.readEntities(self: Save2, stream: any, _saveState: any)
	self:readLegacyEntities(stream)
end

return Save2
