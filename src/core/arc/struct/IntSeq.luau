--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/IntSeq.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: translated to Luau; int arithmetic wraps with Num.

-- A resizable, ordered or unordered int array. Avoids the boxing that occurs with Seq<Integer>. If unordered, this
-- class avoids a memory copy when removing elements (the last element is moved to the removed element's position).
-- @author Nathan Sweet
--
-- The translation:
-- - items is a Luau array as long as Java's, every slot set (0 until written), so #items is Java's items.length and
--   what Java leaves past size stays there too. Java's items[i] is items[i + 1]; every index a method takes or returns
--   is Java's, from 0. An index outside the array errors, as Java's ArrayIndexOutOfBoundsException does, and where
--   Java would have changed something first (pop's size, insert's resize) this changes it too.
-- - The constructors are IntSeq.new: new(), new(capacity), new(ordered, capacity), new(intSeq) (a copy), new(array)
--   and new(ordered, array, start, count). The static with(int...) takes the values: IntSeq.with(1, 2, 3).
-- - add with one to four values is one method, as is addAll (an IntSeq or a Luau array, with an optional offset and
--   length): Java's varargs addAll(1, 2, 3) is addAll({1, 2, 3}). shuffle(rand) takes an optional Rand.
-- - each(Intc) and chunked(Cons<int[]>) take functions; chunked passes each slice as a new Luau array.
-- - equals, hashCode and toString are Java's, so Obj's helpers use them.
local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")

local int32 = Num.int32

-- Java's growth: (int)(size * factor) in floats, and never below 8.
local function grown(size: number, factor: number): number
	return math.max(8, Num.toInt(Num.f32(size * factor)))
end

local F1_75, F1_8 = 1.75, Num.f32(1.8)

-- Java's ArrayIndexOutOfBoundsException, for an index outside the array.
local function checkIndex(items: { number }, index: number)
	if index < 0 or index >= #items then
		error(`Index {index} out of bounds for length {#items}`, 3)
	end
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

local IntSeq = {}
IntSeq.__index = IntSeq

type Fields = {
	items: { number },
	size: number,
	ordered: boolean,
}

export type IntSeq = typeof(setmetatable({} :: Fields, IntSeq))

-- Java's x instanceof IntSeq.
function IntSeq.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == IntSeq
end

local isIntSeq = IntSeq.instanceOf

-- IntSeq.new(): ordered, capacity 16. new(capacity), new(ordered, capacity). new(intSeq): a copy, ordered as it is,
-- with room for its items alone. new(array): an ordered IntSeq of a Luau array's values. new(ordered, array, start,
-- count): count values of array from its index start (from 0).
function IntSeq.new(a: any?, b: any?, c: number?, d: number?): IntSeq
	local ordered, items, size = true, nil :: { number }?, 0
	if type(a) == "boolean" then
		ordered = a
		if type(b) == "table" then
			local start, count = c :: number, d :: number
			items = table.move(b, start + 1, start + count, 1, table.create(count, 0))
			size = count
		else
			items = table.create((b :: number?) or 16, 0)
		end
	elseif type(a) == "number" then
		items = table.create(a, 0)
	elseif isIntSeq(a) then
		local other = a :: IntSeq
		ordered = other.ordered
		size = other.size
		items = table.move(other.items, 1, size, 1, table.create(size, 0))
	elseif type(a) == "table" then
		local array = a :: { number }
		size = #array
		items = table.move(array, 1, size, 1, table.create(size, 0))
	else
		items = table.create(16, 0)
	end
	return setmetatable({ items = items :: { number }, size = size, ordered = ordered } :: Fields, IntSeq)
end

-- An ordered IntSeq of min up to max, max excluded.
function IntSeq.range(min: number, max: number): IntSeq
	local out = IntSeq.new()
	for i = min, max - 1 do
		out:add(i)
	end
	return out
end

-- An ordered IntSeq of the given values.
function IntSeq.with(...: number): IntSeq
	return IntSeq.new({ ... })
end

