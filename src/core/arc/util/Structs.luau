--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/util/Structs.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: arrays and varargs as Luau arrays, overloads by type renamed.
--
-- The translation:
-- - Java's arrays are Luau arrays, from 1, measured with #. A varargs parameter (T...) is a Luau array too, as Java's
--   is an array: a call that passes separate values wraps them, random({a, b}). arr(T...), which exists to make an
--   array of its arguments, takes them as Luau varargs.
-- - Overloads by a parameter's type: contains(T[], Boolf) is containsBoolf, indexOf(T[] or Iterable, Boolf)
--   indexOfBoolf, remove(T[], int) removeInt, findMin(T[], Floatf) findMinFloatf. Overloads Luau tells apart as it
--   runs are one function: random(T...) and random(Rand, T...) by their count; filter(Iterable or Iterator, Boolf)
--   and filter(Class, T[], Boolf) by their count, the Class dropped; findMin's array or Iterable; inBounds by its
--   count and the type of its fourth argument.
-- - An Iterable iterates as for _, t in iterable (CLAUDE.md, rule 3). filter takes an Iterator (hasNext, next and
--   remove), or an Iterable that gives one (Seq.iterator).
-- - equals and compareTo are Obj's. comparingFloat rounds its keys to floats, as Floatf returns a float; Longf's longs
--   are Luau numbers, exact below 2^53.
local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")

local f32 = Num.f32

local Structs = {}

type Comparator = (any, any) -> number

local function compareNumbers(x: number, y: number): number
	return if x < y then -1 elseif x > y then 1 else 0
end

local function isIterable(x: any): boolean
	return type(x) == "table" and getmetatable(x) ~= nil
end

function Structs.eq(a: any, b: any): boolean
	if a == nil then
		return b == nil
	end
	return Obj.equals(a, b)
end

function Structs.arr(...: any): { any }
	return { ... }
end

-- Remove all values that match this predicate: filter(iterable or iterator, removal). filter(type, array, value) is
-- Java's filter(Class, T[], Boolf): a new array of the values that pass value.
function Structs.filter(...: any): any
	if select("#", ...) == 3 then
		local _type, array, value = ...
		local out = {}
		for i = 1, #array do
			local t = array[i]
			if value(t) then
				table.insert(out, t)
			end
		end
		return out
	end
	local a, removal = ...
	local it = if type(a.hasNext) == "function" then a else a:iterator()
	while it:hasNext() do
		if removal(it:next()) then
			it:remove()
		end
	end
	return nil
end

