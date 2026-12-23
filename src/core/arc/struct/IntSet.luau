--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/struct/IntSet.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: translated to Luau.

-- An unordered set that uses int keys. This implementation uses linear probing with the backward shift algorithm for
-- removal. Hashcodes are rehashed using Fibonacci hashing, instead of the more common power-of-two mask, to better
-- distribute poor hashCodes (see Malte Skarupke's blog post). Linear probing continues to work even when all
-- hashCodes collide, just more slowly.
-- @author Nathan Sweet
-- @author Tommy Ettinger
--
-- The translation:
-- - keyTable is a Luau array of mask + 1 ints, 0 where a slot is empty, as Java's is: Java's keyTable[i] is
--   keyTable[i + 1]. The key 0 isn't kept in the table: hasZeroValue says whether the set holds it. Keys are placed
--   as ObjectSet places an Integer, so a set's keys sit, and iterate, in the order Java's would.
-- - IntSet.new(): capacity 51 and load factor 0.8. new(initialCapacity, loadFactor?), and new(set), a copy.
--   The static with(int...) takes the keys: IntSet.with(1, 2).
-- - addAll takes an IntSeq (with an optional offset and length), a Luau array of ints (likewise; Java's varargs
--   addAll(1, 2) is addAll({1, 2})) or another IntSet. clear takes an optional maximumCapacity.
-- - iterator() is Java's: each set keeps two IntSetIterators and hands them out in turn, so one used after the other
--   was handed out errors "#iterator() cannot be used nested.", as Java's does. Its public field hasNext is Java's, as
--   IntSetIterator has no method of that name. Java's IntSet isn't Iterable, so neither is this one.
local IntSeq = require("./IntSeq")
local Num = require("../../java/Num")
local ObjectSet = require("./ObjectSet")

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
-- IntSetIterator's indices: no key returned yet, and the key 0, which is before the table.
local INDEX_ILLEGAL, INDEX_ZERO = -2, -1

local IntSet = {}
IntSet.__index = IntSet

-- IntSetIterator, Java's IntSet.IntSetIterator.
local IntSetIterator = {}
IntSetIterator.__index = IntSetIterator
IntSet.IntSetIterator = IntSetIterator

type Fields = {
	size: number,
	keyTable: { number },
	hasZeroValue: boolean,
	loadFactor: number,
	threshold: number,
	shift: number,
	mask: number,
	iterator1: any,
	iterator2: any,
}

export type IntSet = typeof(setmetatable({} :: Fields, IntSet))

type IteratorFields = {
	hasNext: boolean,
	set: IntSet,
	nextIndex: number,
	currentIndex: number,
	valid: boolean,
}

export type IntSetIterator = typeof(setmetatable({} :: IteratorFields, IntSetIterator))

-- Long.numberOfLeadingZeros of a positive int mask.
local function leadingZeros(mask: number): number
	return 32 + bit32.countlz(mask)
end

-- Java's x instanceof IntSet.
function IntSet.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while class ~= nil do
		if rawequal(class, IntSet) then
			return true
		end
		class = if type(class) == "table" then getmetatable(class) else nil
	end
	return false
end

-- IntSet.new(): capacity 51, load factor 0.8. new(initialCapacity, loadFactor?): a set that holds initialCapacity
-- keys before it grows. new(set): a copy, its table the same size.
function IntSet.new(a: any?, loadFactor: number?): IntSet
	if IntSet.instanceOf(a) then
		local set = a :: IntSet
		local self = IntSet.new(Num.toInt(f32((set.mask + 1) * set.loadFactor)), set.loadFactor)
		if set.mask > self.mask then
			error(`arraycopy: last destination index {set.mask + 1} out of bounds for int[{self.mask + 1}]`, 2)
		end
		table.move(set.keyTable, 1, set.mask + 1, 1, self.keyTable)
		self.size = set.size
		self.hasZeroValue = set.hasZeroValue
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
		hasZeroValue = false,
		loadFactor = load,
		threshold = Num.toInt(f32(size * load)),
		shift = leadingZeros(mask),
		mask = mask,
		iterator1 = nil,
		iterator2 = nil,
	}
	return setmetatable(self :: Fields, IntSet)
end

