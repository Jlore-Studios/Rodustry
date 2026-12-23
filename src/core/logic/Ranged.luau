--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/Ranged.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface as a type, with instanceOf.

-- A positioned thing with a team and a range (upstream's Ranged also extends Posc and Teamc).
-- A class implements it by having its methods, so instanceOf looks for the method `range`
-- (a content class's `range` is a number).
local Ranged = {}

export type Ranged = {
	range: (self: any) -> number,
}

-- Java's `x instanceof Ranged`.
function Ranged.instanceOf(x: any): boolean
	return type(x) == "table" and type(x.range) == "function"
end

return table.freeze(Ranged)
