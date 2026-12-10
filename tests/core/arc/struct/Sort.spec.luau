--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Sort, TimSort and ComparableTimSort (src/core/arc/struct/). Arc has no test of its own for them, so: the 384
-- sorts Arc's Sort ran (data/upstream/vectors/sort.json, from tools/extract/Vectors.java), replayed in order on one
-- Sort. Each must make the same comparisons in the same order (their count and a hash of them), leave the same order,
-- and throw where Java's threw, which only an exact translation of TimSort does.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Num = require("../../../../src/core/java/Num")
local Rand = require("../../../../src/core/arc/math/Rand")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Sort = require("../../../../src/core/arc/struct/Sort")
local TimSort = require("../../../../src/core/arc/struct/TimSort")
local ComparableTimSort = require("../../../../src/core/arc/struct/ComparableTimSort")

local int32 = Num.int32

local vectors = json.decode(fs.readFile("data/upstream/vectors/sort.json"))

-- Vectors.java's sortKeys.
local function sortKeys(pattern: string, n: number, r: Rand.Rand): { number }
	local keys = table.create(n, 0)
	for i = 0, n - 1 do
		local key
		if pattern == "random" then
			key = r:randomInt(0, 1000000)
		elseif pattern == "few" then
			key = r:randomInt(0, 4)
		elseif pattern == "ascending" then
			key = i
		elseif pattern == "descending" then
			key = n - i
		elseif pattern == "noisy" then
			key = i + r:randomInt(0, 10)
		elseif pattern == "sawtooth" then
			key = i % 37
		elseif pattern == "pipe" then
			key = math.min(i, n - i)
		elseif pattern == "equal" then
			key = 7
		elseif pattern == "runs" then
			key = (i // 50) * 50 + (49 - i % 50)
		elseif pattern == "halves" then
			key = if i < n // 2 then 2 * i else 2 * (i - n // 2) + 1
		elseif pattern == "ladder" then
			local p = i % 600
			key = if p < 300 then p elseif p < 500 then p - 300 else p - 500
		elseif pattern == "nan" then
			key = r:randomInt(0, 9)
		else
			error(`sort.json: no pattern {pattern}`)
		end
		keys[i + 1] = key
	end
	return keys
end

local calls, callHash = 0, 0

-- Vectors.java's sortCompare.
local function sortCompare(a: number, b: number, keys: { number }, nan: boolean): number
	calls += 1
	callHash = int32(31 * callHash + 4096 * a + b)
	local ka, kb = keys[a + 1], keys[b + 1]
	if nan and (ka % 3 == 0 or kb % 3 == 0) then
		return 0
	end
	return if ka < kb then -1 elseif ka > kb then 1 else 0
end

-- Vectors.java's SortItem: Comparable, so Obj.compareTo calls its compareTo.
local SortItem = {}
SortItem.__index = SortItem

function SortItem.compareTo(self: any, o: any): number
	return sortCompare(self.id, o.id, self.keys, self.nan)
end

local function orderHash(a: { any }, n: number, id: (any) -> number): number
	local h = 0
	for i = 1, n do
		h = int32(31 * h + id(a[i]))
	end
	return h
end

return {
	["sort.json: every sort, comparison by comparison, as Arc's Sort"] = function()
		local sort = Sort.new()
		for _, case in vectors.sorts do
			local n = case.n
			local keys = sortKeys(case.pattern, n, Rand.new(case.seed))
			local nan = case.pattern == "nan"
			local label = `{case.pattern} n={n} seed={case.seed}{if case.comparable then " comparable" else ""}`
			calls, callHash = 0, 0
			local a: { any } = table.create(n)
			local ok, err
			local order
			if case.comparable then
				for i = 0, n - 1 do
					a[i + 1] = setmetatable({ id = i, keys = keys, nan = nan }, SortItem)
				end
				ok, err = pcall(sort.sort, sort, a, nil, case.lo, case.hi)
				order = orderHash(a, n, function(item)
					return item.id
				end)
			else
				for i = 0, n - 1 do
					a[i + 1] = i
				end
				ok, err = pcall(sort.sort, sort, a, function(x, y)
					return sortCompare(x, y, keys, nan)
				end, case.lo, case.hi)
				order = orderHash(a, n, function(id)
					return id
				end)
			end
			if case.error then
				assert.truthy(not ok, `{label} throws, as Java's did`)
				assert.truthy(
					string.find(tostring(err), "Comparison method violates its general contract!", 1, true),
					label
				)
			else
				assert.truthy(ok, `{label}: {err}`)
			end
			assert.equal(calls, case.calls, `{label}: comparisons`)
			assert.equal(callHash, case.callHash, `{label}: the comparisons, in order`)
			assert.equal(order, case.orderHash, `{label}: the order it left`)
		end
	end,

	["Sort sorts a Seq's items, by a comparator or Comparable's order"] = function()
		local s = Seq.with("pear", "apple", "fig", "Apple")
		Sort.instance():sort(s)
		assert.equal(s:toString(), "[Apple, apple, fig, pear]", "String.compareTo: upper case first")
		Sort.instance():sort(s, function(x, y)
			return #x - #y
		end)
		assert.equal(s:toString(), "[fig, pear, Apple, apple]", "stable: equal lengths keep their order")
		assert.truthy(rawequal(Sort.instance(), Sort.instance()), "one instance")

		local array = { 5, 4, 3, 2, 1 }
		Sort.instance():sort(array, nil, 1, 4)
		assert.equal(array, { 5, 2, 3, 4, 1 }, "a range of an array")
		assert.errors(function()
			Sort.instance():sort(array, nil, 3, 2)
		end, "fromIndex(3) > toIndex(2)")
		assert.errors(function()
			Sort.instance():sort(array, nil, -1, 2)
		end, "Array index out of range: -1")
		assert.errors(function()
			Sort.instance():sort(array, nil, 0, 6)
		end, "Array index out of range: 6")
	end,

	["the static sorts agree with doSort"] = function()
		local r = Rand.new(3)
		for _, n in { 0, 1, 10, 40, 300 } do
			local a, b, c, d = {}, {}, {}, {}
			for i = 1, n do
				local v = r:randomInt(0, 50)
				a[i], b[i], c[i], d[i] = v, v, v, v
			end
			local byValue = function(x: number, y: number): number
				return x - y
			end
			TimSort.sort(a, byValue)
			TimSort.new():doSort(b, byValue, 0, n)
			ComparableTimSort.sort(c)
			TimSort.sort(d, 0, n, nil)
			assert.equal(a, b, `n={n}: TimSort.sort and doSort`)
			assert.equal(c, b, `n={n}: ComparableTimSort.sort`)
			assert.equal(d, b, `n={n}: TimSort.sort without a comparator`)
			for i = 2, n do
				assert.truthy(b[i - 1] <= b[i], `n={n}: sorted`)
			end
		end
	end,
}
