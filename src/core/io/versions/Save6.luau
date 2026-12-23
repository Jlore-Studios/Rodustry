--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/Save6.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- This version does not read custom chunk data.
local LegacyRegionSaveVersion = require("./LegacyRegionSaveVersion")

local Save6 = setmetatable({}, LegacyRegionSaveVersion)
Save6.__index = Save6

export type Save6 = any

function Save6.new(): Save6
	local self = setmetatable({}, Save6)
	LegacyRegionSaveVersion.construct(self, 6)
	return self
end

return Save6
