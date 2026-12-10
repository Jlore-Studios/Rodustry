--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/ArrayMap.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: keysField, valuesField and capacity; renames below.
--
-- A map kept as two parallel arrays, keys and values. Looking a key up compares it with each key in turn, which is
-- slower than a hash map but fine for small maps, and keys and values can be read by index. As with Seq, an
-- unordered map removes by moving the last entry into the gap instead of shifting the rest.
-- @author Nathan Sweet
--
-- The translation:
-- - The public arrays keys and values are keysField and valuesField, since a Luau table can't have a field and a
--   method of one name (keys() and values() are the iterators). They are Luau arrays, so Java's keys[i] is
--   keysField[i + 1], and capacity is Java's keys.length (values.length is always the same). Every index a method
--   takes or returns is Java's, from 0.
-- - ArrayMap.new(): ordered, room for 16. new(capacity), new(ordered, capacity), and new(map), a copy with room for
--   its entries. Java's Class arguments are dropped: new ArrayMap(ordered, capacity, K.class, V.class) is
--   new(ordered, capacity), and new ArrayMap(K.class, V.class), which is unordered, is new(false, 16).
-- - Overloads by arity are optional arguments: put(key, value, index?), putAll(map, offset?, length?) and
--   clear(maximumCapacity?). Keys compare with equals, values with equals unless identity, as Java's do
--   (src/core/java/Obj.luau); nil always by ==.
-- - Where Java's array access or System.arraycopy throws (a negative index, an index past size where Java checks
--   none), this errors at the same point and leaves what Java's leaves.
-- - entries(), values() and keys() are Java's: each map keeps two of each and hands them out in turn, so a loop nested
--   in another of the same kind over the same map errors "#iterator() cannot be used nested.", and Entries returns
--   one ObjectMap.Entry, changed as it goes. Values' and Keys' toArray(array?) are Java's toArray() and
--   toArray(Seq). for _, entry in map iterates as Java's for-each does; so do for _, key in map:keys() and
--   for _, value in map:values().
local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectMap = require("./ObjectMap")

local Entry = ObjectMap.Entry

-- Values and Keys make Seqs, and Seq's asMap makes an ObjectMap, so ArrayMap requires Seq when it first needs it.
local Seq: any
local function getSeq(): any
	if Seq == nil then
		Seq = require("./Seq") :: any
	end
	return Seq
end

local ArrayMap = {}
ArrayMap.__index = ArrayMap

type Fields = {
	keysField: { any },
	valuesField: { any },
	capacity: number,
	size: number,
	ordered: boolean,
	entries1: any,
	entries2: any,
	valuesIter1: any,
	valuesIter2: any,
	keysIter1: any,
	keysIter2: any,
}

export type ArrayMap = typeof(setmetatable({} :: Fields, ArrayMap))

local equals = Obj.equals

-- Java's ArrayIndexOutOfBoundsException for array[i].
local function checkIndex(i: number, length: number)
	if i < 0 or i >= length then
		error(`Index {i} out of bounds for length {length}`, 3)
	end
end

-- Java's IndexOutOfBoundsException(String.valueOf(index)).
local function outOfBounds(index: number): never
	error(`IndexOutOfBoundsException: {index}`, 3)
end

-- Java's System.arraycopy between Luau arrays of the given Java lengths, with the JDK's checks in its order: it
-- checks every bound before it copies anything, and a copy within one array comes out as if through a temporary.
local function arraycopy(
	src: { any },
	srcLength: number,
	srcPos: number,
	dest: { any },
	destLength: number,
	destPos: number,
	length: number
)
	if srcPos < 0 then
		error(`arraycopy: source index {srcPos} out of bounds for object array[{srcLength}]`, 3)
	elseif destPos < 0 then
		error(`arraycopy: destination index {destPos} out of bounds for object array[{destLength}]`, 3)
	elseif length < 0 then
		error(`arraycopy: length {length} is negative`, 3)
	elseif srcPos + length > srcLength then
		error(`arraycopy: last source index {srcPos + length} out of bounds for object array[{srcLength}]`, 3)
	elseif destPos + length > destLength then
		error(`arraycopy: last destination index {destPos + length} out of bounds for object array[{destLength}]`, 3)
	end
	table.move(src, srcPos + 1, srcPos + length, destPos + 1, dest)
end

-- (int)(n * 1.75f), the length a full map grows to before Math.max(8, ...).
local function grown(n: number): number
	return Num.toInt(Num.f32(n * 1.75))
end

