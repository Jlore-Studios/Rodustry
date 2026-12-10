--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/LongQueue.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: each long is two 32-bit halves; IntQueue's translation.

-- Queue for longs: a double-ended queue on a circular array, adding and removing at either end O(1) unless the array
-- has to grow.
--
-- The translation follows IntQueue's (src/core/arc/struct/IntQueue.luau), with longs as the port keeps them:
-- - A long is two unsigned 32-bit halves (src/core/java/Long.luau). Every method that takes a long takes hi, lo, and
--   every method that returns one returns hi, lo: addLast(hi, lo), get(index) -> hi, lo.
-- - values is a Luau array twice as long as Java's, every slot set (0 until written): Java's values[i] is
--   values[2i + 1] (its low half) and values[2i + 2] (its high half), as in Bits, so #values // 2 is Java's
--   values.length. The array new(array) takes and toArray gives is laid out the same way.
-- - LongQueue.new(): room for 16. new(initialSize), and new(array): room for the array's longs or 16, whichever is
--   more, with each added in turn.
-- - indexOf and removeValue take Java's identity flag, which changes nothing for longs.
local Long = require("../../java/Long")
local Num = require("../../java/Num")

local LongQueue = {}
LongQueue.__index = LongQueue

type Fields = {
	size: number,
	values: { number },
	head: number,
	tail: number,
}

export type LongQueue = typeof(setmetatable({} :: Fields, LongQueue))

-- Java's values.length.
local function length(values: { number }): number
	return #values // 2
end

-- Java's ArrayIndexOutOfBoundsException for values[i].
local function checkIndex(i: number, n: number)
	if i < 0 or i >= n then
		error(`Index {i} out of bounds for length {n}`, 3)
	end
end

-- Java's values[i], as hi, lo.
local function read(values: { number }, i: number): (number, number)
	return values[2 * i + 2], values[2 * i + 1]
end

local function write(values: { number }, i: number, hi: number, lo: number)
	values[2 * i + 1] = lo
	values[2 * i + 2] = hi
end

-- Java's System.arraycopy between long arrays, positions and length in longs: it checks every bound before it copies
-- anything, and an overlapping copy within one array comes out as if through a temporary array.
local function arraycopy(src: { number }, srcPos: number, dest: { number }, destPos: number, count: number)
	if count < 0 then
		error(`arraycopy: length {count} is negative`, 3)
	elseif srcPos < 0 or srcPos + count > length(src) then
		error(`arraycopy: last source index {srcPos + count} out of bounds for long[{length(src)}]`, 3)
	elseif destPos < 0 or destPos + count > length(dest) then
		error(`arraycopy: last destination index {destPos + count} out of bounds for long[{length(dest)}]`, 3)
	end
	table.move(src, 2 * srcPos + 1, 2 * (srcPos + count), 2 * destPos + 1, dest)
end

