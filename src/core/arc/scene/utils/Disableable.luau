--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/utils/Disableable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface, as a module without members.

-- An object with the methods
--   isDisabled()
--   setDisabled(isDisabled)
local Disableable = {}

-- x instanceof Disableable.
function Disableable.instanceOf(x: any): boolean
	return type(x) == "table" and type(x.isDisabled) == "function"
end

return table.freeze(Disableable)
