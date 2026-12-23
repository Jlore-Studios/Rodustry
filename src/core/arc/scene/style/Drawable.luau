--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/style/Drawable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface is a type, with its default method.

-- A drawable knows how to draw itself at a given rectangular size. It provides border sizes and a minimum size so that
-- other code can determine how to size and position content.
-- @author Nathan Sweet
--
-- draw(x, y, width, height) draws this drawable at the specified bounds. draw(x, y, originX, originY, width, height,
-- scaleX, scaleY, rotation) is the same method, told apart by its arguments.
export type Drawable = any

local Drawable = {}

function Drawable.imageSize(self: Drawable): number
	return self:getMinWidth()
end

return Drawable
