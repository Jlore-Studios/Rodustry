--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/style/TransformDrawable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface, as a marker.

-- A drawable that supports scale and rotation.
--
-- A class that implements it has it as a key: MyDrawable[TransformDrawable] = true. Its draw(x, y, originX, originY, width,
-- height, scaleX, scaleY, rotation) draws, where another Drawable's may do nothing.
local Class = require("../../../java/Class")

local TransformDrawable = {}

-- x instanceof TransformDrawable.
function TransformDrawable.instanceOf(x: any): boolean
	return type(x) == "table" and x[TransformDrawable] == true
end

Class.define(TransformDrawable, {
	name = "arc.scene.style.TransformDrawable",
	kind = "interface",
	interfaces = { "arc.scene.style.Drawable" },
	opaque = true,
})

return table.freeze(TransformDrawable)