-- A random element of array, by Mathf.rand, or nil if it's empty. random(rand, array): by rand.
function Structs.random(a: any, b: { any }?): any
	if b ~= nil then
		local rand, array = a, b
		if #array == 0 then
			return nil
		end
		return array[rand:randomInt(#array - 1) + 1]
	end
	local array = a :: { any }
	if #array == 0 then
		return nil
	end
	return array[Mathf.randomInt(#array - 1) + 1]
end

function Structs.count(array: { any }, value: (any) -> boolean): number
	local total = 0
	for i = 1, #array do
		if value(array[i]) then
			total += 1
		end
	end
	return total
end

-- Uses identity comparisons.
function Structs.contains(array: { any }, value: any): boolean
	for i = 1, #array do
		local t = array[i]
		if if value == nil then t == nil else Obj.equals(value, t) then
			return true
		end
	end
	return false
end

-- Java's contains(T[], Boolf).
function Structs.containsBoolf(array: { any }, value: (any) -> boolean): boolean
	return Structs.find(array, value) ~= nil
end

function Structs.find(array: { any }, value: (any) -> boolean): any
	for i = 1, #array do
		local t = array[i]
		if value(t) then
			return t
		end
	end
	return nil
end

-- Java's indexOf(Iterable, Boolf) and indexOf(T[], Boolf): the index, from 0, of the first value that passes, or -1.
function Structs.indexOfBoolf(array: any, value: (any) -> boolean): number
	if isIterable(array) then
		local i = 0
		for _, t in array do
			if value(t) then
				return i
			end
			i += 1
		end
		return -1
	end
	for i = 1, #array do
		if value(array[i]) then
			return i - 1
		end
	end
	return -1
end

-- The index, from 0, of value in array, by identity, or -1.
function Structs.indexOf(array: { any }, value: any): number
	for i = 1, #array do
		if rawequal(array[i], value) then
			return i - 1
		end
	end
	return -1
end

-- A new array without value.
function Structs.remove(array: { any }, value: any): { any }
	return Structs.removeInt(array, Structs.indexOf(array, value))
end

-- A new array without the value at index, from 0, or array itself if index is out of it. Java's remove(T[], int).
function Structs.removeInt(array: { any }, index: number): { any }
	local length = #array
	if index < 0 or index >= length then
		return array
	end
	local nextArray = table.create(length - 1)
	table.move(array, 1, index, 1, nextArray)
	if index < length - 1 then
		table.move(array, index + 2, length, index + 1, nextArray)
	end
	return nextArray
end

-- A new array with item after array's values.
function Structs.add(array: { any }, item: any): { any }
	local length = #array
	local nextArray = table.create(length + 1)
	nextArray[length + 1] = item
	table.move(array, 1, length, 1, nextArray)
	return nextArray
end

-- Swaps the values at a and b, from 0.
function Structs.swap(array: { any }, a: number, b: number)
	local temp = array[a + 1]
	array[a + 1] = array[b + 1]
	array[b + 1] = temp
end

-- Equivalent to Comparator#thenComparsing, but more compatible.
function Structs.comps(first: Comparator, second: Comparator): Comparator
	return function(a, b)
		local value = first(a, b)
		return if value ~= 0 then value else second(a, b)
	end
end

-- comparing(keyExtractor): by the keys' Comparable order. comparing(keyExtractor, keyComparator): by keyComparator.
function Structs.comparing(keyExtractor: (any) -> any, keyComparator: Comparator?): Comparator
	if keyComparator ~= nil then
		return function(c1, c2)
			return keyComparator(keyExtractor(c1), keyExtractor(c2))
		end
	end
	return function(c1, c2)
		return Obj.compareTo(keyExtractor(c1), keyExtractor(c2))
	end
end

function Structs.comparingFloat(keyExtractor: (any) -> number): Comparator
	return function(c1, c2)
		return Obj.compareTo(f32(keyExtractor(c1)), f32(keyExtractor(c2))) -- Float.compare
	end
end

function Structs.comparingInt(keyExtractor: (any) -> number): Comparator
	return function(c1, c2)
		return compareNumbers(keyExtractor(c1), keyExtractor(c2))
	end
end

function Structs.comparingLong(keyExtractor: (any) -> number): Comparator
	return function(c1, c2)
		return compareNumbers(keyExtractor(c1), keyExtractor(c2))
	end
end

function Structs.comparingBool(keyExtractor: (any) -> boolean): Comparator
	return function(c1, c2)
		return Obj.compareTo(keyExtractor(c1), keyExtractor(c2)) -- Boolean.compare
	end
end

function Structs.each(cons: (any) -> (), objects: { any })
	for i = 1, #objects do
		cons(objects[i])
	end
end

function Structs.forEach(i: any, cons: (any) -> ())
	for _, t in i do
		cons(t)
	end
end

-- findMin(array or iterable, comp): the value comp finds greatest, the first of equals. findMin(iterable, allow, comp):
-- among the values that pass allow.
function Structs.findMin(arr: any, a: any, b: Comparator?): any
	local allow: ((any) -> boolean)?, comp: Comparator
	if b ~= nil then
		allow, comp = a, b
	else
		comp = a
	end
	local result = nil
	local function consider(t: any)
		if (allow == nil or allow(t)) and (result == nil or comp(result, t) < 0) then
			result = t
		end
	end
	if isIterable(arr) then
		for _, t in arr do
			consider(t)
		end
	else
		for i = 1, #arr do
			consider(arr[i])
		end
	end
	return result
end

-- The value with the least proc(value), the last of equals. Java's findMin(T[], Floatf).
function Structs.findMinFloatf(arr: { any }, proc: (any) -> number): any
	local result = nil
	local min = 3.4028234663852886e38 -- Float.MAX_VALUE
	for i = 1, #arr do
		local t = arr[i]
		local val = f32(proc(t))
		if val <= min then
			result = t
			min = val
		end
	end
	return result
end

-- inBounds(x, y, array): in a 2D array, by its lengths. inBounds(x, y, z, array): in a 3D array.
-- inBounds(x, y, z, size, padding): in a cube of size, padding in from each side. inBounds(x, y, width, height).
function Structs.inBounds(x: number, y: number, a: any, b: any?, padding: number?): boolean
	if padding ~= nil then
		local z, size = a :: number, b :: number
		return x >= padding
			and y >= padding
			and z >= padding
			and x < size - padding
			and y < size - padding
			and z < size - padding
	elseif type(b) == "table" then
		local z, array = a :: number, b :: { { { any } } }
		return x >= 0 and y >= 0 and z >= 0 and x < #array and y < #array[1] and z < #array[1][1]
	elseif b ~= nil then
		local width, height = a :: number, b :: number
		return x >= 0 and y >= 0 and x < width and y < height
	end
	local array = a :: { { any } }
	return x >= 0 and y >= 0 and x < #array and y < #array[1]
end

return table.freeze(Structs)