-- LongQueue.new() (room for 16), new(initialSize), and new(array): its longs, added in turn.
function LongQueue.new(a: (number | { number })?): LongQueue
	if type(a) == "table" then
		local array = a :: { number }
		if #array % 2 ~= 0 then
			error(`an array of longs holds two halves for each: {#array} is odd`, 2)
		end
		local self = LongQueue.new(math.max(#array // 2, 16))
		for i = 0, #array // 2 - 1 do
			self:addLast(read(array, i))
		end
		return self
	end
	local capacity = if a == nil then 16 else a :: number
	if capacity < 0 then
		error(`NegativeArraySizeException: {capacity}`, 2)
	end
	return setmetatable({ size = 0, values = table.create(2 * capacity, 0), head = 0, tail = 0 } :: Fields, LongQueue)
end

-- Java's x instanceof LongQueue.
function LongQueue.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == LongQueue
end

-- Grows (or shrinks) the array to newSize longs, which must hold them, and puts head at 0. Java's is protected.
function LongQueue.resize(self: LongQueue, newSize: number)
	if newSize < 0 then
		error(`NegativeArraySizeException: {newSize}`, 2)
	end
	local values, head, tail = self.values, self.head, self.tail
	local newArray = table.create(2 * newSize, 0)
	if head < tail then
		-- Continuous
		arraycopy(values, head, newArray, 0, tail - head)
	elseif self.size > 0 then
		-- Wrapped
		local rest = length(values) - head
		arraycopy(values, head, newArray, 0, rest)
		arraycopy(values, 0, newArray, rest, tail)
	end
	self.values = newArray
	self.head = 0
	self.tail = self.size
end

-- Adds a long at the tail.
function LongQueue.addLast(self: LongQueue, hi: number, lo: number)
	if self.size == length(self.values) then
		self:resize(Num.int32(length(self.values) * 2))
	end
	local values = self.values
	local tail = self.tail
	-- values[tail++] = object: tail moves on before the store throws.
	self.tail = tail + 1
	checkIndex(tail, length(values))
	write(values, tail, hi, lo)
	if self.tail == length(values) then
		self.tail = 0
	end
	self.size += 1
end

-- Adds a long at the head.
function LongQueue.addFirst(self: LongQueue, hi: number, lo: number)
	if self.size == length(self.values) then
		self:resize(Num.int32(length(self.values) * 2))
	end
	local values = self.values
	local head = self.head - 1
	if head == -1 then
		head = length(values) - 1
	end
	checkIndex(head, length(values))
	write(values, head, hi, lo)
	self.head = head
	self.size += 1
end

-- Shrinks the array to the longs, and returns it.
function LongQueue.shrink(self: LongQueue): { number }
	if length(self.values) ~= self.size then
		self:resize(self.size)
	end
	return self.values
end

-- Grows the array to take additional more longs.
function LongQueue.ensureCapacity(self: LongQueue, additional: number)
	local needed = Num.int32(self.size + additional)
	if length(self.values) < needed then
		self:resize(needed)
	end
end

-- Removes and returns the long at the head, zeroing its slot.
function LongQueue.removeFirst(self: LongQueue): (number, number)
	if self.size == 0 then
		-- Underflow
		error("Queue is empty.", 2)
	end
	local values = self.values
	local head = self.head
	checkIndex(head, length(values))
	local hi, lo = read(values, head)
	write(values, head, 0, 0)
	head += 1
	if head == length(values) then
		head = 0
	end
	self.head = head
	self.size -= 1
	return hi, lo
end

-- Removes and returns the long at the tail, zeroing its slot.
function LongQueue.removeLast(self: LongQueue): (number, number)
	if self.size == 0 then
		error("Queue is empty.", 2)
	end
	local values = self.values
	local tail = self.tail - 1
	if tail == -1 then
		tail = length(values) - 1
	end
	checkIndex(tail, length(values))
	local hi, lo = read(values, tail)
	write(values, tail, 0, 0)
	self.tail = tail
	self.size -= 1
	return hi, lo
end

local function equalAt(values: { number }, i: number, hi: number, lo: number): boolean
	return values[2 * i + 1] == lo and values[2 * i + 2] == hi
end

-- The index of the first instance of the long, counted from the head, or -1. identity changes nothing for longs.
function LongQueue.indexOf(self: LongQueue, hi: number, lo: number, _identity: boolean?): number
	if self.size == 0 then
		return -1
	end
	local values, head, tail = self.values, self.head, self.tail
	local n = length(values)
	if head < tail then
		for i = head, tail - 1 do
			checkIndex(i, n)
			if equalAt(values, i, hi, lo) then
				return i - head
			end
		end
	else
		for i = head, n - 1 do
			if equalAt(values, i, hi, lo) then
				return i - head
			end
		end
		for i = 0, tail - 1 do
			if equalAt(values, i, hi, lo) then
				return i + n - head
			end
		end
	end
	return -1
end

-- Removes the first instance of the long, and returns whether it was there. identity changes nothing for longs.
function LongQueue.removeValue(self: LongQueue, hi: number, lo: number, identity: boolean?): boolean
	local index = self:indexOf(hi, lo, identity)
	if index == -1 then
		return false
	end
	self:removeIndex(index)
	return true
end

-- Removes and returns the long at index, counted from the head.
function LongQueue.removeIndex(self: LongQueue, index: number): (number, number)
	if index < 0 then
		error(`index can't be < 0: {index}`, 2)
	end
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	local values, head, tail = self.values, self.head, self.tail
	local n = length(values)
	index += head
	local hi, lo
	if head < tail then
		-- The index is between head and tail.
		checkIndex(index, n)
		hi, lo = read(values, index)
		arraycopy(values, index + 1, values, index, tail - index)
		self.tail -= 1
	elseif index >= n then
		-- The index is between 0 and tail.
		index -= n
		hi, lo = read(values, index)
		arraycopy(values, index + 1, values, index, tail - index)
		self.tail -= 1
	else
		-- The index is between head and values.length.
		hi, lo = read(values, index)
		arraycopy(values, head, values, head + 1, index - head)
		self.head += 1
		if self.head == n then
			self.head = 0
		end
	end
	self.size -= 1
	return hi, lo
end

function LongQueue.isEmpty(self: LongQueue): boolean
	return self.size == 0
end

-- The long at the head, without removing it.
function LongQueue.first(self: LongQueue): (number, number)
	if self.size == 0 then
		-- Underflow
		error("Queue is empty.", 2)
	end
	checkIndex(self.head, length(self.values))
	return read(self.values, self.head)
end

-- The long at the tail, without removing it.
function LongQueue.last(self: LongQueue): (number, number)
	if self.size == 0 then
		-- Underflow
		error("Queue is empty.", 2)
	end
	local values = self.values
	local tail = self.tail - 1
	if tail == -1 then
		tail = length(values) - 1
	end
	checkIndex(tail, length(values))
	return read(values, tail)
end

-- The array index of the long at index, counted from the head, after Java's checks.
local function slot(self: LongQueue, index: number): number
	if index < 0 then
		error(`index can't be < 0: {index}`, 3)
	end
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 3)
	end
	local n = length(self.values)
	local i = self.head + index
	if i >= n then
		i -= n
	end
	checkIndex(i, n)
	return i
end

-- The long at index, counted from the head: get(0) is first().
function LongQueue.get(self: LongQueue, index: number): (number, number)
	return read(self.values, slot(self, index))
end

function LongQueue.set(self: LongQueue, index: number, hi: number, lo: number)
	write(self.values, slot(self, index), hi, lo)
end

-- Empties the LongQueue. The longs stay in the array, as Java's do.
function LongQueue.clear(self: LongQueue)
	if self.size == 0 then
		return
	end
	self.head = 0
	self.tail = 0
	self.size = 0
end

-- The longs, head to tail, as a new array laid out as values is.
function LongQueue.toArray(self: LongQueue): { number }
	local out = table.create(2 * self.size, 0)
	for i = 0, self.size - 1 do
		write(out, i, self:get(i))
	end
	return out
end

function LongQueue.toString(self: LongQueue): string
	if self.size == 0 then
		return "[]"
	end
	local values, head, tail = self.values, self.head, self.tail
	local capacity = length(values)
	if tail < 0 or tail >= capacity then
		error(`OutOfMemoryError: toString's loop never meets tail {tail} in an array of {capacity}`, 2)
	end
	checkIndex(head, capacity)
	local parts = { Long.toDecimal(read(values, head)) }
	local i = (head + 1) % capacity
	while i ~= tail do
		table.insert(parts, Long.toDecimal(read(values, i)))
		i = (i + 1) % capacity
	end
	return `[{table.concat(parts, ", ")}]`
end

LongQueue.__tostring = function(self: LongQueue): string
	return self:toString()
end

return LongQueue
