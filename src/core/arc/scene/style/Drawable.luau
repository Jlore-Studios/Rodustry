--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/style/Drawable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the two draws are one method, told apart by their arguments' count.

-- A drawable knows how to draw itself at a given rectangular size. It provides border sizes and a minimum size so that
-- other code can determine how to size and position content.
-- @author Nathan Sweet
--
-- An object with the methods
--   draw(x, y, width, height)     draws this drawable at the specified bounds
--   draw(x, y, originX, originY, width, height, scaleX, scaleY, rotation)
--   getLeftWidth(), setLeftWidth(leftWidth), and the same of RightWidth, TopHeight, BottomHeight, MinWidth and MinHeight
-- and imageSize(), whose default a class that implements this copies.
local Drawable = {}

function Drawable.imageSize(self: any): number
	return self:getMinWidth()
end

-- x instanceof Drawable.
function Drawable.instanceOf(x: any): boolean
	return type(x) == "table" and type(x.getMinWidth) == "function" and type(x.getLeftWidth) == "function"
end

return table.freeze(Drawable)
