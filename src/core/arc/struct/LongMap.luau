--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/LongMap.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: each long key is two 32-bit halves; IntMap's translation.

-- An unordered map that uses long keys. (Java's comment calls it a cuckoo hash map; it is IntMap's linear probing with
-- the backward shift algorithm for removal, keys placed by Fibonacci hashing.) Null values are allowed.
-- @author Nathan Sweet
--
-- The translation follows IntMap's (src/core/arc/struct/IntMap.luau), with longs as the port keeps them:
-- - A long is two unsigned 32-bit halves (src/core/java/Long.luau). Every method that takes a key takes hi, lo, and
--   every method that returns one returns hi, lo: put(hi, lo, value), get(hi, lo), Keys:next() -> hi, lo.
-- - keyTable is a Luau array of two halves for each of mask + 1 slots, both 0 where a slot is empty: Java's
--   keyTable[i] is keyTable[2i + 1] (its low half) and keyTable[2i + 2] (its high half), as in Bits. valueTable has one
--   slot each, nil where Java's holds null. The key 0 isn't kept in the tables: hasZeroValue says whether the map holds
--   it, and zeroValue is its value. Keys are placed as Java's place(long) places them, so a map's keys sit, and
--   iterate, in the order Java's would.
-- - LongMap.new(): capacity 51 and load factor 0.8. new(initialCapacity, loadFactor?), and new(map), a copy.
-- - get(hi, lo) and get(hi, lo, defaultValue) are one method: with a third argument, nil or not, a missing key returns
--   it, as Java's get(long, V) does. findKey(value, identity, notFoundHi, notFoundLo) returns hi, lo.
-- - Entry's public long key is keyHi and keyLo.
-- - entries(), values() and keys() are Java's: each map keeps two of each and hands them out in turn, so a loop
--   nested in another of the same kind over the same map errors "#iterator() cannot be used nested.", as Java's does,
--   and Entries returns one Entry, changed as it goes. Their public field hasNext is hasNextField, since Entries and
--   Values also have a method of that name. for _, entry in map iterates as Java's for-each does; so do
--   for _, entry in map:entries() and for _, value in map:values(). Java's Keys isn't Iterable, so neither is this one.
local Long = require("../../java/Long")
local LongSeq = require("./LongSeq")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectMap = require("./ObjectMap")
local ObjectSet = require("./ObjectSet")
local Seq = require("./Seq")

local f32 = Num.f32
local tableSize = ObjectSet.tableSize

local LOAD_FACTOR = f32(0.8)
-- MapIterator's indices: no entry returned yet, and the key 0, which is before the table.
local INDEX_ILLEGAL, INDEX_ZERO = -2, -1
-- 0x9E3779B97F4A7C15, the golden ratio's Fibonacci hashing multiplier, as its halves.
local GOLDEN_HI, GOLDEN_LO = 0x9E3779B9, 0x7F4A7C15

local LongMap = {}
LongMap.__index = LongMap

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

export type LongMap = typeof(setmetatable({} :: Fields, LongMap))

-- Java's LongMap.Entry: a long key, as keyHi and keyLo, and its value.
local Entry = {}
Entry.__index = Entry
LongMap.Entry = Entry

export type Entry = typeof(setmetatable({} :: { keyHi: number, keyLo: number, value: any }, Entry))

function Entry.new(): Entry
	return setmetatable({ keyHi = 0, keyLo = 0, value = nil }, Entry)
end

function Entry.toString(self: Entry): string
	return `{Long.toDecimal(self.keyHi, self.keyLo)}={Obj.toString(self.value)}`
end

Entry.__tostring = Entry.toString

-- Java's private MapIterator, the parent of Entries, Values and Keys.
local MapIterator = {}
MapIterator.__index = MapIterator
LongMap.MapIterator = MapIterator

type IteratorFields = {
	hasNextField: boolean,
	map: LongMap,
	nextIndex: number,
	currentIndex: number,
	valid: boolean,
	entry: Entry?,
}

type MapIterator = typeof(setmetatable({} :: IteratorFields, MapIterator))

local Entries = setmetatable({}, MapIterator)
Entries.__index = Entries
LongMap.Entries = Entries

local Values = setmetatable({}, MapIterator)
Values.__index = Values
LongMap.Values = Values

