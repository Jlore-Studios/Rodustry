--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/style/TransformDrawable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface is a mark on the class.

-- A drawable that supports scale and rotation: its class has isTransformDrawable. x instanceof TransformDrawable is
-- TransformDrawable.instanceOf(x).
export type TransformDrawable = any

local TransformDrawable = {}

function TransformDrawable.instanceOf(x: any): boolean
	return type(x) == "table" and x.isTransformDrawable == true
end

return TransformDrawable
