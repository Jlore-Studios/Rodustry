--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Pool and Pools (src/core/arc/util/pooling/). Arc's PoolTest only measures memory
-- (tests/upstream/arc/math/PoolTest.spec.luau), so these hold the port to Java's code, line by line: what obtain,
-- free and freeAll do with the free list, max and peak, which objects are reset, and the errors.

local assert = require("../../../../assert")
local Pool = require("../../../../../src/core/arc/util/pooling/Pool")
local Pools = require("../../../../../src/core/arc/util/pooling/Pools")
local Seq = require("../../../../../src/core/arc/struct/Seq")

-- A Poolable class, and a class with a reset method that doesn't implement Poolable.
local Thing = {}
Thing.__index = Thing
Thing[Pool.Poolable] = true
function Thing.new(): any
	return setmetatable({ resets = 0 }, Thing)
end
function Thing.reset(self: any)
	self.resets += 1
end

local Other = {}
Other.__index = Other
function Other.new(): any
	return setmetatable({ resets = 0 }, Other)
end
function Other.reset(self: any)
	self.resets += 1
end

return {
	["obtain makes new objects until some are freed, then reuses the last freed"] = function()
		local made = 0
		local pool = Pool.new(function(): any
			made += 1
			return Thing.new()
		end)
		local a, b = pool:obtain(), pool:obtain()
		assert.equal(made, 2)
		pool:free(a)
		pool:free(b)
		assert.equal(pool:getFree(), 2)
		assert.equal(pool.peak, 2)
		assert.truthy(pool:obtain() == b and pool:obtain() == a)
		assert.equal(made, 2)
		pool:obtain()
		assert.equal(made, 3)
		assert.equal(pool.max, 2147483647)
	end,

	["free resets a Poolable, and only a Poolable"] = function()
		local pool = Pool.new(Thing.new)
		local thing, other = Thing.new(), Other.new()
		pool:free(thing)
		pool:free(other)
		assert.equal(thing.resets, 1)
		assert.equal(other.resets, 0)
		-- A value that isn't a table can be pooled too.
		pool:free("text")
		assert.equal(pool:getFree(), 3)
		assert.errors(function()
			pool:free(nil)
		end, "object cannot be null.")
	end,

	["past max, free resets an object but doesn't keep it"] = function()
		local pool = Pool.new(Thing.new, 4, 1)
		local a, b = Thing.new(), Thing.new()
		pool:free(a)
		pool:free(b)
		assert.equal(pool:getFree(), 1)
		assert.equal(b.resets, 1)
		assert.equal(pool.peak, 1)
		pool:clear()
		assert.equal(pool:getFree(), 0)
		assert.equal(pool.peak, 1)
	end,

	["freeAll skips nulls, keeps up to max and sets peak once"] = function()
		local pool = Pool.new(Thing.new, 4, 2)
		local list = Seq.new()
		local things = { Thing.new(), Thing.new(), Thing.new() }
		list:add(things[1])
		list:add(nil)
		list:add(things[2])
		list:add(things[3])
		pool:freeAll(list)
		assert.equal(pool:getFree(), 2)
		assert.equal(pool.peak, 2)
		for _, thing in things do
			assert.equal(thing.resets, 1)
		end
		assert.errors(function()
			pool:freeAll(nil)
		end, "objects cannot be null.")
	end,

	["Pools keeps one pool per class"] = function()
		local made = 0
		local function supplier(): any
			made += 1
			return Other.new()
		end
		local pool = Pools.get(Other, supplier)
		assert.truthy(Pools.get(Other, Other.new, 1) == pool, "the first get makes the pool")
		assert.equal(pool.max, 5000)
		local a = Pools.obtain(Other, supplier)
		assert.equal(made, 1)
		Pools.free(a)
		assert.equal(pool:getFree(), 1)
		assert.truthy(Pools.obtain(Other, supplier) == a)
		-- An object of a class without a pool is ignored.
		Pools.free(Thing.new())
		assert.errors(function()
			Pools.free(nil)
		end, "Object cannot be null.")
		local mine = Pool.new(Thing.new)
		Pools.set(Thing, mine)
		assert.truthy(Pools.get(Thing, Thing.new) == mine)
	end,

	["Pools.freeAll looks up each object's pool unless told they share one"] = function()
		local thingPool = Pool.new(Thing.new)
		local otherPool = Pool.new(Other.new)
		Pools.set(Thing, thingPool)
		Pools.set(Other, otherPool)
		local list = Seq.new()
		list:add(nil)
		list:add(Thing.new())
		list:add(Other.new())
		Pools.freeAll(list)
		assert.equal(thingPool:getFree(), 1)
		assert.equal(otherPool:getFree(), 1)
		-- With samePool, the first object's pool takes them all.
		Pools.freeAll(list, true)
		assert.equal(thingPool:getFree(), 3)
		assert.equal(otherPool:getFree(), 1)
		assert.errors(function()
			Pools.freeAll(nil)
		end, "Objects cannot be null.")
	end,
}
