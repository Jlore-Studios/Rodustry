--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LReadable.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface as a type, with instanceOf.

-- Something a read instruction can read.
-- read(LVar, LVar) is readLVar, since a building's read(Reads, byte) has the name.
-- A class implements it by having its methods, so instanceOf looks for `readable`, which nothing else defines.
local LReadable = {}

export type LReadable = {
	readable: (self: any, exec: any) -> boolean,
	readLVar: (self: any, position: any, output: any) -> (),
}

-- Java's `x instanceof LReadable`.
function LReadable.instanceOf(x: any): boolean
	return type(x) == "table" and type(x.readable) == "function"
end

return table.freeze(LReadable)