-- The value found most often. Java's loop, kept as it is: it counts each value's matches from index 1, and never
-- looks at the last value.
function IntSeq.mode(self: IntSeq): number
	local items = self.items
	local count = 1
	local popular = if self.size == 0 then 0 else items[1]
	for i = 0, self.size - 2 do
		local temp = items[i + 1]
		local tempCount = 0
		for j = 1, self.size - 1 do
			if temp == items[j + 1] then
				tempCount += 1
			end
		end
		if tempCount > count then
			popular = temp
			count = tempCount
		end
	end
	return popular
end

-- Calls iterator with each value, up to the size when it starts.
function IntSeq.each(self: IntSeq, iterator: (number) -> ())
	local size, items = self.size, self.items
	for i = 1, size do
		iterator(items[i])
	end
end

-- How many values equal value.
function IntSeq.count(self: IntSeq, value: number): number
	local out = 0
	for i = 1, self.size do
		if self.items[i] == value then
			out += 1
		end
	end
	return out
end

function IntSeq.sum(self: IntSeq): number
	local sum = 0
	for i = 1, self.size do
		sum = int32(sum + self.items[i])
	end
	return sum
end

-- Calls iterator with each run of chunkSize values, as a new Luau array; the last may be shorter.
function IntSeq.chunked(self: IntSeq, chunkSize: number, iterator: ({ number }) -> ())
	local i = 0
	while i < self.size do
		local last = math.min(i + chunkSize, self.size)
		iterator(table.move(self.items, i + 1, last, 1, table.create(last - i)))
		i += chunkSize
	end
end

-- Adds value if the IntSeq doesn't hold it yet. Returns whether it did.
function IntSeq.addUnique(self: IntSeq, value: number): boolean
	if not self:contains(value) then
		self:add(value)
		return true
	end
	return false
end

-- Adds one to four values: Java's add(int), add(int, int), add(int, int, int) and add(int, int, int, int), each
-- growing the array when its own test says to.
function IntSeq.add(self: IntSeq, value1: number, value2: number?, value3: number?, value4: number?)
	local size = self.size
	local n = if value4 ~= nil then 4 elseif value3 ~= nil then 3 elseif value2 ~= nil then 2 else 1
	if size + n - 1 >= #self.items then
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
	items[size + 1] = value1
	if n >= 2 then
		items[size + 2] = value2 :: number
		if n >= 3 then
			items[size + 3] = value3 :: number
			if n == 4 then
				items[size + 4] = value4 :: number
			end
		end
	end
	self.size = size + n
end

-- addAll(intSeq): another IntSeq's values. addAll(intSeq, offset, length): length of them from offset. addAll(array)
-- and addAll(array, offset, length): a Luau array's, offset from 0.
function IntSeq.addAll(self: IntSeq, a: IntSeq | { number }, offset: number?, length: number?)
	if isIntSeq(a) then
		local array = a :: IntSeq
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
	local from = offset or 0
	local n = length or #array
	local sizeNeeded = self.size + n
	if sizeNeeded > #self.items then
		self:resize(grown(sizeNeeded, F1_75))
	end
	if from < 0 or n < 0 or from + n > #array or self.size < 0 then
		error(`arraycopy: last source index {from + n} out of bounds for length {#array}`, 2)
	end
	table.move(array, from + 1, from + n, self.size + 1, self.items)
	self.size = sizeNeeded
end

function IntSeq.get(self: IntSeq, index: number): number
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	checkIndex(self.items, index)
	return self.items[index + 1]
end

function IntSeq.set(self: IntSeq, index: number, value: number)
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	checkIndex(self.items, index)
	self.items[index + 1] = value
end

-- Adds value to the value at index.
function IntSeq.incr(self: IntSeq, index: number, value: number)
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	checkIndex(self.items, index)
	self.items[index + 1] = int32(self.items[index + 1] + value)
end

-- Multiplies the value at index by value.
function IntSeq.mul(self: IntSeq, index: number, value: number)
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	checkIndex(self.items, index)
	self.items[index + 1] = Num.imul(self.items[index + 1], value)
end

