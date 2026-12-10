--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/OrderedMap.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: translated to Luau; the keys field is keysField.

-- An ObjectMap that also stores keys in a Seq using the insertion order. Iteration over the entries(), keys(), and
-- values() is ordered and faster than an unordered map. Keys can also be accessed and the order changed using
-- orderedKeys(). There is some additional overhead for put and remove. When used for faster iteration versus
-- ObjectMap and the order does not actually matter, copying during remove can be greatly reduced by setting
-- Seq.ordered to false for orderedKeys().
-- @author Nathan Sweet
--
-- The translation:
-- - OrderedMap's metatable is ObjectMap, so it has ObjectMap's methods where Java's inherits them, and a method that
--   calls another through self (put, remove, clear, entries, values, keys, toString) reaches OrderedMap's, as Java's
--   virtual calls do. Java's super.remove(key) is Super.remove(self, key).
-- - Java's field keys shares its name with the method keys(), which a Luau table can't: the field is keysField.
--   orderedKeys() returns it.
-- - OrderedMap.new(): capacity 51 and load factor 0.8. new(initialCapacity, loadFactor?), and new(map), a copy of
--   another OrderedMap. The static of(Object...) takes the keys and values: OrderedMap.of(k1, v1, k2, v2).
-- - Java picks an overload of putAll by the static type of its argument, and calls ObjectMap's putAll(ObjectMap) for
--   any map typed ObjectMap, an OrderedMap among them: that one iterates the other map's table. OrderedMap's own
--   putAll(OrderedMap), which iterates the other map's keys in their order, is putAllOrderedMap.
-- - entries(), values() and keys() hand out OrderedMapEntries, OrderedMapValues and OrderedMapKeys in turn, as
--   ObjectMap's hand out its own, and iterate in insertion order; so does for _, entry in map.
local Obj = require("../../java/Obj")
local ObjectMap = require("./ObjectMap")
local Seq = require("./Seq")

local Super: any = ObjectMap

local OrderedMap = setmetatable({}, ObjectMap)
OrderedMap.__index = OrderedMap

local OrderedMapEntries = setmetatable({}, ObjectMap.Entries)
OrderedMapEntries.__index = OrderedMapEntries
OrderedMap.OrderedMapEntries = OrderedMapEntries

local OrderedMapKeys = setmetatable({}, ObjectMap.Keys)
OrderedMapKeys.__index = OrderedMapKeys
OrderedMap.OrderedMapKeys = OrderedMapKeys

local OrderedMapValues = setmetatable({}, ObjectMap.Values)
OrderedMapValues.__index = OrderedMapValues
OrderedMap.OrderedMapValues = OrderedMapValues

export type OrderedMap = any

-- Java's x instanceof OrderedMap: x's class is OrderedMap or a class that extends it.
function OrderedMap.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while class ~= nil do
		if rawequal(class, OrderedMap) then
			return true
		end
		class = if type(class) == "table" then getmetatable(class) else nil
	end
	return false
end

-- A map of the given keys and values, in their order: OrderedMap.of(k1, v1, k2, v2).
function OrderedMap.of(...: any): OrderedMap
	local map = OrderedMap.new()
	local values = { ... }
	for i = 0, select("#", ...) // 2 - 1 do
		map:put(values[i * 2 + 1], values[i * 2 + 2])
	end
	return map
end

-- OrderedMap.new(): capacity 51, load factor 0.8. new(initialCapacity, loadFactor?): a map that holds
-- initialCapacity entries before it grows. new(map): a copy of another OrderedMap.
function OrderedMap.new(a: any?, loadFactor: number?): OrderedMap
	local self: any
	if OrderedMap.instanceOf(a) then
		self = ObjectMap.new(a)
		self.keysField = Seq.new((a :: any).keysField)
	elseif a == nil then
		self = ObjectMap.new()
		self.keysField = Seq.new()
	else
		self = ObjectMap.new(a, loadFactor)
		self.keysField = Seq.new(a)
	end
	return setmetatable(self, OrderedMap)
end

-- Returns the old value associated with the specified key, or nil.
function OrderedMap.put(self: OrderedMap, key: any, value: any): any
	local i = self:locateKey(key)
	if i >= 0 then -- Existing key was found.
		local oldValue = self.valueTable[i + 1]
		self.valueTable[i + 1] = value
		return oldValue
	end
	i = -(i + 1) -- Empty space was found.
	self.keyTable[i + 1] = key
	self.valueTable[i + 1] = value
	self.keysField:add(key)
	self.size += 1
	if self.size >= self.threshold then
		self:resize((self.mask + 1) * 2)
	end
	return nil
