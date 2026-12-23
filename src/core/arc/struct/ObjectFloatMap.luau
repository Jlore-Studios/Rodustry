--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/struct/ObjectFloatMap.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: translated to Luau; values are rounded to floats.

-- An unordered map where the keys are objects and the values are unboxed floats. Null keys are not allowed. No
-- allocation is done except when growing the table size.
--
-- This class performs fast contains and remove (typically O(1), worst case O(n) but that is rare in practice). Add
-- may be slightly slower, depending on hash collisions. Hashcodes are rehashed to reduce collisions and the need to
-- resize. Load factors greater than 0.91 greatly increase the chances to resize to the next higher POT size.
--
-- Unordered sets and maps are not designed to provide especially fast iteration.
--
-- This implementation uses linear probing with the backward shift algorithm for removal. Hashcodes are rehashed
-- using Fibonacci hashing, instead of the more common power-of-two mask, to better distribute poor hashCodes (see
-- Malte Skarupke's blog post). Linear probing continues to work even when all hashCodes collide, just more slowly.
-- @author Nathan Sweet
-- @author Tommy Ettinger
--
-- The translation:
-- - keyTable is a Luau array of mask + 1 slots, nil where Java's holds null, and valueTable one of as many floats, 0
--   until written: Java's keyTable[i] is keyTable[i + 1]. A removed key's value stays in its slot, as Java's does.
--   Java's float[] holds 32-bit floats, so every value is rounded with Num.f32 as it is stored, as is every float a
--   method takes (Java's float parameter), and increment rounds its sum.
--   Keys hash and compare as Java's hashCode and equals would (src/core/java/Obj.luau), and are placed as ObjectSet
--   places them, so a map's keys sit, and iterate, in the order Java's would.
-- - ObjectFloatMap.new(): capacity 51 and load factor 0.8. new(initialCapacity, loadFactor?), and new(map), a copy.
-- - Overloads that differ in arity are one method with optional arguments: put and putMissing (returning the old
--   value, or defaultValue), containsValue and findKey (with an optional epsilon), toString(separator?). get, remove
--   and increment take a defaultValue, as Java's do. putAll takes another ObjectFloatMap or a Luau array of keys and
--   values (Java's varargs putAll(k1, v1, k2, v2) is putAll({k1, v1, k2, v2}), which returns the map).
-- - entries(), values() and keys() are Java's: each map keeps two of each and hands them out in turn, so a loop nested
--   in another of the same kind over the same map errors "#iterator() cannot be used nested.", as Java's does, and
--   Entries returns one Entry, changed as it goes. Their public field hasNext is hasNextField, since a Luau table can't
--   have a field and a method of one name. for _, entry in map iterates as Java's for-each does; so do
--   for _, key in map:keys() and for _, value in map:values().
local FloatSeq = require("./FloatSeq")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectSet = require("./ObjectSet")

local f32 = Num.f32
local fibonacci, tableSize = ObjectSet.fibonacci, ObjectSet.tableSize

-- Keys make Seqs, and Seq requires the maps it makes, so ObjectFloatMap requires Seq when it first needs it.
local Seq: any
local function getSeq(): any
	Seq = Seq or (require :: any)("./Seq")
	return Seq
end

local LOAD_FACTOR = f32(0.8)

local scratch = buffer.create(4)

-- Float.floatToRawIntBits: a float's bits as a signed int, a NaN's payload included.
local function floatToRawIntBits(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readi32(scratch, 0)
end

local ObjectFloatMap = {}
ObjectFloatMap.__index = ObjectFloatMap

type Fields = {
	size: number,
	keyTable: { any },
	valueTable: { number },
	loadFactor: number,
	threshold: number,
	shift: number,
	mask: number,
	entries1: any,
	entries2: any,
	values1: any,
	values2: any,
	keys1: any,
	keys2: any,
}

export type ObjectFloatMap = typeof(setmetatable({} :: Fields, ObjectFloatMap))

-- Java's ObjectFloatMap.Entry: a key and its value.
local Entry = {}
Entry.__index = Entry
ObjectFloatMap.Entry = Entry

export type Entry = typeof(setmetatable({} :: { key: any, value: number }, Entry))

function Entry.new(): Entry
	return setmetatable({ key = nil :: any, value = 0 }, Entry)
end

function Entry.toString(self: Entry): string
	return `{Obj.toString(self.key)}={Num.floatToString(self.value)}`
end

Entry.__tostring = Entry.toString

-- Java's private MapIterator, the parent of Entries, Values and Keys.
local MapIterator = {}
MapIterator.__index = MapIterator
ObjectFloatMap.MapIterator = MapIterator

type IteratorFields = {
	hasNextField: boolean,
	map: ObjectFloatMap,
	nextIndex: number,
	currentIndex: number,
	valid: boolean,
	entry: Entry?,
}

type MapIterator = typeof(setmetatable({} :: IteratorFields, MapIterator))

local Entries = setmetatable({}, MapIterator)
Entries.__index = Entries
ObjectFloatMap.Entries = Entries

local Values = setmetatable({}, MapIterator)
Values.__index = Values
ObjectFloatMap.Values = Values

local Keys = setmetatable({}, MapIterator)
Keys.__index = Keys
ObjectFloatMap.Keys = Keys

-- Java's x instanceof ObjectFloatMap: x's class is ObjectFloatMap or a class that extends it.
function ObjectFloatMap.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while class ~= nil do
		if rawequal(class, ObjectFloatMap) then
			return true
		end
		class = if type(class) == "table" then getmetatable(class) else nil
	end
	return false
end

-- Long.numberOfLeadingZeros of a positive int mask.
local function leadingZeros(mask: number): number
	return 32 + bit32.countlz(mask)
end

-- ObjectFloatMap.new(): capacity 51, load factor 0.8. new(initialCapacity, loadFactor?): a map that holds
-- initialCapacity entries before it grows. new(map): a copy, its tables the same size.
function ObjectFloatMap.new(a: any?, loadFactor: number?): ObjectFloatMap
	if ObjectFloatMap.instanceOf(a) then
		local map = a :: ObjectFloatMap
		local self = ObjectFloatMap.new(Num.toInt(math.floor(f32((map.mask + 1) * map.loadFactor))), map.loadFactor)
		if map.mask > self.mask then
			error(`arraycopy: last destination index {map.mask + 1} out of bounds for length {self.mask + 1}`, 2)
		end
		table.move(map.keyTable, 1, map.mask + 1, 1, self.keyTable)
		table.move(map.valueTable, 1, map.mask + 1, 1, self.valueTable)
		self.size = map.size
		return self
	end
	local initialCapacity = (a :: number?) or 51
	local load = if loadFactor == nil then LOAD_FACTOR else f32(loadFactor)
	if load <= 0 or load >= 1 then
		error(`loadFactor must be > 0 and < 1: {Num.floatToString(load)}`, 2)
	end
	local size = tableSize(initialCapacity, load)
	local mask = size - 1
	local self = {
		size = 0,
		keyTable = table.create(size),
		valueTable = table.create(size, 0),
		loadFactor = load,
		threshold = Num.toInt(f32(size * load)),
		shift = leadingZeros(mask),
		mask = mask,
	}
	return setmetatable(self :: any, ObjectFloatMap)
end

-- Where key's search starts, from 0: its hash, spread by Fibonacci hashing over the table.
function ObjectFloatMap.place(self: ObjectFloatMap, item: any): number
	return fibonacci(Obj.hashCode(item), self.shift)
end

-- The key's index (from 0) if it is in the table, or -(index + 1) of the empty slot its search ended at.
function ObjectFloatMap.locateKey(self: ObjectFloatMap, key: any): number
	if key == nil then
		error("key cannot be null.", 3)
	end
	local keyTable, mask = self.keyTable, self.mask
	local i = self:place(key)
	while true do
		local other = keyTable[i + 1]
		if other == nil then
			return -(i + 1) -- Empty space is available.
		end
		if Obj.equals(other, key) then
			return i -- Same key was found.
		end
		i = bit32.band(i + 1, mask)
	end
end

-- Puts value for key. Returns the key's old value, or defaultValue if it had none. Java's put(key, value) returns
-- nothing; this returns the old value or nil.
function ObjectFloatMap.put(self: ObjectFloatMap, key: any, value: number, defaultValue: number?): number?
	value = f32(value)
	local i = self:locateKey(key)
	if i >= 0 then -- Existing key was found.
		local oldValue = self.valueTable[i + 1]
		self.valueTable[i + 1] = value
		return oldValue
	end
	i = -(i + 1) -- Empty space was found.
	self.keyTable[i + 1] = key
	self.valueTable[i + 1] = value
	self.size += 1
	if self.size >= self.threshold then
		self:resize((self.mask + 1) * 2)
	end
	return if defaultValue == nil then nil else f32(defaultValue)
end

-- Puts value if key has none. Returns key's value if it had one, else defaultValue (nil if none is given).
function ObjectFloatMap.putMissing(self: ObjectFloatMap, key: any, value: number, defaultValue: number?): number?
	value = f32(value)
	local i = self:locateKey(key)
	if i >= 0 then
		return self.valueTable[i + 1] -- Existing key was found.
	end
	i = -(i + 1) -- Empty space was found.
	self.keyTable[i + 1] = key
	self.valueTable[i + 1] = value
	self.size += 1
	if self.size >= self.threshold then
		self:resize((self.mask + 1) * 2)
	end
	return if defaultValue == nil then nil else f32(defaultValue)
end

-- putAll(map): another ObjectFloatMap's entries. putAll(array): a Luau array of keys and values, k1, v1, k2, v2;
-- returns this map.
function ObjectFloatMap.putAll(self: ObjectFloatMap, a: any): ObjectFloatMap?
	if ObjectFloatMap.instanceOf(a) then
		local map = a :: ObjectFloatMap
		self:ensureCapacity(map.size)
		local keyTable, valueTable = map.keyTable, map.valueTable
		for i = 1, map.mask + 1 do
			local key = keyTable[i]
			if key ~= nil then
				self:put(key, valueTable[i])
			end
		end
		return nil
	end
	local values = a :: { any }
	for i = 0, #values // 2 - 1 do
		self:put(values[i * 2 + 1], values[i * 2 + 2])
	end
	return self
end

function ObjectFloatMap.copy(self: ObjectFloatMap): ObjectFloatMap
	return ObjectFloatMap.new(self)
end

-- Clears this map, then puts all of value's entries.
function ObjectFloatMap.set(self: ObjectFloatMap, value: ObjectFloatMap)
	self:clear()
	self:putAll(value)
end

-- Calls cons with each entry: one Entry, changed as it goes.
function ObjectFloatMap.each(self: ObjectFloatMap, cons: (Entry) -> ())
	for _, e in self:entries() do
		cons(e)
	end
end

-- Java's private putResize: puts an entry whose key is known to be absent, during a resize.
local function putResize(self: ObjectFloatMap, key: any, value: number)
	local keyTable, mask = self.keyTable, self.mask
	local i = self:place(key)
	while true do
		if keyTable[i + 1] == nil then
			keyTable[i + 1] = key
			self.valueTable[i + 1] = value
			return
		end
		i = bit32.band(i + 1, mask)
	end
end

-- key's value, or defaultValue if the map has no such key, or key is nil.
function ObjectFloatMap.get(self: ObjectFloatMap, key: any, defaultValue: number): number
	local default = f32(defaultValue)
	if key == nil then
		return default
	end
	local i = self:locateKey(key)
	return if i < 0 then default else self.valueTable[i + 1]
end

-- Adds increment to key's value, or to defaultValue if it has none. Returns the old value, or defaultValue.
function ObjectFloatMap.increment(self: ObjectFloatMap, key: any, defaultValue: number, increment: number): number
	defaultValue, increment = f32(defaultValue), f32(increment)
	local i = self:locateKey(key)
	if i >= 0 then -- Existing key was found.
		local oldValue = self.valueTable[i + 1]
		self.valueTable[i + 1] = f32(oldValue + increment)
		return oldValue
	end
	i = -(i + 1) -- Empty space was found.
	self.keyTable[i + 1] = key
	self.valueTable[i + 1] = f32(defaultValue + increment)
	self.size += 1
	if self.size >= self.threshold then
		self:resize((self.mask + 1) * 2)
	end
	return defaultValue
end

-- Java's backward shift: empties slot i, moving later entries of the same run back over it so every key stays
-- reachable from where its search starts. The value stays in the slot left empty. Returns that slot.
local function shiftBack(self: ObjectFloatMap, i: number): number
	local keyTable, valueTable, mask = self.keyTable, self.valueTable, self.mask
	local nextSlot = bit32.band(i + 1, mask)
	local key = keyTable[nextSlot + 1]
	while key ~= nil do
		local placement = self:place(key)
		if bit32.band(nextSlot - placement, mask) > bit32.band(i - placement, mask) then
			keyTable[i + 1] = key
			valueTable[i + 1] = valueTable[nextSlot + 1]
			i = nextSlot
		end
		nextSlot = bit32.band(nextSlot + 1, mask)
		key = keyTable[nextSlot + 1]
	end
	keyTable[i + 1] = nil
	return i
end

-- Removes key. Returns its value, or defaultValue if the map had no such key.
function ObjectFloatMap.remove(self: ObjectFloatMap, key: any, defaultValue: number): number
	local i = self:locateKey(key)
	if i < 0 then
		return f32(defaultValue)
	end
	local oldValue = self.valueTable[i + 1]
	shiftBack(self, i)
	self.size -= 1
	return oldValue
end

function ObjectFloatMap.notEmpty(self: ObjectFloatMap): boolean
	return self.size > 0
end

function ObjectFloatMap.isEmpty(self: ObjectFloatMap): boolean
	return self.size == 0
end

-- Reduces the size of the backing arrays to be the specified capacity / loadFactor, or less. If the capacity is
-- already less, nothing is done. If the map contains more items than the specified capacity, the next highest power
-- of two capacity is used instead.
function ObjectFloatMap.shrink(self: ObjectFloatMap, maximumCapacity: number)
	if maximumCapacity < 0 then
		error(`maximumCapacity must be >= 0: {maximumCapacity}`, 2)
	end
	if self.size > maximumCapacity then
		maximumCapacity = self.size
	end
	local size = tableSize(maximumCapacity, self.loadFactor)
	if self.mask + 1 > size then
		self:resize(size)
	end
end

-- clear(): removes every key; the values stay in their slots, as Java's do. clear(maximumCapacity): also shrinks the
-- tables to hold maximumCapacity entries, if they are larger.
function ObjectFloatMap.clear(self: ObjectFloatMap, maximumCapacity: number?)
	if maximumCapacity ~= nil then
		local size = tableSize(maximumCapacity, self.loadFactor)
		if self.mask + 1 <= size then
			self:clear()
			return
		end
		self.size = 0
		self:resize(size)
		return
	end
	if self.size == 0 then
		return
	end
	self.size = 0
	table.clear(self.keyTable)
end

-- containsValue(value): whether some key has value. containsValue(value, epsilon): whether some key's value is
-- within epsilon of it. Searches every slot, so it is slow.
function ObjectFloatMap.containsValue(self: ObjectFloatMap, value: number, epsilon: number?): boolean
	local keyTable, valueTable = self.keyTable, self.valueTable
	value = f32(value)
	if epsilon == nil then
		for i = self.mask + 1, 1, -1 do
			if keyTable[i] ~= nil and valueTable[i] == value then
				return true
			end
		end
	else
		local within = f32(epsilon)
		for i = self.mask + 1, 1, -1 do
			if keyTable[i] ~= nil and math.abs(f32(valueTable[i] - value)) <= within then
				return true
			end
		end
	end
	return false
end

function ObjectFloatMap.containsKey(self: ObjectFloatMap, key: any): boolean
	return self:locateKey(key) >= 0
end

-- findKey(value): the key for the specified value, or nil if it is not in the map. findKey(value, epsilon): the key
-- of a value within epsilon of it. Searches every slot from the last, so it is slow.
function ObjectFloatMap.findKey(self: ObjectFloatMap, value: number, epsilon: number?): any
	local keyTable, valueTable = self.keyTable, self.valueTable
	value = f32(value)
	if epsilon == nil then
		for i = self.mask + 1, 1, -1 do
			local key = keyTable[i]
			if key ~= nil and valueTable[i] == value then
				return key
			end
		end
	else
		local within = f32(epsilon)
		for i = self.mask + 1, 1, -1 do
			local key = keyTable[i]
			if key ~= nil and math.abs(f32(valueTable[i] - value)) <= within then
				return key
			end
		end
	end
	return nil
end

-- Increases the size of the backing arrays to accommodate the specified number of additional items / loadFactor.
-- Useful before adding many items to avoid multiple backing array resizes.
function ObjectFloatMap.ensureCapacity(self: ObjectFloatMap, additionalCapacity: number)
	local size = tableSize(self.size + additionalCapacity, self.loadFactor)
	if self.mask + 1 < size then
		self:resize(size)
	end
end

-- New tables of newSize slots, the entries placed again in the old tables' order.
function ObjectFloatMap.resize(self: ObjectFloatMap, newSize: number)
	local oldCapacity = self.mask + 1
	self.threshold = Num.toInt(f32(newSize * self.loadFactor))
	self.mask = newSize - 1
	self.shift = leadingZeros(self.mask)
	local oldKeyTable, oldValueTable = self.keyTable, self.valueTable
	self.keyTable = table.create(newSize)
	self.valueTable = table.create(newSize, 0)
	if self.size > 0 then
		for i = 1, oldCapacity do
			local key = oldKeyTable[i]
			if key ~= nil then
				putResize(self, key, oldValueTable[i])
			end
		end
	end
end

-- Java's hashCode: the size plus every key's hash and its value's raw bits.
function ObjectFloatMap.hashCode(self: ObjectFloatMap): number
	local h = self.size
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = 1, self.mask + 1 do
		local key = keyTable[i]
		if key ~= nil then
			h = Num.int32(h + Obj.hashCode(key) + floatToRawIntBits(valueTable[i]))
		end
	end
	return h
end

-- Java's equals: another ObjectFloatMap of the same size that maps each of these keys to the same value.
function ObjectFloatMap.equals(self: ObjectFloatMap, obj: any): boolean
	if rawequal(obj, self) then
		return true
	end
	if not ObjectFloatMap.instanceOf(obj) then
		return false
	end
	local other = obj :: ObjectFloatMap
	if other.size ~= self.size then
		return false
	end
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = 1, self.mask + 1 do
		local key = keyTable[i]
		if key ~= nil then
			local otherValue = other:get(key, 0)
			if otherValue == 0 and not other:containsKey(key) then
				return false
			end
			if otherValue ~= valueTable[i] then
				return false
			end
		end
	end
	return true
end

-- toString(): "{k=1.0, k=2.5}". toString(separator): the entries joined by separator, without braces. Each from the last
-- slot down, as Java's.
function ObjectFloatMap.toString(self: ObjectFloatMap, separator: string?): string
	local braces = separator == nil
	if self.size == 0 then
		return if braces then "{}" else ""
	end
	local parts = {}
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = self.mask + 1, 1, -1 do
		local key = keyTable[i]
		if key ~= nil then
			table.insert(parts, `{Obj.toString(key)}={Num.floatToString(valueTable[i])}`)
		end
	end
	local text = table.concat(parts, separator or ", ")
	return if braces then "{" .. text .. "}" else text
end

ObjectFloatMap.__tostring = function(self: ObjectFloatMap): string
	return self:toString()
end

function ObjectFloatMap.iterator(self: ObjectFloatMap): any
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

-- An iterator over the entries. It returns one Entry, changed as it goes.
function ObjectFloatMap.entries(self: ObjectFloatMap): any
	return handOut(self, Entries, "entries1", "entries2")
end

-- An iterator over the values.
function ObjectFloatMap.values(self: ObjectFloatMap): any
	return handOut(self, Values, "values1", "values2")
end

-- An iterator over the keys.
function ObjectFloatMap.keys(self: ObjectFloatMap): any
	return handOut(self, Keys, "keys1", "keys2")
end

function MapIterator.new(class: any, map: ObjectFloatMap): any
	local self = setmetatable({
		hasNextField = false,
		map = map,
		nextIndex = -1,
		currentIndex = -1,
		valid = true,
	}, class)
	self:reset()
	return self
end

function MapIterator.reset(self: MapIterator)
	self.currentIndex = -1
	self.nextIndex = -1
	self:findNextIndex()
end

function MapIterator.findNextIndex(self: MapIterator)
	local keyTable = self.map.keyTable
	local n = self.map.mask + 1
	self.nextIndex += 1
	while self.nextIndex < n do
		if keyTable[self.nextIndex + 1] ~= nil then
			self.hasNextField = true
			return
		end
		self.nextIndex += 1
	end
	self.hasNextField = false
end

-- Removes the entry next last returned.
function MapIterator.remove(self: MapIterator)
	local i = self.currentIndex
	if i < 0 then
		error("next must be called before remove.", 2)
	end
	i = shiftBack(self.map, i)
	self.map.size -= 1
	if i ~= self.currentIndex then
		self.nextIndex -= 1
	end
	self.currentIndex = -1
end

function MapIterator.hasNext(self: MapIterator): boolean
	if not self.valid then
		error("#iterator() cannot be used nested.", 2)
	end
	return self.hasNextField
end

function MapIterator.iterator(self: MapIterator): MapIterator
	return self
end

-- Java's next: moves on, and returns the slot (from 1) of the entry, value or key to return.
local function advance(self: MapIterator): number
	if not self.hasNextField then
		error("NoSuchElementException", 3)
	end
	if not self.valid then
		error("#iterator() cannot be used nested.", 3)
	end
	local index = self.nextIndex
	self.currentIndex = index
	self:findNextIndex()
	return index + 1
end

-- for _, item in iterator: what is left of it. The first value is the item's slot.
MapIterator.__iter = function(self: any): () -> (number?, any)
	return function()
		if not self:hasNext() then
			return nil, nil
		end
		local item = self:next()
		return self.currentIndex, item
	end
end

function Entries.new(map: ObjectFloatMap): any
	local self = MapIterator.new(Entries, map)
	self.entry = Entry.new()
	return self
end

function Entries.next(self: MapIterator): Entry
	local slot = advance(self)
	local entry = self.entry :: Entry
	entry.key = self.map.keyTable[slot]
	entry.value = self.map.valueTable[slot]
	return entry
end

Entries.__iter = MapIterator.__iter

function Values.new(map: ObjectFloatMap): any
	return MapIterator.new(Values, map)
end

function Values.next(self: MapIterator): number
	return self.map.valueTable[advance(self)]
end

-- The values not yet returned, added to array, or to a new FloatSeq.
function Values.toSeq(self: MapIterator, array: FloatSeq.FloatSeq?): FloatSeq.FloatSeq
	local out: FloatSeq.FloatSeq = if array then array else FloatSeq.new(true, self.map.size)
	while self.hasNextField do
		out:add(Values.next(self))
	end
	return out
end

Values.__iter = MapIterator.__iter

function Keys.new(map: ObjectFloatMap): any
	return MapIterator.new(Keys, map)
end

function Keys.next(self: MapIterator): any
	return self.map.keyTable[advance(self)]
end

-- The keys not yet returned, added to array, or to a new Seq.
function Keys.toSeq(self: MapIterator, array: any?): any
	local out = array or getSeq().new(true, self.map.size)
	while self.hasNextField do
		out:add(Keys.next(self))
	end
	return out
end

Keys.__iter = MapIterator.__iter

-- for _, entry in map: Java's for-each, through entries(). The first value is the entry's slot.
function ObjectFloatMap.__iter(self: ObjectFloatMap)
	return MapIterator.__iter(self:entries())
end

return ObjectFloatMap
