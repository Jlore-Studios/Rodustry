--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LDrawable.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface as a type, with instanceOf.

-- Something a drawflush instruction can draw to. draw takes the executor's LongSeq of packed commands.
-- draw(LongSeq) is drawLongSeq, since a building's draw() has the name.
-- A class implements it by having its methods, so instanceOf looks for `drawable`, which nothing else defines.
local LDrawable = {}

export type LDrawable = {
	drawable: (self: any, exec: any) -> boolean,
	drawLongSeq: (self: any, buffer: any) -> (),
}

-- Java's `x instanceof LDrawable`.
function LDrawable.instanceOf(x: any): boolean
	return type(x) == "table" and type(x.drawable) == "function"
end

return table.freeze(LDrawable)
