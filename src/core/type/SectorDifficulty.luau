--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/SectorDifficulty.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the constants as module fields.

-- Note: Don't use this class; difficulty will be reworked in v9 to use specific discrete values instead of
-- arbitrary numbers.
--
-- Note that these values represent the minimum integer value. Thus, low would be 0-2, medium would be 3-4, etc.
local SectorDifficulty = {
	low = 0,
	medium = 3,
	high = 5,
	extreme = 8,
	eradication = 10,
	-- special difficulty reserved for 27
	unreasonable = 13,
}

return table.freeze(SectorDifficulty)
