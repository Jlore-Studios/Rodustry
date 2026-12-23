--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LWritable.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface as a type, with instanceOf.

-- Something a write instruction can write to.
-- write(LVar, LVar) is writeLVar, since a building's write(Writes) has the name.
-- A class implements it by having its methods, so instanceOf looks for `writable`, which nothing else defines.
local LWritable = {}

export type LWritable = {
	writable: (self: any, exec: any) -> boolean,
	writeLVar: (self: any, position: any, value: any) -> (),
}

-- Java's `x instanceof LWritable`.
function LWritable.instanceOf(x: any): boolean
	return type(x) == "table" and type(x.writable) == "function"
end

return table.freeze(LWritable)
