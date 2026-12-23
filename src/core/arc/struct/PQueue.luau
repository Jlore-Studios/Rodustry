--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/struct/PQueue.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: capacity is Java's queue.length; size is sizeField.
--
-- A priority queue: a balanced binary heap in an array, its least element at index 0, by the comparator or, without
-- one, by Comparable's natural order.
--
-- The translation:
-- - queue is a Luau array, so Java's queue[i] is queue[i + 1], and capacity is Java's queue.length. get takes Java's
--   index, from 0.
-- - The public field size is sizeField, since a Luau table can't have a field and a method of one name; size() is
--   the method.
-- - comparator is a function (a, b) -> number, or nil for the natural order (Obj.compareTo).
-- - new() has room for 12 and the natural order, as Java's new PQueue() does; new(initialCapacity, comparator) is
--   Java's other constructor.
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")

local CAPACITY_RATIO_LOW = 1.5
local CAPACITY_RATIO_HI = 2
local INT_MAX = 2147483647

local PQueue = {}
PQueue.__index = PQueue

type Fields = {
	queue: { any },
	capacity: number,
	sizeField: number,
	comparator: ((any, any) -> number)?,
}

export type PQueue = typeof(setmetatable({} :: Fields, PQueue))

-- Java's ArrayIndexOutOfBoundsException for queue[i].
local function checkIndex(i: number, length: number)
	if i < 0 or i >= length then
		error(`Index {i} out of bounds for length {length}`, 3)
	end
end

function PQueue.new(initialCapacity: number?, comparator: ((any, any) -> number)?): PQueue
	local capacity = if initialCapacity == nil then 12 else initialCapacity
	if capacity < 0 then
		error(`NegativeArraySizeException: {capacity}`, 2)
	end
	return setmetatable({ queue = {}, capacity = capacity, sizeField = 0, comparator = comparator } :: Fields, PQueue)
end

-- Java's x instanceof PQueue: x's class is PQueue or one that extends it.
function PQueue.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local mt = getmetatable(x)
	while type(mt) == "table" do
		if mt == PQueue then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

function PQueue.empty(self: PQueue): boolean
	return self.sizeField == 0
end

local function compare(self: PQueue, a: any, b: any): number
	local comparator = self.comparator
	if comparator == nil then
		return Obj.compareTo(a, b)
	end
	return comparator(a, b)
end

-- Puts x at k and moves it up the tree until it is no less than its parent, or is the root.
local function siftUp(self: PQueue, k: number, x: any)
	while k > 0 do
		local parent = (k - 1) // 2
		local e = self.queue[parent + 1]
		if compare(self, x, e) >= 0 then
			break
		end
		self.queue[k + 1] = e
		k = parent
	end
	self.queue[k + 1] = x
end

-- Puts x at k and moves it down the tree until it is no greater than its children, or is a leaf.
local function siftDown(self: PQueue, k: number, x: any)
	local half = self.sizeField // 2 -- loop while a non-leaf
	while k < half do
		local child = k * 2 + 1 -- assume the left child is least
		local c = self.queue[child + 1]
		local right = child + 1
		if right < self.sizeField and compare(self, c, self.queue[right + 1]) > 0 then
			child = right
			c = self.queue[child + 1]
		end
		if compare(self, x, c) <= 0 then
			break
		end
		self.queue[k + 1] = c
		k = child
	end
	self.queue[k + 1] = x
end

-- Grows the array to hold at least minCapacity: double if small, else half again.
local function growToSize(self: PQueue, minCapacity: number)
	if minCapacity < 0 then -- overflow
		error("Capacity upper limit exceeded.", 3)
	end
	local oldCapacity = self.capacity
	local newCapacity = Num.toInt(
		if oldCapacity < 64
			then Num.f32((oldCapacity + 1) * CAPACITY_RATIO_HI)
			else Num.f32(Num.f32(oldCapacity) * CAPACITY_RATIO_LOW)
	)
	if newCapacity < 0 then -- overflow
		newCapacity = INT_MAX
	end
	if newCapacity < minCapacity then
		newCapacity = minCapacity
	end
	local size = self.sizeField
	if size < 0 or size > oldCapacity then
		error(`arraycopy: last source index {size} out of bounds for object array[{oldCapacity}]`, 3)
	end
	self.queue = table.move(self.queue, 1, size, 1, {})
	self.capacity = newCapacity
end

-- Adds e to the queue. Returns true.
function PQueue.add(self: PQueue, e: any): boolean
	if e == nil then
		error("Element cannot be null.", 2)
	end
	local i = self.sizeField
	if i >= self.capacity then
		growToSize(self, Num.int32(i + 1))
	end
	self.sizeField = i + 1
	if i == 0 then
		self.queue[1] = e
	else
		siftUp(self, i, e)
	end
	return true
end

-- The head of the queue, without removing it, or nil if the queue is empty.
function PQueue.peek(self: PQueue): any
	return if self.sizeField == 0 then nil else self.queue[1]
end

-- The element at index, or nil if index >= size. The order by index isn't the queue's order.
function PQueue.get(self: PQueue, index: number): any
	if index >= self.sizeField then
		return nil
	end
	checkIndex(index, self.capacity)
	return self.queue[index + 1]
end

function PQueue.size(self: PQueue): number
	return self.sizeField
end

function PQueue.clear(self: PQueue)
	for i = 0, self.sizeField - 1 do
		self.queue[i + 1] = nil
	end
	self.sizeField = 0
end

-- Removes and returns the head of the queue, or nil if the queue is empty.
function PQueue.poll(self: PQueue): any
	if self.sizeField == 0 then
		return nil
	end
	local s = self.sizeField - 1
	self.sizeField = s
	local result = self.queue[1]
	local x = self.queue[s + 1]
	self.queue[s + 1] = nil
	if s ~= 0 then
		siftDown(self, 0, x)
	end
	return result
end

return PQueue
