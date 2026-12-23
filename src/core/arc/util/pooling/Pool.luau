--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/pooling/Pool.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: newObject is the constructor's function; Poolable is a marker key.

-- A pool of objects that can be reused to avoid allocation.
-- @author Nathan Sweet
--
-- The translation:
-- - Pool is abstract in Java, and its subclasses (mostly anonymous) define newObject. Pool.new(newObject,
--   initialCapacity?, max?) takes it as a function; a named subclass may override newObject and reset on its own class
--   table instead, as a subclass's methods do (CLAUDE.md, rule 3).
-- - Poolable is an interface with one method, reset, and the test `object instanceof Poolable` can't be told from an
--   object's methods: a class with a reset method needn't implement it. A class that implements Poolable says so with
--   `Class[Pool.Poolable] = true`, which its instances inherit.
local Seq = require("../../struct/Seq")

local Pool = {}
Pool.__index = Pool

-- The key a class that implements Pool.Poolable sets to true on its class table.
Pool.Poolable = table.freeze({})

type Fields = {
	-- The maximum number of objects that will be pooled.
	max: number,
	freeObjects: Seq.Seq,
	-- The highest number of free objects. Can be reset any time.
	peak: number,
	newObjectFunction: () -> any,
}
export type Pool = typeof(setmetatable({} :: Fields, Pool))

local Poolable = Pool.Poolable

-- Pool.new(newObject): an initial capacity of 16 and no maximum. Pool.new(newObject, initialCapacity) and
-- Pool.new(newObject, initialCapacity, max): max is the maximum number of free objects to store in this pool.
function Pool.new(newObject: () -> any, initialCapacity: number?, max: number?): Pool
	return setmetatable({
		freeObjects = Seq.new(false, initialCapacity or 16),
		max = max or 2147483647,
		peak = 0,
		newObjectFunction = newObject,
	}, Pool)
end

-- Java's abstract newObject: here, the function the constructor took.
function Pool.newObject(self: Pool): any
	return self.newObjectFunction()
end

-- Returns an object from this pool. The object may be new (from newObject()) or reused (previously
-- freed).
function Pool.obtain(self: Pool): any
	return if self.freeObjects.size == 0 then self:newObject() else self.freeObjects:pop()
end

-- Puts the specified object in the pool, making it eligible to be returned by obtain(). If the pool already contains
-- max free objects, the specified object is reset but not added to the pool.
--
-- The pool does not check if an object is already freed, so the same object must not be freed multiple times.
function Pool.free(self: Pool, object: any)
	if object == nil then
		error("object cannot be null.", 2)
	end
	if self.freeObjects.size < self.max then
		self.freeObjects:add(object)
		self.peak = math.max(self.peak, self.freeObjects.size)
	end
	self:reset(object)
end

-- Called when an object is freed to clear the state of the object for possible later reuse. The default
-- implementation calls Poolable.reset() if the object is Poolable.
function Pool.reset(_self: Pool, object: any)
	if type(object) == "table" and object[Poolable] == true then
		object:reset()
	end
end

-- Puts the specified objects in the pool. Null objects within the array are silently ignored.
--
-- The pool does not check if an object is already freed, so the same object must not be freed multiple times.
function Pool.freeAll(self: Pool, objects: Seq.Seq?)
	if objects == nil then
		error("objects cannot be null.", 2)
	end
	local freeObjects = self.freeObjects
	local max = self.max
	-- reset() may add to objects, or take from it.
	local i = 0
	while i < objects.size do
		local object = objects:get(i)
		i += 1
		if object == nil then
			continue
		end
		if freeObjects.size < max then
			freeObjects:add(object)
		end
		self:reset(object)
	end
	self.peak = math.max(self.peak, freeObjects.size)
end

-- Removes all free objects from this pool.
function Pool.clear(self: Pool)
	self.freeObjects:clear()
end

-- The number of objects available to be obtained.
function Pool.getFree(self: Pool): number
	return self.freeObjects.size
end

return Pool