function IntSeq.insert(self: IntSeq, index: number, value: number)
	if index > self.size then
		error(`index can't be > size: {index} > {self.size}`, 2)
	end
	if self.size == #self.items then
		self:resize(grown(self.size, F1_75))
	end
	local items = self.items
	checkIndex(items, index)
	if self.ordered then
		table.move(items, index + 1, self.size, index + 2)
	else
		items[self.size + 1] = items[index + 1]
	end
	self.size += 1
	items[index + 1] = value
end

function IntSeq.swap(self: IntSeq, first: number, second: number)
	if first >= self.size then
		error(`first can't be >= size: {first} >= {self.size}`, 2)
	end
	if second >= self.size then
		error(`second can't be >= size: {second} >= {self.size}`, 2)
	end
	local items = self.items
	checkIndex(items, first)
	checkIndex(items, second)
	items[first + 1], items[second + 1] = items[second + 1], items[first + 1]
end

function IntSeq.contains(self: IntSeq, value: number): boolean
	local items = self.items
	for i = self.size, 1, -1 do
		if items[i] == value then
			return true
		end
	end
	return false
end

-- The first index of value, or -1.
function IntSeq.indexOf(self: IntSeq, value: number): number
	local items = self.items
	for i = 1, self.size do
		if items[i] == value then
			return i - 1
		end
	end
	return -1
end

-- The last index of value, or -1.
function IntSeq.lastIndexOf(self: IntSeq, value: number): number
	local items = self.items
	for i = self.size, 1, -1 do
		if items[i] == value then
			return i - 1
		end
	end
	return -1
end

-- Removes the first value equal to value. Returns whether one was found.
function IntSeq.removeValue(self: IntSeq, value: number): boolean
	local items = self.items
	for i = 1, self.size do
		if items[i] == value then
			self:removeIndex(i - 1)
			return true
		end
	end
	return false
end

-- Removes and returns the value at index.
function IntSeq.removeIndex(self: IntSeq, index: number): number
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	local items = self.items
	checkIndex(items, index)
	local value = items[index + 1]
	self.size -= 1
	if self.ordered then
		table.move(items, index + 2, self.size + 1, index + 1)
	else
		items[index + 1] = items[self.size + 1]
	end
	return value
end

-- Removes the values from start to end, both included.
function IntSeq.removeRange(self: IntSeq, start: number, finish: number)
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
		table.move(items, start + count + 1, self.size, start + 1)
	else
		local lastIndex = self.size - 1
		for i = 0, count - 1 do
			items[start + i + 1] = items[lastIndex - i + 1]
		end
	end
	self.size -= count
end

-- Removes the first value equal to each of array's. Returns whether any was removed.
function IntSeq.removeAll(self: IntSeq, array: IntSeq): boolean
	local size = self.size
	local startSize = size
	local items = self.items
	for i = 0, array.size - 1 do
		local item = array:get(i)
		for ii = 0, size - 1 do
			if item == items[ii + 1] then
				self:removeIndex(ii)
				size -= 1
				break
			end
		end
	end
	return size ~= startSize
end

-- Removes and returns the last value. On an empty IntSeq it errors, leaving size at -1 as Java does.
function IntSeq.pop(self: IntSeq): number
	self.size -= 1
	checkIndex(self.items, self.size)
	return self.items[self.size + 1]
end

-- The last value.
function IntSeq.peek(self: IntSeq): number
	checkIndex(self.items, self.size - 1)
	return self.items[self.size]
end

-- The first value.
function IntSeq.first(self: IntSeq): number
	if self.size == 0 then
		error("IllegalStateException: Array is empty.", 0)
	end
	return self.items[1]
end

function IntSeq.isEmpty(self: IntSeq): boolean
	return self.size == 0
end

-- Sets size to 0. The values stay in the array, as Java's do.
function IntSeq.clear(self: IntSeq)
	self.size = 0
end

-- Shrinks the array to the size, if it is larger. Returns items.
function IntSeq.shrink(self: IntSeq): { number }
	if #self.items ~= self.size then
		self:resize(self.size)
	end
	return self.items
end

