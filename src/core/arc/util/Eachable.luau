--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/Eachable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: an interface with no default methods, as a type.

-- The translation: Eachable has no default methods, so its module is its type. Something that calls cons with each of
-- its items (Seq, a building's plans).
local Eachable = {}

export type Eachable<T> = {
	each: (self: any, cons: (T) -> ()) -> (),
}

return table.freeze(Eachable)
