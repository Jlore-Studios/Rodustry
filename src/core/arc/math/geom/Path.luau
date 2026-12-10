--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/geom/Path.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: an interface with no default methods, as a type.

-- The translation: Path has no default methods, so its module is its type. A path of type T (a Vec2 or a Vec3)
-- within the window 0.0 <= t <= 1.0; Bezier implements it.
local Path = {}

export type Path<T> = {
	derivativeAt: (self: any, out: T, t: number) -> T,
	-- @return The value of the path at t where 0<=t<=1
	valueAt: (self: any, out: T, t: number) -> T,
	-- @return The approximated value (between 0 and 1) on the path which is closest to the specified value. Note
	-- that the implementation of this method might be optimized for speed against precision, see locate for a more
	-- precise (but more intensive) method.
	approximate: (self: any, v: T) -> number,
	-- @return The precise location (between 0 and 1) on the path which is closest to the specified value. Note that
	-- the implementation of this method might be CPU intensive, see approximate for a faster (but less precise)
	-- method.
	locate: (self: any, v: T) -> number,
	-- @param samples The amount of divisions used to approximate length. Higher values will produce more precise
	-- results, but will be more CPU intensive.
	-- @return An approximated length of the spline through sampling the curve and accumulating the euclidean
	-- distances between the sample points.
	approxLength: (self: any, samples: number) -> number,
}

return table.freeze(Path)
