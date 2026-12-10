--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/IntQueue.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: Queue's translation, with ints.

-- A double-ended queue of ints on a circular array: adding and removing at either end is O(1) unless the array has to
-- grow.
--
-- The translation follows Queue's (src/core/arc/struct/Queue.luau):
-- - values is a Luau array as long as Java's, every slot set (0 until written), so #values is Java's values.length:
--   Java's values[i] is values[i + 1]. head and tail are Java's indices, from 0. As Java's, removeFirst and removeLast
--   zero the slot they empty; removeIndex and clear leave the old ints in place.
-- - shrink() on a full IntQueue leaves tail at values.length, which Java never wraps, and an IntQueue of capacity 0
--   can't take an int. Where Java's array access or System.arraycopy then throws, this errors at the same point and
--   leaves what Java's leaves (addLast has already moved tail on). Java's toString loops forever there, until it runs
--   out of memory; this errors at once.
local Num = require("../../java/Num")

local IntQueue = {}
IntQueue.__index = IntQueue

type Fields = {
	size: number,
	values: { number },
	head: number,
	tail: number,
}

export type IntQueue = typeof(setmetatable({} :: Fields, IntQueue))

-- Java's ArrayIndexOutOfBoundsException for values[i].
local function checkIndex(i: number, length: number)
	if i < 0 or i >= length then
		error(`Index {i} out of bounds for length {length}`, 3)
	end
end

-- Java's System.arraycopy between int arrays: it checks every bound before it copies anything, and an overlapping
-- copy within one array comes out as if through a temporary array.
local function arraycopy(src: { number }, srcPos: number, dest: { number }, destPos: number, length: number)
	if length < 0 then
		error(`arraycopy: length {length} is negative`, 3)
	elseif srcPos < 0 or srcPos + length > #src then
		error(`arraycopy: last source index {srcPos + length} out of bounds for int[{#src}]`, 3)
	elseif destPos < 0 or destPos + length > #dest then
		error(`arraycopy: last destination index {destPos + length} out of bounds for int[{#dest}]`, 3)
	end
	table.move(src, srcPos + 1, srcPos + length, destPos + 1, dest)
end

-- Java's new IntQueue() (room for 16) and new IntQueue(initialSize).
function IntQueue.new(initialSize: number?): IntQueue
	local capacity = if initialSize == nil then 16 else initialSize
	if capacity < 0 then
		error(`NegativeArraySizeException: {capacity}`, 2)
	end
	return setmetatable({ size = 0, values = table.create(capacity, 0), head = 0, tail = 0 } :: Fields, IntQueue)
end

-- Java's x instanceof IntQueue.
function IntQueue.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == IntQueue
end

-- Grows (or shrinks) the array to newSize, which must hold the ints, and puts head at 0. Java's is protected.
function IntQueue.resize(self: IntQueue, newSize: number)
	if newSize < 0 then
		error(`NegativeArraySizeException: {newSize}`, 2)
	end
	local values, head, tail = self.values, self.head, self.tail
	local newArray = table.create(newSize, 0)
	if head < tail then
		-- Continuous
		arraycopy(values, head, newArray, 0, tail - head)
	elseif self.size > 0 then
		-- Wrapped
		local rest = #values - head
		arraycopy(values, head, newArray, 0, rest)
		arraycopy(values, 0, newArray, rest, tail)
	end
	self.values = newArray
	self.head = 0
	self.tail = self.size
end

