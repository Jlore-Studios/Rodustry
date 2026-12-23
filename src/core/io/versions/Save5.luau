--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/Save5.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Uses the legacy readWorldEntities function without entity IDs.
local LegacySaveVersion2 = require("./LegacySaveVersion2")

local Save5 = setmetatable({}, LegacySaveVersion2)
Save5.__index = Save5

export type Save5 = any

function Save5.new(): Save5
	local self = setmetatable({}, Save5)
	LegacySaveVersion2.construct(self, 5)
	return self
end

return Save5
