--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/Save9.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Adds support for the new 7-byte custom tile data. This can read Save8 data, but Save8 doesn't know how to handle this
-- version's output, thus the version change. This version is the last one that uses short chunks.
local ShortChunkSaveVersion = require("./ShortChunkSaveVersion")

local Save9 = setmetatable({}, ShortChunkSaveVersion)
Save9.__index = Save9

export type Save9 = any

function Save9.new(): Save9
	local self = setmetatable({}, Save9)
	ShortChunkSaveVersion.construct(self, 9)
	return self
end

return Save9
