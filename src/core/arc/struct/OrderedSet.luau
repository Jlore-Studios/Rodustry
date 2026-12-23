--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/OrderedSet.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: translated to Luau; addAll(OrderedSet) is addAllOrderedSet.

-- An ObjectSet that also stores keys in a Seq using the insertion order. Iteration over the orderedItems() Seq, the
-- iterator() and toString() is ordered and faster than an unordered set. Keys can also be accessed and the order
-- changed using orderedItems(). There is some additional overhead for put and remove. When used for faster
-- iteration versus ObjectSet and the order does not actually matter, copying during remove can be greatly reduced
-- by setting Seq.ordered to false for orderedItems().
-- @author Nathan Sweet
--
-- The translation:
-- - OrderedSet's metatable is ObjectSet, so it has ObjectSet's methods where Java's inherits them, and a method that
--   calls another through self (add, remove, clear, ensureCapacity, iterator) reaches OrderedSet's, as Java's
--   virtual calls do. Java's super.add(key) is Super.add(self, key).
-- - OrderedSet.new(): capacity 51 and load factor 0.8. new(initialCapacity, loadFactor?), and new(set), a copy of
--   another OrderedSet. The static with(T...) takes the keys: OrderedSet.with(a, b).
-- - add(key, index?) is Java's add(T) and add(T, int). Java picks an overload of addAll by the static type of its
--   argument, and calls ObjectSet's addAll(ObjectSet) for any set typed ObjectSet, an OrderedSet among them: that one
--   iterates the other set's table. OrderedSet's own addAll(OrderedSet), which iterates the other set's items, is
--   addAllOrderedSet.
-- - iterator() hands out OrderedSetIterators in turn, as ObjectSet's hands out its own. for _, key in set iterates in
--   insertion order, its first value the key's index.
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectSet = require("./ObjectSet")
local Seq = require("./Seq")

local Super: any = ObjectSet

local OrderedSet = setmetatable({}, ObjectSet)
OrderedSet.__index = OrderedSet

-- OrderedSetIterator, Java's OrderedSet.OrderedSetIterator.
local OrderedSetIterator = setmetatable({}, ObjectSet.ObjectSetIterator)
OrderedSetIterator.__index = OrderedSetIterator
OrderedSet.OrderedSetIterator = OrderedSetIterator

export type OrderedSet = any
export type OrderedSetIterator = any

-- Java's x instanceof OrderedSet: x's class is OrderedSet or a class that extends it.
function OrderedSet.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while class ~= nil do
		if rawequal(class, OrderedSet) then
			return true
		end
		class = if type(class) == "table" then getmetatable(class) else nil
	end
	return false
end

-- OrderedSet.new(): capacity 51, load factor 0.8. new(initialCapacity, loadFactor?): a set that holds
-- initialCapacity keys before it grows. new(set): a copy of another OrderedSet.
function OrderedSet.new(a: any?, loadFactor: number?): OrderedSet
	local self: any
	if OrderedSet.instanceOf(a) then
		self = ObjectSet.new(a)
		self.items = Seq.new((a :: any).items)
	elseif a == nil then
		self = ObjectSet.new()
		self.items = Seq.new()
	else
		self = ObjectSet.new(a, loadFactor)
		self.items = Seq.new(a)
	end
	return setmetatable(self, OrderedSet)
end

-- Returns true if the key was not already in the set. add(key, index): also moves the key to index in the order,
-- whether it was there before or not.
function OrderedSet.add(self: OrderedSet, key: any, index: number?): boolean
	if index == nil then
		if not Super.add(self, key) then
			return false
		end
		self.items:add(key)
		return true
	end
	if not Super.add(self, key) then
		local oldIndex = self.items:indexOf(key, true)
		if oldIndex ~= index then
			self.items:insert(index, self.items:removeInt(oldIndex))
		end
		return false
	end
	self.items:insert(index, key)
	return true
end

-- Adds another OrderedSet's keys in its order. Java's addAll(OrderedSet).
function OrderedSet.addAllOrderedSet(self: OrderedSet, set: OrderedSet)
	self:ensureCapacity(set.size)
	local keys = set.items.items
	for i = 1, set.items.size do
		self:add(keys[i])
	end
end

function OrderedSet.ensureCapacity(self: OrderedSet, additionalCapacity: number)
	Super.ensureCapacity(self, additionalCapacity)
	self.items:ensureCapacity(additionalCapacity)
end

-- Returns true if the key was removed.
function OrderedSet.remove(self: OrderedSet, key: any): boolean
	if not Super.remove(self, key) then
		return false
	end
	self.items:remove(key, false)
	return true
end

-- Removes and returns the key at index in the order.
function OrderedSet.removeIndex(self: OrderedSet, index: number): any
	local key = self.items:removeInt(index)
	Super.remove(self, key)
	return key
end

-- Changes the item before to after without changing its position in the order. Returns true if after has been
-- added to the OrderedSet and before has been removed; returns false if after is already present or before is not
-- present. If you are iterating over an OrderedSet and have an index, you should prefer alterIndex(), which doesn't
-- need to search for an index like this does and so can be faster.
function OrderedSet.alter(self: OrderedSet, before: any, after: any): boolean
	if self:contains(after) then
		return false
	end
	if not Super.remove(self, before) then
		return false
	end
	Super.add(self, after)
	self.items:set(self.items:indexOf(before, false), after)
	return true
end

