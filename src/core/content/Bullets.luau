--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/Bullets.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: the internal bullets are data; load() makes them from the dump.

-- The base game's special internal bullets: the lightning strikes, the fireball, the placeholder that keeps weapons
-- from nulling. Upstream's load() constructs each with its values in code: placeholder, damageLightning,
-- damageLightningGround, damageLightningAir, fireball and spaceLiquid. Here load() has ContentData build all the
-- bullets from the content dump (./data/bullet.luau), which sets these fields, upstream's names
-- (Bullets.damageLightning), as it goes; each is nil until load() runs. ContentData.finish sets their values once
-- every type is loaded.
local ContentData = require("./ContentData")

local Bullets: { [string]: any } = {}

function Bullets.load()
	ContentData.load("bullet", "Bullets", Bullets)
end

return Bullets
