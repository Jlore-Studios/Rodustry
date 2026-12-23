--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/pooling/Pools.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: a class is its class table; the pools are a Luau table.

-- Stores a map of Pools by type for convenient static access.
-- @author Nathan Sweet
--
-- The translation: a Java Class is the port's class table, the metatable of its instances (CLAUDE.md, rule 3), so an
-- object's getClass() is getmetatable(object). The pools are a Luau table keyed by class, which nothing iterates.
-- Java's synchronized does nothing here: Luau runs one thread.
local Pool = require("./Pool")
local Seq = require("../../struct/Seq")

local Pools = {}

local typePools: { [any]: Pool.Pool } = {}

-- get(class, supplier): a max of 5000. Returns a new or existing pool for the specified type, stored in a Class to
-- Pool map. Note the max size is ignored if this is not the first time this pool has been requested.
function Pools.get(class: any, supplier: () -> any, max: number?): Pool.Pool
	local pool: Pool.Pool? = typePools[class]
	if pool == nil then
		local created = Pool.new(supplier, 4, max or 5000)
		typePools[class] = created
		return created
	end
	return pool
end

-- Sets an existing pool for the specified type, stored in a Class to Pool map.
function Pools.set(class: any, pool: Pool.Pool)
	typePools[class] = pool
end

-- Not upstream's: empties the pools, so a world starts with no object an earlier one freed. Obtaining a pooled entity
-- draws no random numbers where making one does.
function Pools.clear()
	table.clear(typePools)
end

-- Obtains an object from the pool.
function Pools.obtain(class: any, supplier: () -> any): any
	return Pools.get(class, supplier):obtain()
end

-- Frees an object from the pool.
function Pools.free(object: any)
	if object == nil then
		error("Object cannot be null.", 2)
	end
	local pool: Pool.Pool? = typePools[getmetatable(object)]
	if pool == nil then
		return -- Ignore freeing an object that was never retained.
	end
	(pool :: Pool.Pool):free(object)
end

-- freeAll(objects) and freeAll(objects, samePool): frees the specified objects from the pool. Null objects within the
-- array are silently ignored. samePool: If true, objects don't need to be from the same pool but the pool must be
-- looked up for each object.
function Pools.freeAll(objects: Seq.Seq?, samePool: boolean?)
	if objects == nil then
		error("Objects cannot be null.", 2)
	end
	local pool: Pool.Pool? = nil
	for i = 0, objects.size - 1 do
		local object = objects:get(i)
		if object == nil then
			continue
		end
		if pool == nil then
			pool = typePools[getmetatable(object)]
			if pool == nil then
				continue -- Ignore freeing an object that was never retained.
			end
		end
		(pool :: Pool.Pool):free(object)
		if not samePool then
			pool = nil
		end
	end
end

return Pools
