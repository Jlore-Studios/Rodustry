--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/ai/PathfindQueue.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the int and float arrays are buffers; capacity is Java's queue.length.

-- A priority queue of ints with float weights: a balanced binary heap, its lightest element at index 0. The two
-- children of queue[n] are queue[2*n+1] and queue[2*(n+1)].
--
-- The translation:
-- - Java's int[] queue is a buffer of i32 and its float[] weights a buffer of f32, 4 bytes an element from Java's
--   index 0, so a weight is a float once it is stored. add rounds its weight first, as Java's float parameter does.
-- - capacity is Java's queue.length.
-- - new() has room for 12, as Java's new PathfindQueue() does.
local Num = require("../java/Num")

local readi32, writei32 = buffer.readi32, buffer.writei32
local readf32, writef32 = buffer.readf32, buffer.writef32

local CAPACITY_RATIO_LOW = 1.5
local CAPACITY_RATIO_HI = 2
local INT_MAX = 2147483647

local PathfindQueue = {}
PathfindQueue.__index = PathfindQueue

type Fields = {
	queue: buffer,
	-- Weights of each object in the queue.
	weights: buffer,
	-- The number of elements in the priority queue.
	size: number,
	capacity: number,
}

export type PathfindQueue = typeof(setmetatable({} :: Fields, PathfindQueue))

function PathfindQueue.new(initialCapacity: number?): PathfindQueue
	local capacity = if initialCapacity == nil then 12 else initialCapacity
	if capacity < 0 then
		error(`NegativeArraySizeException: {capacity}`, 2)
	end
	return setmetatable(
		{
			queue = buffer.create(capacity * 4),
			weights = buffer.create(capacity * 4),
			size = 0,
			capacity = capacity,
		} :: Fields,
		PathfindQueue
	)
end

function PathfindQueue.empty(self: PathfindQueue): boolean
	return self.size == 0
end

-- Increases the capacity of the array: double if small, else by half.
local function growToSize(self: PathfindQueue, minCapacity: number)
	if minCapacity < 0 then -- overflow
		error("Capacity upper limit exceeded.", 3)
	end
	local oldCapacity = self.capacity
	local newCapacity =
		Num.toInt(if oldCapacity < 64 then (oldCapacity + 1) * CAPACITY_RATIO_HI else oldCapacity * CAPACITY_RATIO_LOW)
	if newCapacity < 0 then -- overflow
		newCapacity = INT_MAX
	end
	if newCapacity < minCapacity then
		newCapacity = minCapacity
	end

	local newQueue = buffer.create(newCapacity * 4)
	local newWeights = buffer.create(newCapacity * 4)
	buffer.copy(newQueue, 0, self.queue, 0, self.size * 4)
	buffer.copy(newWeights, 0, self.weights, 0, self.size * 4)
	self.queue = newQueue
	self.weights = newWeights
	self.capacity = newCapacity
end

-- Inserts x at position k, keeping the heap by promoting x up the tree until it is no lighter than its parent, or is
-- the root.
local function siftUp(self: PathfindQueue, k: number, x: number, weight: number)
	local queue, weights = self.queue, self.weights
	while k > 0 do
		local parent = (k - 1) // 2
		local parentWeight = readf32(weights, parent * 4)
		if weight >= parentWeight then
			break
		end
		writei32(queue, k * 4, readi32(queue, parent * 4))
		writef32(weights, k * 4, parentWeight)
		k = parent
	end
	writei32(queue, k * 4, x)
	writef32(weights, k * 4, weight)
end

-- Inserts x at position k, keeping the heap by demoting x down the tree until it is no heavier than its children, or
-- is a leaf.
local function siftDown(self: PathfindQueue, k: number, x: number, weight: number)
	local queue, weights, size = self.queue, self.weights, self.size
	local half = size // 2 -- loop while a non-leaf
	while k < half do
		local child = k * 2 + 1 -- assume left child is least
		local childWeight = readf32(weights, child * 4)
		local right = child + 1
		if right < size then
			local rightWeight = readf32(weights, right * 4)
			if childWeight > rightWeight then
				child = right
				childWeight = rightWeight
			end
		end
		if weight <= childWeight then
			break
		end
		writei32(queue, k * 4, readi32(queue, child * 4))
		writef32(weights, k * 4, childWeight)
		k = child
	end
	writei32(queue, k * 4, x)
	writef32(weights, k * 4, weight)
end

-- Inserts an element. Returns true: elements may repeat.
function PathfindQueue.add(self: PathfindQueue, e: number, weight: number): boolean
	weight = Num.f32(weight)
	local i = self.size
	if i >= self.capacity then
		growToSize(self, i + 1)
	end
	self.size = i + 1
	if i == 0 then
		writei32(self.queue, 0, e)
		writef32(self.weights, 0, weight)
	else
		siftUp(self, i, e, weight)
	end
	return true
end

-- The head of the queue, left in place, or 0 if it is empty.
function PathfindQueue.peek(self: PathfindQueue): number
	return if self.size == 0 then 0 else readi32(self.queue, 0)
end

-- Removes every element.
function PathfindQueue.clear(self: PathfindQueue)
	self.size = 0
end

-- Removes and returns the head of the queue, or 0 if it is empty.
function PathfindQueue.poll(self: PathfindQueue): number
	if self.size == 0 then
		return 0
	end
	local s = self.size - 1
	self.size = s
	local result = readi32(self.queue, 0)
	if s ~= 0 then
		siftDown(self, 0, readi32(self.queue, s * 4), readf32(self.weights, s * 4))
	end
	return result
end

return PathfindQueue