-- Java's new ArrayMap() and its constructors without Class arguments; new(map) copies map.
function ArrayMap.new(a: any?, b: number?): ArrayMap
	local ordered, capacity = true, 16
	local copy: ArrayMap? = nil
	if type(a) == "boolean" then
		ordered, capacity = a, b :: number
	elseif type(a) == "number" then
		capacity = a
	elseif a ~= nil then
		local other = a :: ArrayMap
		copy = other
		ordered, capacity = other.ordered, other.size
	end
	if capacity < 0 then
		error(`NegativeArraySizeException: {capacity}`, 2)
	end
	local self = setmetatable(
		{
			keysField = {},
			valuesField = {},
			capacity = capacity,
			size = 0,
			ordered = ordered,
		} :: Fields,
		ArrayMap
	)
	if copy ~= nil then
		self.size = copy.size
		table.move(copy.keysField, 1, copy.size, 1, self.keysField)
		table.move(copy.valuesField, 1, copy.size, 1, self.valuesField)
	end
	return self
end

-- Java's x instanceof ArrayMap: x's class is ArrayMap or one that extends it.
function ArrayMap.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while type(class) == "table" do
		if rawequal(class, ArrayMap) then
			return true
		end
		class = getmetatable(class)
	end
	return false
end

-- Java's protected resize: new arrays of newSize, with the first min(size, newSize) entries.
function ArrayMap.resize(self: ArrayMap, newSize: number)
	if newSize < 0 then
		error(`NegativeArraySizeException: {newSize}`, 2)
	end
	local n = math.min(self.size, newSize)
	self.keysField = table.move(self.keysField, 1, n, 1, {})
	self.valuesField = table.move(self.valuesField, 1, n, 1, {})
	self.capacity = newSize
end

-- put(key, value): sets the key's value, adding the key at the end if it is new. put(key, value, index): moves or
-- adds the key to index, shifting the entries from there on. Returns the key's index.
function ArrayMap.put(self: ArrayMap, key: any, value: any, index: number?): number
	if index == nil then
		local at = self:indexOfKey(key)
		if at == -1 then
			if self.size == self.capacity then
				self:resize(math.max(8, grown(self.size)))
			end
			at = self.size
			self.size += 1
			checkIndex(at, self.capacity) -- after a removeIndex(-1) has left size at -1
		end
		self.keysField[at + 1] = key
		self.valuesField[at + 1] = value
		return at
	end
	local existingIndex = self:indexOfKey(key)
	if existingIndex ~= -1 then
		self:removeIndex(existingIndex)
	elseif self.size == self.capacity then
		self:resize(math.max(8, grown(self.size)))
	end
	local size, capacity = self.size, self.capacity
	arraycopy(self.keysField, capacity, index, self.keysField, capacity, index + 1, size - index)
	arraycopy(self.valuesField, capacity, index, self.valuesField, capacity, index + 1, size - index)
	self.keysField[index + 1] = key
	self.valuesField[index + 1] = value
	self.size += 1
	return index
end

-- Adds length of map's entries from offset (all of them, by default) to the end, as Java's does: without checking
-- which keys this map already has.
function ArrayMap.putAll(self: ArrayMap, map: ArrayMap, offset: number?, length: number?)
	local from = offset or 0
	local count = if length == nil then map.size else length
	if from + count > map.size then
		error(`offset + length must be <= size: {from} + {count} <= {map.size}`, 2)
	end
	-- Java's subtracts the offset here, so a large offset can leave too little room and the copy throws.
	local sizeNeeded = self.size + count - from
	if sizeNeeded >= self.capacity then
		self:resize(math.max(8, grown(sizeNeeded)))
	end
	arraycopy(map.keysField, map.capacity, from, self.keysField, self.capacity, self.size, count)
	arraycopy(map.valuesField, map.capacity, from, self.valuesField, self.capacity, self.size, count)
	self.size += count
end

-- The value for key, comparing with each key from the last, or nil.
function ArrayMap.get(self: ArrayMap, key: any): any
	local keys = self.keysField
	for i = self.size, 1, -1 do
		if if key == nil then rawequal(keys[i], nil) else equals(key, keys[i]) then
			return self.valuesField[i]
		end
	end
	return nil
end

-- The key for value, comparing with each value from the last, or nil.
function ArrayMap.getKey(self: ArrayMap, value: any, identity: boolean?): any
	local values = self.valuesField
	for i = self.size, 1, -1 do
		if if identity or value == nil then rawequal(values[i], value) else equals(value, values[i]) then
			return self.keysField[i]
		end
	end
	return nil
