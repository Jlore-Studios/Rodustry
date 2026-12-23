--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- The type of a Java array, for the few places that ask an Object which array it is (TypeIO.writeObject, a block's
-- config). A Java array is a Luau array (CLAUDE.md, rule 3), and a byte[] is a buffer, so nothing says whether an empty
-- table is an int[] or a Point2[], or how long an Object[] that ends in nulls is. JavaArray.of tags an array with
-- both. It is the same table and reads, writes and iterates as it did.
--
-- An array without a tag is read by its elements: all ints an int[], all booleans a boolean[], all Point2s a Point2[],
-- all Vec2s a Vec2[], and anything else an Object[]. So an Object[] that could be mistaken for one of these needs its
-- tag, and so does any array that can be empty: an untagged empty one errors.
local Point2 = require("../arc/math/geom/Point2")
local Vec2 = require("../arc/math/geom/Vec2")

local JavaArray = {}

-- The element type's simple name: "int", "boolean", "Point2", "Vec2", "Object", or another class's ("String").
export type Kind = string

type Tag = { javaKind: Kind, javaLength: number? }

-- One tag for all the arrays of a type, but for those with nulls, whose length the tag holds.
local tags: { [Kind]: Tag } = {}

-- Tags an array and returns it. length is needed if the array can hold nil.
function JavaArray.of(kind: Kind, array: { any }, length: number?): { any }
	local tag: Tag
	if length ~= nil and length ~= #array then
		tag = table.freeze({ javaKind = kind, javaLength = length })
	else
		tag = tags[kind]
		if tag == nil then
			tag = table.freeze({ javaKind = kind }) :: Tag
			tags[kind] = tag
		end
	end
	return setmetatable(array, tag :: any) :: any
end

local function elementKind(x: any): Kind
	if type(x) == "number" then
		local int = x == math.floor(x) and x >= -2147483648 and x <= 2147483647 and (x ~= 0 or 1 / x > 0)
		return if int then "int" else "Object"
	elseif type(x) == "boolean" then
		return "boolean"
	elseif type(x) == "table" then
		local mt = getmetatable(x)
		return if mt == Point2 then "Point2" elseif mt == Vec2 then "Vec2" else "Object"
	end
	return "Object"
end

-- The type of an array's elements, or nil if x isn't an array: a buffer (a byte[]) and an object of a class aren't.
function JavaArray.kind(x: any): Kind?
	if type(x) ~= "table" then
		return nil
	end
	local mt: any = getmetatable(x)
	if mt ~= nil then
		return if type(mt) == "table" then rawget(mt, "javaKind") else nil
	end
	if next(x) == nil then
		error("JavaArray: an empty array needs its type (JavaArray.of)", 2)
	elseif x[1] == nil then
		return nil
	end
	local kind = elementKind(x[1])
	for _, element in ipairs(x) do
		if elementKind(element) ~= kind then
			return "Object"
		end
	end
	return kind
end

-- Java's array.length.
function JavaArray.length(array: { any }): number
	local mt: any = getmetatable(array :: any)
	local length = if type(mt) == "table" then rawget(mt, "javaLength") else nil
	return length or #array
end

return table.freeze(JavaArray)
