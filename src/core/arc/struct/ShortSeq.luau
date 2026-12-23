--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/ShortSeq.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: IntSeq's translation; values wrap to 16 bits with Num.

-- A resizable, ordered or unordered short array. Avoids the boxing that occurs with ArrayList<Short>. If unordered,
-- this class avoids a memory copy when removing elements (the last element is moved to the removed element's
-- position).
-- @author Nathan Sweet
--
-- The translation follows IntSeq's (src/core/arc/struct/IntSeq.luau):
-- - items is a Luau array as long as Java's, every slot set (0 until written), so #items is Java's items.length and
--   what Java leaves past size stays there too. Java's items[i] is items[i + 1]; every index a method takes or returns
--   is Java's, from 0. An index outside the array errors, as Java's ArrayIndexOutOfBoundsException does, and where
--   Java would have changed something first (pop's size, insert's resize) this changes it too.
-- - A value is a number in the short range. incr and mul wrap theirs to it, as Java's compound assignment does.
-- - The constructors are ShortSeq.new: new(), new(capacity), new(ordered, capacity), new(shortSeq) (a copy),
--   new(array) and new(ordered, array, start, count). The static with(short...) takes the values:
--   ShortSeq.with(1, 2, 3).
-- - add with one to four values is one method, as is addAll (a ShortSeq or a Luau array, with an optional offset and
--   length): Java's varargs addAll(1, 2, 3) is addAll({1, 2, 3}).
-- - Java's add(int), which casts its value to a short, is addInt (CLAUDE.md, rule 3).
-- - lastIndexOf takes a char, as Java's lastIndexOf(char value) does: a number from 0 to 0xffff, compared with each
--   value as Java widens both to int.
-- - shuffle and random use Mathf.rand, as Java's do.
-- - equals, hashCode and toString are Java's, so Obj's helpers use them.
local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")

local int32, int16 = Num.int32, Num.int16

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

local ShortSeq = {}
ShortSeq.__index = ShortSeq

type Fields = {
	items: { number },
	size: number,
	ordered: boolean,
}

export type ShortSeq = typeof(setmetatable({} :: Fields, ShortSeq))

-- Java's x instanceof ShortSeq.
function ShortSeq.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == ShortSeq
end

local isShortSeq = ShortSeq.instanceOf

-- ShortSeq.new(): ordered, capacity 16. new(capacity), new(ordered, capacity). new(shortSeq): a copy, ordered as it is,
-- with room for its items alone. new(array): an ordered ShortSeq of a Luau array's values. new(ordered, array, start,
-- count): count values of array from its index start (from 0).
function ShortSeq.new(a: any?, b: any?, c: number?, d: number?): ShortSeq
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
	elseif isShortSeq(a) then
		local other = a :: ShortSeq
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
	return setmetatable({ items = items :: { number }, size = size, ordered = ordered } :: Fields, ShortSeq)
end

-- An ordered ShortSeq of the given values.
function ShortSeq.with(...: number): ShortSeq
	return ShortSeq.new({ ... })
end

-- Adds one to four values: Java's add(short) to add(short, short, short, short), each growing the array when its
-- own test says to.
function ShortSeq.add(self: ShortSeq, value1: number, value2: number?, value3: number?, value4: number?)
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

-- Java's add(int value): casts the value to a short and adds it.
function ShortSeq.addInt(self: ShortSeq, value: number)
	local size = self.size
	if size == #self.items then
		self:resize(grown(size, F1_75))
	end
	if size < 0 then
		self.size = size + 1
		checkIndex(self.items, size)
	end
	self.items[size + 1] = int16(value)
	self.size = size + 1
end

-- addAll(shortSeq): another ShortSeq's values. addAll(shortSeq, offset, length): length of them from offset.
-- addAll(array) and addAll(array, offset, length): a Luau array's, offset from 0.
function ShortSeq.addAll(self: ShortSeq, a: ShortSeq | { number }, offset: number?, length: number?)
	if isShortSeq(a) then
		local array = a :: ShortSeq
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

function ShortSeq.get(self: ShortSeq, index: number): number
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	checkIndex(self.items, index)
	return self.items[index + 1]
end

function ShortSeq.set(self: ShortSeq, index: number, value: number)
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	checkIndex(self.items, index)
	self.items[index + 1] = value
end

-- Adds value to the value at index.
function ShortSeq.incr(self: ShortSeq, index: number, value: number)
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	checkIndex(self.items, index)
	self.items[index + 1] = int16(self.items[index + 1] + value)
end

-- Multiplies the value at index by value.
function ShortSeq.mul(self: ShortSeq, index: number, value: number)
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	checkIndex(self.items, index)
	self.items[index + 1] = int16(self.items[index + 1] * value)
end

function ShortSeq.insert(self: ShortSeq, index: number, value: number)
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

function ShortSeq.swap(self: ShortSeq, first: number, second: number)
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

