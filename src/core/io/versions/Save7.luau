--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/Save7.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- The first version with custom chunks.
local ShortChunkSaveVersion = require("./ShortChunkSaveVersion")

local Save7 = setmetatable({}, ShortChunkSaveVersion)
Save7.__index = Save7

export type Save7 = any

function Save7.new(): Save7
	local self = setmetatable({}, Save7)
	ShortChunkSaveVersion.construct(self, 7)
	return self
end

return Save7
