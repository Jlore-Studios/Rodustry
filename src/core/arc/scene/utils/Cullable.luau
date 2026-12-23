--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/utils/Cullable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface is what has its method.

-- Allows a parent to set the area that is visible on a child actor to allow the child to cull when drawing itself. This
-- must only be used for actors that are not rotated or scaled.
-- @author Nathan Sweet
--
-- setCullingArea(cullingArea), a Rect or nil. x instanceof Cullable is Cullable.instanceOf(x).
local Cullable = {}

function Cullable.instanceOf(x: any): boolean
	return type(x) == "table" and x.setCullingArea ~= nil
end

return Cullable
