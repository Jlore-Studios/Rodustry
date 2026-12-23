--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/utils/Cullable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface, as a module without members.

-- Allows a parent to set the area that is visible on a child actor to allow the child to cull when drawing itself. This
-- must only be used for actors that are not rotated or scaled.
--
-- When Group is given a culling rectangle with Group:setCullingArea(), it will automatically call setCullingArea on its
-- children, upstream says; it doesn't.
-- @author Nathan Sweet
--
-- An object with the method
--   setCullingArea(cullingArea)   the culling area in the child actor's coordinates, or nil
local Cullable = {}

-- x instanceof Cullable.
function Cullable.instanceOf(x: any): boolean
	return type(x) == "table" and type(x.setCullingArea) == "function"
end

return table.freeze(Cullable)