end

-- Puts value if key has none. Returns key's value if it had one, else nil.
function OrderedMap.putMissing(self: OrderedMap, key: any, value: any): any
	local i = self:locateKey(key)
	if i >= 0 then
		return self.valueTable[i + 1] -- Existing key was found.
	end
	i = -(i + 1) -- Empty space was found.
	self.keyTable[i + 1] = key
	self.valueTable[i + 1] = value
	self.keysField:add(key)
	self.size += 1
	if self.size >= self.threshold then
		self:resize((self.mask + 1) * 2)
	end
	return nil
end

-- Puts another OrderedMap's entries, in its order. Java's putAll(OrderedMap).
function OrderedMap.putAllOrderedMap(self: OrderedMap, map: OrderedMap)
	self:ensureCapacity(map.size)
	local keys = map.keysField.items
	for i = 1, map.keysField.size do
		local key = keys[i]
		self:put(key, map:get(key))
	end
end

-- Removes key's entry and returns its value, or nil if it had none.
function OrderedMap.remove(self: OrderedMap, key: any): any
	self.keysField:remove(key, false)
	return Super.remove(self, key)
end

-- Removes the entry at index in the order and returns its value.
function OrderedMap.removeIndex(self: OrderedMap, index: number): any
	return Super.remove(self, self.keysField:removeInt(index))
end

-- Changes the key before to after without changing its position in the order or its value. Returns true if after
-- has been added to the OrderedMap and before has been removed; returns false if after is already present or before
-- is not present. If you are iterating over an OrderedMap and have an index, you should prefer alterIndex(), which
-- doesn't need to search for an index like this does and so can be faster.
function OrderedMap.alter(self: OrderedMap, before: any, after: any): boolean
	if self:containsKey(after) then
		return false
	end
	local index = self.keysField:indexOf(before, false)
	if index == -1 then
		return false
	end
	Super.put(self, after, Super.remove(self, before))
	self.keysField:set(index, after)
	return true
end

-- Changes the key at the given index in the order to after, without changing the ordering of other entries or any
-- values. If after is already present, this returns false; it will also return false if index is invalid for the
-- size of this map. Otherwise, it returns true. Unlike alter(), this operates in constant time.
function OrderedMap.alterIndex(self: OrderedMap, index: number, after: any): boolean
	if index < 0 or index >= self.size or self:containsKey(after) then
		return false
	end
	Super.put(self, after, Super.remove(self, self.keysField:get(index)))
	self.keysField:set(index, after)
	return true
end

-- clear(): removes every entry. clear(maximumCapacity): also shrinks the tables to hold maximumCapacity entries, if
-- they are larger.
function OrderedMap.clear(self: OrderedMap, maximumCapacity: number?)
	self.keysField:clear()
	Super.clear(self, maximumCapacity)
end

-- The keys in their order: the Seq itself, not a copy.
function OrderedMap.orderedKeys(self: OrderedMap): any
	return self.keysField
end

function OrderedMap.iterator(self: OrderedMap): any
	return self:entries()
end

-- One of a pair of iterators, reset, the other marked invalid: Java's entries(), values() and keys().
local function handOut(self: any, class: any, first: string, second: string): any
	if self[first] == nil then
		self[first] = class.new(self)
		self[second] = class.new(self)
	end
	local one, two = self[first], self[second]
	if not one.valid then
		one:reset()
		one.valid = true
		two.valid = false
		return one
	end
	two:reset()
	two.valid = true
	one.valid = false
	return two
end

-- An iterator over the entries, in their order. It returns one Entry, changed as it goes.
function OrderedMap.entries(self: OrderedMap): any
	return handOut(self, OrderedMapEntries, "entries1", "entries2")
end

-- An iterator over the values, in their keys' order.
function OrderedMap.values(self: OrderedMap): any
	return handOut(self, OrderedMapValues, "values1", "values2")
end

-- An iterator over the keys, in their order.
function OrderedMap.keys(self: OrderedMap): any
	return handOut(self, OrderedMapKeys, "keys1", "keys2")
end

