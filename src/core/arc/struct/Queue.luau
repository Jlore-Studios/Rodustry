--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/Queue.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: capacity is Java's values.length; renames below.
--
-- A double-ended queue on a circular array: adding and removing at either end is O(1) unless the array has to grow.
--
-- The translation:
-- - values is a Luau array, so Java's values[i] is values[i + 1], and capacity is Java's values.length. head and tail
--   are Java's indices, from 0. A Queue may hold nil, as Java's holds null. Java's Class arguments are dropped:
--   new Queue<>(n, Block.class) is Queue.new(n), and toArray(Class) is toArray().
-- - Renames: indexOf(Boolf) is indexOfBoolf and remove(Boolf) is removeBoolf. contains(value) compares by identity
--   and remove(value) with equals, as Java's one-argument forms do; contains, indexOf and remove take identity as an
--   optional second argument. Identity is rawequal, as in Seq.
-- - shrink() on a full Queue leaves tail at values.length, which Java never wraps. Where Java's array access or
--   System.arraycopy then throws, this errors at the same point and leaves what Java's leaves (addLast has already
--   moved tail on). Java's toString loops forever there, until it runs out of memory; this errors at once.
-- - QueueIterable hands out two iterators in turn, and a new one when both are in use, as Java's does. A for loop
--   over a Queue (for i, item in queue) goes through iterator(), as Java's for-each does, with i from 0.
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")

local Queue = {}
Queue.__index = Queue

type Fields = {
	size: number,
	values: { any },
	capacity: number,
	head: number,
	tail: number,
	iterable: any,
}

export type Queue = typeof(setmetatable({} :: Fields, Queue))

-- Java's ArrayIndexOutOfBoundsException for values[i].
local function checkIndex(i: number, length: number)
	if i < 0 or i >= length then
		error(`Index {i} out of bounds for length {length}`, 3)
	end
end

-- Java's System.arraycopy between Luau arrays of the given Java lengths: it checks every bound before it copies
-- anything, and an overlapping copy within one array comes out as if through a temporary array.
local function arraycopy(
	src: { any },
	srcLength: number,
	srcPos: number,
	dest: { any },
	destLength: number,
	destPos: number,
	length: number
)
	if length < 0 then
		error(`arraycopy: length {length} is negative`, 3)
	elseif srcPos < 0 or srcPos + length > srcLength then
		error(`arraycopy: last source index {srcPos + length} out of bounds for object array[{srcLength}]`, 3)
	elseif destPos < 0 or destPos + length > destLength then
		error(`arraycopy: last destination index {destPos + length} out of bounds for object array[{destLength}]`, 3)
	end
	table.move(src, srcPos + 1, srcPos + length, destPos + 1, dest)
end

-- Java's new Queue() (room for 16) and new Queue(initialSize).
function Queue.new(initialSize: number?): Queue
	local capacity = if initialSize == nil then 16 else initialSize
	if capacity < 0 then
		error(`NegativeArraySizeException: {capacity}`, 2)
	end
	return setmetatable(
		{ size = 0, values = {}, capacity = capacity, head = 0, tail = 0, iterable = nil } :: Fields,
		Queue
	)
end

-- Java's x instanceof Queue: x's class is Queue or one that extends it.
function Queue.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while class ~= nil do
		if rawequal(class, Queue) then
			return true
		end
		class = if type(class) == "table" then getmetatable(class) else nil
	end
	return false
end

-- The items, head to tail, in a new Luau array.
function Queue.toArray(self: Queue): { any }
	local out = table.create(self.size)
	for i = 0, self.size - 1 do
		out[i + 1] = self:get(i)
	end
	return out
end

-- Grows (or shrinks) the array to newSize, which must hold the items, and puts head at 0.
function Queue.resize(self: Queue, newSize: number)
	if newSize < 0 then
		error(`NegativeArraySizeException: {newSize}`, 2)
	end
	local values, head, tail, capacity = self.values, self.head, self.tail, self.capacity
	local newArray = {}
	if head < tail then
		arraycopy(values, capacity, head, newArray, newSize, 0, tail - head)
	elseif self.size > 0 then
		local rest = capacity - head
		arraycopy(values, capacity, head, newArray, newSize, 0, rest)
		arraycopy(values, capacity, 0, newArray, newSize, rest, tail)
	end
	self.values = newArray
	self.capacity = newSize
	self.head = 0
	self.tail = self.size
