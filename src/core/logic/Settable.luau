--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/Settable.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface as a type, with instanceOf; setProp's overloads have names of their own.

-- Something a setprop instruction can change. setProp(LAccess, double) keeps the name, setProp(LAccess, Object) is
-- setPropObject, and setProp(UnlockableContent, double) is setPropContent.
-- A class implements it by having its methods, so instanceOf looks for `setProp`.
local Settable = {}

export type Settable = {
	setProp: (self: any, prop: any, value: number) -> (),
	setPropObject: (self: any, prop: any, value: any) -> (),
	setPropContent: (self: any, content: any, value: number) -> (),
}

-- Java's `x instanceof Settable`.
function Settable.instanceOf(x: any): boolean
	return type(x) == "table" and type(x.setProp) == "function"
end

return table.freeze(Settable)
