--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/Displayable.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface's module holds its default method.

-- An interface for things that can be displayed when hovered over: display(self, table) fills a Table. A class that
-- implements it copies displayable, unless it has its own.
local Displayable = {}

function Displayable.displayable(_self: any): boolean
	return true
end

return table.freeze(Displayable)
