--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/LongSeq.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: each long is two 32-bit halves; IntSeq's translation otherwise.
--
-- A resizable, ordered or unordered long array. If unordered, removing a value moves the last one into its place
-- instead of shifting the rest.
--
-- The translation follows IntSeq's (src/core/arc/struct/IntSeq.luau), with longs as the port keeps them:
-- - A long is two unsigned 32-bit halves (src/core/java/Long.luau). Every method that takes a long takes hi, lo, and
--   every method that returns one returns hi, lo: add(hi, lo), get(index) -> hi, lo.
-- - items is a Luau array twice as long as Java's, every slot set (0 until written): Java's items[i] is items[2i + 1]
--   (its low half) and items[2i + 2] (its high half), as in Bits, so #items // 2 is Java's items.length. Arrays that
--   new, addAll and toArray take or give are laid out the same way.
-- - The constructors are LongSeq.new: new(), new(capacity), new(ordered, capacity), new(longSeq), new(array) and
--   new(ordered, array, start, count), start and count in longs. with(hi, lo, hi, lo, ...) takes the values.
-- - add takes one to four longs, as Java's overloads do. addAll takes a LongSeq or an array, with an optional offset
--   and length in longs.
-- - lastIndexOf takes a char, as Java's lastIndexOf(char value) does: a number from 0 to 0xffff, compared with each
--   long as Java widens it.
-- - shuffle and random use Mathf.rand, as Java's do.
local Long = require("../../java/Long")
local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")

local int32 = Num.int32

-- Java's growth: (int)(size * factor) in floats, and never below 8.
local function grown(size: number, factor: number): number
	return math.max(8, Num.toInt(Num.f32(size * factor)))
end

local F1_75, F1_8 = 1.75, Num.f32(1.8)

-- Java's items.length.
local function capacity(items: { number }): number
	return #items // 2
end

-- Java's ArrayIndexOutOfBoundsException, for an index outside the array.
local function checkIndex(items: { number }, index: number)
	local length = #items // 2
	if index < 0 or index >= length then
		error(`Index {index} out of bounds for length {length}`, 3)
	end
end

-- Java's items[i], as hi, lo.
local function read(items: { number }, i: number): (number, number)
	return items[2 * i + 2], items[2 * i + 1]
end

local function write(items: { number }, i: number, hi: number, lo: number)
	items[2 * i + 1] = lo
	items[2 * i + 2] = hi
end

-- Copies count longs from src's long index from to dest's long index to, as table.move does (overlap and all).
local function move(src: { number }, from: number, count: number, to: number, dest: { number }?)
	table.move(src, 2 * from + 1, 2 * (from + count), 2 * to + 1, dest or src)
end

-- Java's new T[newSize] and System.arraycopy refuse a negative size or length before resize replaces the array: a
-- failed pop leaves size at -1, and then every resize throws.
local function checkResize(size: number, newSize: number)
	if newSize < 0 then
		error(`NegativeArraySizeException: {newSize}`, 3)
	end
	local count = math.min(size, newSize)
	if count < 0 then
		error(`arraycopy: length {count} is negative`, 3)
	end
end

local LongSeq = {}
LongSeq.__index = LongSeq

type Fields = {
	items: { number },
	size: number,
	ordered: boolean,
}

export type LongSeq = typeof(setmetatable({} :: Fields, LongSeq))

-- Java's x instanceof LongSeq.
function LongSeq.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == LongSeq
end

local isLongSeq = LongSeq.instanceOf

local function checkArray(array: { number })
	if #array % 2 ~= 0 then
		error(`an array of longs holds two halves for each: {#array} is odd`, 3)
	end
end

-- LongSeq.new(): ordered, capacity 16. new(capacity), new(ordered, capacity). new(longSeq): a copy, ordered as it is,
-- with room for its values alone. new(array): an ordered LongSeq of an array's longs. new(ordered, array, start,
-- count): count longs of array from long index start.
function LongSeq.new(a: any?, b: any?, c: number?, d: number?): LongSeq
	local ordered, items, size = true, nil :: { number }?, 0
	if type(a) == "boolean" then
		ordered = a
		if type(b) == "table" then
			checkArray(b)
			local start, count = c :: number, d :: number
			items = table.create(2 * count, 0)
			move(b, start, count, 0, items)
			size = count
		else
			items = table.create(2 * ((b :: number?) or 16), 0)
		end
	elseif type(a) == "number" then
		items = table.create(2 * a, 0)
	elseif isLongSeq(a) then
		local other = a :: LongSeq
		ordered = other.ordered
		size = other.size
		items = table.create(2 * size, 0)
		move(other.items, 0, size, 0, items)
	elseif type(a) == "table" then
		local array = a :: { number }
		checkArray(array)
		size = #array // 2
		items = table.create(2 * size, 0)
		move(array, 0, size, 0, items)
	else
		items = table.create(32, 0)
	end
	return setmetatable({ items = items :: { number }, size = size, ordered = ordered } :: Fields, LongSeq)
