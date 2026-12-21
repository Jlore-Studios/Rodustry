--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/ExplosionShield.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: translated to Luau.

-- A building that can soak up an explosion before it lands: the damage code asks each shield in
-- reach, and one that answers true has absorbed the blast and taken the damage onto itself, so
-- nothing behind it is hurt (a force projector's building is upstream's one shield). Upstream
-- calls its own design horrible in a comment and asks people not to use the class. The
-- translation: the interface has no default methods, so its module is its type. A building that
-- implements it defines absorbExplosion itself; the buildings come with the entities.
local ExplosionShield = {}

export type ExplosionShield = {
	absorbExplosion: (self: any, x: number, y: number, damage: number) -> boolean,
}

return table.freeze(ExplosionShield)
