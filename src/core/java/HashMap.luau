--!strict
-- Rodustry: original file (GPL-3.0).
-- java.util.HashMap, for upstream's few whose order shows: Settings saves its values in the order one iterates. It
-- iterates as Java's does: by bucket, the hash's low bits, and within a bucket in the order added, with the table
-- doubling past three quarters full. Keys hash and compare by Obj's rules, so a key whose Java hash is its identity has
-- no order to match.
--
-- A bucket of nine keys or more turns into a tree in Java, whose root moves to the front: that isn't ported, and errors.
-- for _, key, value in map iterates the entries, and keySet() is an array of the keys.
local Obj = require("./Obj")

local HashMap = {}
HashMap.__index = HashMap

type Node = { hash: number, key: any, value: any }
export type HashMap = typeof(setmetatable({} :: { buckets: { { Node } }, capacity: number, count: number }, HashMap))

local TREEIFY_THRESHOLD = 8
local MIN_TREEIFY_CAPACITY = 64

function HashMap.new(): HashMap
	return setmetatable({ buckets = {}, capacity = 16, count = 0 }, HashMap)
end

local function spread(key: any): number
	local h = Obj.hashCode(key) % 4294967296
	return bit32.bxor(h, bit32.rshift(h, 16))
end

local function find(self: HashMap, key: any): (Node?, number, number)
	local hash = spread(key)
	local index = bit32.band(hash, self.capacity - 1)
	local bucket = self.buckets[index]
	if bucket ~= nil then
		for i, node in bucket do
			if node.hash == hash and (rawequal(node.key, key) or Obj.equals(node.key, key)) then
				return node, index, i
			end
		end
	end
	return nil, index, hash
end

-- Doubles the table. Each bucket's keys keep their order in the two it splits into.
local function resize(self: HashMap)
	local old, oldCapacity = self.buckets, self.capacity
	local buckets: { { Node } } = {}
	self.capacity = oldCapacity * 2
	for index = 0, oldCapacity - 1 do
		local from = old[index]
		if from == nil then
			continue
		end
		for _, node in from do
			local at = bit32.band(node.hash, self.capacity - 1)
			local bucket = buckets[at]
			if bucket == nil then
				bucket = {}
				buckets[at] = bucket
			end
			table.insert(bucket, node)
		end
	end
	self.buckets = buckets
end

function HashMap.get(self: HashMap, key: any): any
	local node = find(self, key)
	return if node then node.value else nil
end

function HashMap.containsKey(self: HashMap, key: any): boolean
	return find(self, key) ~= nil
end

-- Returns the value there was.
function HashMap.put(self: HashMap, key: any, value: any): any
	local node, index, hash = find(self, key)
	if node ~= nil then
		local before = node.value
		node.value = value
		return before
	end
	local bucket = self.buckets[index]
	if bucket == nil then
		bucket = {}
		self.buckets[index] = bucket
	end
	table.insert(bucket, { hash = hash, key = key, value = value })
	if #bucket > TREEIFY_THRESHOLD then
		if self.capacity >= MIN_TREEIFY_CAPACITY then
			error("HashMap: a bucket of nine keys is not yet ported", 2)
		end
		resize(self)
	end
	self.count += 1
	if self.count > 0.75 * self.capacity then
		resize(self)
	end
	return nil
end

-- Returns the value there was.
function HashMap.remove(self: HashMap, key: any): any
	local node, index, i = find(self, key)
	if node == nil then
		return nil
	end
	table.remove(self.buckets[index], i)
	self.count -= 1
	return node.value
end

-- Removes every key. The table keeps its size, as Java's does.
function HashMap.clear(self: HashMap)
	self.buckets = {}
	self.count = 0
end

function HashMap.size(self: HashMap): number
	return self.count
end

function HashMap.keySet(self: HashMap): { any }
	local keys = {}
	for _, key in self :: any do
		table.insert(keys, key)
	end
	return keys
end

function HashMap.__iter(self: HashMap): any
	local index, i = 0, 0
	return function(_: any, n: number?): (number?, any, any)
		while index < self.capacity do
			local bucket = self.buckets[index]
			i += 1
			local node = bucket and bucket[i]
			if node then
				return (n or 0) + 1, node.key, node.value
			end
			index += 1
			i = 0
		end
		return nil, nil, nil
	end,
		nil,
		0
end

return HashMap