local Keys = setmetatable({}, MapIterator)
Keys.__index = Keys
LongMap.Keys = Keys

-- Java's x instanceof LongMap.
function LongMap.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while class ~= nil do
		if rawequal(class, LongMap) then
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

-- Java's keyTable[i] (i from 0), as hi, lo.
local function keyAt(keyTable: { number }, i: number): (number, number)
	return keyTable[2 * i + 2], keyTable[2 * i + 1]
end

local function setKey(keyTable: { number }, i: number, hi: number, lo: number)
	keyTable[2 * i + 1] = lo
	keyTable[2 * i + 2] = hi
end

-- Java's keyTable[i] != 0.
local function occupied(keyTable: { number }, i: number): boolean
	return keyTable[2 * i + 1] ~= 0 or keyTable[2 * i + 2] ~= 0
end

-- LongMap.new(): capacity 51, load factor 0.8. new(initialCapacity, loadFactor?): a map that holds initialCapacity
-- entries before it grows. new(map): a copy, its tables the same size.
function LongMap.new(a: any?, loadFactor: number?): LongMap
	if LongMap.instanceOf(a) then
		local map = a :: LongMap
		local self = LongMap.new(Num.toInt(f32((map.mask + 1) * map.loadFactor)), map.loadFactor)
		if map.mask > self.mask then
			error(`arraycopy: last destination index {map.mask + 1} out of bounds for long[{self.mask + 1}]`, 2)
		end
		table.move(map.keyTable, 1, 2 * (map.mask + 1), 1, self.keyTable)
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
		keyTable = table.create(2 * size, 0),
		valueTable = table.create(size),
		zeroValue = nil,
		hasZeroValue = false,
		loadFactor = load,
		threshold = Num.toInt(f32(size * load)),
		shift = leadingZeros(mask),
		mask = mask,
	}
	return setmetatable(self :: any, LongMap)
end

-- Where a key's search starts, from 0: (int)((key ^ key >>> 32) * 0x9E3779B97F4A7C15L >>> shift). The shift is over
-- 32, so this is the product's high half shifted right by shift - 32.
@native
function LongMap.place(self: LongMap, hi: number, lo: number): number
	local productHi = Long.mul(hi, bit32.bxor(lo, hi), GOLDEN_HI, GOLDEN_LO)
	return bit32.rshift(productHi, self.shift - 32)
end

-- The key's index (from 0) if it is in the table, or -(index + 1) of the empty slot its search ended at.
@native
local function locateKey(self: LongMap, hi: number, lo: number): number
	local keyTable, mask = self.keyTable, self.mask
	local i = self:place(hi, lo)
	while true do
		local otherHi, otherLo = keyAt(keyTable, i)
		if otherHi == 0 and otherLo == 0 then
			return -(i + 1) -- Empty space is available.
		end
		if otherHi == hi and otherLo == lo then
			return i -- Same key was found.
		end
		i = bit32.band(i + 1, mask)
	end
end

-- Returns the old value associated with the specified key, or nil.
function LongMap.put(self: LongMap, hi: number, lo: number, value: any): any
	if hi == 0 and lo == 0 then
		local oldValue = self.zeroValue
		self.zeroValue = value
		if not self.hasZeroValue then
			self.hasZeroValue = true
			self.size += 1
		end
		return oldValue
	end
	local i = locateKey(self, hi, lo)
	if i >= 0 then -- Existing key was found.
		local oldValue = self.valueTable[i + 1]
		self.valueTable[i + 1] = value
		return oldValue
	end
	i = -(i + 1) -- Empty space was found.
	setKey(self.keyTable, i, hi, lo)
	self.valueTable[i + 1] = value
	self.size += 1
	if self.size >= self.threshold then
		self:resize((self.mask + 1) * 2)
	end
	return nil
end

-- Puts value if the key has none. Returns the key's value if it had one, else nil.
function LongMap.putMissing(self: LongMap, hi: number, lo: number, value: any): any
	if hi == 0 and lo == 0 then
		local oldValue = self.zeroValue
		if not self.hasZeroValue then
			self.zeroValue = value
			self.hasZeroValue = true
			self.size += 1
		end
		return oldValue
	end
	local i = locateKey(self, hi, lo)
	if i >= 0 then
		return self.valueTable[i + 1] -- Existing key was found.
	end
	i = -(i + 1) -- Empty space was found.
	setKey(self.keyTable, i, hi, lo)
	self.valueTable[i + 1] = value
	self.size += 1
	if self.size >= self.threshold then
		self:resize((self.mask + 1) * 2)
	end
	return nil
