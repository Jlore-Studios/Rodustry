--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/style/Style.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Superclass for all styles. A style's class table is what a Scene keeps the default one by.
local Style = {}
Style.__index = Style

Style.className = "Style"

export type Style = any

return Style
