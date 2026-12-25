--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/ObjectSet.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: translated to Luau; Java's long hash multiply in halves.

-- An unordered set where the keys are objects. Null keys are not allowed. No allocation is done except when growing
-- the table size.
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
-- - keyTable is a Luau array of mask + 1 slots, nil where Java's holds null: Java's keyTable[i] is keyTable[i + 1],
--   and keyTable.length is mask + 1. Keys hash and compare as Java's hashCode and equals would (src/core/java/Obj.luau),
--   so a set's keys sit, and iterate, in the order Java's would.
-- - place(key) is Java's (int)(key.hashCode() * 0x9E3779B97F4A7C15L >>> shift). Arc's other hash collections place
--   their keys the same way, so the multiply is ObjectSet.fibonacci(hash, shift), which isn't Java's.
-- - ObjectSet.new(): capacity 51 and load factor 0.8. new(initialCapacity, loadFactor?), and new(set), a copy.
--   The static with(T...) takes the keys: ObjectSet.with(a, b). Its Seq overload is withSeq.
-- - addAll takes a Seq (with an optional offset and length), a Luau array (likewise; Java's varargs addAll(a, b) is
--   addAll({a, b})) or another ObjectSet. removeAll takes a Seq or a Luau array. clear takes an optional
--   maximumCapacity.
-- - iterator() is Java's: each set keeps two iterators and hands them out in turn, so a loop nested in another over
--   the same set errors "#iterator() cannot be used nested.", as Java's does. Its public field hasNext is
--   hasNextField, since a Luau table can't have a field and a method of one name. for _, key in set iterates as
--   Java's for-each does.
local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")

local f32 = Num.f32

-- ObjectSet.toSeq and addAll need Seq, and Seq's asSet needs ObjectSet, so ObjectSet requires Seq when it first needs
-- it.
local Seq: any
local function getSeq(): any
	Seq = Seq or (require :: any)("./Seq")
	return Seq
end

local TWO32 = 4294967296
local LOAD_FACTOR = f32(0.8)

local ObjectSet = {}
ObjectSet.__index = ObjectSet

-- ObjectSetIterator, Java's ObjectSet.ObjectSetIterator.
local ObjectSetIterator = {}
ObjectSetIterator.__index = ObjectSetIterator
ObjectSet.ObjectSetIterator = ObjectSetIterator

type Fields = {
	size: number,
	keyTable: { any },
	loadFactor: number,
	threshold: number,
	shift: number,
	mask: number,
	iterator1: any,
	iterator2: any,
}

export type ObjectSet = typeof(setmetatable({} :: Fields, ObjectSet))

type IteratorFields = {
	hasNextField: boolean,
	set: ObjectSet,
	nextIndex: number,
	currentIndex: number,
	valid: boolean,
}

export type ObjectSetIterator = typeof(setmetatable({} :: IteratorFields, ObjectSetIterator))

-- Java's (int)(hash * 0x9E3779B97F4A7C15L >>> shift), for an int hash and a shift from 33 to 63: the high word of
-- the long product, shifted. The product's low word never reaches the result, so this sums the high word's parts: what
-- hash * 0x7F4A7C15 carries into it, and hash * 0x9E3779B9. The hash is split in 16-bit halves, the upper one signed, so
-- no partial product passes 2^53. The maps with int keys have a copy, which the compiler inlines there.
@native
function ObjectSet.fibonacci(hash: number, shift: number): number
	local a1, a0 = hash // 65536, hash % 65536
	local carry = (a1 * 0x7F4A7C15 + a0 * 0x7F4A7C15 // 65536) // 65536
	return bit32.rshift((carry + a1 * 0x9E3779B9 % 65536 * 65536 + a0 * 0x9E3779B9) % TWO32, shift - 32)
end

-- Java's static tableSize: the power of two a table needs to hold capacity keys under loadFactor.
function ObjectSet.tableSize(capacity: number, loadFactor: number): number
	if capacity < 0 then
		error(`capacity must be >= 0: {capacity}`, 2)
	end
	local tableSize = Mathf.nextPowerOfTwo(math.max(2, Num.toInt(math.ceil(f32(f32(capacity) / loadFactor)))))
	if tableSize > 2 ^ 30 then
		error(`The required capacity is too large: {capacity}`, 2)
	end
	return tableSize
end

local tableSize = ObjectSet.tableSize

-- Java's x instanceof ObjectSet: x's class is ObjectSet or a class that extends it.
function ObjectSet.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while class ~= nil do
		if rawequal(class, ObjectSet) then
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

-- ObjectSet.new(): capacity 51, load factor 0.8. new(initialCapacity, loadFactor?): a set that holds
-- initialCapacity keys before it grows. new(set): a copy, its table the same size.
function ObjectSet.new(a: any?, loadFactor: number?): ObjectSet
	if ObjectSet.instanceOf(a) then
		local set = a :: ObjectSet
		local self = ObjectSet.new(Num.toInt(f32((set.mask + 1) * set.loadFactor)), set.loadFactor)
		if set.mask > self.mask then
			error(`arraycopy: last destination index {set.mask + 1} out of bounds for length {self.mask + 1}`, 2)
		end
		table.move(set.keyTable, 1, set.mask + 1, 1, self.keyTable)
		self.size = set.size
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
		loadFactor = load,
		threshold = Num.toInt(f32(size * load)),
		shift = leadingZeros(mask),
		mask = mask,
		iterator1 = nil,
		iterator2 = nil,
	}
	return setmetatable(self :: Fields, ObjectSet)