end

-- Puts all of another LongMap's entries, its key 0 first.
function LongMap.putAll(self: LongMap, map: LongMap)
	self:ensureCapacity(map.size)
	if map.hasZeroValue then
		self:put(0, 0, map.zeroValue)
	end
	local keyTable, valueTable = map.keyTable, map.valueTable
	for i = 0, map.mask do
		if occupied(keyTable, i) then
			local hi, lo = keyAt(keyTable, i)
			self:put(hi, lo, valueTable[i + 1])
		end
	end
end

-- Java's private putResize: puts an entry whose key is known to be absent, during a resize.
local function putResize(self: LongMap, hi: number, lo: number, value: any)
	local keyTable, mask = self.keyTable, self.mask
	local i = self:place(hi, lo)
	while true do
		if not occupied(keyTable, i) then
			setKey(keyTable, i, hi, lo)
			self.valueTable[i + 1] = value
			return
		end
		i = bit32.band(i + 1, mask)
	end
end

-- get(hi, lo): the key's value, or nil if the map has no such key. get(hi, lo, defaultValue): defaultValue in its
-- place.
@native
function LongMap.get(self: LongMap, hi: number, lo: number, ...: any): any
	local defaultValue = if select("#", ...) > 0 then ... else nil
	if hi == 0 and lo == 0 then
		return if self.hasZeroValue then self.zeroValue else defaultValue
	end
	local i = locateKey(self, hi, lo)
	return if i >= 0 then self.valueTable[i + 1] else defaultValue
end

-- Java's backward shift: empties slot i, moving later entries of the same run back over it so every key stays
-- reachable from where its search starts. Returns the slot left empty.
local function shiftBack(self: LongMap, i: number): number
	local keyTable, valueTable, mask = self.keyTable, self.valueTable, self.mask
	local nextSlot = bit32.band(i + 1, mask)
	local hi, lo = keyAt(keyTable, nextSlot)
	while hi ~= 0 or lo ~= 0 do
		local placement = self:place(hi, lo)
		if bit32.band(nextSlot - placement, mask) > bit32.band(i - placement, mask) then
			setKey(keyTable, i, hi, lo)
			valueTable[i + 1] = valueTable[nextSlot + 1]
			i = nextSlot
		end
		nextSlot = bit32.band(nextSlot + 1, mask)
		hi, lo = keyAt(keyTable, nextSlot)
	end
	setKey(keyTable, i, 0, 0)
	valueTable[i + 1] = nil
	return i
end

-- Removes the key's entry and returns its value, or nil if it had none.
function LongMap.remove(self: LongMap, hi: number, lo: number): any
	if hi == 0 and lo == 0 then
		if not self.hasZeroValue then
			return nil
		end
		self.hasZeroValue = false
		local oldValue = self.zeroValue
		self.zeroValue = nil
		self.size -= 1
		return oldValue
	end
	local i = locateKey(self, hi, lo)
	if i < 0 then
		return nil
	end
	local oldValue = self.valueTable[i + 1]
	shiftBack(self, i)
	self.size -= 1
	return oldValue
end

-- Calls iterator with each value: the key 0's first, then the tables' from the last slot down, skipping nil ones.
function LongMap.eachValue(self: LongMap, iterator: (any) -> ())
	-- The table as it is now, whatever the first call does to the map.
	local valueTable, length = self.valueTable, self.mask + 1
	if self.hasZeroValue then
		iterator(self.zeroValue)
	end
	for i = length, 1, -1 do
		local value = valueTable[i]
		if value ~= nil then
			iterator(value)
		end
	end
end

function LongMap.notEmpty(self: LongMap): boolean
	return self.size > 0
end

function LongMap.isEmpty(self: LongMap): boolean
	return self.size == 0
end