end

-- Adds an item at the tail.
function Queue.addLast(self: Queue, object: any)
	if self.size == self.capacity then
		self:resize(Num.int32(self.capacity * 2))
	end
	local tail = self.tail
	-- values[tail++] = object: tail moves on before the store throws.
	self.tail = tail + 1
	checkIndex(tail, self.capacity)
	self.values[tail + 1] = object
	if self.tail == self.capacity then
		self.tail = 0
	end
	self.size += 1
end

-- Adds an item at the tail.
function Queue.add(self: Queue, object: any)
	self:addLast(object)
end

-- Adds an item at the head.
function Queue.addFirst(self: Queue, object: any)
	if self.size == self.capacity then
		self:resize(Num.int32(self.capacity * 2))
	end
	local head = self.head - 1
	if head == -1 then
		head = self.capacity - 1
	end
	checkIndex(head, self.capacity)
	self.values[head + 1] = object
	self.head = head
	self.size += 1
end

-- Shrinks the array to the items, and returns it.
function Queue.shrink(self: Queue): { any }
	if self.capacity ~= self.size then
		self:resize(self.size)
	end
	return self.values
end

-- Grows the array to take additional more items.
function Queue.ensureCapacity(self: Queue, additional: number)
	local needed = Num.int32(self.size + additional)
	if self.capacity < needed then
		self:resize(needed)
	end
end

-- Removes and returns the item at the head.
function Queue.removeFirst(self: Queue): any
	if self.size == 0 then
		error("Queue is empty.", 2)
	end
	local values = self.values
	local head = self.head
	local result = values[head + 1]
	values[head + 1] = nil
	head += 1
	if head == self.capacity then
		head = 0
	end
	self.head = head
	self.size -= 1
	return result
end

-- Removes and returns the item at the tail.
function Queue.removeLast(self: Queue): any
	if self.size == 0 then
		error("Queue is empty.", 2)
	end
	local values = self.values
	local tail = self.tail - 1
	if tail == -1 then
		tail = self.capacity - 1
	end
	checkIndex(tail, self.capacity)
	local result = values[tail + 1]
	values[tail + 1] = nil
	self.tail = tail
	self.size -= 1
	return result
end

-- Whether the Queue holds value: by identity unless identity is false.
function Queue.contains(self: Queue, value: any, identity: boolean?): boolean
	return self:indexOf(value, identity ~= false) ~= -1
end

-- The first index, from the head, at which test passes, or -1. The same walk for indexOf and indexOfBoolf.
local function firstIndex(self: Queue, test: (any) -> boolean): number
	if self.size == 0 then
		return -1
	end
	local values, head, tail, capacity = self.values, self.head, self.tail, self.capacity
	if head < tail then
		for i = head, tail - 1 do
			checkIndex(i, capacity)
			if test(values[i + 1]) then
				return i - head
			end
		end
	else
		for i = head, capacity - 1 do
			if test(values[i + 1]) then
				return i - head
			end
		end
		for i = 0, tail - 1 do
			if test(values[i + 1]) then
				return i + capacity - head
			end
		end
	end
	return -1
end

-- The index of the first instance of value from the head, or -1, compared with equals unless identity is true or
-- value is nil.
function Queue.indexOf(self: Queue, value: any, identity: boolean?): number
	if identity or value == nil then
		return firstIndex(self, function(item)
			return rawequal(item, value)
		end)
	end
	return firstIndex(self, function(item)
		return Obj.equals(value, item)
	end)
end

-- Java's indexOf(Boolf).
function Queue.indexOfBoolf(self: Queue, value: (any) -> boolean): number
	return firstIndex(self, value)
end

-- Java's remove(Boolf): removes the first item that passes, and returns whether one did.
function Queue.removeBoolf(self: Queue, value: (any) -> boolean): boolean
	local i = self:indexOfBoolf(value)
	if i ~= -1 then
		self:removeIndex(i)
		return true
	end
	return false
end

-- Removes the first instance of value, compared with equals unless identity is true, and returns whether it was there.
function Queue.remove(self: Queue, value: any, identity: boolean?): boolean
	local index = self:indexOf(value, identity == true)
	if index == -1 then
		return false
	end
	self:removeIndex(index)
	return true
end

