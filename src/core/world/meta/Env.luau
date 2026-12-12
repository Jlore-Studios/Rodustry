--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/meta/Env.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: translated to Luau.

-- Environmental flags for different types of locations.
--
-- any is Java's 0xffffffff, the int -1.
local Env = table.freeze({
	-- is on a planet
	terrestrial = 1,
	-- is in space, no atmosphere
	space = bit32.lshift(1, 1),
	-- is underwater, on a planet
	underwater = bit32.lshift(1, 2),
	-- has a spores
	spores = bit32.lshift(1, 3),
	-- has a scorching env effect
	scorching = bit32.lshift(1, 4),
	-- has oil reservoirs
	groundOil = bit32.lshift(1, 5),
	-- has water reservoirs
	groundWater = bit32.lshift(1, 6),
	-- has oxygen in the atmosphere
	oxygen = bit32.lshift(1, 7),
	-- all attributes combined, only used for bitmasking purposes
	any = -1,
	-- no attributes (0)
	none = 0,
})

return Env