-- Reduces the size of the backing arrays to be the specified capacity / loadFactor, or less. If the capacity is
-- already less, nothing is done. If the map contains more items than the specified capacity, the next highest power
-- of two capacity is used instead.
function LongMap.shrink(self: LongMap, maximumCapacity: number)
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
function LongMap.clear(self: LongMap, maximumCapacity: number?)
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
	for i = 1, 2 * (self.mask + 1) do
		keyTable[i] = 0
	end
	table.clear(self.valueTable)
	self.zeroValue = nil
	self.hasZeroValue = false
end

-- Whether some key has value: by equals, or by identity if identity is true. Searches every slot, so it is slow.
function LongMap.containsValue(self: LongMap, value: any, identity: boolean): boolean
	local keyTable, valueTable = self.keyTable, self.valueTable
	if value == nil then
		if self.hasZeroValue and self.zeroValue == nil then
			return true
		end
		for i = self.mask, 0, -1 do
			if occupied(keyTable, i) and valueTable[i + 1] == nil then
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

function LongMap.containsKey(self: LongMap, hi: number, lo: number): boolean
	if hi == 0 and lo == 0 then
		return self.hasZeroValue
	end
	return locateKey(self, hi, lo) >= 0
end

-- The key of some entry with value, by equals or by identity, as hi, lo, or notFound. Searches every slot, so it is
-- slow.
function LongMap.findKey(
	self: LongMap,
	value: any,
	identity: boolean,
	notFoundHi: number,
	notFoundLo: number
): (number, number)
	local keyTable, valueTable = self.keyTable, self.valueTable
	if value == nil then
		if self.hasZeroValue and self.zeroValue == nil then
			return 0, 0
		end
		for i = self.mask, 0, -1 do
			if occupied(keyTable, i) and valueTable[i + 1] == nil then
				return keyAt(keyTable, i)
			end
		end
	elseif identity then
		if rawequal(value, self.zeroValue) then
			return 0, 0
		end
		for i = self.mask, 0, -1 do
			if rawequal(valueTable[i + 1], value) then
				return keyAt(keyTable, i)
			end
		end
	else
		if self.hasZeroValue and Obj.equals(value, self.zeroValue) then
			return 0, 0
		end
		for i = self.mask, 0, -1 do
			if Obj.equals(value, valueTable[i + 1]) then
				return keyAt(keyTable, i)
			end
		end
	end
	return notFoundHi, notFoundLo
end

-- Increases the size of the backing array to accommodate the specified number of additional items / loadFactor.
-- Useful before adding many items to avoid multiple backing array resizes.
function LongMap.ensureCapacity(self: LongMap, additionalCapacity: number)
	local size = tableSize(self.size + additionalCapacity, self.loadFactor)
	if self.mask + 1 < size then
		self:resize(size)
	end
end

-- New tables of newSize slots, the entries placed again in the old tables' order. Java's is private.
function LongMap.resize(self: LongMap, newSize: number)
	local oldCapacity = self.mask + 1
	self.threshold = Num.toInt(f32(newSize * self.loadFactor))
	self.mask = newSize - 1
	self.shift = leadingZeros(self.mask)
	local oldKeyTable, oldValueTable = self.keyTable, self.valueTable
	self.keyTable = table.create(2 * newSize, 0)
	self.valueTable = table.create(newSize)
	if self.size > 0 then
		for i = 0, oldCapacity - 1 do
			if occupied(oldKeyTable, i) then
				local hi, lo = keyAt(oldKeyTable, i)
				putResize(self, hi, lo, oldValueTable[i + 1])
			end
		end
	end
end

-- Java's hashCode: the size, the key 0's value's hash, and each other key times 31 plus its value's hash. Java adds
-- key * 31, a long, to an int, so only the product's low half counts: the key's low half times 31.
function LongMap.hashCode(self: LongMap): number
	local h = self.size
	if self.hasZeroValue and self.zeroValue ~= nil then
		h = Num.int32(h + Obj.hashCode(self.zeroValue))
	end
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = 0, self.mask do
		if occupied(keyTable, i) then
			h = Num.int32(h + Num.imul(keyTable[2 * i + 1], 31))
			local value = valueTable[i + 1]
			if value ~= nil then
				h = Num.int32(h + Obj.hashCode(value))
			end
		end
	end
	return h
end

