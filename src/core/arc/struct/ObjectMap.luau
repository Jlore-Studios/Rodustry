--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/struct/ObjectMap.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: translated to Luau.

-- An unordered map where the keys are objects and values can be null. Null keys are not allowed. No allocation is
-- done except when growing the table size.
--
-- This class performs fast contains and remove (typically O(1), worst case O(n) but that is rare in practice). Add
-- may be slightly slower, depending on hash collisions. Hashcodes are rehashed to reduce collisions and the need to
-- resize. Load factors greater than 0.91 greatly increase the chances to resize to the next higher POT size.
--
-- Unordered sets and maps are not designed to provide especially fast iteration. Iteration is faster with
-- OrderedSet and OrderedMap.
--
-- This implementation uses linear probing with the backward shift algorithm for removal. Hashcodes are rehashed
-- using Fibonacci hashing, instead of the more common power-of-two mask, to better distribute poor hashCodes (see
-- Malte Skarupke's blog post). Linear probing continues to work even when all hashCodes collide, just more slowly.
-- @author Nathan Sweet
-- @author Tommy Ettinger
--
-- The translation:
-- - keyTable and valueTable are Luau arrays of mask + 1 slots, nil where Java's hold null: Java's keyTable[i] is
--   keyTable[i + 1]. Keys hash and compare as Java's hashCode and equals would (src/core/java/Obj.luau), and are placed
--   as ObjectSet places them, so a map's keys sit, and iterate, in the order Java's would.
-- - ObjectMap.new(): capacity 51 and load factor 0.8. new(initialCapacity, loadFactor?), and new(map), a copy. The
--   static of(Object...) takes the keys and values: ObjectMap.of(k1, v1, k2, v2).
-- - get(key) and get(key, defaultValue) are one method: with a second argument, nil or not, a nil key returns it, as
--   Java's get(K, V) does, where get(T) throws. get(K, Prov) is getProv(key, supplier). putAll takes another ObjectMap
--   or a Luau array of keys and values (Java's varargs putAll(k1, v1, k2, v2) is putAll({k1, v1, k2, v2})). clear and
--   toString take Java's optional arguments.
-- - entries(), values() and keys() are Java's: each map keeps two of each and hands them out in turn, so a loop nested
--   in another of the same kind over the same map errors "#iterator() cannot be used nested.", as Java's does, and
--   Entries returns one Entry, changed as it goes. Their public field hasNext is hasNextField, since a Luau table can't
--   have a field and a method of one name. for _, entry in map iterates as Java's for-each does; so do
--   for _, key in map:keys() and for _, value in map:values().
-- - found has the slot, from 1, where get last found a key: hashing and comparing take some eight calls. A key that is in that slot
--   of keyTable is the one, so what found says of keys that moved since does no harm. A number isn't kept there, since 0 and -0
--   are two keys here.
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectSet = require("./ObjectSet")

local f32 = Num.f32
local fibonacci, tableSize = ObjectSet.fibonacci, ObjectSet.tableSize

-- Values and Keys make Seqs, and Seq's asMap makes an ObjectMap, so ObjectMap requires Seq when it first needs it.
local Seq: any
local function getSeq(): any
	Seq = Seq or (require :: any)("./Seq")
	return Seq
end

local dummy = {}
local LOAD_FACTOR = f32(0.8)

local ObjectMap = {}
ObjectMap.__index = ObjectMap

-- A value no map holds: get(key, dummy) tells a key mapped to nil from a missing one. IntMap's equals uses it too.
ObjectMap.dummy = dummy

type Fields = {
	size: number,
	keyTable: { any },
	valueTable: { any },
	found: { [any]: number },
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

export type ObjectMap = typeof(setmetatable({} :: Fields, ObjectMap))

-- Java's ObjectMap.Entry: a key and its value.
local Entry = {}
Entry.__index = Entry
ObjectMap.Entry = Entry

export type Entry = typeof(setmetatable({} :: { key: any, value: any }, Entry))

function Entry.new(): Entry
	return setmetatable({ key = nil, value = nil }, Entry)
end

function Entry.toString(self: Entry): string
	return `{Obj.toString(self.key)}={Obj.toString(self.value)}`
end

Entry.__tostring = Entry.toString

-- Java's private MapIterator, the parent of Entries, Values and Keys.
local MapIterator = {}
MapIterator.__index = MapIterator
ObjectMap.MapIterator = MapIterator

type IteratorFields = {
	hasNextField: boolean,
	map: ObjectMap,
	nextIndex: number,
	currentIndex: number,
	valid: boolean,
	entry: Entry?,
}

type MapIterator = typeof(setmetatable({} :: IteratorFields, MapIterator))

local Entries = setmetatable({}, MapIterator)
Entries.__index = Entries
ObjectMap.Entries = Entries

local Values = setmetatable({}, MapIterator)
Values.__index = Values
ObjectMap.Values = Values

local Keys = setmetatable({}, MapIterator)
Keys.__index = Keys
ObjectMap.Keys = Keys

-- Java's x instanceof ObjectMap: x's class is ObjectMap or a class that extends it.
function ObjectMap.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while class ~= nil do
		if rawequal(class, ObjectMap) then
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

-- A map of the given keys and values: ObjectMap.of(k1, v1, k2, v2).
function ObjectMap.of(...: any): ObjectMap
	local map = ObjectMap.new()
	local values = { ... }
	for i = 0, select("#", ...) // 2 - 1 do
		map:put(values[i * 2 + 1], values[i * 2 + 2])
	end
	return map
end

-- ObjectMap.new(): capacity 51, load factor 0.8. new(initialCapacity, loadFactor?): a map that holds initialCapacity
-- entries before it grows. new(map): a copy, its tables the same size.
function ObjectMap.new(a: any?, loadFactor: number?): ObjectMap
	if ObjectMap.instanceOf(a) then
		local map = a :: ObjectMap
		local self = ObjectMap.new(Num.toInt(f32((map.mask + 1) * map.loadFactor)), map.loadFactor)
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
		valueTable = table.create(size),
		found = {},
		loadFactor = load,
		threshold = Num.toInt(f32(size * load)),
		shift = leadingZeros(mask),
		mask = mask,
	}
	return setmetatable(self :: any, ObjectMap)
end

-- Where key's search starts, from 0: its hash, spread by Fibonacci hashing over the table.
function ObjectMap.place(self: ObjectMap, item: any): number
	return fibonacci(Obj.hashCode(item), self.shift)
end

-- The key's index (from 0) if it is in the table, or -(index + 1) of the empty slot its search ended at.
function ObjectMap.locateKey(self: ObjectMap, key: any): number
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

-- Returns the old value associated with the specified key, or nil.
function ObjectMap.put(self: ObjectMap, key: any, value: any): any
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
	return nil
end

-- Puts value if key has none. Returns key's value if it had one, else nil.
function ObjectMap.putMissing(self: ObjectMap, key: any, value: any): any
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
	return nil
end

-- putAll(map): another ObjectMap's entries. putAll(array): a Luau array of keys and values, k1, v1, k2, v2, whose n, if
-- set, counts its nils.
function ObjectMap.putAll(self: ObjectMap, a: any)
	if ObjectMap.instanceOf(a) then
		local map = a :: ObjectMap
		self:ensureCapacity(map.size)
		local keyTable, valueTable = map.keyTable, map.valueTable
		for i = 1, map.mask + 1 do
			local key = keyTable[i]
			if key ~= nil then
				self:put(key, valueTable[i])
			end
		end
		return
	end
	local values = a :: { any }
	for i = 0, ((values :: any).n or #values) // 2 - 1 do
		self:put(values[i * 2 + 1], values[i * 2 + 2])
	end
end

-- putAll(map), returning this map.
function ObjectMap.merge(self: ObjectMap, map: ObjectMap): ObjectMap
	self:putAll(map)
	return self
end

-- Calls cons with each key and its value.
function ObjectMap.each(self: ObjectMap, cons: (any, any) -> ())
	for _, entry in self:entries() do
		cons(entry.key, entry.value)
	end
end

function ObjectMap.copy(self: ObjectMap): ObjectMap
	return ObjectMap.new(self)
end

-- Clears this map, then puts all of value's entries.
function ObjectMap.set(self: ObjectMap, value: ObjectMap)
	self:clear()
	self:putAll(value)
end

-- Java's private putResize: puts an entry whose key is known to be absent, during a resize.
local function putResize(self: ObjectMap, key: any, value: any)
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

-- key's value, or, if the map has no such key, the error made by err.
function ObjectMap.getThrow(self: ObjectMap, key: any, err: () -> any): any
	if not self:containsKey(key) then
		error(err(), 2)
	end
	return self:get(key)
end

-- key's value, or, if it has none (or nil), supplier's value, which is put first. Java's get(K, Prov).
function ObjectMap.getProv(self: ObjectMap, key: any, supplier: () -> any): any
	local val = self:get(key)
	if val == nil then
		val = supplier()
		self:put(key, val)
	end
	return val
end

-- get(key): key's value, or nil if the map has no such key. get(key, defaultValue): defaultValue in its place, and
-- for a nil key too.
function ObjectMap.get(self: ObjectMap, key: any, ...: any): any
	local at = self.found[key]
	if at and rawequal(self.keyTable[at], key) then
		return self.valueTable[at]
	end
	if select("#", ...) > 0 then
		local defaultValue = ...
		if key == nil then
			return defaultValue
		end
		local i = self:locateKey(key)
		return if i < 0 then defaultValue else self.valueTable[i + 1]
	end
	local i = self:locateKey(key)
	if i < 0 then
		return nil
	elseif type(key) ~= "number" then
		self.found[key] = i + 1
	end
	return self.valueTable[i + 1]
end

-- Java's backward shift: empties slot i, moving later entries of the same run back over it so every key stays
-- reachable from where its search starts. Returns the slot left empty.
local function shiftBack(self: ObjectMap, i: number): number
	local keyTable, valueTable, mask = self.keyTable, self.valueTable, self.mask
	self.found[keyTable[i + 1]] = nil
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
	valueTable[i + 1] = nil
	return i
end

-- Returns the value of the key removed, or nil.
function ObjectMap.remove(self: ObjectMap, key: any): any
	local i = self:locateKey(key)
	if i < 0 then
		return nil
	end
	local oldValue = self.valueTable[i + 1]
	shiftBack(self, i)
	self.size -= 1
	return oldValue
end

function ObjectMap.notEmpty(self: ObjectMap): boolean
	return self.size > 0
end

function ObjectMap.isEmpty(self: ObjectMap): boolean
	return self.size == 0
end

-- Reduces the size of the backing arrays to be the specified capacity / loadFactor, or less. If the capacity is
-- already less, nothing is done. If the map contains more items than the specified capacity, the next highest power
-- of two capacity is used instead.
function ObjectMap.shrink(self: ObjectMap, maximumCapacity: number)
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

-- clear(): removes every entry. clear(maximumCapacity): also shrinks the tables to hold maximumCapacity entries, if
-- they are larger.
function ObjectMap.clear(self: ObjectMap, maximumCapacity: number?)
	if maximumCapacity ~= nil then
		local size = tableSize(maximumCapacity, self.loadFactor)
		if self.mask + 1 <= size then
			self:clear()
			return
		end
		self.size = 0
		table.clear(self.found)
		self:resize(size)
		return
	end
	if self.size == 0 then
		return
	end
	self.size = 0
	table.clear(self.keyTable)
	table.clear(self.valueTable)
	table.clear(self.found)
end

-- Whether some key has value: by equals, or by identity if identity is true. Searches every slot, so it is slow.
function ObjectMap.containsValue(self: ObjectMap, value: any, identity: boolean): boolean
	local keyTable, valueTable = self.keyTable, self.valueTable
	if value == nil then
		for i = self.mask + 1, 1, -1 do
			if keyTable[i] ~= nil and valueTable[i] == nil then
				return true
			end
		end
	elseif identity then
		for i = self.mask + 1, 1, -1 do
			if rawequal(valueTable[i], value) then
				return true
			end
		end
	else
		for i = self.mask + 1, 1, -1 do
			if Obj.equals(value, valueTable[i]) then
				return true
			end
		end
	end
	return false
end

function ObjectMap.containsKey(self: ObjectMap, key: any): boolean
	return self:locateKey(key) >= 0
end

-- The key for the specified value, or nil if it is not in the map: by equals, or by identity if identity is true.
-- Searches every slot from the last, so it is slow.
function ObjectMap.findKey(self: ObjectMap, value: any, identity: boolean): any
	local keyTable, valueTable = self.keyTable, self.valueTable
	if value == nil then
		for i = self.mask + 1, 1, -1 do
			if keyTable[i] ~= nil and valueTable[i] == nil then
				return keyTable[i]
			end
		end
	elseif identity then
		for i = self.mask + 1, 1, -1 do
			if rawequal(valueTable[i], value) then
				return keyTable[i]
			end
		end
	else
		for i = self.mask + 1, 1, -1 do
			if Obj.equals(value, valueTable[i]) then
				return keyTable[i]
			end
		end
	end
	return nil
end

-- Increases the size of the backing arrays to accommodate the specified number of additional items / loadFactor.
-- Useful before adding many items to avoid multiple backing array resizes.
function ObjectMap.ensureCapacity(self: ObjectMap, additionalCapacity: number)
	local size = tableSize(self.size + additionalCapacity, self.loadFactor)
	if self.mask + 1 < size then
		self:resize(size)
	end
end

-- New tables of newSize slots, the entries placed again in the old tables' order.
function ObjectMap.resize(self: ObjectMap, newSize: number)
	local oldCapacity = self.mask + 1
	self.threshold = Num.toInt(f32(newSize * self.loadFactor))
	self.mask = newSize - 1
	self.shift = leadingZeros(self.mask)
	local oldKeyTable, oldValueTable = self.keyTable, self.valueTable
	self.keyTable = table.create(newSize)
	self.valueTable = table.create(newSize)
	if self.size > 0 then
		for i = 1, oldCapacity do
			local key = oldKeyTable[i]
			if key ~= nil then
				putResize(self, key, oldValueTable[i])
			end
		end
	end
end

-- Java's hashCode: the size plus every key's hash and every non-null value's.
function ObjectMap.hashCode(self: ObjectMap): number
	local h = self.size
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = 1, self.mask + 1 do
		local key = keyTable[i]
		if key ~= nil then
			h = Num.int32(h + Obj.hashCode(key))
			local value = valueTable[i]
			if value ~= nil then
				h = Num.int32(h + Obj.hashCode(value))
			end
		end
	end
	return h
end

-- Java's equals: another ObjectMap of the same size that maps each of these keys to an equal value.
function ObjectMap.equals(self: ObjectMap, obj: any): boolean
	if rawequal(obj, self) then
		return true
	end
	if not ObjectMap.instanceOf(obj) then
		return false
	end
	local other = obj :: ObjectMap
	if other.size ~= self.size then
		return false
	end
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = 1, self.mask + 1 do
		local key = keyTable[i]
		if key ~= nil then
			local value = valueTable[i]
			if value == nil then
				if other:get(key, dummy) ~= nil then
					return false
				end
			elseif not Obj.equals(value, other:get(key)) then
				return false
			end
		end
	end
	return true
end

-- toString(): "{k=v, k=v}". toString(separator): the entries joined by separator, without braces.
-- toString(separator, braces). Each from the last slot down, as Java's.
function ObjectMap.toString(self: ObjectMap, separator: string?, braces: boolean?): string
	if separator == nil then
		separator, braces = ", ", true
	end
	if self.size == 0 then
		return if braces then "{}" else ""
	end
	local parts = {}
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = self.mask + 1, 1, -1 do
		local key = keyTable[i]
		if key ~= nil then
			local value = valueTable[i]
			table.insert(
				parts,
				(if rawequal(key, self) then "(this)" else Obj.toString(key))
					.. "="
					.. (if rawequal(value, self) then "(this)" else Obj.toString(value))
			)
		end
	end
	local text = table.concat(parts, separator)
	return if braces then "{" .. text .. "}" else text
end

ObjectMap.__tostring = function(self: ObjectMap): string
	return self:toString()
end

function ObjectMap.iterator(self: ObjectMap): any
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
function ObjectMap.entries(self: ObjectMap): any
	return handOut(self, Entries, "entries1", "entries2")
end

-- An iterator over the values.
function ObjectMap.values(self: ObjectMap): any
	return handOut(self, Values, "values1", "values2")
end

-- An iterator over the keys.
function ObjectMap.keys(self: ObjectMap): any
	return handOut(self, Keys, "keys1", "keys2")
end

function MapIterator.new(class: any, map: ObjectMap): any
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

-- Java's next: the slot's entry, value or key, by the iterator's kind.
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

function Entries.new(map: ObjectMap): any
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

function Values.new(map: ObjectMap): any
	return MapIterator.new(Values, map)
end

function Values.next(self: MapIterator): any
	return self.map.valueTable[advance(self)]
end

-- The values not yet returned, added to array, or to a new Seq.
function Values.toSeq(self: MapIterator, array: any?): any
	local out = array or getSeq().new(true, self.map.size)
	while self.hasNextField do
		out:add((self :: any):next())
	end
	return out
end

Values.__iter = MapIterator.__iter

function Keys.new(map: ObjectMap): any
	return MapIterator.new(Keys, map)
end

function Keys.next(self: MapIterator): any
	return self.map.keyTable[advance(self)]
end

-- The keys not yet returned, added to array, or to a new Seq.
function Keys.toSeq(self: MapIterator, array: any?): any
	local out = array or getSeq().new(true, self.map.size)
	while self.hasNextField do
		out:add((self :: any):next())
	end
	return out
end

Keys.__iter = MapIterator.__iter

-- for _, entry in map: Java's for-each, through entries(). The first value is the entry's slot.
ObjectMap.__iter = function(self: ObjectMap)
	return MapIterator.__iter(self:entries())
end

return ObjectMap
