--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/builder/UiStyleLookup.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a style is looked up in Styles each time, by its class.

-- Grabs style fields by name from Styles.
local Styles = require("../Styles")

local UiStyleLookup = {}

-- type: the style's class, as TextButton.TextButtonStyle. A style of another class isn't found, a subclass's neither.
function UiStyleLookup.get(type: any, name: string): any
	local style = (Styles :: any)[name]
	return if typeof(style) == "table" and getmetatable(style) == type then style else nil
end

return table.freeze(UiStyleLookup)
