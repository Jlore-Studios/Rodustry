--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/Save10.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Removes short entity chunks, switching to 4 byte lengths for all chunks.
local SaveVersion = require("../SaveVersion")

local Save10 = setmetatable({}, SaveVersion)
Save10.__index = Save10

export type Save10 = any

function Save10.new(): Save10
	local self = setmetatable({}, Save10)
	SaveVersion.construct(self, 10)
	return self
end

return Save10