-- Changes the item at the given index in the order to after, without changing the ordering of other items. If
-- after is already present, this returns false; it will also return false if index is invalid for the size of this
-- set. Otherwise, it returns true. Unlike alter(), this operates in constant time.
function OrderedSet.alterIndex(self: OrderedSet, index: number, after: any): boolean
	if index < 0 or index >= self.size or self:contains(after) then
		return false
	end
	Super.remove(self, self.items:get(index))
	Super.add(self, after)
	self.items:set(index, after)
	return true
end

-- clear(): removes every key. clear(maximumCapacity): also shrinks the table to hold maximumCapacity keys, if it
-- is larger.
function OrderedSet.clear(self: OrderedSet, maximumCapacity: number?)
	self.items:clear()
	Super.clear(self, maximumCapacity)
end

-- The keys in their order: the Seq itself, not a copy.
function OrderedSet.orderedItems(self: OrderedSet): any
	return self.items
end

function OrderedSet.first(self: OrderedSet): any
	return self.items:first()
end

-- Java's hashCode: the size plus every key's hash, in the order.
function OrderedSet.hashCode(self: OrderedSet): number
	local h = self.size
	local items = self.items.items
	for i = 1, self.items.size do
		local key = items[i]
		if key ~= nil then
			h = Num.int32(h + Obj.hashCode(key))
		end
	end
	return h
end

-- Java's equals: another ObjectSet of the same size that contains each of these keys.
function OrderedSet.equals(self: OrderedSet, obj: any): boolean
	if not ObjectSet.instanceOf(obj) then
		return false
	end
	local other = obj :: any
	if other.size ~= self.size then
		return false
	end
	local items = self.items.items
	for i = 1, self.items.size do
		if items[i] ~= nil and not other:contains(items[i]) then
			return false
		end
	end
	return true
end

-- One of the set's two OrderedSetIterators, reset, the other marked invalid.
function OrderedSet.iterator(self: OrderedSet): OrderedSetIterator
	if self.iterator1 == nil then
		self.iterator1 = OrderedSetIterator.new(self)
		self.iterator2 = OrderedSetIterator.new(self)
	end
	if not self.iterator1.valid then
		self.iterator1:reset()
		self.iterator1.valid = true
		self.iterator2.valid = false
		return self.iterator1
	end
	self.iterator2:reset()
	self.iterator2.valid = true
	self.iterator1.valid = false
	return self.iterator2
end

-- Java's items.items[i]: the Seq's backing array, nil past its size and an error past its capacity. An add at an
-- index past the items' size puts the key in the table and then throws, so the set's size can pass the items'.
local function arrayItem(items: any, i: number): any
	if i >= items.capacity then
		error(`Index {i} out of bounds for length {items.capacity}`, 3)
	end
	return items.items[i + 1]
end

-- toString(): "{a, b}", in the order. toString(separator): the keys joined by separator, by the items' toString.
function OrderedSet.toString(self: OrderedSet, separator: string?): string
	if separator ~= nil then
		return self.items:toString(separator)
	end
	if self.size == 0 then
		return "{}"
	end
	local items = self.items
	local parts = { Obj.toString(arrayItem(items, 0)) }
	for i = 1, self.size - 1 do
		table.insert(parts, Obj.toString(arrayItem(items, i)))
	end
	return "{" .. table.concat(parts, ", ") .. "}"
end

OrderedSet.__tostring = ObjectSet.__tostring

function OrderedSetIterator.new(set: OrderedSet): OrderedSetIterator
	local self = setmetatable({
		hasNextField = false,
		set = set,
		nextIndex = -1,
		currentIndex = -1,
		valid = true,
		items = set.items,
	}, OrderedSetIterator)
	self:reset()
	return self
end

function OrderedSetIterator.reset(self: OrderedSetIterator)
	self.nextIndex = 0
	self.hasNextField = self.set.size > 0
end

function OrderedSetIterator.next(self: OrderedSetIterator): any
	if not self.hasNextField then
		error("NoSuchElementException", 2)
	end
	if not self.valid then
		error("#iterator() cannot be used nested.", 2)
	end
	local key = self.items:get(self.nextIndex)
	self.nextIndex += 1
	self.hasNextField = self.nextIndex < self.set.size
	return key
end

-- Removes the key next last returned.
function OrderedSetIterator.remove(self: OrderedSetIterator)
	if self.nextIndex < 0 then
		error("next must be called before remove.", 2)
	end
	self.nextIndex -= 1
	self.set:removeIndex(self.nextIndex)
end

-- The keys not yet returned, added to array, or to a new Seq.
function OrderedSetIterator.toSeq(self: OrderedSetIterator, array: any?): any
	local out: any = if array then array else Seq.new(true, self.set.size - self.nextIndex)
	out:addAll(self.items, self.nextIndex, self.items.size - self.nextIndex)
	self.nextIndex = self.items.size
	self.hasNextField = false
	return out
end

-- for _, key in iterator: what is left of it. The first value is the key's index in the order.
function OrderedSetIterator.__iter(self: OrderedSetIterator): () -> (number?, any)
	return function()
		if not self:hasNext() then
			return nil, nil
		end
		local key = self:next()
		return self.nextIndex - 1, key
	end
end

-- for _, key in set: Java's for-each, through iterator(), in insertion order.
function OrderedSet.__iter(self: OrderedSet)
	return OrderedSetIterator.__iter(self:iterator())
end

-- A set of the given keys, in their order.
function OrderedSet.with(...: any): OrderedSet
	local set = OrderedSet.new()
	set:addAll(table.pack(...))
	return set
end

return OrderedSet
