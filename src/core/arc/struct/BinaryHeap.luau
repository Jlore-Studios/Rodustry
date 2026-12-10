--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/BinaryHeap.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: capacity is Java's nodes.length; renames below.
--
-- A binary heap of nodes, each with a float value: the least value at the top, or the greatest in a max heap.
-- @author Nathan Sweet
--
-- The translation:
-- - nodes is a Luau array, so Java's nodes[i] is nodes[i + 1], and capacity is Java's nodes.length. A node's index is
--   Java's, from 0.
-- - BinaryHeap.Node is Java's nested class: Node.new(value), its value rounded to a float. A class that extends it
--   takes Node as its metatable's __index.
-- - Overloads: add(node) and add(node, value) are add(node, value?). Java's private remove(int) is a local function,
--   and pop() calls it, as Java's does.
-- - Where Java's code dereferences null (down() with no right child, in a max heap of values no greater than
--   Float.MIN_VALUE, or a min heap of values no less than Float.MAX_VALUE; contains(node, false) once it reaches an
--   empty slot), this errors NullPointerException at the same point and leaves what Java's leaves. pop() on an empty
--   heap leaves size at -1, as Java's does before it throws.
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")

local FLOAT_MIN_VALUE = 2 ^ -149 -- Float.MIN_VALUE, the least positive float
local FLOAT_MAX_VALUE = 3.4028234663852886e38 -- Float.MAX_VALUE

local BinaryHeap = {}
BinaryHeap.__index = BinaryHeap

local Node = {}
Node.__index = Node
BinaryHeap.Node = Node

export type Node = typeof(setmetatable({} :: { value: number, index: number }, Node))

type Fields = {
	isMaxHeap: boolean,
	size: number,
	nodes: { Node },
	capacity: number,
}

export type BinaryHeap = typeof(setmetatable({} :: Fields, BinaryHeap))

function Node.new(value: number): Node
	return setmetatable({ value = Num.f32(value), index = 0 }, Node)
end

function Node.getValue(self: Node): number
	return self.value
end

function Node.toString(self: Node): string
	return Num.floatToString(self.value)
end

Node.__tostring = function(self: Node): string
	return self:toString()
end

-- Java's ArrayIndexOutOfBoundsException for nodes[i].
local function checkIndex(i: number, length: number)
	if i < 0 or i >= length then
		error(`Index {i} out of bounds for length {length}`, 3)
	end
end

local function nonNull(node: Node?): Node
	if node == nil then
		error("NullPointerException", 3)
	end
	return node
end

-- Java's new BinaryHeap() (room for 16, a min heap) and new BinaryHeap(capacity, isMaxHeap).
function BinaryHeap.new(capacity: number?, isMaxHeap: boolean?): BinaryHeap
	local n = if capacity == nil then 16 else capacity
	if n < 0 then
		error(`NegativeArraySizeException: {n}`, 2)
	end
	return setmetatable({ isMaxHeap = isMaxHeap == true, size = 0, nodes = {}, capacity = n } :: Fields, BinaryHeap)
end

-- Java's x instanceof BinaryHeap: x's class is BinaryHeap or one that extends it.
function BinaryHeap.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local mt = getmetatable(x)
	while type(mt) == "table" do
		if mt == BinaryHeap then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- Moves the node at index up until its parent's value is no greater (no less, in a max heap).
local function up(self: BinaryHeap, index: number)
	local nodes = self.nodes
	checkIndex(index, self.capacity)
	local node = nonNull(nodes[index + 1])
	local value = node.value
	while index > 0 do
		local parentIndex = (index - 1) // 2
		local parent = nonNull(nodes[parentIndex + 1])
		if (value < parent.value) ~= self.isMaxHeap then
			nodes[index + 1] = parent
			parent.index = index
			index = parentIndex
		else
			break
		end
	end
	nodes[index + 1] = node
	node.index = index
end

-- Moves the node at index down until its children's values are no less (no greater, in a max heap).
local function down(self: BinaryHeap, index: number)
	local nodes = self.nodes
	local size = self.size
	local isMaxHeap = self.isMaxHeap

	checkIndex(index, self.capacity)
	local node = nonNull(nodes[index + 1])
	local value = node.value

	while true do
		local leftIndex = 1 + index * 2
		if leftIndex >= size then
			break
		end
		local rightIndex = leftIndex + 1

		-- Always has a left child.
		checkIndex(leftIndex, self.capacity)
		local leftNode = nonNull(nodes[leftIndex + 1])
		local leftValue = leftNode.value

		-- May have a right child.
		local rightNode: Node?
		local rightValue: number
		if rightIndex >= size then
			rightNode = nil
			rightValue = if isMaxHeap then FLOAT_MIN_VALUE else FLOAT_MAX_VALUE
		else
			checkIndex(rightIndex, self.capacity)
			rightNode = nonNull(nodes[rightIndex + 1])
			rightValue = (rightNode :: Node).value
		end

		-- The least of the three values is the parent.
		if (leftValue < rightValue) ~= isMaxHeap then
			if leftValue == value or ((leftValue > value) ~= isMaxHeap) then
				break
			end
			nodes[index + 1] = leftNode
			leftNode.index = index
			index = leftIndex
		else
			if rightValue == value or ((rightValue > value) ~= isMaxHeap) then
				break
			end
			nodes[index + 1] = rightNode :: any
			nonNull(rightNode).index = index
			index = rightIndex
		end
	end

	nodes[index + 1] = node
	node.index = index
