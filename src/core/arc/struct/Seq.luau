--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/Seq.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: translated to Luau.

-- A resizable, ordered or unordered array of objects. If unordered, this class avoids a memory copy when removing
-- elements (the last element is moved to the removed element's position).
-- @author Nathan Sweet
--
-- The translation:
-- - A loop that calls back reads size and items at every step, as Java's for(int i = 0; i < size; i++) does, so a
--   callback that adds or removes items changes what the loop sees as it would in Java.
-- - items is a Luau array, so Java's items[i] is items[i + 1]. Every index a method takes or returns is Java's, from
--   0. A Seq may hold nil, as Java's holds null: size, not #items, says how many it holds.
-- - capacity is Java's items.length, and the array grows, shrinks and is replaced when Java's is. A Luau table needs
--   no room set aside, but Java's removeRange leaves items behind past size, and setSize brings them back until the
--   array is next replaced: capacity keeps that as it is. Java's Class arguments, which choose the backing array's
--   type, are dropped: new Seq<>(Block.class) is Seq.new(), and toArray(Class) is toArray().
-- - Elements are compared and hashed as Java's equals and hashCode would (src/core/java/Obj.luau).
-- - Overloads that differ by type take the distinguishing parameter's type as a suffix: contains(Boolf) is
--   containsBoolf, indexOf(Boolf) indexOfBoolf, remove(Boolf) removeBoolf, remove(int) removeInt, min(Floatf)
--   minFloatf (and max, sort), add(Seq) addSeq, add(T[]) addArray, with(Cons) withCons, the static with(Iterable)
--   withIterable. Java's static map(T[], Func) and select(T[], Boolf) share their names with instance methods: they are
--   mapArray and selectArray. random(T exclude) is randomExclude. A T parameter always gets its own name, since a T
--   can be a function or a Seq. Overloads Luau can tell apart as it runs (a Seq, a Luau array or a function; or how
--   many arguments were passed, counting nils) are one method: set, addAll, removeAll, replace, add with up to four
--   values.
-- - Java's static with(T...) takes the elements. Its array overload is Seq.new(array); Java's varargs addAll(a, b, c)
--   is addAll({a, b, c}).
-- - x instanceof Seq is Seq.instanceOf(x), true for a subclass too. A subclass's metatable is its parent class.
-- - for i, item in seq do ... end iterates as Java's for-each does, i from 0, reading size as it goes. Any Java
--   Iterable iterates as for _, item in x, its item the second value. Code that removes as it walks uses iterator(),
--   Java's SeqIterator (hasNext, next and remove), which SeqIterable's iterator() returns in Java. Iterators allocate
--   nothing to count, so iteratorsAllocated stays 0.
-- - list() and toArray() return Luau arrays.
local FloatSeq = require("./FloatSeq")
local IntSeq = require("./IntSeq")
local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectIntMap = require("./ObjectIntMap")
local ObjectMap = require("./ObjectMap")
local ObjectSet = require("./ObjectSet")
local Select = require("../util/Select")
local Sort = require("./Sort")
local Structs = require("../util/Structs")

local f32, int32 = Num.f32, Num.int32
local equals = Obj.equals

-- Java's growth: (int)(size * factor) in floats, and never below 8.
local function grown(size: number, factor: number): number
	return math.max(8, Num.toInt(f32(size * factor)))
end

local F1_75, F1_8 = 1.75, f32(1.8)

local Seq = {}
Seq.__index = Seq

Seq.iteratorsAllocated = 0

type Fields = {
	-- Provides direct access to the underlying array, from index 1 to size. If the Seq's generic type is not Object,
	-- this field may only be accessed if the Seq was created with a Class argument.
	items: { any },
	size: number,
	ordered: boolean,
	-- Java's items.length: how many items the array holds before it must grow. Nothing past it is set.
	capacity: number,
}

export type Seq = typeof(setmetatable({} :: Fields, Seq))

local function outOfBounds(message: string): never
	error(message, 3)
end

-- Java's x instanceof Seq: x's class is Seq or a class that extends it. A subclass is a table whose metatable is its
-- parent, so walking the metatables reaches Seq (SnapshotSeq's metatable is Seq; it copies __iter and __tostring).
function Seq.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while class ~= nil do
		if rawequal(class, Seq) then
			return true
		end
		class = if type(class) == "table" then getmetatable(class) else nil
	end
	return false
end

local isSeq = Seq.instanceOf

-- Seq.new(): ordered. Seq.new(capacity), Seq.new(ordered), Seq.new(ordered, capacity): capacity is dropped.
-- Seq.new(seq): a copy, ordered as it is. Seq.new(array): an ordered Seq of a Luau array's elements.
-- Seq.new(ordered, array, start, count): count elements of array from its index start (from 0).
function Seq.new(a: any?, b: any?, c: number?, d: number?): Seq
	local self = setmetatable({ items = {}, size = 0, ordered = true, capacity = 16 } :: Fields, Seq)
	if type(a) == "boolean" then
		self.ordered = a
		if type(b) == "table" then
			local start, count = c :: number, d :: number
			if count < 0 then
				error(`NegativeArraySizeException: {count}`, 2)
			end
			table.move(b, start + 1, start + count, 1, self.items)
			self.size = count
			self.capacity = count
		elseif type(b) == "number" then
			self.capacity = b
		end
	elseif type(a) == "number" then
		self.capacity = a
	elseif isSeq(a) then
		local other = a :: any
		self.ordered = other.ordered
		table.move(other.items, 1, other.size, 1, self.items)
		self.size = other.size
		self.capacity = other.size
	elseif type(a) == "table" then
		local array = a :: { any }
		table.move(array, 1, #array, 1, self.items)
		self.size = #array
		self.capacity = #array
	end
	return self
end

-- A Seq of the given values, adding all of each Seq among them.
function Seq.withArrays(...: any): Seq
	local result = Seq.new()
	for i = 1, select("#", ...) do
		local a = select(i, ...)
		if isSeq(a) then
			result:addAll(a)
		else
			result:add(a)
		end
	end
	return result
end

-- An ordered Seq of the given values.
function Seq.with(...: any): Seq
	local result = Seq.new()
	local n = select("#", ...)
	result.items = { ... }
	result.size = n
	result.capacity = n
	return result
end

-- A Seq of the items of anything Luau can iterate, each the second value it yields. Java's static with(Iterable).
function Seq.withIterable(iterable: any): Seq
	local out = Seq.new()
	for _, thing in iterable do
		out:add(thing)
	end
	return out
end

-- A Seq of mapper(item) for each item of a Luau array. Java's static map(T[], Func).
function Seq.mapArray(array: { any }, mapper: (any) -> any): Seq
	local result = Seq.new(#array)
	for i = 1, #array do
		result:add(mapper(array[i]))
	end
	return result
end

-- A Seq of the items of a Luau array that pass test. Java's static select(T[], Boolf).
function Seq.selectArray(array: { any }, test: (any) -> boolean): Seq
	local out = Seq.new(#array)
	for _, t in array do
		if test(t) then
			out:add(t)
		end
	end
	return out
end

-- A new ObjectMap of keygen(item) to valgen(item), or to the item itself if valgen is not given.
function Seq.asMap(self: Seq, keygen: (any) -> any, valgen: ((any) -> any)?): ObjectMap.ObjectMap
	local map = ObjectMap.new()
	local i = 1
	while i <= self.size do
		local item = self.items[i]
		map:put(keygen(item), if valgen then valgen(item) else item)
		i += 1
	end
	return map
end

-- A new ObjectMap of keygen(item) to a Seq of the items with that key, in order.
function Seq.groupBy(self: Seq, keygen: (any) -> any): ObjectMap.ObjectMap
	local map = ObjectMap.new()
	local i = 1
	while i <= self.size do
		local item = self.items[i]
		map:getProv(keygen(item), Seq.new):add(item)
		i += 1
	end
	return map
end

-- A new ObjectIntMap of keygen(item) to how many items have that key.
function Seq.groupByCount(self: Seq, keygen: (any) -> any): ObjectIntMap.ObjectIntMap
	local map = ObjectIntMap.new()
	local i = 1
	while i <= self.size do
		map:increment(keygen(self.items[i]))
		i += 1
	end
	return map
end

-- A new ObjectSet of the items.
function Seq.asSet(self: Seq): ObjectSet.ObjectSet
	return ObjectSet.withSeq(self)
end

function Seq.copy(self: Seq): Seq
	return Seq.new(self)
end

-- The items, as a Luau array. Java returns an ArrayList.
function Seq.list(self: Seq): { any }
	return table.move(self.items, 1, self.size, 1, {})
end

-- The float sum of summer(item) over the items, rounded as Java's float sum is.
function Seq.sumf(self: Seq, summer: (any) -> number): number
	local sum = 0
	local i = 1
	while i <= self.size do
		sum = f32(sum + f32(summer(self.items[i]))) -- Floatf returns a float
		i += 1
	end
	return sum
end

-- The int sum of summer(item) over the items, wrapped as Java's int sum is.
@native
function Seq.sum(self: Seq, summer: (any) -> number): number
	local sum = 0
	local i = 1
	while i <= self.size do
		sum = int32(sum + summer(self.items[i]))
		i += 1
	end
	return sum
end

-- each(consumer): consumer(item) for each item. each(pred, consumer): for each item that passes pred.
function Seq.each(self: Seq, a: (any) -> ...any, b: ((any) -> ())?)
	local i = 1
	if b ~= nil then
		while i <= self.size do
			if a(self.items[i]) then
				b(self.items[i])
			end
			i += 1
		end
		return
	end
	while i <= self.size do
		a(self.items[i])
		i += 1
	end
end

-- replace(mapper): replaces each item with mapper(item). replace(from, to): replaces the first item that equals
-- from with to, and returns whether it found one.
function Seq.replace(self: Seq, ...: any): any
	if select("#", ...) == 1 then
		local mapper = ...
		local i = 1
		while i <= self.size do
			self.items[i] = mapper(self.items[i])
			i += 1
		end
		return nil
	end
	local from, to = ...
	local idx = self:indexOf(from)
	if idx ~= -1 then
		self.items[idx + 1] = to
		return true
	end
	return false
end

-- For a Seq of Seqs: one Seq of all their items.
function Seq.flatten(self: Seq): Seq
	local arr = Seq.new()
	local i = 1
	while i <= self.size do
		arr:addAll(self.items[i])
		i += 1
	end
	return arr
end

-- One Seq of all the items of mapper(item) for each item.
function Seq.flatMap(self: Seq, mapper: (any) -> any): Seq
	local arr = Seq.new(self.size)
	local i = 1
	while i <= self.size do
		arr:addAll(mapper(self.items[i]))
		i += 1
	end
	return arr
end

function Seq.map(self: Seq, mapper: (any) -> any): Seq
	local arr = Seq.new(self.size)
	local i = 1
	while i <= self.size do
		arr:add(mapper(self.items[i]))
		i += 1
	end
	return arr
end

-- mapInt(mapper): a new IntSeq of each item through mapper. mapInt(mapper, retain): of the items retain keeps.
function Seq.mapInt(self: Seq, mapper: (any) -> number, retain: ((any) -> boolean)?): IntSeq.IntSeq
	local arr = IntSeq.new(self.size)
	local i = 1
	while i <= self.size do
		local item = self.items[i]
		if retain == nil or retain(item) then
			arr:add(mapper(item))
		end
		i += 1
	end
	return arr
end

-- A new FloatSeq of each item through mapper.
function Seq.mapFloat(self: Seq, mapper: (any) -> number): FloatSeq.FloatSeq
	local arr = FloatSeq.new(self.size)
	local i = 1
	while i <= self.size do
		arr:add(mapper(self.items[i]))
		i += 1
	end
	return arr
end

-- reducer(item, result) over the items, from initial.
function Seq.reduce(self: Seq, initial: any, reducer: (any, any) -> any): any
	local result = initial
	local i = 1
	while i <= self.size do
		result = reducer(self.items[i], result)
		i += 1
	end
	return result
end

-- Whether every item passes predicate.
function Seq.allMatch(self: Seq, predicate: (any) -> boolean): boolean
	local i = 1
	while i <= self.size do
		if not predicate(self.items[i]) then
			return false
		end
		i += 1
	end
	return true
end

-- Whether any item passes predicate. Java's contains(Boolf).
function Seq.containsBoolf(self: Seq, predicate: (any) -> boolean): boolean
	local i = 1
	while i <= self.size do
		if predicate(self.items[i]) then
			return true
		end
		i += 1
	end
	return false
end

-- min(func): the item func(result, item) finds least, the first of equals. min(filter, func): among the items that
-- pass filter.
function Seq.min(self: Seq, a: any, b: ((any, any) -> number)?): any
	local filter: ((any) -> boolean)?, func: (any, any) -> number
	if b ~= nil then
		filter, func = a, b
	else
		func = a
	end
	local result = nil
	local i = 1
	while i <= self.size do
		local t = self.items[i]
		if (filter == nil or filter(t)) and (result == nil or func(result, t) > 0) then
			result = t
		end
		i += 1
	end
	return result
end

-- The item func(result, item) finds greatest, the first of equals.
function Seq.max(self: Seq, func: (any, any) -> number): any
	local result = nil
	local i = 1
	while i <= self.size do
		local t = self.items[i]
		if result == nil or func(result, t) < 0 then
			result = t
		end
		i += 1
	end
	return result
end

-- minFloatf(func): the item with the least func(item), the last of equals. minFloatf(filter, func): among the items
-- that pass filter. Java's min(Floatf) and min(Boolf, Floatf).
function Seq.minFloatf(self: Seq, a: any, b: ((any) -> number)?): any
	local filter: ((any) -> boolean)?, func: (any) -> number
	if b ~= nil then
		filter, func = a, b
	else
		func = a
	end
	local result = nil
	local min = 3.4028234663852886e38 -- Float.MAX_VALUE
	local i = 1
	while i <= self.size do
		local t = self.items[i]
		if filter == nil or filter(t) then
			local val = f32(func(t)) -- Floatf returns a float
			if val <= min then
				result = t
				min = val
			end
		end
		i += 1
	end
	return result
end

-- The item with the greatest func(item), the last of equals. Java's max(Floatf).
function Seq.maxFloatf(self: Seq, func: (any) -> number): any
	local result = nil
	local max = -math.huge
	local i = 1
	while i <= self.size do
		local t = self.items[i]
		local val = f32(func(t)) -- Floatf returns a float
		if val >= max then
			result = t
			max = val
		end
		i += 1
	end
	return result
end

-- The first item that passes predicate, or nil.
function Seq.find(self: Seq, predicate: (any) -> boolean): any
	local i = 1
	while i <= self.size do
		if predicate(self.items[i]) then
			return self.items[i]
		end
		i += 1
	end
	return nil
end

-- cons(this), then this. Java's with(Cons).
function Seq.withCons(self: Seq, cons: (Seq) -> ()): Seq
	cons(self)
	return self
end

-- Adds value unless the Seq contains it, and returns whether it did.
@native
function Seq.addUnique(self: Seq, value: any): boolean
	if not self:contains(value) then
		self:add(value)
		return true
	end
	return false
end

-- Adds one to four values, nil among them if passed: Java's add(T), add(T, T), add(T, T, T) and add(T, T, T, T),
-- each growing the array when its own test says to.
@native
function Seq.add(self: Seq, ...: any): Seq
	local n = select("#", ...)
	local size = self.size
	if n == 1 then
		if size == self.capacity then
			self:resize(grown(size, F1_75))
		end
		self.items[size + 1] = ...
	elseif n >= 2 and n <= 4 then
		if size + n - 1 >= self.capacity then
			self:resize(grown(size, if n == 4 then F1_8 else F1_75)) -- 1.75 isn't enough when size=5.
		end
		local items = self.items
		for i = 1, n do
			items[size + i] = (select(i, ...))
		end
	else
		error(`add takes one to four values, not {n}: addAll takes any number`, 2)
	end
	self.size = size + n
	return self
end

-- Adds the items of another Seq. Java's add(Seq).
function Seq.addSeq(self: Seq, array: Seq): Seq
	return self:addAll(array)
end

-- Adds the elements of a Luau array. Java's add(T[]).
function Seq.addArray(self: Seq, array: { any }): Seq
	return self:addAll(array)
end

-- addAll(seq): the items of another Seq. addAll(seq, start, count): count of them from start. addAll(array) and
-- addAll(array, start, count): of a Luau array, start from 0. addAll(iterable): of any collection Luau can iterate,
-- in its order: each value it yields after its key.
function Seq.addAll(self: Seq, a: any, start: number?, count: number?): Seq
	if isSeq(a) then
		local other = a :: Seq
		if start ~= nil then
			if start + (count :: number) > other.size then
				error(`start + count must be <= size: {start} + {count} <= {other.size}`, 2)
			end
			return self:addAll(other.items, start, count)
		end
		return self:addAll(other.items, 0, other.size)
	elseif getmetatable(a) ~= nil then
		for _, t in a do
			self:add(t)
		end
		return self
	end
	local array = a :: { any }
	local from = start or 0
	local n = count or #array
	local sizeNeeded = self.size + n
	if sizeNeeded > self.capacity then
		self:resize(grown(sizeNeeded, F1_75))
	end
	-- Java's System.arraycopy throws before it copies, leaving size as it was.
	if from < 0 then
		error(`arraycopy: source index {from} out of bounds for object array`, 2)
	elseif n < 0 then
		error(`arraycopy: length {n} is negative`, 2)
	end
	table.move(array, from + 1, from + n, self.size + 1, self.items)
	self.size = sizeNeeded
	return self
end

-- set(seq) and set(array): the Seq's items become a copy of another's. set(index, value): sets one item.
function Seq.set(self: Seq, ...: any)
	if select("#", ...) == 2 then
		local index, value = ...
		if index >= self.size or index < 0 then
			outOfBounds(`index can't be >= size: {index} >= {self.size}`)
		end
		self.items[index + 1] = value
		return
	end
	local array = ...
	if rawequal(array, self) then
		return
	end
	self:clear()
	self:addAll(array)
end

-- The item at index * size, clamped to the items, or nil if there are none.
function Seq.getFrac(self: Seq, index: number): any
	if self:isEmpty() then
		return nil
	end
	return self:get(Mathf.clampInt(Num.toInt(f32(index * self.size)), 0, self.size - 1))
end

@native
function Seq.get(self: Seq, index: number): any
	if index >= self.size or index < 0 then
		outOfBounds(`index can't be >= size: {index} >= {self.size}`)
	end
	return self.items[index + 1]
end

-- Inserts value at index, moving what follows up one if ordered, or the item there to the end if not.
function Seq.insert(self: Seq, index: number, value: any)
	if index > self.size then
		outOfBounds(`index can't be > size: {index} > {self.size}`)
	end
	if self.size == self.capacity then
		self:resize(grown(self.size, F1_75))
	end
	if index < 0 then
		-- Java's array throws only here, once a full array has grown.
		outOfBounds(`Index {index} out of bounds for length {self.capacity}`)
	end
	local items = self.items
	if self.ordered then
		table.move(items, index + 1, self.size, index + 2)
	else
		items[self.size + 1] = items[index + 1]
	end
	self.size += 1
	items[index + 1] = value
end

function Seq.swap(self: Seq, first: number, second: number)
	if first >= self.size or first < 0 then
		outOfBounds(`first can't be >= size: {first} >= {self.size}`)
	end
	if second >= self.size or second < 0 then
		outOfBounds(`second can't be >= size: {second} >= {self.size}`)
	end
	local items = self.items
	items[first + 1], items[second + 1] = items[second + 1], items[first + 1]
end

-- Whether the Seq contains every item of another, compared with equals unless identity.
function Seq.containsAll(self: Seq, seq: Seq, identity: boolean?): boolean
	local others = seq.items
	for i = 1, seq.size do
		if not self:contains(others[i], identity) then
			return false
		end
	end
	return true
end

-- Whether the Seq contains value, compared with equals unless identity is true or value is nil.
@native
function Seq.contains(self: Seq, value: any, identity: boolean?): boolean
	local items = self.items
	local i = self.size
	if identity or value == nil then
		while i >= 1 do
			if rawequal(items[i], value) then
				return true
			end
			i -= 1
		end
	else
		while i >= 1 do
			if equals(value, items[i]) then
				return true
			end
			i -= 1
		end
	end
	return false
end

-- The first index of value, or -1, compared with equals unless identity is true or value is nil.
function Seq.indexOf(self: Seq, value: any, identity: boolean?): number
	local items = self.items
	if identity or value == nil then
		for i = 1, self.size do
			if rawequal(items[i], value) then
				return i - 1
			end
		end
	else
		for i = 1, self.size do
			if equals(value, items[i]) then
				return i - 1
			end
		end
	end
	return -1
end

-- The index of the first item that passes value, or -1. Java's indexOf(Boolf).
function Seq.indexOfBoolf(self: Seq, value: (any) -> boolean): number
	local items = self.items
	for i = 1, self.size do
		if value(items[i]) then
			return i - 1
		end
	end
	return -1
end

-- The last index of value, or -1, compared with equals unless identity is true or value is nil.
function Seq.lastIndexOf(self: Seq, value: any, identity: boolean?): number
	local items = self.items
	if identity or value == nil then
		for i = self.size, 1, -1 do
			if rawequal(items[i], value) then
				return i - 1
			end
		end
	else
		for i = self.size, 1, -1 do
			if equals(value, items[i]) then
				return i - 1
			end
		end
	end
	return -1
end

-- Removes the first item that passes value, and returns whether there was one. Java's remove(Boolf).
function Seq.removeBoolf(self: Seq, value: (any) -> boolean): boolean
	local i = 1
	while i <= self.size do
		if value(self.items[i]) then
			self:removeInt(i - 1)
			return true
		end
		i += 1
	end
	return false
end

-- Removes the first instance of value, compared with equals unless identity is true or value is nil, and returns
-- whether there was one.
function Seq.remove(self: Seq, value: any, identity: boolean?): boolean
	local items = self.items
	if identity or value == nil then
		for i = 1, self.size do
			if rawequal(items[i], value) then
				self:removeInt(i - 1)
				return true
			end
		end
	else
		for i = 1, self.size do
			if equals(value, items[i]) then
				self:removeInt(i - 1)
				return true
			end
		end
	end
	return false
end

-- Removes and returns the item at index. Java's remove(int).
function Seq.removeInt(self: Seq, index: number): any
	if index >= self.size or index < 0 then
		outOfBounds(`index can't be >= size: {index} >= {self.size}`)
	end
	local items = self.items
	local value = items[index + 1]
	self.size -= 1
	if self.ordered then
		table.move(items, index + 2, self.size + 1, index + 1)
	else
		items[index + 1] = items[self.size + 1]
	end
	items[self.size + 1] = nil
	return value
end

-- Removes the items from start to end, inclusive.
function Seq.removeRange(self: Seq, start: number, finish: number)
	if finish >= self.size then
		outOfBounds(`end can't be >= size: {finish} >= {self.size}`)
	end
	if start > finish then
		outOfBounds(`start can't be > end: {start} > {finish}`)
	end
	if start < 0 then
		outOfBounds(`start can't be < 0: {start}`) -- Java's array throws before anything moves
	end
	local items = self.items
	local count = finish - start + 1
	if self.ordered then
		table.move(items, start + count + 1, self.size, start + 1)
	else
		local lastIndex = self.size - 1
		for i = 0, count - 1 do
			items[start + i + 1] = items[lastIndex - i + 1]
		end
	end
	-- As Java's, this leaves the moved items behind past size, where setSize can bring them back until a resize.
	self.size -= count
end

-- removeAll(pred): removes every item that passes pred, and returns this. removeAll(seq, identity?): removes the
-- first instance of each of another Seq's items, compared with equals unless identity, and returns whether any went.
function Seq.removeAll(self: Seq, array: any, identity: boolean?): any
	if type(array) == "function" then
		-- Java's iterator: each removal steps the index back.
		local index = 0
		while index < self.size do
			local item = self.items[index + 1]
			index += 1
			if array(item) then
				index -= 1
				self:removeInt(index)
			end
		end
		return self
	end
	local other = array :: Seq
	local size = self.size
	local startSize = size
	local items = self.items
	for i = 0, other.size - 1 do
		local item = other:get(i)
		for ii = 1, size do
			if if identity then rawequal(item, items[ii]) else equals(item, items[ii]) then
				self:removeInt(ii - 1)
				size -= 1
				break
			end
		end
	end
	return size ~= startSize
end

-- pop(): removes and returns the last item. pop(constructor): constructor() if the Seq is empty.
function Seq.pop(self: Seq, constructor: (() -> any)?): any
	if constructor ~= nil and self.size == 0 then
		return constructor()
	end
	if self.size == 0 then
		error("IllegalStateException: Array is empty.", 0)
	end
	local item = self.items[self.size]
	self.items[self.size] = nil
	self.size -= 1
	return item
end

-- The last item.
@native
function Seq.peek(self: Seq): any
	if self.size == 0 then
		error("IllegalStateException: Array is empty.", 0)
	end
	return self.items[self.size]
end

-- The first item.
function Seq.first(self: Seq): any
	if self.size == 0 then
		error("IllegalStateException: Array is empty.", 0)
	end
	return self.items[1]
end

-- The first item, or nil if there is none.
function Seq.firstOpt(self: Seq): any
	if self.size == 0 then
		return nil
	end
	return self.items[1]
end

@native
function Seq.isEmpty(self: Seq): boolean
	return self.size == 0
end

function Seq.any(self: Seq): boolean
	return self.size > 0
end

@native
function Seq.clear(self: Seq): Seq
	local items = self.items
	for i = 1, self.size do
		items[i] = nil
	end
	self.size = 0
	return self
end

-- Reduces the capacity to the size, to release memory when many items have been removed. Returns the items.
function Seq.shrink(self: Seq): { any }
	if self.capacity ~= self.size then
		self:resize(self.size)
	end
	return self.items
end

-- Grows the capacity to take additionalCapacity more items. Returns the items.
function Seq.ensureCapacity(self: Seq, additionalCapacity: number): { any }
	if additionalCapacity < 0 then
		error(`additionalCapacity must be >= 0: {additionalCapacity}`, 2)
	end
	local sizeNeeded = self.size + additionalCapacity
	if sizeNeeded > self.capacity then
		self:resize(math.max(8, sizeNeeded))
	end
	return self.items
end

-- Sets the size, leaving any values beyond the current size as the array holds them: nil, or what removeRange left
-- behind. Returns the items.
function Seq.setSize(self: Seq, newSize: number): { any }
	self:truncate(newSize)
	if newSize > self.capacity then
		self:resize(math.max(8, newSize))
	end
	self.size = newSize
	return self.items
end

-- Java's protected resize: a new items array of capacity newSize, with the first min(size, newSize) items and
-- nothing else. SnapshotSeq uses it to stop sharing items with a snapshot.
function Seq.resize(self: Seq, newSize: number): { any }
	local newItems = table.move(self.items, 1, math.min(self.size, newSize), 1, {})
	self.items = newItems
	self.capacity = newSize
	return newItems
end

-- Sorts the items, stably: by comparator, or without one by Comparable's order (Obj.compareTo). This method is not
-- thread safe (uses Sort.instance()).
function Seq.sort(self: Seq, comparator: ((any, any) -> number)?): Seq
	Sort.instance():sort(self, comparator)
	return self
end

-- Sorts the items by comparator(item), a float, lowest first. Java's sort(Floatf).
function Seq.sortFloatf(self: Seq, comparator: (any) -> number): Seq
	Sort.instance():sort(self, Structs.comparingFloat(comparator))
	return self
end

-- Sorts the items by keyExtractor(item), in its Comparable order.
function Seq.sortComparing(self: Seq, keyExtractor: (any) -> any): Seq
	self:sort(Structs.comparing(keyExtractor))
	return self
end

-- Clears this Seq, then adds the items of base that pass predicate.
function Seq.selectFrom(self: Seq, base: Seq, predicate: (any) -> boolean): Seq
	self:clear()
	base:each(function(t)
		if predicate(t) then
			self:add(t)
		end
	end)
	return self
end

-- Removes the items equal to an earlier one. They come back in the order a new ObjectSet of them iterates in, as
-- Java's do. Note that this allocates a new set. Mutates.
function Seq.distinct(self: Seq): Seq
	local set = self:asSet()
	self:clear()
	self:addAll(set)
	return self
end

-- This Seq, as a Seq of another type: the same Seq here.
function Seq.as(self: Seq): Seq
	return self
end

-- A new Seq of the items that pass predicate.
function Seq.select(self: Seq, predicate: (any) -> boolean): Seq
	local arr = Seq.new()
	local i = 1
	while i <= self.size do
		if predicate(self.items[i]) then
			arr:add(self.items[i])
		end
		i += 1
	end
	return arr
end

-- Removes every item that fails predicate.
function Seq.retainAll(self: Seq, predicate: (any) -> boolean): Seq
	return self:removeAll(function(e)
		return not predicate(e)
	end)
end

-- How many items pass predicate.
@native
function Seq.count(self: Seq, predicate: (any) -> boolean): number
	local count = 0
	local i = 1
	while i <= self.size do
		if predicate(self.items[i]) then
			count += 1
		end
		i += 1
	end
	return count
end

-- Selects the nth-lowest element from the Seq according to Comparator ranking. This might partially sort the Array.
-- The array must have a size greater than 0, or an error is thrown.
-- @param comparator used for comparison
-- @param kthLowest rank of desired object according to comparison, n is based on ordinal numbers, not array indices.
--   for min value use 1, for max value use size of array, using 0 results in runtime exception.
-- @return the value of the Nth lowest ranked object.
function Seq.selectRanked(self: Seq, comparator: (any, any) -> number, kthLowest: number): any
	if kthLowest < 1 then
		error("nth_lowest must be greater than 0, 1 = first, 2 = second...", 2)
	end
	return Select.instance():select(self.items, comparator, kthLowest, self.size)
end

-- As selectRanked, but returns the index, from 0, of the Nth lowest ranked object.
function Seq.selectRankedIndex(self: Seq, comparator: (any, any) -> number, kthLowest: number): number
	if kthLowest < 1 then
		error("nth_lowest must be greater than 0, 1 = first, 2 = second...", 2)
	end
	return Select.instance():selectIndex(self.items, comparator, kthLowest, self.size)
end

function Seq.reverse(self: Seq): Seq
	local items = self.items
	local lastIndex = self.size - 1
	for i = 0, self.size // 2 - 1 do
		local ii = lastIndex - i
		items[i + 1], items[ii + 1] = items[ii + 1], items[i + 1]
	end
	return self
end

-- Shuffles the items with Mathf.rand.
function Seq.shuffle(self: Seq): Seq
	local items = self.items
	for i = self.size - 1, 0, -1 do
		local ii = Mathf.randomInt(i)
		items[i + 1], items[ii + 1] = items[ii + 1], items[i + 1]
	end
	return self
end

-- Reduces the size of the Seq to newSize. If it is already smaller, nothing is done.
function Seq.truncate(self: Seq, newSize: number)
	if newSize < 0 then
		error(`newSize must be >= 0: {newSize}`, 2)
	end
	if self.size <= newSize then
		return
	end
	for i = newSize + 1, self.size do
		self.items[i] = nil
	end
	self.size = newSize
end

-- A random item, from rand or Mathf.rand, or nil if there are none.
function Seq.random(self: Seq, rand: any?): any
	if self.size == 0 then
		return nil
	end
	local r = rand or Mathf.rand
	return self.items[r:randomInt(0, self.size - 1) + 1]
end

-- A random item other than exclude, from Mathf.rand, or nil if there are none. Java's random(T exclude).
function Seq.randomExclude(self: Seq, exclude: any): any
	if exclude == nil then
		return self:random()
	end
	if self.size == 0 then
		return nil
	end
	if self.size == 1 then
		return self:first()
	end
	local eidx = self:indexOf(exclude)
	if eidx == -1 then
		return self:random()
	end
	local index = Mathf.randomInt(0, self.size - 2)
	if index >= eidx then
		index += 1
	end
	return self.items[index + 1]
end

-- The items, as a new Luau array.
function Seq.toArray(self: Seq): { any }
	return table.move(self.items, 1, self.size, 1, {})
end

-- Java's hashCode: by the items in order if ordered, by identity if not.
function Seq.hashCode(self: Seq): number
	if not self.ordered then
		return Obj.identityHashCode(self)
	end
	local h = 1
	for i = 1, self.size do
		h = int32(h * 31)
		local item = self.items[i]
		if item ~= nil then
			h = int32(h + Obj.hashCode(item))
		end
	end
	return h
end

-- Java's equals: another ordered Seq whose items equal these, in order. An unordered Seq equals only itself.
function Seq.equals(self: Seq, object: any): boolean
	if rawequal(object, self) then
		return true
	end
	if not self.ordered then
		return false
	end
	if not isSeq(object) then
		return false
	end
	local array = object :: Seq
	if not array.ordered then
		return false
	end
	local n = self.size
	if n ~= array.size then
		return false
	end
	for i = 1, n do
		local o1, o2 = self.items[i], array.items[i]
		if not (if o1 == nil then o2 == nil else equals(o1, o2)) then
			return false
		end
	end
	return true
end

-- toString(): "[a, b, c]". toString(separator, stringifier?): the items joined by separator, each through
-- stringifier or Java's String.valueOf.
function Seq.toString(self: Seq, separator: string?, stringifier: ((any) -> string)?): string
	if separator == nil then
		if self.size == 0 then
			return "[]"
		end
		local parts = table.create(self.size)
		for i = 1, self.size do
			parts[i] = Obj.toString(self.items[i])
		end
		return `[{table.concat(parts, ", ")}]`
	end
	if self.size == 0 then
		return ""
	end
	local toString = stringifier or Obj.toString
	local parts = table.create(self.size)
	for i = 1, self.size do
		parts[i] = toString(self.items[i])
	end
	return table.concat(parts, separator)
end

Seq.__tostring = function(self: Seq): string
	return self:toString()
end

-- Java's SeqIterator, for code that walks a Seq with an Iterator: hasNext, next, and remove, which removes the item
-- next last returned. A for loop over the Seq (__iter, below) is the for-each loop.
local SeqIterator = {}
SeqIterator.__index = SeqIterator

type SeqIterator = {
	array: Seq,
	index: number,
	allowRemove: boolean,
}

function Seq.iterator(self: Seq): SeqIterator
	return setmetatable({ array = self, index = 0, allowRemove = true }, SeqIterator) :: any
end

function SeqIterator.hasNext(self: SeqIterator): boolean
	return self.index < self.array.size
end

function SeqIterator.next(self: SeqIterator): any
	if self.index >= self.array.size then
		error(`NoSuchElementException: {self.index}`, 2)
	end
	self.index += 1
	return self.array.items[self.index]
end

function SeqIterator.remove(self: SeqIterator)
	if not self.allowRemove then
		error("Remove not allowed.", 2)
	end
	self.index -= 1
	self.array:removeInt(self.index)
end

-- for i, item in seq: i from 0, reading size and items as it goes, as Java's iterator does.
Seq.__iter = function(self: Seq): () -> (number?, any)
	local index = 0
	return @native function()
		if index >= self.size then
			return nil, nil
		end
		index += 1
		return index - 1, self.items[index]
	end
end

return Seq