-- Grows the array, if it must, to hold additionalCapacity more values. Returns items.
function IntSeq.ensureCapacity(self: IntSeq, additionalCapacity: number): { number }
	if additionalCapacity < 0 then
		error(`additionalCapacity must be >= 0: {additionalCapacity}`, 2)
	end
	local sizeNeeded = self.size + additionalCapacity
	if sizeNeeded > #self.items then
		self:resize(math.max(8, sizeNeeded))
	end
	return self.items
end

-- Sets the size, growing the array if it must. Values past the old size are whatever the array holds there.
-- Returns items.
function IntSeq.setSize(self: IntSeq, newSize: number): { number }
	if newSize < 0 then
		error(`newSize must be >= 0: {newSize}`, 2)
	end
	if newSize > #self.items then
		self:resize(math.max(8, newSize))
	end
	self.size = newSize
	return self.items
end

-- A new array of newSize, holding as many of the values as fit. Returns it.
function IntSeq.resize(self: IntSeq, newSize: number): { number }
	checkResize(self.size, newSize)
	local newItems = table.create(newSize, 0)
	table.move(self.items, 1, math.min(self.size, newSize), 1, newItems)
	self.items = newItems
	return newItems
end

-- Sorts the values ascending.
function IntSeq.sort(self: IntSeq)
	local size = self.size
	local sorted = table.move(self.items, 1, size, 1, table.create(size))
	table.sort(sorted)
	table.move(sorted, 1, size, 1, self.items)
end

function IntSeq.reverse(self: IntSeq)
	local items = self.items
	local lastIndex = self.size - 1
	for i = 0, Num.idiv(self.size, 2) - 1 do
		local ii = lastIndex - i
		items[i + 1], items[ii + 1] = items[ii + 1], items[i + 1]
	end
end

-- Shuffles the values with rand, or Mathf.rand.
function IntSeq.shuffle(self: IntSeq, rand: any?)
	local random = rand or Mathf.rand
	local items = self.items
	for i = self.size - 1, 0, -1 do
		local ii = random:nextInt(i + 1)
		items[i + 1], items[ii + 1] = items[ii + 1], items[i + 1]
	end
end

-- Reduces the size to newSize, if it is larger. The values stay in the array.
function IntSeq.truncate(self: IntSeq, newSize: number)
	if self.size > newSize then
		self.size = newSize
	end
end

-- A random value, from Mathf.rand, or 0 if empty.
function IntSeq.random(self: IntSeq): number
	if self.size == 0 then
		return 0
	end
	return self.items[Mathf.randomInt(0, self.size - 1) + 1]
end

-- The values, as a new Luau array.
function IntSeq.toArray(self: IntSeq): { number }
	return table.move(self.items, 1, self.size, 1, table.create(self.size))
end

-- Java's hashCode: by the values in order if ordered, by identity if not.
function IntSeq.hashCode(self: IntSeq): number
	if not self.ordered then
		return Obj.identityHashCode(self)
	end
	local items = self.items
	local h = 1
	for i = 1, self.size do
		h = int32(h * 31 + items[i])
	end
	return h
end

-- Java's equals: another ordered IntSeq with the same values, in order. An unordered IntSeq equals only itself.
function IntSeq.equals(self: IntSeq, object: any): boolean
	if rawequal(object, self) then
		return true
	end
	if not self.ordered then
		return false
	end
	if not isIntSeq(object) then
		return false
	end
	local array = object :: IntSeq
	if not array.ordered then
		return false
	end
	local n = self.size
	if n ~= array.size then
		return false
	end
	for i = 1, n do
		if self.items[i] ~= array.items[i] then
			return false
		end
	end
	return true
end

-- toString(): "[1, 2, 3]". toString(separator): the values joined by separator.
function IntSeq.toString(self: IntSeq, separator: string?): string
	if self.size == 0 then
		return if separator == nil then "[]" else ""
	end
	-- Java writes items[0] before it looks at size again.
	checkIndex(self.items, 0)
	local parts = { string.format("%d", self.items[1]) }
	for i = 2, self.size do
		parts[i] = string.format("%d", self.items[i])
	end
	if separator == nil then
		return `[{table.concat(parts, ", ")}]`
	end
	return table.concat(parts, separator)
end

IntSeq.__tostring = function(self: IntSeq): string
	return self:toString()
end

return IntSeq