-- A set of the given keys, sized for them.
function IntSet.with(...: number): IntSet
	local array = { ... }
	local set = IntSet.new(#array)
	set:addAll(array)
	return set
end

-- Calls cons with each key, in the set's order.
function IntSet.each(self: IntSet, cons: (number) -> ())
	local iter = self:iterator()
	while iter.hasNext do
		cons(iter:next())
	end
end

-- Where key's search starts, from 0: its hash, spread by Fibonacci hashing over the table.
function IntSet.place(self: IntSet, item: number): number
	return fibonacci(item, self.shift)
end

-- The key's index (from 0) if it is in the table, or -(index + 1) of the empty slot its search ended at.
local function locateKey(self: IntSet, key: number): number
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

-- Returns true if the key was not already in the set.
function IntSet.add(self: IntSet, key: number): boolean
	if key == 0 then
		if self.hasZeroValue then
			return false
		end
		self.hasZeroValue = true
		self.size += 1
		return true
	end
	local i = locateKey(self, key)
	if i >= 0 then
		return false -- Existing key was found.
	end
	i = -(i + 1) -- Empty space was found.
	self.keyTable[i + 1] = key
	self.size += 1
	if self.size >= self.threshold then
		self:resize((self.mask + 1) * 2)
	end
	return true
end

-- addAll(intSeq) and addAll(intSeq, offset, length): an IntSeq's items. addAll(array) and addAll(array, offset,
-- length): a Luau array's, offset from 0. addAll(set): another IntSet's keys.
function IntSet.addAll(self: IntSet, a: any, offset: number?, length: number?)
	if IntSet.instanceOf(a) then
		local set = a :: IntSet
		self:ensureCapacity(set.size)
		if set.hasZeroValue then
			self:add(0)
		end
		local keyTable = set.keyTable
		for i = 1, set.mask + 1 do
			local key = keyTable[i]
			if key ~= 0 then
				self:add(key)
			end
		end
		return
	elseif IntSeq.instanceOf(a) then
		if offset ~= nil then
			if offset + (length :: number) > a.size then
				error(`offset + length must be <= size: {offset} + {length} <= {a.size}`, 2)
			end
			self:addAll(a.items, offset, length)
		else
			self:addAll(a.items, 0, a.size)
		end
		return
	end
	local array = a :: { number }
	local from = offset or 0
	local n = length or #array
	self:ensureCapacity(n)
	for i = from + 1, from + n do
		self:add(array[i])
	end
end

-- Java's private addResize: puts a key known to be absent, during a resize.
local function addResize(self: IntSet, key: number)
	local keyTable, mask = self.keyTable, self.mask
	local i = fibonacci(key, self.shift)
	while true do
		if keyTable[i + 1] == 0 then
			keyTable[i + 1] = key
			return
		end
		i = bit32.band(i + 1, mask)
	end
end

-- Java's backward shift: empties slot i, moving later keys of the same run back over it so every key stays
-- reachable from where its search starts. Returns the slot left empty.
local function shiftBack(self: IntSet, i: number): number
	local keyTable, mask = self.keyTable, self.mask
	local nextSlot = bit32.band(i + 1, mask)
	local key = keyTable[nextSlot + 1]
	while key ~= 0 do
		local placement = fibonacci(key, self.shift)
		if bit32.band(nextSlot - placement, mask) > bit32.band(i - placement, mask) then
			keyTable[i + 1] = key
			i = nextSlot
		end
		nextSlot = bit32.band(nextSlot + 1, mask)
		key = keyTable[nextSlot + 1]
	end
	keyTable[i + 1] = 0
	return i
end

-- Returns true if the key was removed.
function IntSet.remove(self: IntSet, key: number): boolean
	if key == 0 then
		if not self.hasZeroValue then
			return false
		end
		self.hasZeroValue = false
		self.size -= 1
		return true
	end
	local i = locateKey(self, key)
	if i < 0 then
		return false
	end
	shiftBack(self, i)
	self.size -= 1
	return true
end

function IntSet.notEmpty(self: IntSet): boolean
	return self.size > 0
end

function IntSet.isEmpty(self: IntSet): boolean
	return self.size == 0
end

-- Reduces the size of the backing arrays to be the specified capacity / loadFactor, or less. If the capacity is
-- already less, nothing is done. If the set contains more items than the specified capacity, the next highest power
-- of two capacity is used instead.
function IntSet.shrink(self: IntSet, maximumCapacity: number)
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

-- clear(): removes every key. clear(maximumCapacity): also shrinks the table to hold maximumCapacity keys, if it
-- is larger.
function IntSet.clear(self: IntSet, maximumCapacity: number?)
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
	self.size = 0
	local keyTable = self.keyTable
	for i = 1, self.mask + 1 do
		keyTable[i] = 0
	end
	self.hasZeroValue = false
end

function IntSet.contains(self: IntSet, key: number): boolean
	if key == 0 then
		return self.hasZeroValue
	end
	return locateKey(self, key) >= 0
end

-- 0 if the set holds it, else the key in the lowest slot.
function IntSet.first(self: IntSet): number
	if self.hasZeroValue then
		return 0
	end
	local keyTable = self.keyTable
	for i = 1, self.mask + 1 do
		if keyTable[i] ~= 0 then
			return keyTable[i]
		end
	end
	error("IntSet is empty.", 2)
end

-- Increases the size of the backing array to accommodate the specified number of additional items / loadFactor.
-- Useful before adding many items to avoid multiple backing array resizes.
function IntSet.ensureCapacity(self: IntSet, additionalCapacity: number)
	local size = tableSize(self.size + additionalCapacity, self.loadFactor)
	if self.mask + 1 < size then
		self:resize(size)
	end