function ShortSeq.contains(self: ShortSeq, value: number): boolean
	local items = self.items
	for i = self.size, 1, -1 do
		if items[i] == value then
			return true
		end
	end
	return false
end

-- The first index of value, or -1.
function ShortSeq.indexOf(self: ShortSeq, value: number): number
	local items = self.items
	for i = 1, self.size do
		if items[i] == value then
			return i - 1
		end
	end
	return -1
end

-- Java's lastIndexOf(char value): the last index of the value equal to the char, or -1.
function ShortSeq.lastIndexOf(self: ShortSeq, value: number): number
	local items = self.items
	for i = self.size, 1, -1 do
		if items[i] == value then
			return i - 1
		end
	end
	return -1
end

-- Removes the first value equal to value. Returns whether one was found.
function ShortSeq.removeValue(self: ShortSeq, value: number): boolean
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
function ShortSeq.removeIndex(self: ShortSeq, index: number): number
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
function ShortSeq.removeRange(self: ShortSeq, start: number, finish: number)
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
function ShortSeq.removeAll(self: ShortSeq, array: ShortSeq): boolean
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

-- Removes and returns the last value. On an empty ShortSeq it errors, leaving size at -1 as Java does.
function ShortSeq.pop(self: ShortSeq): number
	self.size -= 1
	checkIndex(self.items, self.size)
	return self.items[self.size + 1]
end

-- The last value.
function ShortSeq.peek(self: ShortSeq): number
	checkIndex(self.items, self.size - 1)
	return self.items[self.size]
end

-- The first value.
function ShortSeq.first(self: ShortSeq): number
	if self.size == 0 then
		error("IllegalStateException: Array is empty.", 0)
	end
	return self.items[1]
end

function ShortSeq.isEmpty(self: ShortSeq): boolean
	return self.size == 0
end

-- Sets size to 0. The values stay in the array, as Java's do.
function ShortSeq.clear(self: ShortSeq)
	self.size = 0
end

-- Shrinks the array to the size, if it is larger. Returns items.
function ShortSeq.shrink(self: ShortSeq): { number }
	if #self.items ~= self.size then
		self:resize(self.size)
	end
	return self.items
end

-- Grows the array, if it must, to hold additionalCapacity more values. Returns items.
function ShortSeq.ensureCapacity(self: ShortSeq, additionalCapacity: number): { number }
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
function ShortSeq.setSize(self: ShortSeq, newSize: number): { number }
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
function ShortSeq.resize(self: ShortSeq, newSize: number): { number }
	checkResize(self.size, newSize)
	local newItems = table.create(newSize, 0)
	table.move(self.items, 1, math.min(self.size, newSize), 1, newItems)
	self.items = newItems
	return newItems
end

-- Sorts the values ascending.
function ShortSeq.sort(self: ShortSeq)
	local size = self.size
	local sorted = table.move(self.items, 1, size, 1, table.create(size))
	table.sort(sorted)
	table.move(sorted, 1, size, 1, self.items)
end

function ShortSeq.reverse(self: ShortSeq)
	local items = self.items
	local lastIndex = self.size - 1
	for i = 0, Num.idiv(self.size, 2) - 1 do
		local ii = lastIndex - i
		items[i + 1], items[ii + 1] = items[ii + 1], items[i + 1]
	end
end

-- Shuffles the values with Mathf.rand.
function ShortSeq.shuffle(self: ShortSeq)
	local items = self.items
	for i = self.size - 1, 0, -1 do
		local ii = Mathf.randomInt(i)
		items[i + 1], items[ii + 1] = items[ii + 1], items[i + 1]
	end
end

-- Reduces the size to newSize, if it is larger. The values stay in the array.
function ShortSeq.truncate(self: ShortSeq, newSize: number)
	if self.size > newSize then
		self.size = newSize
	end
end

-- A random value, from Mathf.rand, or 0 if empty.
function ShortSeq.random(self: ShortSeq): number
	if self.size == 0 then
		return 0
	end
	return self.items[Mathf.randomInt(0, self.size - 1) + 1]
end

-- The values, as a new Luau array.
function ShortSeq.toArray(self: ShortSeq): { number }
	return table.move(self.items, 1, self.size, 1, table.create(self.size))
end

-- Java's hashCode: by the values in order if ordered, by identity if not.
function ShortSeq.hashCode(self: ShortSeq): number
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

-- Java's equals: another ordered ShortSeq with the same values, in order. An unordered ShortSeq equals only itself.
function ShortSeq.equals(self: ShortSeq, object: any): boolean
	if rawequal(object, self) then
		return true
	end
	if not self.ordered then
		return false
	end
	if not isShortSeq(object) then
		return false
	end
	local array = object :: ShortSeq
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
function ShortSeq.toString(self: ShortSeq, separator: string?): string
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

ShortSeq.__tostring = function(self: ShortSeq): string
	return self:toString()
end

return ShortSeq