-- Removes and returns the item at index, counted from the head.
function Queue.removeIndex(self: Queue, index: number): any
	if index < 0 then
		error(`index can't be < 0: {index}`, 2)
	end
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	local values, head, tail, capacity = self.values, self.head, self.tail, self.capacity
	index += head
	local value
	if head < tail then
		-- The index is between head and tail.
		checkIndex(index, capacity)
		value = values[index + 1]
		arraycopy(values, capacity, index + 1, values, capacity, index, tail - index)
		values[tail + 1] = nil
		self.tail -= 1
	elseif index >= capacity then
		-- The index is between 0 and tail.
		index -= capacity
		value = values[index + 1]
		arraycopy(values, capacity, index + 1, values, capacity, index, tail - index)
		self.tail -= 1
	else
		-- The index is between head and the end of the array.
		value = values[index + 1]
		arraycopy(values, capacity, head, values, capacity, head + 1, index - head)
		values[head + 1] = nil
		self.head += 1
		if self.head == capacity then
			self.head = 0
		end
	end
	self.size -= 1
	return value
end

function Queue.isEmpty(self: Queue): boolean
	return self.size == 0
end

-- The item at the head, without removing it.
function Queue.first(self: Queue): any
	if self.size == 0 then
		error("Queue is empty.", 2)
	end
	return self.values[self.head + 1]
end

-- The item at the tail, without removing it.
function Queue.last(self: Queue): any
	if self.size == 0 then
		error("Queue is empty.", 2)
	end
	local tail = self.tail - 1
	if tail == -1 then
		tail = self.capacity - 1
	end
	checkIndex(tail, self.capacity)
	return self.values[tail + 1]
end

-- The item at index, counted from the head: get(0) is first().
function Queue.get(self: Queue, index: number): any
	if index < 0 then
		error(`index can't be < 0: {index}`, 2)
	end
	if index >= self.size then
		error(`index can't be >= size: {index} >= {self.size}`, 2)
	end
	local i = self.head + index
	if i >= self.capacity then
		i -= self.capacity
	end
	return self.values[i + 1]
end

-- Removes every item, clearing their slots.
function Queue.clear(self: Queue)
	if self.size == 0 then
		return
	end
	local values, head, tail, capacity = self.values, self.head, self.tail, self.capacity
	if head < tail then
		for i = head, tail - 1 do
			checkIndex(i, capacity)
			values[i + 1] = nil
		end
	else
		for i = head, capacity - 1 do
			values[i + 1] = nil
		end
		for i = 0, tail - 1 do
			values[i + 1] = nil
		end
	end
	self.head = 0
	self.tail = 0
	self.size = 0
end

-- Calls c with each item, head to tail. Like Java's, it reads size and head at every step but keeps the array it
-- started with.
function Queue.each(self: Queue, c: (any) -> ())
	local values, capacity = self.values, self.capacity
	local index = 0
	while index < self.size do
		local i = self.head + index
		if i >= capacity then
			i -= capacity
		end
		checkIndex(i, capacity)
		c(values[i + 1])
		index += 1
	end
end

-- The first item, head to tail, that func passes, or nil.
function Queue.find(self: Queue, func: (any) -> boolean): any
	local values, capacity = self.values, self.capacity
	local index = 0
	while index < self.size do
		local i = self.head + index
		if i >= capacity then
			i -= capacity
		end
		checkIndex(i, capacity)
		local val = values[i + 1]
		if func(val) then
			return val
		end
		index += 1
	end
	return nil
end

function Queue.toString(self: Queue): string
	if self.size == 0 then
		return "[]"
	end
	local values, head, tail, capacity = self.values, self.head, self.tail, self.capacity
	if tail < 0 or tail >= capacity then
		error(`OutOfMemoryError: toString's loop never meets tail {tail} in an array of {capacity}`, 2)
	end
	local parts = { Obj.toString(values[head + 1]) }
	local i = (head + 1) % capacity
	while i ~= tail do
		table.insert(parts, Obj.toString(values[i + 1]))
		i = (i + 1) % capacity
	end
	return `[{table.concat(parts, ", ")}]`
end

function Queue.hashCode(self: Queue): number
	local size, values, backingLength = self.size, self.values, self.capacity
	local index = self.head
	local hash = Num.int32(size + 1)
	for _ = 1, size do
		local value = values[index + 1]
		hash = Num.imul(hash, 31)
		if value ~= nil then
			hash = Num.int32(hash + Obj.hashCode(value))
		end
		index += 1
		if index == backingLength then
			index = 0
		end
	end
	return hash
