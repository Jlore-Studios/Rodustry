--!strict
-- Rodustry: derived from Arc arc-core/test/math/PoolTest.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: Luau's gcinfo() for the JVM's memory; print for Log.info.

-- Java's test only logs the memory a second round of pooled objects takes, so it passes unless the pool errors.
-- Object is a class of the test's own; Runtime's memory is gcinfo(), in kilobytes, times 1024.
local Pools = require("../../../../src/core/arc/util/pooling/Pools")
local Seq = require("../../../../src/core/arc/struct/Seq")

local Object = {}
Object.__index = Object
function Object.new(): any
	return setmetatable({}, Object)
end

local function memory(): number
	return gcinfo() * 1024
end

return {
	allocation = function()
		local start = 0

		local objects = 100000
		local list = Seq.new(objects)
		Pools.get(Object, Object.new, objects)

		for _ = 0, objects - 1 do
			list:add(Pools.obtain(Object, Object.new))
		end

		Pools.freeAll(list, true)
		list:clear()

		local pre = memory()

		for _ = 0, objects - 1 do
			list:add(Pools.get(Object, Object.new):obtain())
		end

		Pools.freeAll(list, true)
		list:clear()

		for _ = 0, objects - 1 do
			list:add(Pools.get(Object, Object.new):obtain())
		end

		local post = memory()

		-- Two method references are two objects in Java: here, two closures.
		local a = function(): any
			return Object.new()
		end
		local b = function(): any
			return Object.new()
		end

		print(`a == b: {a == b}; codes: {tostring(a)} {tostring(b)}; equality: {a == b}`)
		print(`Memory delta: {post - pre} b`)
		print(`Total memory allocated: {string.format("%.1f", (post - start) / 1024 / 1024)} mb`)
	end,
}