end

-- A new table of newSize slots, its keys placed again in the old table's order. Java's is private.
function IntSet.resize(self: IntSet, newSize: number)
	local oldCapacity = self.mask + 1
	self.threshold = Num.toInt(f32(newSize * self.loadFactor))
	self.mask = newSize - 1
	self.shift = leadingZeros(self.mask)
	local oldKeyTable = self.keyTable
	self.keyTable = table.create(newSize, 0)
	if self.size > 0 then
		for i = 1, oldCapacity do
			local key = oldKeyTable[i]
			if key ~= 0 then
				addResize(self, key)
			end
		end
	end
end

-- Java's hashCode: the size plus every key in the table (0 adds nothing).
function IntSet.hashCode(self: IntSet): number
	local h = self.size
	local keyTable = self.keyTable
	for i = 1, self.mask + 1 do
		local key = keyTable[i]
		if key ~= 0 then
			h = Num.int32(h + key)
		end
	end
	return h
end

-- Java's equals: another IntSet of the same size, with 0 or without it as this one, that contains each of these
-- keys.
function IntSet.equals(self: IntSet, obj: any): boolean
	if not IntSet.instanceOf(obj) then
		return false
	end
	local other = obj :: IntSet
	if other.size ~= self.size then
		return false
	end
	if other.hasZeroValue ~= self.hasZeroValue then
		return false
	end
	local keyTable = self.keyTable
	for i = 1, self.mask + 1 do
		if keyTable[i] ~= 0 and not other:contains(keyTable[i]) then
			return false
		end
	end
	return true
end

-- "[0, 5, 3]": 0 first if the set holds it, then the table from the last slot down, as Java's.
function IntSet.toString(self: IntSet): string
	if self.size == 0 then
		return "[]"
	end
	local parts = {}
	if self.hasZeroValue then
		table.insert(parts, "0")
	end
	local keyTable = self.keyTable
	for i = self.mask + 1, 1, -1 do
		local key = keyTable[i]
		if key ~= 0 then
			table.insert(parts, string.format("%d", key))
		end
	end
	return "[" .. table.concat(parts, ", ") .. "]"
end

IntSet.__tostring = function(self: IntSet): string
	return self:toString()
end

-- One of the set's two iterators, reset, the other marked invalid.
function IntSet.iterator(self: IntSet): IntSetIterator
	if self.iterator1 == nil then
		self.iterator1 = IntSetIterator.new(self)
		self.iterator2 = IntSetIterator.new(self)
	end
	if not self.iterator1.valid then
		self.iterator1:reset()
		self.iterator1.valid = true
		self.iterator2.valid = false
		return self.iterator1
	end
	self.iterator2:reset()
	self.iterator2.valid = true
	self.iterator1.valid = false
	return self.iterator2
end

function IntSetIterator.new(set: IntSet): IntSetIterator
	local self = setmetatable(
		{
			hasNext = false,
			set = set,
			nextIndex = INDEX_ZERO,
			currentIndex = INDEX_ILLEGAL,
			valid = true,
		} :: IteratorFields,
		IntSetIterator
	)
	self:reset()
	return self
end

function IntSetIterator.reset(self: IntSetIterator)
	self.currentIndex = INDEX_ILLEGAL
	self.nextIndex = INDEX_ZERO
	if self.set.hasZeroValue then
		self.hasNext = true
	else
		self:findNextIndex()
	end
end

function IntSetIterator.findNextIndex(self: IntSetIterator)
	local keyTable = self.set.keyTable
	local n = self.set.mask + 1
	self.nextIndex += 1
	while self.nextIndex < n do
		if keyTable[self.nextIndex + 1] ~= 0 then
			self.hasNext = true
			return
		end
		self.nextIndex += 1
	end
	self.hasNext = false
end

-- Removes the key next last returned.
function IntSetIterator.remove(self: IntSetIterator)
	local i = self.currentIndex
	if i == INDEX_ZERO and self.set.hasZeroValue then
		self.set.hasZeroValue = false
	elseif i < 0 then
		error("next must be called before remove.", 2)
	else
		i = shiftBack(self.set, i)
		if i ~= self.currentIndex then
			self.nextIndex -= 1
		end
	end
	self.currentIndex = INDEX_ILLEGAL
	self.set.size -= 1
end

function IntSetIterator.next(self: IntSetIterator): number
	if not self.hasNext then
		error("NoSuchElementException", 2)
	end
	if not self.valid then
		error("#iterator() cannot be used nested.", 2)
	end
	local key = if self.nextIndex == INDEX_ZERO then 0 else self.set.keyTable[self.nextIndex + 1]
	self.currentIndex = self.nextIndex
	self:findNextIndex()
	return key
end

-- The keys not yet returned, as a new IntSeq.
function IntSetIterator.toArray(self: IntSetIterator): any
	local array = IntSeq.new(true, self.set.size)
	while self.hasNext do
		array:add(self:next())
	end
	return array
end

return IntSet