end

-- An ordered LongSeq of the given longs: with(hi, lo, hi, lo, ...).
function LongSeq.with(...: number): LongSeq
	local halves = { ... }
	checkArray(halves)
	local array = table.create(#halves)
	for i = 0, #halves // 2 - 1 do
		write(array, i, halves[2 * i + 1], halves[2 * i + 2])
	end
	return LongSeq.new(array)
end

-- Adds one to four longs, each hi, lo: Java's add(long) to add(long, long, long, long), each growing the array when
-- its own test says to.
function LongSeq.add(self: LongSeq, ...: number)
	local halves = select("#", ...)
	-- One long, with room for it: without the table below.
	if halves == 2 and self.size >= 0 and self.size < #self.items // 2 then
		local hi, lo = ...
		write(self.items, self.size, hi, lo)
		self.size += 1
		return
	end
	if halves < 2 or halves > 8 or halves % 2 ~= 0 then
		error(`add takes one to four longs, each hi, lo: not {halves} numbers`, 2)
	end
	local n = halves // 2
	local size = self.size
	if size + n - 1 >= capacity(self.items) then
		self:resize(grown(size, if n == 4 then F1_8 else F1_75)) -- 1.75 isn't enough when size=5.
	end
	local items = self.items
	if size < 0 then
		-- Only a failed pop leaves size below 0. Java's items[size++] = value counts before it throws.
		if n == 1 then
			self.size = size + 1
		end
		checkIndex(items, size)
	end
	local values = { ... }
	for k = 0, n - 1 do
		write(items, size + k, values[2 * k + 1], values[2 * k + 2])
	end
	self.size = size + n
end

-- addAll(longSeq): another LongSeq's values. addAll(longSeq, offset, length): length of them from offset.
-- addAll(array) and addAll(array, offset, length): an array's, offset and length in longs.
function LongSeq.addAll(self: LongSeq, a: LongSeq | { number }, offset: number?, length: number?)
	if isLongSeq(a) then
		local array = a :: LongSeq
		if offset ~= nil then
			if offset + (length :: number) > array.size then
				error(`offset + length must be <= size: {offset} + {length} <= {array.size}`, 2)
			end
			self:addAll(array.items, offset, length)
		else
			self:addAll(array.items, 0, array.size)
		end
		return
	end
	local array = a :: { number }
	checkArray(array)
	local from = offset or 0
	local n = length or #array // 2
	local sizeNeeded = self.size + n
	if sizeNeeded > capacity(self.items) then
		self:resize(grown(sizeNeeded, F1_75))
	end
	if from < 0 or n < 0 or from + n > #array // 2 or self.size < 0 then
		error(`arraycopy: last source index {from + n} out of bounds for length {#array // 2}`, 2)
	end
	move(array, from, n, self.size, self.items)
	self.size = sizeNeeded
end

local function checkSize(self: LongSeq, index: number)
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 3)
	end
	checkIndex(self.items, index)
end

function LongSeq.get(self: LongSeq, index: number): (number, number)
	checkSize(self, index)
	return read(self.items, index)
end

function LongSeq.set(self: LongSeq, index: number, hi: number, lo: number)
	checkSize(self, index)
	write(self.items, index, hi, lo)
end

-- Adds a long to the long at index, wrapping as Java's do.
function LongSeq.incr(self: LongSeq, index: number, hi: number, lo: number)
	checkSize(self, index)
	local items = self.items
	local ahi, alo = read(items, index)
	write(items, index, Long.add(ahi, alo, hi, lo))
end

-- Multiplies the long at index by a long, wrapping as Java's do.
function LongSeq.mul(self: LongSeq, index: number, hi: number, lo: number)
	checkSize(self, index)
	local items = self.items
	local ahi, alo = read(items, index)
	write(items, index, Long.mul(ahi, alo, hi, lo))
end

function LongSeq.insert(self: LongSeq, index: number, hi: number, lo: number)
	if index > self.size then
		error(`index can't be > size: {index} > {self.size}`, 2)
	end
	if self.size == capacity(self.items) then
		self:resize(grown(self.size, F1_75))
	end
	local items = self.items
	checkIndex(items, index)
	if self.ordered then
		move(items, index, self.size - index, index + 1)
	else
		write(items, self.size, read(items, index))
	end
	self.size += 1
	write(items, index, hi, lo)
