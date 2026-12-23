--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/Save13.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- New asset-based data patch system.
local SaveVersion = require("../SaveVersion")

local Save13 = setmetatable({}, SaveVersion)
Save13.__index = Save13

export type Save13 = any

function Save13.new(): Save13
	local self = setmetatable({}, Save13)
	SaveVersion.construct(self, 13)
	return self
end

return Save13