-- toString(): "{k=v, k=v}". toString(separator): the entries joined by separator, without braces.
-- toString(separator, braces). Each in the order.
function OrderedMap.toString(self: OrderedMap, separator: string?, braces: boolean?): string
	if separator == nil then
		separator, braces = ", ", true
	end
	if self.size == 0 then
		return if braces then "{}" else ""
	end
	local parts = {}
	local keys = self.keysField
	for i = 0, keys.size - 1 do
		local key = keys:get(i)
		local value = self:get(key)
		table.insert(
			parts,
			(if rawequal(key, self) then "(this)" else Obj.toString(key))
				.. "="
				.. (if rawequal(value, self) then "(this)" else Obj.toString(value))
		)
	end
	local text = table.concat(parts, separator)
	return if braces then "{" .. text .. "}" else text
end

OrderedMap.__tostring = ObjectMap.__tostring
OrderedMap.__iter = ObjectMap.__iter

-- Java's OrderedMapEntries, OrderedMapKeys and OrderedMapValues share their reset.
local function reset(self: any)
	self.currentIndex = -1
	self.nextIndex = 0
	self.hasNextField = self.map.size > 0
end

-- Java's next checks, before it reads the next index.
local function checkNext(self: any)
	if not self.hasNextField then
		error("NoSuchElementException", 3)
	end
	if not self.valid then
		error("#iterator() cannot be used nested.", 3)
	end
end

function OrderedMapEntries.new(map: OrderedMap): any
	local self = ObjectMap.MapIterator.new(OrderedMapEntries, map)
	self.keysField = map.keysField
	self.entry = ObjectMap.Entry.new()
	return self
end

OrderedMapEntries.reset = reset

function OrderedMapEntries.next(self: any): any
	checkNext(self)
	self.currentIndex = self.nextIndex
	local entry = self.entry
	entry.key = self.keysField:get(self.nextIndex)
	entry.value = self.map:get(entry.key)
	self.nextIndex += 1
	self.hasNextField = self.nextIndex < self.map.size
	return entry
end

-- Removes the entry next last returned.
function OrderedMapEntries.remove(self: any)
	if self.currentIndex < 0 then
		error("next must be called before remove.", 2)
	end
	self.map:remove(self.entry.key)
	self.nextIndex -= 1
	self.currentIndex = -1
end

OrderedMapEntries.__iter = ObjectMap.MapIterator.__iter

function OrderedMapKeys.new(map: OrderedMap): any
	local self = ObjectMap.MapIterator.new(OrderedMapKeys, map)
	self.keysField = map.keysField
	return self
end

OrderedMapKeys.reset = reset

function OrderedMapKeys.next(self: any): any
	checkNext(self)
	local key = self.keysField:get(self.nextIndex)
	self.currentIndex = self.nextIndex
	self.nextIndex += 1
	self.hasNextField = self.nextIndex < self.map.size
	return key
end

-- Removes the key next last returned, and its value.
function OrderedMapKeys.remove(self: any)
	if self.currentIndex < 0 then
		error("next must be called before remove.", 2)
	end
	self.map:removeIndex(self.currentIndex)
	self.nextIndex = self.currentIndex
	self.currentIndex = -1
end

-- The keys not yet returned, added to array, or to a new Seq.
function OrderedMapKeys.toSeq(self: any, array: any?): any
	local keys = self.keysField
	local out: any = if array then array else Seq.new(true, keys.size - self.nextIndex)
	out:addAll(keys, self.nextIndex, keys.size - self.nextIndex)
	self.nextIndex = keys.size
	self.hasNextField = false
	return out
end

OrderedMapKeys.__iter = ObjectMap.MapIterator.__iter

function OrderedMapValues.new(map: OrderedMap): any
	local self = ObjectMap.MapIterator.new(OrderedMapValues, map)
	self.keysField = map.keysField
	return self
end

OrderedMapValues.reset = reset

function OrderedMapValues.next(self: any): any
	checkNext(self)
	local value = self.map:get(self.keysField:get(self.nextIndex))
	self.currentIndex = self.nextIndex
	self.nextIndex += 1
	self.hasNextField = self.nextIndex < self.map.size
	return value
end

-- Removes the value next last returned, and its key.
OrderedMapValues.remove = OrderedMapKeys.remove

-- The values not yet returned, added to array, or to a new Seq.
function OrderedMapValues.toSeq(self: any, array: any?): any
	local out: any = if array then array else Seq.new(true, self.keysField.size - self.nextIndex)
	local n = self.keysField.size
	out:ensureCapacity(n - self.nextIndex)
	local keys = self.keysField.items
	for i = self.nextIndex + 1, n do
		out:add(self.map:get(keys[i]))
	end
	self.currentIndex = n - 1
	self.nextIndex = n
	self.hasNextField = false
	return out
end

OrderedMapValues.__iter = ObjectMap.MapIterator.__iter

return OrderedMap