end

-- Adds node, first setting its value to value if given. Returns node.
function BinaryHeap.add(self: BinaryHeap, node: Node, value: number?): Node
	if value ~= nil then
		nonNull(node).value = Num.f32(value)
	end
	-- Expand if necessary.
	local size = self.size
	if size == self.capacity then
		local newCapacity = Num.int32(size * 2)
		if newCapacity < 0 then
			error(`NegativeArraySizeException: {newCapacity}`, 2)
		end
		self.nodes = table.move(self.nodes, 1, size, 1, {})
		self.capacity = newCapacity
	end
	-- Insert at the end and bubble up.
	nonNull(node).index = size
	checkIndex(size, self.capacity)
	self.nodes[size + 1] = node
	self.size = size + 1
	up(self, size)
	return node
end

-- Whether the heap holds node (which may be nil), by == if identity, else by equals. Like Java's, it looks at every
-- slot of the array, not only the first size.
function BinaryHeap.contains(self: BinaryHeap, node: Node?, identity: boolean): boolean
	local nodes = self.nodes
	if identity or node == nil then
		for i = 1, self.capacity do
			if rawequal(nodes[i], node) then
				return true
			end
		end
	else
		for i = 1, self.capacity do
			if Obj.equals(nonNull(nodes[i]), node) then
				return true
			end
		end
	end
	return false
end

function BinaryHeap.peek(self: BinaryHeap): Node
	if self.size == 0 then
		error("The heap is empty.", 2)
	end
	checkIndex(0, self.capacity)
	return self.nodes[1]
end

-- Java's private remove(int index).
local function removeAt(self: BinaryHeap, index: number): Node
	local nodes = self.nodes
	checkIndex(index, self.capacity)
	local removed = nodes[index + 1]
	local size = self.size - 1
	self.size = size
	checkIndex(size, self.capacity)
	nodes[index + 1] = nodes[size + 1]
	nodes[size + 1] = nil
	if size > 0 and index < size then
		down(self, index)
	end
	return removed
end

function BinaryHeap.pop(self: BinaryHeap): Node
	return removeAt(self, 0)
end

-- Removes node, which must be in the heap: it removes whatever is at node's index.
function BinaryHeap.remove(self: BinaryHeap, node: Node): Node
	return removeAt(self, nonNull(node).index)
end

-- Whether the heap is empty.
function BinaryHeap.isEmpty(self: BinaryHeap): boolean
	return self.size == 0
end

function BinaryHeap.clear(self: BinaryHeap)
	for i = 1, self.size do
		self.nodes[i] = nil
	end
	self.size = 0
end

-- Sets node's value and moves it up or down to its place.
function BinaryHeap.setValue(self: BinaryHeap, node: Node, value: number)
	local oldValue = nonNull(node).value
	value = Num.f32(value)
	node.value = value
	if (value < oldValue) ~= self.isMaxHeap then
		up(self, node.index)
	else
		down(self, node.index)
	end
end

-- Equal if obj is a BinaryHeap of the same size whose nodes hold the same values, slot by slot (by ==, so NaN
-- never matches).
function BinaryHeap.equals(self: BinaryHeap, obj: any): boolean
	if not BinaryHeap.instanceOf(obj) then
		return false
	end
	local other = obj :: BinaryHeap
	if other.size ~= self.size then
		return false
	end
	for i = 1, self.size do
		if nonNull(other.nodes[i]).value ~= nonNull(self.nodes[i]).value then
			return false
		end
	end
	return true
end

function BinaryHeap.hashCode(self: BinaryHeap): number
	local h = 1
	for i = 1, self.size do
		h = Num.int32(Num.imul(h, 31) + Num.floatToIntBits(nonNull(self.nodes[i]).value))
	end
	return h
end

function BinaryHeap.toString(self: BinaryHeap): string
	if self.size == 0 then
		return "[]"
	end
	local nodes = self.nodes
	checkIndex(0, self.capacity)
	local parts = { Num.floatToString(nonNull(nodes[1]).value) }
	for i = 1, self.size - 1 do
		table.insert(parts, Num.floatToString(nonNull(nodes[i + 1]).value))
	end
	return `[{table.concat(parts, ", ")}]`
end

BinaryHeap.__tostring = function(self: BinaryHeap): string
	return self:toString()
end

return BinaryHeap
