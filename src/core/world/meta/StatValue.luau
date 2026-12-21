--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/meta/StatValue.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: translated to Luau.

-- A base interface for a value of a stat that is displayed: a functional interface, so a StatValue is a Luau
-- function (display(table) is the call) and this module is its type.
export type StatValue = (any) -> ()

local StatValue = {}

return StatValue
