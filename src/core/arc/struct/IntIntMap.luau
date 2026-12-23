--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/struct/IntIntMap.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: translated to Luau; int arithmetic wraps with Num.

-- An unordered map where the keys and values are ints. This implementation uses linear probing with the backward
-- shift algorithm for removal. Hashcodes are rehashed using Fibonacci hashing, instead of the more common
-- power-of-two mask, to better distribute poor hashCodes (see Malte Skarupke's blog post). Linear probing continues
-- to work even when all hashCodes collide, just more slowly.
-- @author Nathan Sweet
-- @author Tommy Ettinger
--
-- The translation:
-- - keyTable and valueTable are Luau arrays of mask + 1 ints, 0 until written: Java's keyTable[i] is keyTable[i + 1].
--   The key 0 isn't kept in the tables: hasZeroValue says whether the map holds it, and zeroValue is its value. As in
--   Java, a removed key's value stays in its slot, clear() leaves the values and zeroValue, and a slot's key of 0 is
--   what makes it empty. Keys are placed as ObjectSet places an Integer, so a map's keys sit, and iterate, in the
--   order Java's would.
-- - IntIntMap.new(): capacity 51 and load factor 0.8. new(initialCapacity, loadFactor?), and new(map), a copy. The
--   static of(int...) takes the keys and values: IntIntMap.of(k1, v1, k2, v2).
-- - Overloads that differ in arity are one method with optional arguments: put (Java's put(key, value) returns
--   nothing; put(key, value, defaultValue) the old value or defaultValue), putMissing (defaultValue is value unless
--   given), get and remove (defaultValue 0), increment (Java's increment(key), increment(key, increment) and
--   increment(key, defaultValue, increment)), and the iterators' toArray(array?).
-- - entries(), values() and keys() are Java's: each map keeps two of each and hands them out in turn, so a loop
--   nested in another of the same kind over the same map errors "#iterator() cannot be used nested.", as Java's does,
--   and Entries returns one Entry, changed as it goes. Their public field hasNext is hasNextField, since Entries and
--   Values also have a method of that name. for _, entry in map iterates as Java's for-each does; so does
--   for _, entry in map:entries(). Java's Values and Keys aren't Iterable, so neither are these.
local IntSeq = require("./IntSeq")
local Num = require("../../java/Num")
local ObjectSet = require("./ObjectSet")

local f32, int32 = Num.f32, Num.int32
local tableSize = ObjectSet.tableSize

local TWO32 = 4294967296

-- ObjectSet.fibonacci, which the compiler inlines only from its own module.
local function fibonacci(hash: number, shift: number): number
	local a1, a0 = hash // 65536, hash % 65536
	local carry = (a1 * 0x7F4A7C15 + a0 * 0x7F4A7C15 // 65536) // 65536
	return bit32.rshift((carry + a1 * 0x9E3779B9 % 65536 * 65536 + a0 * 0x9E3779B9) % TWO32, shift - 32)
end

local LOAD_FACTOR = f32(0.8)
-- MapIterator's indices: no entry returned yet, and the key 0, which is before the table.
local INDEX_ILLEGAL, INDEX_ZERO = -2, -1

local IntIntMap = {}
IntIntMap.__index = IntIntMap

type Fields = {
	size: number,
	keyTable: { number },
	valueTable: { number },
	zeroValue: number,
	hasZeroValue: boolean,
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

export type IntIntMap = typeof(setmetatable({} :: Fields, IntIntMap))

-- Java's IntIntMap.Entry: an int key and its int value.
local Entry = {}
Entry.__index = Entry
IntIntMap.Entry = Entry

export type Entry = typeof(setmetatable({} :: { key: number, value: number }, Entry))

function Entry.new(): Entry
	return setmetatable({ key = 0, value = 0 }, Entry)
end

function Entry.toString(self: Entry): string
	return string.format("%d=%d", self.key, self.value)
end

Entry.__tostring = Entry.toString

-- Java's private MapIterator, the parent of Entries, Values and Keys.
local MapIterator = {}
MapIterator.__index = MapIterator
IntIntMap.MapIterator = MapIterator

type IteratorFields = {
	hasNextField: boolean,
	map: IntIntMap,
	nextIndex: number,
	currentIndex: number,
	valid: boolean,
	entry: Entry?,
}

type MapIterator = typeof(setmetatable({} :: IteratorFields, MapIterator))

local Entries = setmetatable({}, MapIterator)
Entries.__index = Entries
IntIntMap.Entries = Entries

local Values = setmetatable({}, MapIterator)
Values.__index = Values
IntIntMap.Values = Values

local Keys = setmetatable({}, MapIterator)
Keys.__index = Keys
IntIntMap.Keys = Keys

-- Java's x instanceof IntIntMap.
function IntIntMap.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while class ~= nil do
		if rawequal(class, IntIntMap) then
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

-- A map of the given keys and values: IntIntMap.of(k1, v1, k2, v2). An odd count puts the pairs, then errors, as
-- Java's reads past its array.
function IntIntMap.of(...: number): IntIntMap
	local map = IntIntMap.new()
	local n = select("#", ...)
	local values = { ... }
	for i = 0, n - 1, 2 do
		if i + 1 >= n then
			error(`Index {i + 1} out of bounds for length {n}`, 2)
		end
		map:put(values[i + 1], values[i + 2])
	end
	return map
end

-- IntIntMap.new(): capacity 51, load factor 0.8. new(initialCapacity, loadFactor?): a map that holds initialCapacity
-- entries before it grows. new(map): a copy, its tables the same size.
function IntIntMap.new(a: any?, loadFactor: number?): IntIntMap
	if IntIntMap.instanceOf(a) then
		local map = a :: IntIntMap
		local self = IntIntMap.new(Num.toInt(f32((map.mask + 1) * map.loadFactor)), map.loadFactor)
		if map.mask > self.mask then
			error(`arraycopy: last destination index {map.mask + 1} out of bounds for int[{self.mask + 1}]`, 2)
		end
		table.move(map.keyTable, 1, map.mask + 1, 1, self.keyTable)
		table.move(map.valueTable, 1, map.mask + 1, 1, self.valueTable)
		self.size = map.size
		self.zeroValue = map.zeroValue
		self.hasZeroValue = map.hasZeroValue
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
		keyTable = table.create(size, 0),
		valueTable = table.create(size, 0),
		zeroValue = 0,
		hasZeroValue = false,
		loadFactor = load,
		threshold = Num.toInt(f32(size * load)),
		shift = leadingZeros(mask),
		mask = mask,
	}
	return setmetatable(self :: any, IntIntMap)
end

-- Where key's search starts, from 0: its hash, spread by Fibonacci hashing over the table.
function IntIntMap.place(self: IntIntMap, item: number): number
	return fibonacci(item, self.shift)
end

-- The key's index (from 0) if it is in the table, or -(index + 1) of the empty slot its search ended at.
local function locateKey(self: IntIntMap, key: number): number
	local keyTable, mask = self.keyTable, self.mask
	local i = fibonacci(key, self.shift)
	while true do
		local other = keyTable[i + 1]
		if other == 0 then
			return -(i + 1) -- Empty space is available.
		end
		if other == key then
			return i -- Same key was found.
		end
		i = bit32.band(i + 1, mask)
	end
end

-- Puts value for key. Returns the old value, or, if key had none, defaultValue (nil if none is given).
function IntIntMap.put(self: IntIntMap, key: number, value: number, defaultValue: number?): number?
	if key == 0 then
		local oldValue = self.zeroValue
		self.zeroValue = value
		if not self.hasZeroValue then
			self.hasZeroValue = true
			self.size += 1
			return defaultValue
		end
		return oldValue
	end
	local i = locateKey(self, key)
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
	return defaultValue
end

-- Puts value if key has none. Returns key's value if it had one, else defaultValue, which is value unless given.
function IntIntMap.putMissing(self: IntIntMap, key: number, value: number, defaultValue: number?): number
	local default = if defaultValue == nil then value else defaultValue
	if key == 0 then
		if not self.hasZeroValue then
			self.zeroValue = value
			self.hasZeroValue = true
			self.size += 1
			return default
		end
		return self.zeroValue
	end
	local i = locateKey(self, key)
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
	return default
end

-- Puts all of another IntIntMap's entries, its key 0 first.
function IntIntMap.putAll(self: IntIntMap, map: IntIntMap)
	self:ensureCapacity(map.size)
	if map.hasZeroValue then
		self:put(0, map.zeroValue)
	end
	local keyTable, valueTable = map.keyTable, map.valueTable
	for i = 1, map.mask + 1 do
		local key = keyTable[i]
		if key ~= 0 then
			self:put(key, valueTable[i])
		end
	end
end

-- Java's private putResize: puts an entry whose key is known to be absent, during a resize.
local function putResize(self: IntIntMap, key: number, value: number)
	local keyTable, mask = self.keyTable, self.mask
	local i = fibonacci(key, self.shift)
	while true do
		if keyTable[i + 1] == 0 then
			keyTable[i + 1] = key
			self.valueTable[i + 1] = value
			return
		end
		i = bit32.band(i + 1, mask)
	end
end

-- key's value, or defaultValue (0 unless given) if the map has no such key.
function IntIntMap.get(self: IntIntMap, key: number, defaultValue: number?): number
	local default = defaultValue or 0
	if key == 0 then
		return if self.hasZeroValue then self.zeroValue else default
	end
	local i = locateKey(self, key)
	return if i >= 0 then self.valueTable[i + 1] else default
end

-- Returns the key's current value and increments the stored value. If the key is not in the map, defaultValue +
-- increment is put into the map and defaultValue is returned. increment(key): by 1 from 0. increment(key, increment):
-- from 0. increment(key, defaultValue, increment).
function IntIntMap.increment(self: IntIntMap, key: number, a: number?, b: number?): number
	local defaultValue, increment
	if b ~= nil then
		defaultValue, increment = a :: number, b
	else
		defaultValue, increment = 0, a or 1
	end
	if key == 0 then
		if not self.hasZeroValue then
			self.hasZeroValue = true
			self.zeroValue = int32(defaultValue + increment)
			self.size += 1
			return defaultValue
		end
		local oldValue = self.zeroValue
		self.zeroValue = int32(oldValue + increment)
		return oldValue
	end
	local i = locateKey(self, key)
	if i >= 0 then -- Existing key was found.
		local oldValue = self.valueTable[i + 1]
		self.valueTable[i + 1] = int32(oldValue + increment)
		return oldValue
	end
	i = -(i + 1) -- Empty space was found.
	self.keyTable[i + 1] = key
	self.valueTable[i + 1] = int32(defaultValue + increment)
	self.size += 1
	if self.size >= self.threshold then
		self:resize((self.mask + 1) * 2)
	end
	return defaultValue
end

-- Java's backward shift: empties slot i, moving later entries of the same run back over it so every key stays
-- reachable from where its search starts. The value stays in the slot left empty. Returns that slot.
local function shiftBack(self: IntIntMap, i: number): number
	local keyTable, valueTable, mask = self.keyTable, self.valueTable, self.mask
	local nextSlot = bit32.band(i + 1, mask)
	local key = keyTable[nextSlot + 1]
	while key ~= 0 do
		local placement = fibonacci(key, self.shift)
		if bit32.band(nextSlot - placement, mask) > bit32.band(i - placement, mask) then
			keyTable[i + 1] = key
			valueTable[i + 1] = valueTable[nextSlot + 1]
			i = nextSlot
		end
		nextSlot = bit32.band(nextSlot + 1, mask)
		key = keyTable[nextSlot + 1]
	end
	keyTable[i + 1] = 0
	return i
end

-- Returns the value for the removed key, or defaultValue (0 unless given) if the key is not in the map.
function IntIntMap.remove(self: IntIntMap, key: number, defaultValue: number?): number
	local default = defaultValue or 0
	if key == 0 then
		if not self.hasZeroValue then
			return default
		end
		self.hasZeroValue = false
		self.size -= 1
		return self.zeroValue
	end
	local i = locateKey(self, key)
	if i < 0 then
		return default
	end
	local oldValue = self.valueTable[i + 1]
	shiftBack(self, i)
	self.size -= 1
	return oldValue
end

function IntIntMap.notEmpty(self: IntIntMap): boolean
	return self.size > 0
end

function IntIntMap.isEmpty(self: IntIntMap): boolean
	return self.size == 0
end

-- Reduces the size of the backing arrays to be the specified capacity / loadFactor, or less. If the capacity is
-- already less, nothing is done. If the map contains more items than the specified capacity, the next highest power
-- of two capacity is used instead.
function IntIntMap.shrink(self: IntIntMap, maximumCapacity: number)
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

-- clear(): removes every entry, leaving the values. clear(maximumCapacity): also shrinks the tables to hold
-- maximumCapacity entries, if they are larger.
function IntIntMap.clear(self: IntIntMap, maximumCapacity: number?)
	if maximumCapacity ~= nil then
		local size = tableSize(maximumCapacity, self.loadFactor)
		if self.mask + 1 <= size then
			self:clear()
			return
		end
		self.size = 0
		self.hasZeroValue = false
		self:resize(size)
		return
	end
	if self.size == 0 then
		return
	end
	local keyTable = self.keyTable
	for i = 1, self.mask + 1 do
		keyTable[i] = 0
	end
	self.size = 0
	self.hasZeroValue = false
end

-- Whether some key has value. Searches every slot, so it is slow.
function IntIntMap.containsValue(self: IntIntMap, value: number): boolean
	if self.hasZeroValue and self.zeroValue == value then
		return true
	end
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = self.mask + 1, 1, -1 do
		if keyTable[i] ~= 0 and valueTable[i] == value then
			return true
		end
	end
	return false
end

function IntIntMap.containsKey(self: IntIntMap, key: number): boolean
	if key == 0 then
		return self.hasZeroValue
	end
	return locateKey(self, key) >= 0
end

-- The key of some entry with value, or notFound. Searches every slot, so it is slow.
function IntIntMap.findKey(self: IntIntMap, value: number, notFound: number): number
	if self.hasZeroValue and self.zeroValue == value then
		return 0
	end
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = self.mask + 1, 1, -1 do
		local key = keyTable[i]
		if key ~= 0 and valueTable[i] == value then
			return key
		end
	end
	return notFound
end

-- Increases the size of the backing array to accommodate the specified number of additional items / loadFactor.
-- Useful before adding many items to avoid multiple backing array resizes.
function IntIntMap.ensureCapacity(self: IntIntMap, additionalCapacity: number)
	local size = tableSize(self.size + additionalCapacity, self.loadFactor)
	if self.mask + 1 < size then
		self:resize(size)
	end
end

-- New tables of newSize slots, the entries placed again in the old tables' order. Java's is private.
function IntIntMap.resize(self: IntIntMap, newSize: number)
	local oldCapacity = self.mask + 1
	self.threshold = Num.toInt(f32(newSize * self.loadFactor))
	self.mask = newSize - 1
	self.shift = leadingZeros(self.mask)
	local oldKeyTable, oldValueTable = self.keyTable, self.valueTable
	self.keyTable = table.create(newSize, 0)
	self.valueTable = table.create(newSize, 0)
	if self.size > 0 then
		for i = 1, oldCapacity do
			local key = oldKeyTable[i]
			if key ~= 0 then
				putResize(self, key, oldValueTable[i])
			end
		end
	end
end

-- Java's hashCode: the size, the key 0's value, and each other key times 31 plus its value.
function IntIntMap.hashCode(self: IntIntMap): number
	local h = self.size
	if self.hasZeroValue then
		h = int32(h + self.zeroValue)
	end
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = 1, self.mask + 1 do
		local key = keyTable[i]
		if key ~= 0 then
			h = int32(h + Num.imul(key, 31) + valueTable[i])
		end
	end
	return h
end

-- Java's equals: another IntIntMap of the same size that maps each of these keys to the same value.
function IntIntMap.equals(self: IntIntMap, obj: any): boolean
	if rawequal(obj, self) then
		return true
	end
	if not IntIntMap.instanceOf(obj) then
		return false
	end
	local other = obj :: IntIntMap
	if other.size ~= self.size then
		return false
	end
	if other.hasZeroValue ~= self.hasZeroValue then
		return false
	end
	if self.hasZeroValue and other.zeroValue ~= self.zeroValue then
		return false
	end
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = 1, self.mask + 1 do
		local key = keyTable[i]
		if key ~= 0 then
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

-- "[0=1, 5=2]": the key 0 first if the map holds it, then the tables from the last slot down, as Java's.
function IntIntMap.toString(self: IntIntMap): string
	if self.size == 0 then
		return "[]"
	end
	local parts = {}
	if self.hasZeroValue then
		table.insert(parts, string.format("0=%d", self.zeroValue))
	end
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = self.mask + 1, 1, -1 do
		local key = keyTable[i]
		if key ~= 0 then
			table.insert(parts, string.format("%d=%d", key, valueTable[i]))
		end
	end
	return "[" .. table.concat(parts, ", ") .. "]"
end

IntIntMap.__tostring = function(self: IntIntMap): string
	return self:toString()
end

function IntIntMap.iterator(self: IntIntMap): any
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
function IntIntMap.entries(self: IntIntMap): any
	return handOut(self, Entries, "entries1", "entries2")
end

-- An iterator over the values.
function IntIntMap.values(self: IntIntMap): any
	return handOut(self, Values, "values1", "values2")
end

-- An iterator over the keys.
function IntIntMap.keys(self: IntIntMap): any
	return handOut(self, Keys, "keys1", "keys2")
end

function MapIterator.new(class: any, map: IntIntMap): any
	local self = setmetatable({
		hasNextField = false,
		map = map,
		nextIndex = INDEX_ZERO,
		currentIndex = INDEX_ILLEGAL,
		valid = true,
	}, class)
	self:reset()
	return self
end

function MapIterator.reset(self: MapIterator)
	self.currentIndex = INDEX_ILLEGAL
	self.nextIndex = INDEX_ZERO
	if self.map.hasZeroValue then
		self.hasNextField = true
	else
		self:findNextIndex()
	end
end

function MapIterator.findNextIndex(self: MapIterator)
	local keyTable = self.map.keyTable
	local n = self.map.mask + 1
	self.nextIndex += 1
	while self.nextIndex < n do
		if keyTable[self.nextIndex + 1] ~= 0 then
			self.hasNextField = true
			return
		end
		self.nextIndex += 1
	end
	self.hasNextField = false
end

-- Removes the entry next last returned. Its value stays in the table, and the key 0's in zeroValue.
function MapIterator.remove(self: MapIterator)
	local i = self.currentIndex
	if i == INDEX_ZERO and self.map.hasZeroValue then
		self.map.hasZeroValue = false
	elseif i < 0 then
		error("next must be called before remove.", 2)
	else
		i = shiftBack(self.map, i)
		if i ~= self.currentIndex then
			self.nextIndex -= 1
		end
	end
	self.currentIndex = INDEX_ILLEGAL
	self.map.size -= 1
end

-- Java's next: the checks, then the slot (from 0, or INDEX_ZERO) whose entry, value or key comes next.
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
	return index
end

-- Entries' and Values' hasNext: whether next has more, erroring if another iterator has since been handed out.
local function hasNext(self: MapIterator): boolean
	if not self.valid then
		error("#iterator() cannot be used nested.", 2)
	end
	return self.hasNextField
end

-- The values or keys not yet returned, added to array, or to a new IntSeq.
local function toArray(self: any, array: any?): any
	local out: any = if array then array else IntSeq.new(true, self.map.size)
	while self.hasNextField do
		out:add(self:next())
	end
	return out
end

function Entries.new(map: IntIntMap): any
	local self = MapIterator.new(Entries, map)
	self.entry = Entry.new()
	return self
end

function Entries.next(self: MapIterator): Entry
	local index = advance(self)
	local entry = self.entry :: Entry
	if index == INDEX_ZERO then
		entry.key = 0
		entry.value = self.map.zeroValue
	else
		entry.key = self.map.keyTable[index + 1]
		entry.value = self.map.valueTable[index + 1]
	end
	return entry
end

Entries.hasNext = hasNext

function Entries.iterator(self: MapIterator): MapIterator
	return self
end

-- for _, entry in entries: what is left of it. The first value is the entry's slot, -1 for the key 0.
function Entries.__iter(self: any): () -> (number?, any)
	return function()
		if not self:hasNext() then
			return nil, nil
		end
		local entry = self:next()
		return self.currentIndex, entry
	end
end

function Values.new(map: IntIntMap): any
	return MapIterator.new(Values, map)
end

function Values.next(self: MapIterator): number
	local index = advance(self)
	return if index == INDEX_ZERO then self.map.zeroValue else self.map.valueTable[index + 1]
end

Values.hasNext = hasNext

function Values.iterator(self: MapIterator): MapIterator
	return self
end

Values.toArray = toArray

function Keys.new(map: IntIntMap): any
	return MapIterator.new(Keys, map)
end

function Keys.next(self: MapIterator): number
	local index = advance(self)
	return if index == INDEX_ZERO then 0 else self.map.keyTable[index + 1]
end

Keys.toArray = toArray

-- for _, entry in map: Java's for-each, through entries(). The first value is the entry's slot, -1 for the key 0.
function IntIntMap.__iter(self: IntIntMap)
	return Entries.__iter(self:entries())
end

return IntIntMap
