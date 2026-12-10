--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/geom/Vector.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: an interface's default methods, for classes to copy.

-- Encapsulates a general vector. Allows chaining operations by returning a reference to itself in all modification
-- methods. See Vec2 and Vec3 for specific implementations.
-- @author Xoppa
--
-- The translation: Java's interface declares the methods every vector has (cpy, len, add, scl, ...), which each class
-- defines. What's left are its default methods, the operators Kotlin reads, which a class copies (Vec2.plus =
-- Vector.plus). Like Java's, they change the vector they're called on.
local Vector = {}

function Vector.plus(self: any, other: any): any
	return self:add(other)
end

function Vector.minus(self: any, other: any): any
	return self:sub(other)
end

function Vector.unaryMinus(self: any): any
	return self:scl(-1)
end

function Vector.times(self: any, other: any): any
	return self:scl(other)
end

return table.freeze(Vector)
