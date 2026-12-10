--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's SnapshotSeq (src/core/arc/struct/SnapshotSeq.luau). Arc has no test of its own for it, so: 24 scripts of
-- random operations that Arc's SnapshotSeq ran (data/upstream/vectors/snapshotseq.json, from
-- tools/extract/Vectors.java), replayed op by op: each op's result, the size and whole items array after it, the open
-- snapshots, whether the snapshot is the items array, the recycled array's length, and what each of the last four
-- arrays begin() returned holds, which is what a reader of it would see. Then what the scripts don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Seq = require("../../../../src/core/arc/struct/Seq")
local SnapshotSeq = require("../../../../src/core/arc/struct/SnapshotSeq")

local vectors = json.decode(fs.readFile("data/upstream/vectors/snapshotseq.json"))

local function show(xs: { any }, n: number): string
	local parts = {}
	for i = 1, n do
		parts[i] = if xs[i] == nil then "null" else tostring(xs[i])
	end
	return table.concat(parts, ", ")
end

-- One op of a script, as Vectors.snapshotSeq() ran it. Returns its result.
local function run(s: SnapshotSeq.SnapshotSeq, taken: { { any } }, op: string, a: { number }): any
	if op == "add" then
		s:add(a[1])
	elseif op == "begin" then
		table.insert(taken, s:begin())
	elseif op == "end_" then
		s:end_()
	elseif op == "set" then
		s:set(a[1], a[2])
	elseif op == "insert" then
		s:insert(a[1], a[2])
	elseif op == "swap" then
		s:swap(a[1], a[2])
	elseif op == "remove" then
		return s:remove(a[1])
	elseif op == "removeInt" then
		return s:removeInt(a[1])
	elseif op == "removeRange" then
		s:removeRange(a[1], a[2])
	elseif op == "removeAllSeq" then
		return s:removeAll(Seq.with(a[1], a[2]), false)
	elseif op == "removeAllPred" then
		s:removeAll(function(x)
			return x > a[1]
		end)
	elseif op == "pop" then
		return s:pop()
	elseif op == "popConstructor" then
		return s:pop(function()
			return 99
		end)
	elseif op == "clear" then
		s:clear()
	elseif op == "sort" then
		s:sort()
	elseif op == "sortComparator" then
		s:sort(function(x, y)
			return y - x
		end)
	elseif op == "sortFloatf" then
		s:sortFloatf(function(x)
			return -x
		end)
	elseif op == "reverse" then
		s:reverse()
	elseif op == "shuffle" then
		s:shuffle()
	elseif op == "truncate" then
		s:truncate(a[1])
	elseif op == "setSize" then
		s:setSize(a[1])
	elseif op == "setSeq" then
		s:set(Seq.with(a[1], a[2]))
	elseif op == "addAll" then
		s:addAll({ a[1], a[2] })
	elseif op == "shrink" then
		s:shrink()
	elseif op == "ensureCapacity" then
		s:ensureCapacity(a[1])
	else
		error(`snapshotseq.json: no op {op}`)
	end
	return nil
end

return {
	["snapshotseq.json: every op of every script, the items, the snapshots and what each reader sees, as Arc's"] = function()
		local ran = 0
		for number, script in vectors.scripts do
			local s = SnapshotSeq.new(script.ordered, 4)
			Mathf.rand:setSeed(number - 1)
			local taken = {}
			for n, step in script.steps do
				local label = `script {number} step {n} {step.op}({table.concat(step.args, ", ")})`
				local ok, result = pcall(run, s, taken, step.op, step.args)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
				else
					assert.truthy(ok, if ok then label else `{label}: {result}`)
					assert.equal(result, step.result, label)
				end
				assert.equal(s.size, step.size, `{label}: size`)
				assert.equal(show(s.items, s.capacity), show(step.items, #step.items), `{label}: items`)
				assert.equal(s.snapshots, step.snapshots, `{label}: snapshots`)
				assert.equal(rawequal(s.snapshot, s.items), step.snapshotIsItems, `{label}: the snapshot is items`)
				assert.equal(if s.recycled == nil then -1 else s.recycledCapacity, step.recycled, `{label}: recycled`)
				assert.equal(#step.taken, math.min(#taken, 4), `{label}: arrays taken`)
				for k, expected in step.taken do
					local array = taken[#taken - #step.taken + k]
					assert.equal(show(array, #expected), show(expected, #expected), `{label}: taken array {k}`)
				end
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["a reader's array keeps what it held while the SnapshotSeq changes"] = function()
		local s = SnapshotSeq.new(true, 8)
		s:addAll({ 1, 2, 3 })
		local items = s:begin()
		s:add(4)
		assert.truthy(rawequal(s.items, items), "adding past size writes nothing a reader holds, so no copy")
		s:removeInt(0)
		assert.truthy(not rawequal(s.items, items), "a change copies the items away first")
		assert.equal({ items[1], items[2], items[3], items[4] }, { 1, 2, 3, 4 })
		assert.equal(s:toString(), "[2, 3, 4]")
		s:end_()
		assert.truthy(rawequal(s.recycled, items) and next(items) == nil, "end empties the old array and keeps it")
		assert.equal(s.recycledCapacity, 8)
		local again = s:begin()
		s:set(0, 9)
		assert.truthy(rawequal(s.items, items), "the next copy goes into the recycled array")
		assert.equal(again[1], 2)
		s:end_()
		s:end_()
		assert.equal(s.snapshots, 0, "never below 0")
		local out = {}
		for i, x in s do
			out[i + 1] = x
		end
		assert.equal(out, { 9, 3, 4 })
		assert.truthy(Seq.instanceOf(s) and tostring(s) == "[9, 3, 4]")
	end,

	["with(...) and growing past the array's length"] = function()
		local s = SnapshotSeq.with(1, 2, 3)
		local items = s:begin()
		s:add(4)
		assert.truthy(not rawequal(s.items, items), "a full array grows into a new one")
		assert.truthy(rawequal(s.snapshot, items) and s.snapshots == 1)
		assert.equal(SnapshotSeq.with(nil, 2).size, 2, "a nil among the values counts")
	end,

	["set(itself) copies nothing; set(seq) clears, which copies"] = function()
		local s = SnapshotSeq.with(1, 2)
		local items = s:begin()
		s:set(s)
		assert.truthy(rawequal(s.items, items), "set(itself) returns before Java's clear()")
		s:set(Seq.with(3))
		assert.truthy(not rawequal(s.items, items) and items[1] == 1 and s:toString() == "[3]")
	end,

	["pop(constructor) on an empty SnapshotSeq copies nothing"] = function()
		local s = SnapshotSeq.new()
		local items = s:begin()
		assert.equal(
			s:pop(function()
				return 7
			end),
			7
		)
		assert.truthy(rawequal(s.items, items), "Java's pop(Prov) returns before pop() and its copy")
		assert.errors(function()
			s:pop()
		end, "Array is empty.")
		assert.truthy(not rawequal(s.items, items), "pop() copies, then throws")
	end,
}
