--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/TargetPriority.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: translated to Luau.

-- Higher priority blocks will always get targeted over those of lower priority, regardless of distance.
local TargetPriority = table.freeze({
	-- nobody cares about walls
	wall = -3,
	-- anything that has underBullets gets this priority (it's probably still more important than a wall)
	under = -2,
	-- transport infrastructure isn't as important as factories
	transport = -1,
	-- most blocks
	base = 0,
	-- turrets deal damage so they are more important
	turret = 1,
	-- core is always the most important thing to destroy
	core = 2,
})

return TargetPriority