end

function ArrayMap.getKeyAt(self: ArrayMap, index: number): any
	if index >= self.size then
		outOfBounds(index)
	end
	checkIndex(index, self.capacity)
	return self.keysField[index + 1]
end

function ArrayMap.getValueAt(self: ArrayMap, index: number): any
	if index >= self.size then
		outOfBounds(index)
	end
	checkIndex(index, self.capacity)
	return self.valuesField[index + 1]
end

function ArrayMap.firstKey(self: ArrayMap): any
	if self.size == 0 then
		error("Map is empty.", 2)
	end
	return self.keysField[1]
end

function ArrayMap.firstValue(self: ArrayMap): any
	if self.size == 0 then
		error("Map is empty.", 2)
	end
	return self.valuesField[1]
end

function ArrayMap.setKey(self: ArrayMap, index: number, key: any)
	if index >= self.size then
		outOfBounds(index)
	end
	checkIndex(index, self.capacity)
	self.keysField[index + 1] = key
end

function ArrayMap.setValue(self: ArrayMap, index: number, value: any)
	if index >= self.size then
		outOfBounds(index)
	end
	checkIndex(index, self.capacity)
	self.valuesField[index + 1] = value
end

-- Adds an entry at index. Ordered, the entries from index on shift up; unordered, the one at index moves to the end.
function ArrayMap.insert(self: ArrayMap, index: number, key: any, value: any)
	if index > self.size then
		outOfBounds(index)
	end
	if self.size == self.capacity then
		self:resize(math.max(8, grown(self.size)))
	end
	local size, capacity = self.size, self.capacity
	local keys, values = self.keysField, self.valuesField
	if self.ordered then
		arraycopy(keys, capacity, index, keys, capacity, index + 1, size - index)
		arraycopy(values, capacity, index, values, capacity, index + 1, size - index)
	else
		checkIndex(index, capacity)
		keys[size + 1] = keys[index + 1]
		values[size + 1] = values[index + 1]
	end
	self.size += 1
	keys[index + 1] = key
	values[index + 1] = value
end

function ArrayMap.containsKey(self: ArrayMap, key: any): boolean
	local keys = self.keysField
	for i = self.size, 1, -1 do
		if if key == nil then rawequal(keys[i], nil) else equals(key, keys[i]) then
			return true
		end
	end
	return false
end

function ArrayMap.containsValue(self: ArrayMap, value: any, identity: boolean?): boolean
	local values = self.valuesField
	for i = self.size, 1, -1 do
		if if identity or value == nil then rawequal(values[i], value) else equals(value, values[i]) then
			return true
		end
	end
	return false
end

function ArrayMap.indexOfKey(self: ArrayMap, key: any): number
	local keys = self.keysField
	for i = 1, self.size do
		if if key == nil then rawequal(keys[i], nil) else equals(key, keys[i]) then
			return i - 1
		end
	end
	return -1
end

function ArrayMap.indexOfValue(self: ArrayMap, value: any, identity: boolean?): number
	local values = self.valuesField
	for i = 1, self.size do
		if if identity or value == nil then rawequal(values[i], value) else equals(value, values[i]) then
			return i - 1
		end
	end
	return -1
end

-- Removes key and returns its value, or nil if the map has no such key.
function ArrayMap.removeKey(self: ArrayMap, key: any): any
	local index = self:indexOfKey(key)
	if index == -1 then
		return nil
	end
	local value = self.valuesField[index + 1]
	self:removeIndex(index)
	return value
end

-- Removes the first entry with value, and returns whether there was one.
function ArrayMap.removeValue(self: ArrayMap, value: any, identity: boolean?): boolean
	local index = self:indexOfValue(value, identity)
	if index == -1 then
		return false
	end
	self:removeIndex(index)
	return true
end

function ArrayMap.removeIndex(self: ArrayMap, index: number)
	if index >= self.size then
		outOfBounds(index)
	end
	local keys, values = self.keysField, self.valuesField
	self.size -= 1
	local size, capacity = self.size, self.capacity
	if self.ordered then
		arraycopy(keys, capacity, index + 1, keys, capacity, index, size - index)
		arraycopy(values, capacity, index + 1, values, capacity, index, size - index)
	else
		checkIndex(index, capacity)
		keys[index + 1] = keys[size + 1]
		values[index + 1] = values[size + 1]
	end
	keys[size + 1] = nil
	values[size + 1] = nil
end

function ArrayMap.isEmpty(self: ArrayMap): boolean
	return self.size == 0