end

-- Whether o is a Queue with equal items in the same order, whatever their slots.
function Queue.equals(self: Queue, o: any): boolean
	if rawequal(self, o) then
		return true
	end
	if not Queue.instanceOf(o) then
		return false
	end
	local q = o :: Queue
	local size = self.size
	if q.size ~= size then
		return false
	end
	local myValues, myBackingLength = self.values, self.capacity
	local itsValues, itsBackingLength = q.values, q.capacity
	local myIndex, itsIndex = self.head, q.head
	for _ = 1, size do
		local myValue, itsValue = myValues[myIndex + 1], itsValues[itsIndex + 1]
		if myValue == nil then
			if itsValue ~= nil then
				return false
			end
		elseif not Obj.equals(myValue, itsValue) then
			return false
		end
		myIndex += 1
		itsIndex += 1
		if myIndex == myBackingLength then
			myIndex = 0
		end
		if itsIndex == itsBackingLength then
			itsIndex = 0
		end
	end
	return true
end

Queue.__tostring = function(self: Queue): string
	return self:toString()
end

-- Java's QueueIterator: hasNext, next and remove, which removes the item next last returned. done says whether
-- its QueueIterable may hand it out again: hasNext sets it once the walk reaches the end.
local QueueIterator = {}
QueueIterator.__index = QueueIterator

type QueueIterator = {
	iterable: any,
	index: number,
	done: boolean,
}

function QueueIterator.hasNext(self: QueueIterator): boolean
	local size = self.iterable.queue.size
	if self.index >= size then
		self.done = true
	end
	return self.index < size
end

function QueueIterator.next(self: QueueIterator): any
	local queue = self.iterable.queue
	if self.index >= queue.size then
		error(`NoSuchElementException: {self.index}`, 2)
	end
	local index = self.index
	self.index = index + 1
	return queue:get(index)
end

function QueueIterator.remove(self: QueueIterator)
	if not self.iterable.allowRemove then
		error("Remove not allowed.", 2)
	end
	self.index -= 1
	self.iterable.queue:removeIndex(self.index)
end

function QueueIterator.reset(self: QueueIterator)
	self.index = 0
end

function QueueIterator.iterator(self: QueueIterator): QueueIterator
	return self
end

-- Java's for-each over an iterator: hasNext, then next, yielding the item's index from 0 and the item.
local function walk(it: any): () -> (number?, any)
	return function()
		if not it:hasNext() then
			return nil, nil
		end
		local index = it.index
		return index, it:next()
	end
end

QueueIterator.__iter = walk

-- Java's Queue.QueueIterable: walks a Queue, with remove unless allowRemove is false.
local QueueIterable = {}
QueueIterable.__index = QueueIterable
Queue.QueueIterable = QueueIterable

type QueueIterable = {
	queue: Queue,
	allowRemove: boolean,
	iterator1: QueueIterator?,
	iterator2: QueueIterator?,
}

local function newIterator(iterable: QueueIterable): QueueIterator
	return setmetatable({ iterable = iterable, index = 0, done = true }, QueueIterator) :: any
end

function QueueIterable.new(queue: Queue, allowRemove: boolean?): QueueIterable
	return setmetatable({ queue = queue, allowRemove = allowRemove ~= false }, QueueIterable) :: any
end

function QueueIterable.iterator(self: QueueIterable): QueueIterator
	if self.iterator1 == nil then
		self.iterator1 = newIterator(self)
		self.iterator2 = newIterator(self)
	end
	local iterator1 = self.iterator1 :: QueueIterator
	local iterator2 = self.iterator2 :: QueueIterator
	if iterator1.done then
		iterator1.index = 0
		iterator1.done = false
		return iterator1
	end
	if iterator2.done then
		iterator2.index = 0
		iterator2.done = false
		return iterator2
	end
	-- A third walk at once gets a new iterator.
	return newIterator(self)
end

QueueIterable.__iter = function(self: QueueIterable)
	return walk(QueueIterable.iterator(self))
end

-- The Queue's iterator, from its one QueueIterable. Remove is supported.
function Queue.iterator(self: Queue): QueueIterator
	if self.iterable == nil then
		self.iterable = QueueIterable.new(self)
	end
	return self.iterable:iterator()
end

-- for i, item in queue: Java's for-each, through iterator().
Queue.__iter = function(self: Queue)
	return walk(self:iterator())
end

return Queue