end

-- A set of the given keys.
function ObjectSet.with(...: any): ObjectSet
	local set = ObjectSet.new()
	set:addAll(table.pack(...))
	return set
end

-- A set of a Seq's items. Java's with(Seq).
function ObjectSet.withSeq(array: any): ObjectSet
	local set = ObjectSet.new()
	set:addAll(array)
	return set
end

-- A new set with these keys, made as new ObjectSet() is and filled by add.
function ObjectSet.copy(self: ObjectSet): ObjectSet
	local result = ObjectSet.new()
	result:addAll(self)
	return result
end

-- A new set of the keys predicate keeps, in this set's order.
function ObjectSet.select(self: ObjectSet, predicate: (any) -> boolean): ObjectSet
	local arr = ObjectSet.new()
	for _, t in self do
		if predicate(t) then
			arr:add(t)
		end
	end
	return arr
end

-- The keys, as a new Seq.
function ObjectSet.toSeq(self: ObjectSet): any
	return self:iterator():toSeq()
end

function ObjectSet.each(self: ObjectSet, cons: (any) -> ())
	for _, t in self do
		cons(t)
	end
end

-- The first key predicate accepts, or nil.
function ObjectSet.find(self: ObjectSet, predicate: (any) -> boolean): any
	for _, t in self do
		if predicate(t) then
			return t
		end
	end
	return nil
end

-- Where key's search starts, from 0: its hash, spread by Fibonacci hashing over the table.
function ObjectSet.place(self: ObjectSet, item: any): number
	return ObjectSet.fibonacci(Obj.hashCode(item), self.shift)
end

-- The key's index (from 0) if it is in the table, or -(index + 1) of the empty slot its search ended at.
function ObjectSet.locateKey(self: ObjectSet, key: any): number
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

function ObjectSet.any(self: ObjectSet): boolean
	return self.size > 0
end

-- Returns true if the key was not already in the set. If this set already contains the key, the call leaves the set
-- unchanged and returns false.
function ObjectSet.add(self: ObjectSet, key: any): boolean
	if key == nil then
		return false
	end
	local i = self:locateKey(key)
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

-- Java's addAll(T[], int, int): the keys at from and after, n of them, of an array of the given length.
local function addRange(self: ObjectSet, array: { any }, from: number, n: number, arrayLength: number): boolean
	self:ensureCapacity(n)
	local oldSize = self.size
	for i = from, from + n - 1 do
		if i < 0 or i >= arrayLength then
			error(`ArrayIndexOutOfBoundsException: Index {i} out of bounds for length {arrayLength}`, 0)
		end
		local value = array[i + 1]
		if value ~= nil then
			self:add(value)
		end
	end
	return oldSize ~= self.size
end

-- addAll(seq) and addAll(seq, offset, length): a Seq's items. addAll(array) and addAll(array, offset, length): a Luau
-- array's (whose n, if set, counts its nils), offset from 0; returns whether the set changed. addAll(set): another ObjectSet's keys.
function ObjectSet.addAll(self: ObjectSet, a: any, offset: number?, length: number?): boolean?
	if ObjectSet.instanceOf(a) then
		local set = a :: ObjectSet
		self:ensureCapacity(set.size)
		local keyTable = set.keyTable
		for i = 1, set.mask + 1 do
			local key = keyTable[i]
			if key ~= nil then
				self:add(key)
			end
		end
		return nil
	elseif getSeq().instanceOf(a) then
		if offset ~= nil then
			if offset + (length :: number) > a.size then
				error(`offset + length must be <= size: {offset} + {length} <= {a.size}`, 2)
			end
			addRange(self, a.items, offset, length :: number, a.capacity)
		else
			addRange(self, a.items, 0, a.size, a.capacity)
		end
		return nil
	end
	local array = a :: { any }
	local arrayLength = (array :: any).n or #array
	return addRange(self, array, offset or 0, length or arrayLength, arrayLength)