end

-- The last key.
function ArrayMap.peekKey(self: ArrayMap): any
	checkIndex(self.size - 1, self.capacity)
	return self.keysField[self.size]
end

-- The last value.
function ArrayMap.peekValue(self: ArrayMap): any
	checkIndex(self.size - 1, self.capacity)
	return self.valuesField[self.size]
end

-- clear(): removes every entry. clear(maximumCapacity): also shrinks the arrays to maximumCapacity if they are
-- longer.
function ArrayMap.clear(self: ArrayMap, maximumCapacity: number?)
	if maximumCapacity ~= nil and self.capacity > maximumCapacity then
		self.size = 0
		self:resize(maximumCapacity)
		return
	end
	local keys, values = self.keysField, self.valuesField
	for i = 1, self.size do
		keys[i] = nil
		values[i] = nil
	end
	self.size = 0
end

-- Shrinks the arrays to the size.
function ArrayMap.shrink(self: ArrayMap)
	if self.capacity == self.size then
		return
	end
	self:resize(self.size)
end

-- Grows the arrays, if needed, to take additionalCapacity more entries.
function ArrayMap.ensureCapacity(self: ArrayMap, additionalCapacity: number)
	if additionalCapacity < 0 then
		error(`additionalCapacity must be >= 0: {additionalCapacity}`, 2)
	end
	local sizeNeeded = self.size + additionalCapacity
	if sizeNeeded >= self.capacity then
		self:resize(math.max(8, sizeNeeded))
	end
end

function ArrayMap.reverse(self: ArrayMap)
	local keys, values = self.keysField, self.valuesField
	local lastIndex = self.size - 1
	for i = 0, Num.idiv(self.size, 2) - 1 do
		local ii = lastIndex - i
		keys[i + 1], keys[ii + 1] = keys[ii + 1], keys[i + 1]
		values[i + 1], values[ii + 1] = values[ii + 1], values[i + 1]
	end
end

-- Shuffles the entries with Mathf's generator.
function ArrayMap.shuffle(self: ArrayMap)
	local keys, values = self.keysField, self.valuesField
	for i = self.size - 1, 0, -1 do
		local ii = Mathf.randomInt(i)
		keys[i + 1], keys[ii + 1] = keys[ii + 1], keys[i + 1]
		values[i + 1], values[ii + 1] = values[ii + 1], values[i + 1]
	end
end

-- Reduces the size to newSize. If it is already no larger, nothing is done.
function ArrayMap.truncate(self: ArrayMap, newSize: number)
	if self.size <= newSize then
		return
	end
	checkIndex(newSize, self.capacity)
	for i = newSize + 1, self.size do
		self.keysField[i] = nil
		self.valuesField[i] = nil
	end
	self.size = newSize
end

function ArrayMap.hashCode(self: ArrayMap): number
	local keys, values = self.keysField, self.valuesField
	local h = 0
	for i = 1, self.size do
		local key, value = keys[i], values[i]
		if key ~= nil then
			h = Num.int32(h + Num.imul(Obj.hashCode(key), 31))
		end
		if value ~= nil then
			h = Num.int32(h + Obj.hashCode(value))
		end
	end
	return h
end

-- Equal if obj is an ArrayMap with as many entries, each of this map's keys mapped there to an equal value, in any
-- order.
function ArrayMap.equals(self: ArrayMap, obj: any): boolean
	if rawequal(obj, self) then
		return true
	end
	if not ArrayMap.instanceOf(obj) then
		return false
	end
	local other = obj :: ArrayMap
	if other.size ~= self.size then
		return false
	end
	local keys, values = self.keysField, self.valuesField
	for i = 1, self.size do
		local key, value = keys[i], values[i]
		if value == nil then
			if not other:containsKey(key) or other:get(key) ~= nil then
				return false
			end
		elseif not equals(value, other:get(key)) then
			return false
		end
	end
	return true
end

function ArrayMap.toString(self: ArrayMap): string
	if self.size == 0 then
		return "{}"
	end
	-- Like Java's, it writes the first entry before it loops, so a size of -1 shows it.
	local keys, values = self.keysField, self.valuesField
	checkIndex(0, self.capacity)
	local parts = { `{Obj.toString(keys[1])}={Obj.toString(values[1])}` }
	for i = 2, self.size do
		parts[i] = `{Obj.toString(keys[i])}={Obj.toString(values[i])}`
	end
	return `\{{table.concat(parts, ", ")}}`
end

