--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LPrintable.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface as a type, with instanceOf.

-- Something a printflush instruction can print to. print takes the executor's StringBuilder.
-- A class implements it by having its methods, so instanceOf looks for `printable`, which nothing else defines.
local LPrintable = {}

export type LPrintable = {
	printable: (self: any, exec: any) -> boolean,
	print: (self: any, text: any) -> (),
}

-- Java's `x instanceof LPrintable`.
function LPrintable.instanceOf(x: any): boolean
	return type(x) == "table" and type(x.printable) == "function"
end

return table.freeze(LPrintable)
