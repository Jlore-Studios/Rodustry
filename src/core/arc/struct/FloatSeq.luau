--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/FloatSeq.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: translated to Luau; values are rounded to floats.

-- A resizable, ordered or unordered float array. Avoids the boxing that occurs with Seq<Float>. If unordered, this
-- class avoids a memory copy when removing elements (the last element is moved to the removed element's position).
-- @author Nathan Sweet
--
-- The translation:
-- - items is a Luau array as long as Java's, every slot set (0 until written), so #items is Java's items.length and
--   what Java leaves past size stays there too. Java's items[i] is items[i + 1]; every index a method takes or returns
--   is Java's, from 0. An index outside the array errors, as Java's ArrayIndexOutOfBoundsException does, and where
--   Java would have changed something first (pop's size, insert's resize) this changes it too.
-- - Java's float[] holds 32-bit floats, so every value is rounded with Num.f32 as it is stored, as is every float a
--   method takes (Java's float parameter), and sum, incr and mul round each step. Values compare as Java's floats do: NaN equals nothing, and -0 equals 0, except in sort, which
--   puts -0 before 0 and NaN last, as Java's Arrays.sort does.
-- - The constructors are FloatSeq.new: new(), new(capacity), new(ordered, capacity), new(floatSeq) (a copy),
--   new(array) and new(ordered, array, start, count). The static with(float...) takes the values: FloatSeq.with(1, 2).
-- - add with one to four values is one method, as is addAll (a FloatSeq or a Luau array, with an optional offset and
--   length): Java's varargs addAll(1, 2, 3) is addAll({1, 2, 3}). equals(object) and equals(object, epsilon) are one
--   method.
-- - equals, hashCode and toString are Java's, so Obj's helpers use them.
local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local Vec2 = require("../math/geom/Vec2")

local f32 = Num.f32

-- Seq.mapFloat makes a FloatSeq, so FloatSeq requires Seq when it first needs it.
local Seq: any

-- Java's growth: (int)(size * factor) in floats, and never below 8.
local function grown(size: number, factor: number): number
	return math.max(8, Num.toInt(f32(size * factor)))
end

local F1_75, F1_8 = 1.75, f32(1.8)

-- Java's ArrayIndexOutOfBoundsException, for an index outside the array.
local function checkIndex(items: { number }, index: number)
	if index < 0 or index >= #items then
		error(`Index {index} out of bounds for length {#items}`, 3)
	end
end

-- count values of array from its index from (both Luau's), rounded to floats, into items from its index to.
local function copyRounded(array: { number }, from: number, count: number, items: { number }, to: number)
	for k = 0, count - 1 do
		items[to + k] = f32(array[from + k])
	end
end

-- Float.compare's order, as Arrays.sort uses it: -0 before 0, and NaN after everything.
local function before(a: number, b: number): boolean
	if a < b then
		return true
	elseif a > b or a ~= a then
		return false
	elseif b ~= b then
		return true
	end
	return a == 0 and 1 / a < 0 and 1 / b > 0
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

local FloatSeq = {}
FloatSeq.__index = FloatSeq

type Fields = {
	items: { number },
	size: number,
	ordered: boolean,
}

export type FloatSeq = typeof(setmetatable({} :: Fields, FloatSeq))

-- Java's x instanceof FloatSeq.
function FloatSeq.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == FloatSeq
end

local isFloatSeq = FloatSeq.instanceOf

-- FloatSeq.new(): ordered, capacity 16. new(capacity), new(ordered, capacity). new(floatSeq): a copy, ordered as it
-- is, with room for its values alone. new(array): an ordered FloatSeq of a Luau array's values. new(ordered, array,
-- start, count): count values of array from its index start (from 0).
function FloatSeq.new(a: any?, b: any?, c: number?, d: number?): FloatSeq
	local ordered, items, size = true, nil :: { number }?, 0
	if type(a) == "boolean" then
		ordered = a
		if type(b) == "table" then
			local start, count = c :: number, d :: number
			items = table.create(count, 0)
			copyRounded(b, start + 1, count, items :: { number }, 1)
			size = count
		else
			items = table.create((b :: number?) or 16, 0)
		end
	elseif type(a) == "number" then
		items = table.create(a, 0)
	elseif isFloatSeq(a) then
		local other = a :: FloatSeq
		ordered = other.ordered
		size = other.size
		items = table.move(other.items, 1, size, 1, table.create(size, 0))
	elseif type(a) == "table" then
		local array = a :: { number }
		size = #array
		items = table.create(size, 0)
		copyRounded(array, 1, size, items :: { number }, 1)
	else
		items = table.create(16, 0)
	end
	return setmetatable({ items = items :: { number }, size = size, ordered = ordered } :: Fields, FloatSeq)
end

-- An ordered FloatSeq of the given values.
function FloatSeq.with(...: number): FloatSeq
	return FloatSeq.new({ ... })
end

-- A Seq of a Vec2 for each pair of values. An odd size reads one value past it, as Java does.
function FloatSeq.toVec2Array(self: FloatSeq): any
	Seq = Seq or (require :: any)("./Seq")
	local out = Seq.new(Num.idiv(self.size, 2))
	local items = self.items
	local i = 0
	while i < self.size do
		checkIndex(items, i + 1)
		out:add(Vec2.new(items[i + 1], items[i + 2]))
		i += 2
	end
	return out
end

-- Adds one to four values: Java's add(float), add(float, float), add(float, float, float) and add(float, float,
-- float, float), each growing the array when its own test says to.
function FloatSeq.add(self: FloatSeq, value1: number, value2: number?, value3: number?, value4: number?)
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
	items[size + 1] = f32(value1)
	if n >= 2 then
		items[size + 2] = f32(value2 :: number)
		if n >= 3 then
			items[size + 3] = f32(value3 :: number)
			if n == 4 then
				items[size + 4] = f32(value4 :: number)
			end
		end
	end
	self.size = size + n
end

-- addAll(floatSeq): another FloatSeq's values. addAll(floatSeq, offset, length): length of them from offset.
-- addAll(array) and addAll(array, offset, length): a Luau array's, offset from 0.
function FloatSeq.addAll(self: FloatSeq, a: FloatSeq | { number }, offset: number?, length: number?)
	if isFloatSeq(a) then
		local array = a :: FloatSeq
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
	if rawequal(array, self.items) then
		-- An array's own values are floats already, and table.move copies an overlapping range as arraycopy does.
		table.move(array, from + 1, from + n, self.size + 1, self.items)
	else
		copyRounded(array, from + 1, n, self.items, self.size + 1)
	end
	self.size = sizeNeeded
end

function FloatSeq.get(self: FloatSeq, index: number): number
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	checkIndex(self.items, index)
	return self.items[index + 1]
end

function FloatSeq.set(self: FloatSeq, index: number, value: number)
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	checkIndex(self.items, index)
	self.items[index + 1] = f32(value)
end

-- Adds value to the value at index.
function FloatSeq.incr(self: FloatSeq, index: number, value: number)
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	checkIndex(self.items, index)
	self.items[index + 1] = f32(self.items[index + 1] + f32(value))
end

-- Multiplies the value at index by value.
function FloatSeq.mul(self: FloatSeq, index: number, value: number)
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	checkIndex(self.items, index)
	self.items[index + 1] = f32(self.items[index + 1] * f32(value))
end

function FloatSeq.insert(self: FloatSeq, index: number, value: number)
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
	items[index + 1] = f32(value)
end

function FloatSeq.swap(self: FloatSeq, first: number, second: number)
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

function FloatSeq.contains(self: FloatSeq, value: number): boolean
	local items = self.items
	value = f32(value)
	for i = self.size, 1, -1 do
		if items[i] == value then
			return true
		end
	end
	return false
end

-- The first index of value, or -1.
function FloatSeq.indexOf(self: FloatSeq, value: number): number
	local items = self.items
	value = f32(value)
	for i = 1, self.size do
		if items[i] == value then
			return i - 1
		end
	end
	return -1
end

-- The last index of value, or -1.
function FloatSeq.lastIndexOf(self: FloatSeq, value: number): number
	local items = self.items
	value = f32(value)
	for i = self.size, 1, -1 do
		if items[i] == value then
			return i - 1
		end
	end
	return -1
end

-- Removes the first value equal to value. Returns whether one was found.
function FloatSeq.removeValue(self: FloatSeq, value: number): boolean
	local items = self.items
	value = f32(value)
	for i = 1, self.size do
		if items[i] == value then
			self:removeIndex(i - 1)
			return true
		end
	end
	return false
end

-- Removes and returns the value at index.
function FloatSeq.removeIndex(self: FloatSeq, index: number): number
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
function FloatSeq.removeRange(self: FloatSeq, start: number, finish: number)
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
function FloatSeq.removeAll(self: FloatSeq, array: FloatSeq): boolean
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

-- Removes and returns the last value. On an empty FloatSeq it errors, leaving size at -1 as Java does.
function FloatSeq.pop(self: FloatSeq): number
	self.size -= 1
	checkIndex(self.items, self.size)
	return self.items[self.size + 1]
end

-- The last value.
function FloatSeq.peek(self: FloatSeq): number
	checkIndex(self.items, self.size - 1)
	return self.items[self.size]
end

-- The first value.
function FloatSeq.first(self: FloatSeq): number
	if self.size == 0 then
		error("IllegalStateException: Array is empty.", 0)
	end
	return self.items[1]
end

function FloatSeq.isEmpty(self: FloatSeq): boolean
	return self.size == 0
end

-- Sets size to 0. The values stay in the array, as Java's do.
function FloatSeq.clear(self: FloatSeq)
	self.size = 0
end

-- The values' sum, in floats.
function FloatSeq.sum(self: FloatSeq): number
	local s = 0
	for i = 1, self.size do
		s = f32(s + self.items[i])
	end
	return s
end

-- Shrinks the array to the size, if it is larger. Returns items.
function FloatSeq.shrink(self: FloatSeq): { number }
	if #self.items ~= self.size then
		self:resize(self.size)
	end
	return self.items
end

-- Grows the array, if it must, to hold additionalCapacity more values. Returns items.
function FloatSeq.ensureCapacity(self: FloatSeq, additionalCapacity: number): { number }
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
function FloatSeq.setSize(self: FloatSeq, newSize: number): { number }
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
function FloatSeq.resize(self: FloatSeq, newSize: number): { number }
	checkResize(self.size, newSize)
	local newItems = table.create(newSize, 0)
	table.move(self.items, 1, math.min(self.size, newSize), 1, newItems)
	self.items = newItems
	return newItems
end

-- Sorts the values ascending, -0 before 0 and NaN last.
function FloatSeq.sort(self: FloatSeq)
	local size = self.size
	local sorted = table.move(self.items, 1, size, 1, table.create(size))
	table.sort(sorted, before)
	table.move(sorted, 1, size, 1, self.items)
end

function FloatSeq.reverse(self: FloatSeq)
	local items = self.items
	local lastIndex = self.size - 1
	for i = 0, Num.idiv(self.size, 2) - 1 do
		local ii = lastIndex - i
		items[i + 1], items[ii + 1] = items[ii + 1], items[i + 1]
	end
end

-- Shuffles the values with Mathf.rand.
function FloatSeq.shuffle(self: FloatSeq)
	local items = self.items
	for i = self.size - 1, 0, -1 do
		local ii = Mathf.randomInt(i)
		items[i + 1], items[ii + 1] = items[ii + 1], items[i + 1]
	end
end

-- Reduces the size to newSize, if it is larger. The values stay in the array.
function FloatSeq.truncate(self: FloatSeq, newSize: number)
	if self.size > newSize then
		self.size = newSize
	end
end

-- A random value, from Mathf.rand, or 0 if empty.
function FloatSeq.random(self: FloatSeq): number
	if self.size == 0 then
		return 0
	end
	return self.items[Mathf.randomInt(0, self.size - 1) + 1]
end

-- The values, as a new Luau array.
function FloatSeq.toArray(self: FloatSeq): { number }
	return table.move(self.items, 1, self.size, 1, table.create(self.size))
end

-- Java's hashCode: by the values' bits in order if ordered, by identity if not.
function FloatSeq.hashCode(self: FloatSeq): number
	if not self.ordered then
		return Obj.identityHashCode(self)
	end
	local items = self.items
	local h = 1
	for i = 1, self.size do
		h = Num.int32(h * 31 + Num.floatToIntBits(items[i]))
	end
	return h
end

-- equals(object): another ordered FloatSeq with the same values, in order; an unordered FloatSeq equals only itself.
-- equals(object, epsilon): the same, with values that differ by no more than epsilon.
function FloatSeq.equals(self: FloatSeq, object: any, epsilon: number?): boolean
	if rawequal(object, self) then
		return true
	end
	if epsilon == nil and not self.ordered then
		return false
	end
	if not isFloatSeq(object) then
		return false
	end
	local array = object :: FloatSeq
	local n = self.size
	if epsilon == nil then
		if not array.ordered or n ~= array.size then
			return false
		end
	elseif n ~= array.size or not self.ordered or not array.ordered then
		return false
	end
	local items1, items2 = self.items, array.items
	local within = if epsilon == nil then 0 else f32(epsilon)
	for i = 1, n do
		if epsilon == nil then
			if items1[i] ~= items2[i] then
				return false
			end
		elseif math.abs(f32(items1[i] - items2[i])) > within then
			return false
		end
	end
	return true
end

-- toString(): "[1.0, 2.5]". toString(separator): the values joined by separator.
function FloatSeq.toString(self: FloatSeq, separator: string?): string
	if self.size == 0 then
		return if separator == nil then "[]" else ""
	end
	-- Java writes items[0] before it looks at size again.
	checkIndex(self.items, 0)
	local parts = { Num.floatToString(self.items[1]) }
	for i = 2, self.size do
		parts[i] = Num.floatToString(self.items[i])
	end
	if separator == nil then
		return `[{table.concat(parts, ", ")}]`
	end
	return table.concat(parts, separator)
end

FloatSeq.__tostring = function(self: FloatSeq): string
	return self:toString()
end

return FloatSeq
