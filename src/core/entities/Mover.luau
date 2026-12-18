--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/Mover.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: a functional interface, so the module is a type.

-- Applies custom movement to a bullet. A functional interface is a Luau function (CLAUDE.md, rule 3):
-- mover.move(bullet) is mover(bullet).
export type Mover = (bullet: any) -> ()

local Mover = {}

return Mover
