--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/Controllable.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface as a type, with instanceOf; control's object overload is controlObject.

-- An object that can be controlled with logic. control(LAccess, double p1, ...) keeps the name, and
-- control(LAccess, Object p1, ...) is controlObject.
-- A class implements it by having its methods, so instanceOf looks for `control`.
local Controllable = {}

export type Controllable = {
	control: (self: any, type: any, p1: number, p2: number, p3: number, p4: number) -> (),
	controlObject: (self: any, type: any, p1: any, p2: number, p3: number, p4: number) -> (),
}

-- Java's `x instanceof Controllable`.
function Controllable.instanceOf(x: any): boolean
	return type(x) == "table" and type(x.control) == "function"
end

return table.freeze(Controllable)