-- Adds an int at the tail.
function IntQueue.addLast(self: IntQueue, object: number)
	if self.size == #self.values then
		self:resize(Num.int32(#self.values * 2))
	end
	local values = self.values
	local tail = self.tail
	-- values[tail++] = object: tail moves on before the store throws.
	self.tail = tail + 1
	checkIndex(tail, #values)
	values[tail + 1] = object
	if self.tail == #values then
		self.tail = 0
	end
	self.size += 1
end

-- Adds an int at the head.
function IntQueue.addFirst(self: IntQueue, object: number)
	if self.size == #self.values then
		self:resize(Num.int32(#self.values * 2))
	end
	local values = self.values
	local head = self.head - 1
	if head == -1 then
		head = #values - 1
	end
	checkIndex(head, #values)
	values[head + 1] = object
	self.head = head
	self.size += 1
end

-- Shrinks the array to the ints, and returns it.
function IntQueue.shrink(self: IntQueue): { number }
	if #self.values ~= self.size then
		self:resize(self.size)
	end
	return self.values
end

-- Grows the array to take additional more ints.
function IntQueue.ensureCapacity(self: IntQueue, additional: number)
	local needed = Num.int32(self.size + additional)
	if #self.values < needed then
		self:resize(needed)
	end
end

-- Removes and returns the int at the head, zeroing its slot.
function IntQueue.removeFirst(self: IntQueue): number
	if self.size == 0 then
		-- Underflow
		error("Queue is empty.", 2)
	end
	local values = self.values
	local head = self.head
	checkIndex(head, #values)
	local result = values[head + 1]
	values[head + 1] = 0
	head += 1
	if head == #values then
		head = 0
	end
	self.head = head
	self.size -= 1
	return result
end

-- Removes and returns the int at the tail, zeroing its slot.
function IntQueue.removeLast(self: IntQueue): number
	if self.size == 0 then
		error("Queue is empty.", 2)
	end
	local values = self.values
	local tail = self.tail - 1
	if tail == -1 then
		tail = #values - 1
	end
	checkIndex(tail, #values)
	local result = values[tail + 1]
	values[tail + 1] = 0
	self.tail = tail
	self.size -= 1
	return result
end

-- The index of the first instance of value, counted from the head, or -1.
function IntQueue.indexOf(self: IntQueue, value: number): number
	if self.size == 0 then
		return -1
	end
	local values, head, tail = self.values, self.head, self.tail
	if head < tail then
		for i = head, tail - 1 do
			checkIndex(i, #values)
			if values[i + 1] == value then
				return i - head
			end
		end
	else
		for i = head, #values - 1 do
			if values[i + 1] == value then
				return i - head
			end
		end
		for i = 0, tail - 1 do
			if values[i + 1] == value then
				return i + #values - head
			end
		end
	end
	return -1
end

-- Removes the first instance of value, and returns whether it was there.
function IntQueue.removeValue(self: IntQueue, value: number): boolean
	local index = self:indexOf(value)
	if index == -1 then
		return false
	end
	self:removeIndex(index)
	return true
end

-- Removes and returns the int at index, counted from the head.
function IntQueue.removeIndex(self: IntQueue, index: number): number
	if index < 0 then
		error(`index can't be < 0: {index}`, 2)
	end
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	local values, head, tail = self.values, self.head, self.tail
	index += head
	local value
	if head < tail then
		-- The index is between head and tail.
		checkIndex(index, #values)
		value = values[index + 1]
		arraycopy(values, index + 1, values, index, tail - index)
		self.tail -= 1
	elseif index >= #values then
		-- The index is between 0 and tail.
		index -= #values
		value = values[index + 1]
		arraycopy(values, index + 1, values, index, tail - index)
		self.tail -= 1
	else
		-- The index is between head and values.length.
		value = values[index + 1]
		arraycopy(values, head, values, head + 1, index - head)
		self.head += 1
		if self.head == #values then
			self.head = 0
		end
	end
	self.size -= 1
	return value
end

function IntQueue.isEmpty(self: IntQueue): boolean
	return self.size == 0
end

-- The int at the head, without removing it.
function IntQueue.first(self: IntQueue): number
	if self.size == 0 then
		-- Underflow
		error("Queue is empty.", 2)
	end
	checkIndex(self.head, #self.values)
	return self.values[self.head + 1]
end

-- The int at the tail, without removing it.
function IntQueue.last(self: IntQueue): number
	if self.size == 0 then
		-- Underflow
		error("Queue is empty.", 2)
	end
	local values = self.values
	local tail = self.tail - 1
	if tail == -1 then
		tail = #values - 1
	end
	checkIndex(tail, #values)
	return values[tail + 1]
end

-- The array index of the int at index, counted from the head, after Java's checks.
local function slot(self: IntQueue, index: number): number
	if index < 0 then
		error(`index can't be < 0: {index}`, 3)
	end
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 3)
	end
	local i = self.head + index
	if i >= #self.values then
		i -= #self.values
	end
	checkIndex(i, #self.values)
	return i
end

-- The int at index, counted from the head: get(0) is first().
function IntQueue.get(self: IntQueue, index: number): number
	return self.values[slot(self, index) + 1]
end

function IntQueue.set(self: IntQueue, index: number, value: number)
	self.values[slot(self, index) + 1] = value
end

-- Empties the IntQueue. The ints stay in the array, as Java's do.
function IntQueue.clear(self: IntQueue)
	if self.size == 0 then
		return
	end
	self.head = 0
	self.tail = 0
	self.size = 0
end

function IntQueue.toString(self: IntQueue): string
	if self.size == 0 then
		return "[]"
	end
	local values, head, tail = self.values, self.head, self.tail
	local capacity = #values
	if tail < 0 or tail >= capacity then
		error(`OutOfMemoryError: toString's loop never meets tail {tail} in an array of {capacity}`, 2)
	end
	checkIndex(head, capacity)
	local parts = { string.format("%d", values[head + 1]) }
	local i = (head + 1) % capacity
	while i ~= tail do
		table.insert(parts, string.format("%d", values[i + 1]))
		i = (i + 1) % capacity
	end
	return `[{table.concat(parts, ", ")}]`
end

IntQueue.__tostring = function(self: IntQueue): string
	return self:toString()
end

return IntQueue