end

-- Java's private addResize: puts a key known to be absent, during a resize.
local function addResize(self: ObjectSet, key: any)
	local keyTable, mask = self.keyTable, self.mask
	local i = self:place(key)
	while true do
		if keyTable[i + 1] == nil then
			keyTable[i + 1] = key
			return
		end
		i = bit32.band(i + 1, mask)
	end
end

-- removeAll(array) and removeAll(array, offset, length): a Luau array's keys, offset from 0. removeAll(seq): a
-- Seq's items.
function ObjectSet.removeAll(self: ObjectSet, a: any, offset: number?, length: number?)
	if getSeq().instanceOf(a) then
		self:removeAll(a.items, 0, a.size)
		return
	end
	local array = a :: { any }
	local from = offset or 0
	for i = from + 1, from + (length or #array) do
		self:remove(array[i])
	end
end

-- Java's backward shift: empties slot i, moving later keys of the same run back over it so every key stays
-- reachable from where its search starts. Returns the slot left empty.
local function shiftBack(self: ObjectSet, i: number): number
	local keyTable, mask = self.keyTable, self.mask
	local nextSlot = bit32.band(i + 1, mask)
	local key = keyTable[nextSlot + 1]
	while key ~= nil do
		local placement = self:place(key)
		if bit32.band(nextSlot - placement, mask) > bit32.band(i - placement, mask) then
			keyTable[i + 1] = key
			i = nextSlot
		end
		nextSlot = bit32.band(nextSlot + 1, mask)
		key = keyTable[nextSlot + 1]
	end
	keyTable[i + 1] = nil
	return i
end

-- Returns true if the key was removed.
function ObjectSet.remove(self: ObjectSet, key: any): boolean
	local i = self:locateKey(key)
	if i < 0 then
		return false
	end
	shiftBack(self, i)
	self.size -= 1
	return true
end

function ObjectSet.notEmpty(self: ObjectSet): boolean
	return self.size > 0
end

function ObjectSet.isEmpty(self: ObjectSet): boolean
	return self.size == 0
end

-- Reduces the size of the backing arrays to be the specified capacity / loadFactor, or less. If the capacity is
-- already less, nothing is done. If the set contains more items than the specified capacity, the next highest power
-- of two capacity is used instead.
function ObjectSet.shrink(self: ObjectSet, maximumCapacity: number)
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
function ObjectSet.clear(self: ObjectSet, maximumCapacity: number?)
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

function ObjectSet.contains(self: ObjectSet, key: any): boolean
	return self:locateKey(key) >= 0
end

-- The set's own key equal to key, or nil.
function ObjectSet.get(self: ObjectSet, key: any): any
	local i = self:locateKey(key)
	return if i < 0 then nil else self.keyTable[i + 1]
end

-- The key in the lowest slot.
function ObjectSet.first(self: ObjectSet): any
	local keyTable = self.keyTable
	for i = 1, self.mask + 1 do
		if keyTable[i] ~= nil then
			return keyTable[i]
		end
	end
	error("ObjectSet is empty.", 2)
end

-- Increases the size of the backing array to accommodate the specified number of additional items / loadFactor.
-- Useful before adding many items to avoid multiple backing array resizes.
function ObjectSet.ensureCapacity(self: ObjectSet, additionalCapacity: number)
	local size = tableSize(self.size + additionalCapacity, self.loadFactor)
	if self.mask + 1 < size then
		self:resize(size)
	end
end

-- A new table of newSize slots, its keys placed again in the old table's order.
function ObjectSet.resize(self: ObjectSet, newSize: number)
	local oldCapacity = self.mask + 1
	self.threshold = Num.toInt(f32(newSize * self.loadFactor))
	self.mask = newSize - 1
	self.shift = leadingZeros(self.mask)
	local oldKeyTable = self.keyTable
	self.keyTable = table.create(newSize)
	if self.size > 0 then
		for i = 1, oldCapacity do
			local key = oldKeyTable[i]
			if key ~= nil then
				addResize(self, key)
			end
		end
	end
end

-- Java's hashCode: the size plus every key's hash.
function ObjectSet.hashCode(self: ObjectSet): number
	local h = self.size
	local keyTable = self.keyTable
	for i = 1, self.mask + 1 do
		local key = keyTable[i]
		if key ~= nil then
			h = Num.int32(h + Obj.hashCode(key))
		end
	end
	return h
end

-- Java's equals: another ObjectSet of the same size that contains each of these keys.
function ObjectSet.equals(self: ObjectSet, obj: any): boolean
	if not ObjectSet.instanceOf(obj) then
		return false
	end
	local other = obj :: ObjectSet
	if other.size ~= self.size then
		return false
	end
	local keyTable = self.keyTable
	for i = 1, self.mask + 1 do
		if keyTable[i] ~= nil and not other:contains(keyTable[i]) then
			return false
		end
	end
	return true
end

-- toString(): "{a, b}". toString(separator): the keys joined by separator. Both from the last slot down, as Java's.
function ObjectSet.toString(self: ObjectSet, separator: string?): string
	if separator == nil then
		return "{" .. self:toString(", ") .. "}"
	end
	if self.size == 0 then
		return ""
	end
	local parts = {}
	local keyTable = self.keyTable
	for i = self.mask + 1, 1, -1 do
		local key = keyTable[i]
		if key ~= nil then
			table.insert(parts, if rawequal(key, self) then "(this)" else Obj.toString(key))
		end
	end
	return table.concat(parts, separator)
end

ObjectSet.__tostring = function(self: ObjectSet): string
	return self:toString()
end

-- One of the set's two iterators, reset, the other marked invalid.
function ObjectSet.iterator(self: ObjectSet): ObjectSetIterator
	if self.iterator1 == nil then
		self.iterator1 = ObjectSetIterator.new(self)
		self.iterator2 = ObjectSetIterator.new(self)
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

function ObjectSetIterator.new(set: ObjectSet): ObjectSetIterator
	local self = setmetatable(
		{
			hasNextField = false,
			set = set,
			nextIndex = -1,
			currentIndex = -1,
			valid = true,
		} :: IteratorFields,
		ObjectSetIterator
	)
	self:reset()
	return self
end

function ObjectSetIterator.reset(self: ObjectSetIterator)
	self.currentIndex = -1
	self.nextIndex = -1
	self:findNextIndex()
end

@native
function ObjectSetIterator.findNextIndex(self: ObjectSetIterator)
	local keyTable = self.set.keyTable
	local n = self.set.mask + 1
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

-- Removes the key next last returned.
function ObjectSetIterator.remove(self: ObjectSetIterator)
	local i = self.currentIndex
	if i < 0 then
		error("next must be called before remove.", 2)
	end
	i = shiftBack(self.set, i)
	self.set.size -= 1
	if i ~= self.currentIndex then
		self.nextIndex -= 1
	end
	self.currentIndex = -1
end

function ObjectSetIterator.hasNext(self: ObjectSetIterator): boolean
	if not self.valid then
		error("#iterator() cannot be used nested.", 2)
	end
	return self.hasNextField
end

function ObjectSetIterator.next(self: ObjectSetIterator): any
	if not self.hasNextField then
		error("NoSuchElementException", 2)
	end
	if not self.valid then
		error("#iterator() cannot be used nested.", 2)
	end
	local key = self.set.keyTable[self.nextIndex + 1]
	self.currentIndex = self.nextIndex
	self:findNextIndex()
	return key
end

function ObjectSetIterator.iterator(self: ObjectSetIterator): ObjectSetIterator
	return self
end

-- The keys not yet returned, added to array, or to a new Seq.
function ObjectSetIterator.toSeq(self: ObjectSetIterator, array: any?): any
	local out = array or getSeq().new(true, self.set.size)
	while self.hasNextField do
		out:add(self:next())
	end
	return out
end

-- for _, key in iterator: what is left of it. The first value is the key's slot.
ObjectSetIterator.__iter = @native function(self: ObjectSetIterator): () -> (number?, any)
	return function()
		if not self:hasNext() then
			return nil, nil
		end
		local key = self:next()
		return self.currentIndex, key
	end
end

-- for _, key in set: Java's for-each, through iterator(). The first value is the key's slot.
function ObjectSet.__iter(self: ObjectSet)
	return ObjectSetIterator.__iter(self:iterator())
end

return ObjectSet