end

function LongSeq.swap(self: LongSeq, first: number, second: number)
	if first >= self.size then
		error(`first can't be >= size: {first} >= {self.size}`, 2)
	end
	if second >= self.size then
		error(`second can't be >= size: {second} >= {self.size}`, 2)
	end
	local items = self.items
	checkIndex(items, first)
	checkIndex(items, second)
	local fhi, flo = read(items, first)
	write(items, first, read(items, second))
	write(items, second, fhi, flo)
end

local function equalAt(items: { number }, i: number, hi: number, lo: number): boolean
	return items[2 * i + 1] == lo and items[2 * i + 2] == hi
end

function LongSeq.contains(self: LongSeq, hi: number, lo: number): boolean
	local items = self.items
	for i = self.size - 1, 0, -1 do
		if equalAt(items, i, hi, lo) then
			return true
		end
	end
	return false
end

-- The first index of the long, or -1.
function LongSeq.indexOf(self: LongSeq, hi: number, lo: number): number
	local items = self.items
	for i = 0, self.size - 1 do
		if equalAt(items, i, hi, lo) then
			return i
		end
	end
	return -1
end

-- Java's lastIndexOf(char value): the last index of the long equal to the char, or -1.
function LongSeq.lastIndexOf(self: LongSeq, value: number): number
	local items = self.items
	for i = self.size - 1, 0, -1 do
		if equalAt(items, i, 0, value) then
			return i
		end
	end
	return -1
end

-- Removes the first long equal to the one given. Returns whether one was found.
function LongSeq.removeValue(self: LongSeq, hi: number, lo: number): boolean
	local items = self.items
	for i = 0, self.size - 1 do
		if equalAt(items, i, hi, lo) then
			self:removeIndex(i)
			return true
		end
	end
	return false
end

-- Removes and returns the long at index.
function LongSeq.removeIndex(self: LongSeq, index: number): (number, number)
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	local items = self.items
	checkIndex(items, index)
	local hi, lo = read(items, index)
	self.size -= 1
	if self.ordered then
		move(items, index + 1, self.size - index, index)
	else
		write(items, index, read(items, self.size))
	end
	return hi, lo
end

-- Removes the longs from start to end, both included.
function LongSeq.removeRange(self: LongSeq, start: number, finish: number)
	if finish >= self.size then
		error(`end can't be >= size: {finish} >= {self.size}`, 2)
	end
	if start > finish then
		error(`start can't be > end: {start} > {finish}`, 2)
	end
	local items = self.items
	checkIndex(items, start)
	local count = finish - start + 1
	if self.ordered then
		move(items, start + count, self.size - (start + count), start)
	else
		local lastIndex = self.size - 1
		for i = 0, count - 1 do
			write(items, start + i, read(items, lastIndex - i))
		end
	end
	self.size -= count
end

-- Removes the first long equal to each of array's. Returns whether any was removed.
function LongSeq.removeAll(self: LongSeq, array: LongSeq): boolean
	local size = self.size
	local startSize = size
	local items = self.items
	for i = 0, array.size - 1 do
		local hi, lo = array:get(i)
		for ii = 0, size - 1 do
			if equalAt(items, ii, hi, lo) then
				self:removeIndex(ii)
				size -= 1
				break
			end
		end
	end
	return size ~= startSize
end

-- Removes and returns the last long. On an empty LongSeq it errors, leaving size at -1 as Java does.
function LongSeq.pop(self: LongSeq): (number, number)
	self.size -= 1
	checkIndex(self.items, self.size)
	return read(self.items, self.size)
end

-- The last long.
function LongSeq.peek(self: LongSeq): (number, number)
	checkIndex(self.items, self.size - 1)
	return read(self.items, self.size - 1)
end

-- The first long.
function LongSeq.first(self: LongSeq): (number, number)
	if self.size == 0 then
		error("IllegalStateException: Array is empty.", 0)
	end
	return read(self.items, 0)
end

function LongSeq.isEmpty(self: LongSeq): boolean
	return self.size == 0
end

-- Sets size to 0. The longs stay in the array, as Java's do.
function LongSeq.clear(self: LongSeq)
	self.size = 0
end

-- Shrinks the array to the size, if it is larger. Returns items.
function LongSeq.shrink(self: LongSeq): { number }
	if capacity(self.items) ~= self.size then
		self:resize(self.size)
	end
	return self.items
end

-- Grows the array, if it must, to hold additionalCapacity more longs. Returns items.
function LongSeq.ensureCapacity(self: LongSeq, additionalCapacity: number): { number }
	if additionalCapacity < 0 then
		error(`additionalCapacity must be >= 0: {additionalCapacity}`, 2)
	end
	local sizeNeeded = self.size + additionalCapacity
	if sizeNeeded > capacity(self.items) then
		self:resize(math.max(8, sizeNeeded))
	end
	return self.items