-- Java's equals: another LongMap of the same size that maps each of these keys to an equal value.
function LongMap.equals(self: LongMap, obj: any): boolean
	if rawequal(obj, self) then
		return true
	end
	if not LongMap.instanceOf(obj) then
		return false
	end
	local other = obj :: LongMap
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
	for i = 0, self.mask do
		if occupied(keyTable, i) then
			local hi, lo = keyAt(keyTable, i)
			local value = valueTable[i + 1]
			if value == nil then
				if other:get(hi, lo, ObjectMap.dummy) ~= nil then
					return false
				end
			elseif not Obj.equals(value, other:get(hi, lo)) then
				return false
			end
		end
	end
	return true
end

-- As equals, comparing values by identity.
function LongMap.equalsIdentity(self: LongMap, obj: any): boolean
	if rawequal(obj, self) then
		return true
	end
	if not LongMap.instanceOf(obj) then
		return false
	end
	local other = obj :: LongMap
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
	for i = 0, self.mask do
		if occupied(keyTable, i) then
			local hi, lo = keyAt(keyTable, i)
			if not rawequal(valueTable[i + 1], other:get(hi, lo, ObjectMap.dummy)) then
				return false
			end
		end
	end
	return true
end

-- "[0=a, 5=b]": the key 0 first if the map holds it, then the tables from the last slot down, as Java's.
function LongMap.toString(self: LongMap): string
	if self.size == 0 then
		return "[]"
	end
	local parts = {}
	if self.hasZeroValue then
		table.insert(parts, "0=" .. Obj.toString(self.zeroValue))
	end
	local keyTable, valueTable = self.keyTable, self.valueTable
	for i = self.mask, 0, -1 do
		if occupied(keyTable, i) then
			table.insert(parts, `{Long.toDecimal(keyAt(keyTable, i))}={Obj.toString(valueTable[i + 1])}`)
		end
	end
	return "[" .. table.concat(parts, ", ") .. "]"
end

LongMap.__tostring = function(self: LongMap): string
	return self:toString()
end

function LongMap.iterator(self: LongMap): any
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
function LongMap.entries(self: LongMap): any
	return handOut(self, Entries, "entries1", "entries2")
end

-- An iterator over the values.
function LongMap.values(self: LongMap): any
	return handOut(self, Values, "values1", "values2")
end

-- An iterator over the keys.
function LongMap.keys(self: LongMap): any
	return handOut(self, Keys, "keys1", "keys2")
end

function MapIterator.new(class: any, map: LongMap): any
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
		if occupied(keyTable, self.nextIndex) then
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

function Entries.new(map: LongMap): any
	local self = MapIterator.new(Entries, map)
	self.entry = Entry.new()
	return self
end

function Entries.next(self: MapIterator): Entry
	local index = advance(self)
	local entry = self.entry :: Entry
	if index == INDEX_ZERO then
		entry.keyHi, entry.keyLo = 0, 0
		entry.value = self.map.zeroValue
	else
		entry.keyHi, entry.keyLo = keyAt(self.map.keyTable, index)
		entry.value = self.map.valueTable[index + 1]
	end
	return entry
end

Entries.hasNext = hasNext

function Entries.iterator(self: MapIterator): MapIterator
	return self
end

Entries.__iter = iterate

function Values.new(map: LongMap): any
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
function Values.toSeq(self: MapIterator): any
	local array = Seq.new(true, self.map.size)
	while self.hasNextField do
		array:add((self :: any):next())
	end
	return array
end

Values.__iter = iterate

function Keys.new(map: LongMap): any
	return MapIterator.new(Keys, map)
end

-- The next key, as hi, lo.
function Keys.next(self: MapIterator): (number, number)
	local index = advance(self)
	if index == INDEX_ZERO then
		return 0, 0
	end
	return keyAt(self.map.keyTable, index)
end

-- The keys not yet returned, added to array, or to a new LongSeq.
function Keys.toSeq(self: MapIterator, array: any?): any
	local out: any = if array then array else LongSeq.new(true, self.map.size)
	while self.hasNextField do
		out:add((self :: any):next())
	end
	return out
end

-- for _, entry in map: Java's for-each, through entries(). The first value is the entry's slot, -1 for the key 0.
function LongMap.__iter(self: LongMap)
	return iterate(self:entries())
end

return LongMap
