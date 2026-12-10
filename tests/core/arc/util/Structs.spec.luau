--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Structs (src/core/arc/util/Structs.luau). Arc has no test of its own for it: each function against what its
-- Java does.

local assert = require("../../../assert")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Rand = require("../../../../src/core/arc/math/Rand")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Structs = require("../../../../src/core/arc/util/Structs")

local function collect(s: any): { any }
	local out = {}
	for i, item in s do
		out[i + 1] = item
	end
	return out
end

return {
	["eq, arr, count, contains, find and indexOf"] = function()
		assert.truthy(Structs.eq(nil, nil))
		assert.truthy(not Structs.eq(nil, 1))
		assert.truthy(not Structs.eq(1, nil))
		assert.truthy(Structs.eq("a", "a"))
		assert.truthy(not Structs.eq(0, -0), "Float's equals")
		assert.equal(Structs.arr(1, 2, 3), { 1, 2, 3 })

		local array = { 3, 1, 4, 1, 5 }
		local function isOne(x: number): boolean
			return x == 1
		end
		assert.equal(Structs.count(array, isOne), 2)
		assert.truthy(Structs.contains(array, 4))
		assert.truthy(not Structs.contains(array, 9))
		assert.truthy(not Structs.contains(array, nil))
		assert.truthy(Structs.containsBoolf(array, isOne))
		assert.equal(
			Structs.find(array, function(x)
				return x > 3
			end),
			4
		)
		assert.equal(
			Structs.find(array, function(x)
				return x > 9
			end),
			nil
		)
		assert.equal(Structs.indexOf(array, 1), 1, "from 0")
		assert.equal(Structs.indexOf(array, 9), -1)
		assert.equal(Structs.indexOfBoolf(array, isOne), 1)
		assert.equal(Structs.indexOfBoolf(Seq.with(5, 1), isOne), 1, "an Iterable")
		assert.equal(Structs.indexOfBoolf(Seq.with(5), isOne), -1)
	end,

	["remove, removeInt, add and swap make or change arrays as Java's do"] = function()
		local array = { "a", "b", "c" }
		assert.equal(Structs.remove(array, "b"), { "a", "c" })
		assert.truthy(rawequal(Structs.remove(array, "z"), array), "nothing to remove: the same array")
		assert.equal(Structs.removeInt(array, 0), { "b", "c" })
		assert.equal(Structs.removeInt(array, 2), { "a", "b" })
		assert.truthy(rawequal(Structs.removeInt(array, 3), array))
		assert.truthy(rawequal(Structs.removeInt(array, -1), array))
		local added = Structs.add(array, "d")
		assert.equal(added, { "a", "b", "c", "d" })
		assert.equal(array, { "a", "b", "c" }, "add makes a new array")
		Structs.swap(array, 0, 2)
		assert.equal(array, { "c", "b", "a" })
	end,

	["filter: removes from an Iterable or an Iterator, or makes an array"] = function()
		local s = Seq.with(1, 2, 3, 4, 5)
		Structs.filter(s, function(x)
			return x % 2 == 0
		end)
		assert.equal(collect(s), { 1, 3, 5 })
		Structs.filter(s:iterator(), function(x)
			return x == 3
		end)
		assert.equal(collect(s), { 1, 5 })
		local kept = Structs.filter(nil, { 1, 2, 3, 4 }, function(x)
			return x > 2
		end)
		assert.equal(kept, { 3, 4 }, "filter(Class, T[], Boolf)")
	end,

	["random: by Mathf.rand, or by a Rand"] = function()
		assert.equal(Structs.random({}), nil)
		Mathf.rand:setSeed(5)
		local expected = Mathf.randomInt(2)
		Mathf.rand:setSeed(5)
		assert.equal(Structs.random({ "a", "b", "c" }), ({ "a", "b", "c" })[expected + 1])
		local r1, r2 = Rand.new(9), Rand.new(9)
		assert.equal(Structs.random(r1, { 10, 20, 30, 40 }), ({ 10, 20, 30, 40 })[r2:randomInt(3) + 1])
		assert.equal(Structs.random(r1, {}), nil)
	end,

	["the comparators"] = function()
		local function sorted(array: { any }, comparator: (any, any) -> number): { any }
			local s = Seq.new(array)
			s:sort(comparator)
			return s:toArray()
		end
		local words = { "ccc", "a", "bb", "dd" }
		assert.equal(
			sorted(
				words,
				Structs.comparingInt(function(x)
					return #x
				end)
			),
			{ "a", "bb", "dd", "ccc" }
		)
		assert.equal(
			sorted(
				words,
				Structs.comparingLong(function(x)
					return -#x
				end)
			),
			{ "ccc", "bb", "dd", "a" }
		)
		assert.equal(
			sorted(
				words,
				Structs.comparing(function(x)
					return x
				end)
			),
			{ "a", "bb", "ccc", "dd" },
			"Comparable"
		)
		assert.equal(
			sorted(
				words,
				Structs.comparing(function(x)
					return #x
				end, function(a, b)
					return b - a
				end)
			),
			{ "ccc", "bb", "dd", "a" },
			"with a key comparator"
		)
		assert.equal(
			sorted(
				words,
				Structs.comps(
					Structs.comparingBool(function(x)
						return #x ~= 2
					end),
					Structs.comparing(function(x)
						return x
					end)
				)
			),
			{ "bb", "dd", "a", "ccc" },
			"false before true, then by name"
		)
		local cf = Structs.comparingFloat(function(x)
			return x
		end)
		assert.equal(cf(1, 1 + 2 ^ -30), 0, "keys are floats")
		assert.equal(cf(-0, 0), -1, "Float.compare")
		assert.equal(cf(0 / 0, math.huge), 1)
	end,

	["each, forEach, findMin and findMinFloatf"] = function()
		local seen = {}
		Structs.each(function(x)
			table.insert(seen, x)
		end, { 1, 2 })
		Structs.forEach(Seq.with(3, 4), function(x)
			table.insert(seen, x)
		end)
		assert.equal(seen, { 1, 2, 3, 4 })

		local function byValue(a: number, b: number): number
			return a - b
		end
		assert.equal(Structs.findMin({ 3, 9, 2 }, byValue), 9, "Java's findMin keeps what compares greater")
		assert.equal(Structs.findMin(Seq.with(3, 9, 2), byValue), 9)
		assert.equal(
			Structs.findMin(Seq.with(3, 9, 2), function(x)
				return x < 5
			end, byValue),
			3
		)
		assert.equal(Structs.findMin({}, byValue), nil)
		assert.equal(
			Structs.findMinFloatf({ "a", "b", "c" }, function(x)
				return if x == "b" then 1 else 2
			end),
			"b"
		)
		assert.equal(
			Structs.findMinFloatf({ "a", "b" }, function(_x)
				return 1
			end),
			"b",
			"the last of equals"
		)
	end,

	["inBounds, each of its forms"] = function()
		local grid = { { 0, 0, 0 }, { 0, 0, 0 } } -- 2 by 3
		assert.truthy(Structs.inBounds(1, 2, grid))
		assert.truthy(not Structs.inBounds(2, 0, grid))
		assert.truthy(not Structs.inBounds(0, 3, grid))
		assert.truthy(not Structs.inBounds(-1, 0, grid))
		assert.truthy(not Structs.inBounds(0, 0, {}), "an empty array")
		local cube = { { { 0, 0 } } } -- 1 by 1 by 2
		assert.truthy(Structs.inBounds(0, 0, 1, cube))
		assert.truthy(not Structs.inBounds(0, 0, 2, cube))
		assert.truthy(Structs.inBounds(1, 1, 1, 4, 1), "size 4, padding 1")
		assert.truthy(not Structs.inBounds(0, 1, 1, 4, 1))
		assert.truthy(not Structs.inBounds(1, 1, 3, 4, 1))
		assert.truthy(Structs.inBounds(4, 0, 5, 1), "width 5, height 1")
		assert.truthy(not Structs.inBounds(5, 0, 5, 1))
		assert.truthy(not Structs.inBounds(0, 1, 5, 1))
	end,
}
