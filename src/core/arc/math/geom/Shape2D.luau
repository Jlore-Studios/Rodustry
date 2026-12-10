--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/geom/Shape2D.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: an interface with no default methods, as a type.

-- The translation: Shape2D has no default methods, so its module is its type. Each class that implements it (Rect,
-- Circle) takes its two contains overloads as one method that tells a Vec2 from x and y as it runs.
local Shape2D = {}

export type Shape2D = {
	-- contains(point): whether the given Vec2 is contained within the shape. contains(x, y): whether a point with the
	-- given coordinates is contained within the shape.
	contains: (self: any, a: any, b: number?) -> boolean,
}

return table.freeze(Shape2D)
