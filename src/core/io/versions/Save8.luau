--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/Save8.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Adds support for the marker binary data region. The code is unchanged here, because it was easier to add a >= 8 check
-- in the SaveVersion class itself.
local ShortChunkSaveVersion = require("./ShortChunkSaveVersion")

local Save8 = setmetatable({}, ShortChunkSaveVersion)
Save8.__index = Save8

export type Save8 = any

function Save8.new(): Save8
	local self = setmetatable({}, Save8)
	ShortChunkSaveVersion.construct(self, 8)
	return self
end

return Save8
