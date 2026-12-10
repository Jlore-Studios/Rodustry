--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's GridMap (src/core/arc/struct/GridMap.luau), against Java's code: a LongMap keyed by ((long)x << 32) | y.

local assert = require("../../../assert")
local GridMap = require("../../../../src/core/arc/struct/GridMap")

return {
	["put, get, containsKey and remove by x and y"] = function()
		local g = GridMap.new()
		assert.equal(g:size(), 0)
		g:put(3, 4, "a")
		g:put(4, 3, "b")
		g:put(-1, -2, "c")
		assert.equal(g:size(), 3)
		assert.truthy(g:get(3, 4) == "a" and g:get(4, 3) == "b" and g:get(-1, -2) == "c")
		assert.truthy(g:containsKey(-1, -2) and not g:containsKey(-2, -1))
		assert.equal(g:get(5, 5), nil)
		g:remove(3, 4)
		assert.truthy(not g:containsKey(3, 4) and g:size() == 2)
		g:clear()
		assert.equal(g:size(), 0)
		assert.truthy(GridMap.instanceOf(g) and not GridMap.instanceOf({}))
	end,

	["get with a default: only a missing coordinate gives it"] = function()
		local g = GridMap.new()
		g:put(1, 1, nil)
		assert.equal(g:get(1, 1, "d"), nil, "(1, 1) is mapped to null")
		assert.equal(g:get(2, 2, "d"), "d")
		assert.equal(g:get(2, 2, nil), nil)
		g:put(0, 0, "origin")
		assert.equal(g:get(0, 0, "d"), "origin", "(0, 0) is the LongMap's key 0")
	end,

	["the key: x in the high half, y's 32 bits in the low"] = function()
		local g = GridMap.new()
		g:put(-1, -1, "corner")
		g:put(2, 0x7fffffff, "edge")
		assert.truthy(g.map:containsKey(0xffffffff, 0xffffffff), "(-1, -1) is the long -1")
		assert.truthy(g.map:containsKey(2, 0x7fffffff))
		local seen = {}
		local keys = g:keys()
		while keys.hasNextField do
			local hi, lo = keys:next()
			table.insert(seen, `{hi},{lo}`)
		end
		table.sort(seen)
		assert.equal(seen, { "2,2147483647", "4294967295,4294967295" })
		local values = {}
		for _, v in g:values() do
			table.insert(values, v)
		end
		table.sort(values)
		assert.equal(values, { "corner", "edge" })
	end,
}
