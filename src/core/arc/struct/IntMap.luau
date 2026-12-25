--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/IntMap.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: translated to Luau.

-- An unordered map that uses int keys. Null values are allowed. This implementation uses linear probing with the
-- backward shift algorithm for removal. Hashcodes are rehashed using Fibonacci hashing, instead of the more common
-- power-of-two mask, to better distribute poor hashCodes (see Malte Skarupke's blog post). Linear probing continues
-- to work even when all hashCodes collide, just more slowly.
-- @author Nathan Sweet
-- @author Tommy Ettinger
--
-- The translation:
-- - keyTable is a Luau array of mask + 1 ints, 0 where a slot is empty, and valueTable an array of as many slots, nil
--   where Java's holds null: Java's keyTable[i] is keyTable[i + 1]. The key 0 isn't kept in the tables: hasZeroValue
--   says whether the map holds it, and zeroValue is its value. Keys are placed as ObjectSet places an Integer, so a
--   map's keys sit, and iterate, in the order Java's would.
-- - IntMap.new(): capacity 51 and load factor 0.8. new(initialCapacity, loadFactor?), and new(map), a copy. The
--   static of(Object...) takes the keys and values: IntMap.of(k1, v1, k2, v2). A key may be a one-character string,
--   Java's char, which is its code.
-- - get(key) and get(key, defaultValue) are one method: with a second argument, nil or not, a missing key returns it,
--   as Java's get(int, V) does. get(int, Prov) is getProv(key, supplier). findKey(value, identity, notFound) and clear
--   take Java's arguments.
-- - entries(), values() and keys() are Java's: each map keeps two of each and hands them out in turn, so a loop
--   nested in another of the same kind over the same map errors "#iterator() cannot be used nested.", as Java's does,
--   and Entries returns one Entry, changed as it goes. Their public field hasNext is hasNextField, since Entries and
--   Values also have a method of that name. for _, entry in map iterates as Java's for-each does; so do
--   for _, entry in map:entries() and for _, value in map:values(). Java's Keys isn't Iterable, so neither is this one.
local IntSeq = require("./IntSeq")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectMap = require("./ObjectMap")
local ObjectSet = require("./ObjectSet")
local Seq = require("./Seq")

local f32 = Num.f32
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

local IntMap = {}
IntMap.__index = IntMap

type Fields = {
	size: number,
	keyTable: { number },
	valueTable: { any },
	zeroValue: any,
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

export type IntMap = typeof(setmetatable({} :: Fields, IntMap))

-- Java's IntMap.Entry: an int key and its value.
local Entry = {}
Entry.__index = Entry
IntMap.Entry = Entry

export type Entry = typeof(setmetatable({} :: { key: number, value: any }, Entry))

function Entry.new(): Entry
	return setmetatable({ key = 0, value = nil }, Entry)
end

function Entry.toString(self: Entry): string
	return `{string.format("%d", self.key)}={Obj.toString(self.value)}`
end

Entry.__tostring = Entry.toString

-- Java's private MapIterator, the parent of Entries, Values and Keys.
local MapIterator = {}
MapIterator.__index = MapIterator
IntMap.MapIterator = MapIterator

type IteratorFields = {
	hasNextField: boolean,
	map: IntMap,
	nextIndex: number,
	currentIndex: number,
	valid: boolean,
	entry: Entry?,
}

type MapIterator = typeof(setmetatable({} :: IteratorFields, MapIterator))

local Entries = setmetatable({}, MapIterator)
Entries.__index = Entries
IntMap.Entries = Entries

local Values = setmetatable({}, MapIterator)
Values.__index = Values
IntMap.Values = Values

local Keys = setmetatable({}, MapIterator)
Keys.__index = Keys
IntMap.Keys = Keys

-- Java's x instanceof IntMap.
function IntMap.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while class ~= nil do
		if rawequal(class, IntMap) then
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

-- A map of the given keys and values: IntMap.of(k1, v1, k2, v2). A key may be an int or a char.
function IntMap.of(...: any): IntMap
	local map = IntMap.new()
	local values = { ... }
	for i = 0, select("#", ...) // 2 - 1 do
		local key = values[i * 2 + 1]
		local keyInt = if type(key) == "string" then utf8.codepoint(key) else key
		map:put(keyInt, values[i * 2 + 2])
	end
	return map
end

-- IntMap.new(): capacity 51, load factor 0.8. new(initialCapacity, loadFactor?): a map that holds initialCapacity
-- entries before it grows. new(map): a copy, its tables the same size.
function IntMap.new(a: any?, loadFactor: number?): IntMap
	if IntMap.instanceOf(a) then
		local map = a :: IntMap
		local self = IntMap.new(Num.toInt(f32((map.mask + 1) * map.loadFactor)), map.loadFactor)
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
		valueTable = table.create(size),
		zeroValue = nil,
		hasZeroValue = false,
		loadFactor = load,
		threshold = Num.toInt(f32(size * load)),
		shift = leadingZeros(mask),
		mask = mask,
	}
	return setmetatable(self :: any, IntMap)
end

-- Where key's search starts, from 0: its hash, spread by Fibonacci hashing over the table.
function IntMap.place(self: IntMap, item: number): number
	return fibonacci(item, self.shift)
end

-- The key's index (from 0) if it is in the table, or -(index + 1) of the empty slot its search ended at.
@native
local function locateKey(self: IntMap, key: number): number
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

-- Returns the old value associated with the specified key, or nil.
function IntMap.put(self: IntMap, key: number, value: any): any
	if key == 0 then
		local oldValue = self.zeroValue
		self.zeroValue = value
		if not self.hasZeroValue then
			self.hasZeroValue = true
			self.size += 1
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
	return nil
end

-- Puts value if key has none. Returns key's value if it had one, else nil.
function IntMap.putMissing(self: IntMap, key: number, value: any): any
	if key == 0 then
		local oldValue = self.zeroValue
		if not self.hasZeroValue then
			self.zeroValue = value
			self.hasZeroValue = true
			self.size += 1
		end
		return oldValue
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
	return nil
end

-- Puts all of another IntMap's entries, its key 0 first.
function IntMap.putAll(self: IntMap, map: IntMap)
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
local function putResize(self: IntMap, key: number, value: any)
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

-- get(key): key's value, or nil if the map has no such key. get(key, defaultValue): defaultValue in its place.
@native
function IntMap.get(self: IntMap, key: number, ...: any): any
	local defaultValue = if select("#", ...) > 0 then ... else nil
	if key == 0 then
		return if self.hasZeroValue then self.zeroValue else defaultValue
	end
	local i = locateKey(self, key)
	return if i >= 0 then self.valueTable[i + 1] else defaultValue
end

-- key's value, or, if it has none (or nil), supplier's value, which is put first. Java's get(int, Prov).
function IntMap.getProv(self: IntMap, key: number, supplier: () -> any): any
	local out = self:get(key)
	if out == nil then
		out = supplier()
		self:put(key, out)
	end
	return out
end

-- Java's backward shift: empties slot i, moving later entries of the same run back over it so every key stays
-- reachable from where its search starts. Returns the slot left empty.
local function shiftBack(self: IntMap, i: number): number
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
	valueTable[i + 1] = nil
	return i
end

-- Removes key's entry and returns its value, or nil if it had none.
function IntMap.remove(self: IntMap, key: number): any
	if key == 0 then
		if not self.hasZeroValue then
			return nil
		end
		self.hasZeroValue = false
		local oldValue = self.zeroValue
		self.zeroValue = nil
		self.size -= 1
		return oldValue
	end
	local i = locateKey(self, key)
	if i < 0 then
		return nil
	end
	local oldValue = self.valueTable[i + 1]
	shiftBack(self, i)
	self.size -= 1
	return oldValue
end

function IntMap.notEmpty(self: IntMap): boolean
	return self.size > 0
end

function IntMap.isEmpty(self: IntMap): boolean
	return self.size == 0
end

-- Reduces the size of the backing arrays to be the specified capacity / loadFactor, or less. If the capacity is
-- already less, nothing is done. If the map contains more items than the specified capacity, the next highest power
-- of two capacity is used instead.
function IntMap.shrink(self: IntMap, maximumCapacity: number)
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
function IntMap.clear(self: IntMap, maximumCapacity: number?)
	if maximumCapacity ~= nil then
		local size = tableSize(maximumCapacity, self.loadFactor)
		if self.mask + 1 <= size then
			self:clear()
			return
		end
		self.size = 0
		self.hasZeroValue = false
		self.zeroValue = nil
		self:resize(size)
		return
	end
	if self.size == 0 then
		return
	end
	self.size = 0
	local keyTable = self.keyTable
	for i = 1, self.mask + 1 do
		keyTable[i] = 0
	end
	table.clear(self.valueTable)
	self.zeroValue = nil
	self.hasZeroValue = false
end

-- Whether some key has value: by equals, or by identity if identity is true. Searches every slot, so it is slow.
function IntMap.containsValue(self: IntMap, value: any, identity: boolean): boolean
	local keyTable, valueTable = self.keyTable, self.valueTable
	if value == nil then
		if self.hasZeroValue and self.zeroValue == nil then
			return true
		end
		for i = self.mask + 1, 1, -1 do
			if keyTable[i] ~= 0 and valueTable[i] == nil then
				return true
			end
		end
	elseif identity then
		if rawequal(value, self.zeroValue) then
			return true
		end
		for i = self.mask + 1, 1, -1 do
			if rawequal(valueTable[i], value) then
				return true
			end
		end
	else
		if self.hasZeroValue and Obj.equals(value, self.zeroValue) then
			return true
		end
		for i = self.mask + 1, 1, -1 do
			if Obj.equals(value, valueTable[i]) then
				return true
			end
		end
	end
	return false
end

function IntMap.containsKey(self: IntMap, key: number): boolean
	if key == 0 then
		return self.hasZeroValue
	end
	return locateKey(self, key) >= 0
end

-- The key of some entry with value, by equals or by identity, or notFound. Searches every slot, so it is slow.
function IntMap.findKey(self: IntMap, value: any, identity: boolean, notFound: number): number
	local keyTable, valueTable = self.keyTable, self.valueTable
	if value == nil then
		if self.hasZeroValue and self.zeroValue == nil then
			return 0
		end
		for i = self.mask + 1, 1, -1 do
			if keyTable[i] ~= 0 and valueTable[i] == nil then
				return keyTable[i]
			end
		end
	elseif identity then
		if rawequal(value, self.zeroValue) then
			return 0
		end
		for i = self.mask + 1, 1, -1 do
			if rawequal(valueTable[i], value) then
				return keyTable[i]
			end
		end
	else
		if self.hasZeroValue and Obj.equals(value, self.zeroValue) then
			return 0
		end
		for i = self.mask + 1, 1, -1 do
			if Obj.equals(value, valueTable[i]) then
				return keyTable[i]
			end
		end
	end
	return notFound
end

-- Increases the size of the backing array to accommodate the specified number of additional items / loadFactor.
-- Useful before adding many items to avoid multiple backing array resizes.
function IntMap.ensureCapacity(self: IntMap, additionalCapacity: number)
	local size = tableSize(self.size + additionalCapacity, self.loadFactor)
	if self.mask + 1 < size then
		self:resize(size)
	end
end

-- New tables of newSize slots, the entries placed again in the old tables' order. Java's is private.
function IntMap.resize(self: IntMap, newSize: number)
	local oldCapacity = self.mask + 1
	self.threshold = Num.toInt(f32(newSize * self.loadFactor))
	self.mask = newSize - 1
	self.shift = leadingZeros(self.mask)
	local oldKeyTable, oldValueTable = self.keyTable, self.valueTable
	self.keyTable = table.create(newSize, 0)
	self.valueTable = table.create(newSize)
	if self.size > 0 then
		for i = 1, oldCapacity do
			local key = oldKeyTable[i]
			if key ~= 0 then
				putResize(self, key, oldValueTable[i])
			end
		end
	end
end

-- Java's hashCode: the size, the key 0's value's hash, and each other key times 31 plus its value's hash.
function IntMap.hashCode(self: IntMap): number
	local h = self.size
	if self.hasZeroValue and self.zeroValue ~= nil then
		h = Num.int32(h + Obj.hashCode(self.zeroValue))
	end
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = 1, self.mask + 1 do
		local key = keyTable[i]
		if key ~= 0 then
			h = Num.int32(h + Num.imul(key, 31))
			local value = valueTable[i]
			if value ~= nil then
				h = Num.int32(h + Obj.hashCode(value))
			end
		end
	end
	return h
end

-- Java's equals: another IntMap of the same size that maps each of these keys to an equal value.
function IntMap.equals(self: IntMap, obj: any): boolean
	if rawequal(obj, self) then
		return true
	end
	if not IntMap.instanceOf(obj) then
		return false
	end
	local other = obj :: IntMap
	if other.size ~= self.size then
		return false
	end
	if other.hasZeroValue ~= self.hasZeroValue then
		return false
	end
	if self.hasZeroValue then
		if other.zeroValue == nil then
			if self.zeroValue ~= nil then
				return false
			end
		elseif not Obj.equals(other.zeroValue, self.zeroValue) then
			return false
		end
	end
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = 1, self.mask + 1 do
		local key = keyTable[i]
		if key ~= 0 then
			local value = valueTable[i]
			if value == nil then
				if other:get(key, ObjectMap.dummy) ~= nil then
					return false
				end
			elseif not Obj.equals(value, other:get(key)) then
				return false
			end
		end
	end
	return true
end

-- As equals, comparing values by identity.
function IntMap.equalsIdentity(self: IntMap, obj: any): boolean
	if rawequal(obj, self) then
		return true
	end
	if not IntMap.instanceOf(obj) then
		return false
	end
	local other = obj :: IntMap
	if other.size ~= self.size then
		return false
	end
	if other.hasZeroValue ~= self.hasZeroValue then
		return false
	end
	if self.hasZeroValue and not rawequal(self.zeroValue, other.zeroValue) then
		return false
	end
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = 1, self.mask + 1 do
		local key = keyTable[i]
		if key ~= 0 and not rawequal(valueTable[i], other:get(key, ObjectMap.dummy)) then
			return false
		end
	end
	return true
end

-- "[0=a, 5=b]": the key 0 first if the map holds it, then the tables from the last slot down, as Java's.
function IntMap.toString(self: IntMap): string
	if self.size == 0 then
		return "[]"
	end
	local parts = {}
	if self.hasZeroValue then
		table.insert(parts, "0=" .. Obj.toString(self.zeroValue))
	end
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = self.mask + 1, 1, -1 do
		local key = keyTable[i]
		if key ~= 0 then
			table.insert(parts, `{string.format("%d", key)}={Obj.toString(valueTable[i])}`)
		end
	end
	return "[" .. table.concat(parts, ", ") .. "]"
end

IntMap.__tostring = function(self: IntMap): string
	return self:toString()
end

function IntMap.iterator(self: IntMap): any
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
function IntMap.entries(self: IntMap): any
	return handOut(self, Entries, "entries1", "entries2")
end

-- An iterator over the values.
function IntMap.values(self: IntMap): any
	return handOut(self, Values, "values1", "values2")
end

-- An iterator over the keys.
function IntMap.keys(self: IntMap): any
	return handOut(self, Keys, "keys1", "keys2")
end

function MapIterator.new(class: any, map: IntMap): any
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

-- Removes the entry next last returned.
function MapIterator.remove(self: MapIterator)
	local i = self.currentIndex
	if i == INDEX_ZERO and self.map.hasZeroValue then
		self.map.hasZeroValue = false
		self.map.zeroValue = nil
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

-- for _, item in iterator: what is left of it. The first value is the item's slot, -1 for the key 0.
local function iterate(self: any): () -> (number?, any)
	return function()
		if not self:hasNext() then
			return nil, nil
		end
		local item = self:next()
		return self.currentIndex, item
	end
end

function Entries.new(map: IntMap): any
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

Entries.__iter = iterate

function Values.new(map: IntMap): any
	return MapIterator.new(Values, map)
end

function Values.next(self: MapIterator): any
	local index = advance(self)
	return if index == INDEX_ZERO then self.map.zeroValue else self.map.valueTable[index + 1]
end

Values.hasNext = hasNext

function Values.iterator(self: MapIterator): MapIterator
	return self
end

-- The values not yet returned, as a new Seq.
function Values.toArray(self: MapIterator): any
	local array = Seq.new(true, self.map.size)
	while self.hasNextField do
		array:add((self :: any):next())
	end
	return array
end

Values.__iter = iterate

function Keys.new(map: IntMap): any
	return MapIterator.new(Keys, map)
end

function Keys.next(self: MapIterator): number
	local index = advance(self)
	return if index == INDEX_ZERO then 0 else self.map.keyTable[index + 1]
end

-- The keys not yet returned, added to array, or to a new IntSeq.
function Keys.toSeq(self: MapIterator, array: any?): any
	local out: any = if array then array else IntSeq.new(true, self.map.size)
	while self.hasNextField do
		out:add((self :: any):next())
	end
	return out
end

-- for _, entry in map: Java's for-each, through entries(). The first value is the entry's slot, -1 for the key 0.
function IntMap.__iter(self: IntMap)
	return iterate(self:entries())
end

return IntMap
