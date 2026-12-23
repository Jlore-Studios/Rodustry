--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/StringMap.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: of takes Luau varargs; getLong's long is hi, lo.
--
-- An ObjectMap of strings to strings, with parsers for its values.
--
-- The translation:
-- - StringMap's metatable is ObjectMap, so every ObjectMap method works on it, and it iterates and prints as one.
-- - of(key, value, ...) takes the pairs as Luau varargs: Java's of(Object...) exists to build a map of its
--   arguments. A key must be a string, as Java's cast demands; a value is written as String.valueOf writes it.
-- - getInt(name, def?), getFloat(name, def?) and getLong(name, defHi?, defLo?) are Java's overloads by arity, each
--   default 0. getLong returns a long as hi, lo (src/core/java/Long.luau).
local ObjectMap = require("./ObjectMap")
local Obj = require("../../java/Obj")
local Strings = require("../util/Strings")

local StringMap = setmetatable({}, ObjectMap)
StringMap.__index = StringMap

export type StringMap = ObjectMap.ObjectMap

-- Java's x instanceof StringMap.
function StringMap.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while class ~= nil do
		if rawequal(class, StringMap) then
			return true
		end
		class = if type(class) == "table" then getmetatable(class) else nil
	end
	return false
end

-- Java's new StringMap(), and new StringMap(map), a copy of another map of strings.
function StringMap.new(map: ObjectMap.ObjectMap?): StringMap
	local self: any = if map == nil then ObjectMap.new() else ObjectMap.new(map)
	return setmetatable(self, StringMap)
end

-- A map of the pairs given: of("a", 1, "b", true) maps "a" to "1" and "b" to "true". An odd last value is dropped, as
-- Java's loop over values.length / 2 drops it.
function StringMap.of(...: any): StringMap
	local values = table.pack(...)
	local map = StringMap.new()
	for i = 0, values.n // 2 - 1 do
		local key = values[i * 2 + 1]
		if type(key) ~= "string" then
			error(`ClassCastException: of's key {i} is {Obj.toString(key)}, not a string`, 2)
		end
		map:put(key, Obj.toString(values[i * 2 + 2]))
	end
	return map
end

-- Whether the value is "true".
function StringMap.getBool(self: StringMap, name: string): boolean
	local value = self:get(name, "")
	if value == nil then
		error("NullPointerException", 0)
	end
	return value == "true"
end

-- The value as an int, or def (0 if not given) if it isn't one.
function StringMap.getInt(self: StringMap, name: string, def: number?): number
	return Strings.parseInt(self:get(name, ""), if def == nil then 0 else def)
end

-- The value as a float, or def (0 if not given) if it isn't one.
function StringMap.getFloat(self: StringMap, name: string, def: number?): number
	return Strings.parseFloat(self:get(name, ""), if def == nil then 0 else def)
end

-- The value as a long (hi, lo), or the long def (0 if not given) if it isn't one.
function StringMap.getLong(self: StringMap, name: string, defHi: number?, defLo: number?): (number, number)
	return Strings.parseLong(self:get(name, ""), defHi or 0, defLo or 0)
end

StringMap.__tostring = ObjectMap.__tostring
StringMap.__iter = ObjectMap.__iter

return StringMap