ArrayMap.__tostring = function(self: ArrayMap): string
	return self:toString()
end

-- Java's Entries, Values and Keys: an index into the map, and whether this one is the iterator handed out last.
local MapIterator = {}
MapIterator.__index = MapIterator

local Entries = setmetatable({}, MapIterator)
Entries.__index = Entries
ArrayMap.Entries = Entries

local Values = setmetatable({}, MapIterator)
Values.__index = Values
ArrayMap.Values = Values

local Keys = setmetatable({}, MapIterator)
Keys.__index = Keys
ArrayMap.Keys = Keys

-- One of a pair of iterators, reset, the other marked invalid: Java's entries(), values() and keys().
local function handOut(self: any, class: any, first: string, second: string): any
	if self[first] == nil then
		self[first] = class.new(self)
		self[second] = class.new(self)
	end
	local one, two = self[first], self[second]
	if not one.valid then
		one.index = 0
		one.valid = true
		two.valid = false
		return one
	end
	two.index = 0
	two.valid = true
	one.valid = false
	return two
end

-- Java's iterator(): entries().
function ArrayMap.iterator(self: ArrayMap): any
	return self:entries()
end

-- An iterator over the entries. It returns one Entry, changed as it goes.
function ArrayMap.entries(self: ArrayMap): any
	return handOut(self, Entries, "entries1", "entries2")
end

-- An iterator over the values.
function ArrayMap.values(self: ArrayMap): any
	return handOut(self, Values, "valuesIter1", "valuesIter2")
end

-- An iterator over the keys.
function ArrayMap.keys(self: ArrayMap): any
	return handOut(self, Keys, "keysIter1", "keysIter2")
end

function MapIterator.hasNext(self: any): boolean
	if not self.valid then
		error("#iterator() cannot be used nested.", 2)
	end
	return self.index < self.map.size
end

function MapIterator.iterator(self: any): any
	return self
end

-- Java's next, up to the read: the index it returns from, which it then moves past.
local function advance(self: any): number
	local index = self.index
	if index >= self.map.size then
		error(`NoSuchElementException: {index}`, 3)
	end
	if not self.valid then
		error("#iterator() cannot be used nested.", 3)
	end
	self.index = index + 1
	return index + 1
end

-- Removes the entry next last returned.
function MapIterator.remove(self: any)
	self.index -= 1
	self.map:removeIndex(self.index)
end

function MapIterator.reset(self: any)
	self.index = 0
end

-- for _, item in iterator: what is left of it. The first value is the item's index.
MapIterator.__iter = function(self: any): () -> (number?, any)
	return function()
		if not self:hasNext() then
			return nil, nil
		end
		local item = self:next()
		return self.index - 1, item
	end
end

local function newIterator(class: any, map: ArrayMap): any
	return setmetatable({ map = map, index = 0, valid = true }, class)
end

function Entries.new(map: ArrayMap): any
	local self = newIterator(Entries, map)
	self.entry = Entry.new()
	return self
end

function Entries.next(self: any): ObjectMap.Entry
	local slot = advance(self)
	local entry = self.entry
	entry.key = self.map.keysField[slot]
	entry.value = self.map.valuesField[slot]
	return entry
end

Entries.__iter = MapIterator.__iter

function Values.new(map: ArrayMap): any
	return newIterator(Values, map)
end

function Values.next(self: any): any
	return self.map.valuesField[advance(self)]
end

-- The values not yet returned, without moving past them: added to array, or in a new ordered Seq.
function Values.toArray(self: any, array: any?): any
	local map = self.map
	if array ~= nil then
		array:addAll(map.valuesField, self.index, map.size - self.index)
		return array
	end
	return getSeq().new(true, map.valuesField, self.index, map.size - self.index)
end

Values.__iter = MapIterator.__iter

function Keys.new(map: ArrayMap): any
	return newIterator(Keys, map)
end

function Keys.next(self: any): any
	return self.map.keysField[advance(self)]
end

-- The keys not yet returned, without moving past them: added to array, or in a new ordered Seq.
function Keys.toArray(self: any, array: any?): any
	local map = self.map
	if array ~= nil then
		array:addAll(map.keysField, self.index, map.size - self.index)
		return array
	end
	return getSeq().new(true, map.keysField, self.index, map.size - self.index)
end

Keys.__iter = MapIterator.__iter

-- for _, entry in map: Java's for-each, through entries(). The first value is the entry's index.
ArrayMap.__iter = function(self: ArrayMap)
	return MapIterator.__iter(self:entries())
end

return ArrayMap
