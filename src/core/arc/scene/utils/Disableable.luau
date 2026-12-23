--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/utils/Disableable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface is what has its methods.

-- An element that can be disabled: isDisabled(), and setDisabled(isDisabled). x instanceof Disableable is
-- Disableable.instanceOf(x).
local Disableable = {}

function Disableable.instanceOf(x: any): boolean
	return type(x) == "table" and x.isDisabled ~= nil and x.setDisabled ~= nil
end

return Disableable
