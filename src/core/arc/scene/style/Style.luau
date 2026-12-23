--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/style/Style.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- What every style extends: a style's class table has it as its metatable.
local Style = {}
Style.__index = Style

return table.freeze(Style)