end

-- Sets the size, growing the array if it must. Longs past the old size are whatever the array holds there.
-- Returns items.
function LongSeq.setSize(self: LongSeq, newSize: number): { number }
	if newSize < 0 then
		error(`newSize must be >= 0: {newSize}`, 2)
	end
	if newSize > capacity(self.items) then
		self:resize(math.max(8, newSize))
	end
	self.size = newSize
	return self.items
end

-- A new array of newSize longs, holding as many of the longs as fit. Returns it.
function LongSeq.resize(self: LongSeq, newSize: number): { number }
	checkResize(self.size, newSize)
	local newItems = table.create(2 * newSize, 0)
	move(self.items, 0, math.min(self.size, newSize), 0, newItems)
	self.items = newItems
	return newItems
end

-- Sorts the longs ascending, as signed longs.
function LongSeq.sort(self: LongSeq)
	local items = self.items
	local pairs = table.create(self.size)
	for i = 0, self.size - 1 do
		local hi, lo = read(items, i)
		pairs[i + 1] = { hi, lo }
	end
	table.sort(pairs, function(a, b)
		return Long.compare(a[1], a[2], b[1], b[2]) < 0
	end)
	for i, pair in pairs do
		write(items, i - 1, pair[1], pair[2])
	end
end

function LongSeq.reverse(self: LongSeq)
	local items = self.items
	local lastIndex = self.size - 1
	for i = 0, Num.idiv(self.size, 2) - 1 do
		local ii = lastIndex - i
		local hi, lo = read(items, i)
		write(items, i, read(items, ii))
		write(items, ii, hi, lo)
	end
end

-- Shuffles the longs with Mathf.rand.
function LongSeq.shuffle(self: LongSeq)
	local items = self.items
	for i = self.size - 1, 0, -1 do
		local ii = Mathf.randomInt(i)
		local hi, lo = read(items, i)
		write(items, i, read(items, ii))
		write(items, ii, hi, lo)
	end
end

-- Reduces the size to newSize, if it is larger. The longs stay in the array.
function LongSeq.truncate(self: LongSeq, newSize: number)
	if self.size > newSize then
		self.size = newSize
	end
end

-- A random long, from Mathf.rand, or 0 if empty.
function LongSeq.random(self: LongSeq): (number, number)
	if self.size == 0 then
		return 0, 0
	end
	return read(self.items, Mathf.randomInt(0, self.size - 1))
end

-- The longs, as a new array laid out as items is.
function LongSeq.toArray(self: LongSeq): { number }
	local array = table.create(2 * self.size, 0)
	move(self.items, 0, self.size, 0, array)
	return array
end

-- Java's hashCode: by the longs in order, each folded to an int (low half xor high half), if ordered; by identity
-- if not.
function LongSeq.hashCode(self: LongSeq): number
	if not self.ordered then
		return Obj.identityHashCode(self)
	end
	local items = self.items
	local h = 1
	for i = 0, self.size - 1 do
		h = int32(h * 31 + int32(bit32.bxor(items[2 * i + 1], items[2 * i + 2])))
	end
	return h
end

-- Java's equals: another ordered LongSeq with the same longs, in order. An unordered LongSeq equals only itself.
function LongSeq.equals(self: LongSeq, object: any): boolean
	if rawequal(object, self) then
		return true
	end
	if not self.ordered then
		return false
	end
	if not isLongSeq(object) then
		return false
	end
	local array = object :: LongSeq
	if not array.ordered then
		return false
	end
	local n = self.size
	if n ~= array.size then
		return false
	end
	for i = 1, 2 * n do
		if self.items[i] ~= array.items[i] then
			return false
		end
	end
	return true
end

-- toString(): "[1, 2, 3]". toString(separator): the longs joined by separator. Each long in decimal.
function LongSeq.toString(self: LongSeq, separator: string?): string
	if self.size == 0 then
		return if separator == nil then "[]" else ""
	end
	-- Java writes items[0] before it looks at size again, so a failed pop's size of -1 shows one long.
	checkIndex(self.items, 0)
	local parts = { Long.toDecimal(read(self.items, 0)) }
	for i = 1, self.size - 1 do
		parts[i + 1] = Long.toDecimal(read(self.items, i))
	end
	if separator == nil then
		return `[{table.concat(parts, ", ")}]`
	end
	return table.concat(parts, separator)
end

LongSeq.__tostring = function(self: LongSeq): string
	return self:toString()
end

return LongSeq
