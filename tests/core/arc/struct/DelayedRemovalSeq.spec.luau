--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's DelayedRemovalSeq (src/core/arc/struct/DelayedRemovalSeq.luau). Arc has no test of its own for it, so: 24
-- scripts of random operations that Arc's DelayedRemovalSeq ran (data/upstream/vectors/delayedremovalseq.json, from
-- tools/extract/Vectors.java), with begin() and end() nested, replayed op by op: each op's result, the size and the
-- whole items array after it, how deep the iteration is, the noted indices and the clear mark. Then what the scripts
-- don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Seq = require("../../../../src/core/arc/struct/Seq")
local DelayedRemovalSeq = require("../../../../src/core/arc/struct/DelayedRemovalSeq")

local vectors = json.decode(fs.readFile("data/upstream/vectors/delayedremovalseq.json"))

local function show(xs: { any }, n: number): string
	local parts = {}
	for i = 1, n do
		parts[i] = if xs[i] == nil then "null" else tostring(xs[i])
	end
	return table.concat(parts, ", ")
end

-- One op of a script, as Vectors.delayedRemovalSeq() ran it. Returns its result.
local function run(s: DelayedRemovalSeq.DelayedRemovalSeq, op: string, a: { number }): any
	if op == "add" then
		s:add(a[1])
	elseif op == "begin" then
		s:begin()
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
	elseif op == "indexOf" then
		return s:indexOf(a[1])
	else
		error(`delayedremovalseq.json: no op {op}`)
	end
	return nil
end

local function noted(s: DelayedRemovalSeq.DelayedRemovalSeq): { number }
	local out = {}
	for i = 0, s.removeField.size - 1 do
		out[i + 1] = s.removeField:get(i)
	end
	return out
end

local function invalid(f: () -> ())
	assert.errors(f, "Invalid between begin/end.")
end

return {
	["delayedremovalseq.json: every op of every script, the items, the noted indices and the clear mark"] = function()
		local ran = 0
		for number, script in vectors.scripts do
			local s = DelayedRemovalSeq.new(script.ordered, 4)
			Mathf.rand:setSeed(number - 1)
			for n, step in script.steps do
				local label = `script {number} step {n} {step.op}({table.concat(step.args, ", ")})`
				local ok, result = pcall(run, s, step.op, step.args)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
				else
					assert.truthy(ok, if ok then label else `{label}: {result}`)
					assert.equal(result, step.result, label)
				end
				assert.equal(s.size, step.size, `{label}: size`)
				assert.equal(show(s.items, s.capacity), show(step.items, #step.items), `{label}: items`)
				assert.equal(s.iterating, step.iterating, `{label}: iterating`)
				assert.equal(noted(s), step.remove, `{label}: the noted indices`)
				assert.equal(s.clearField, step.clear, `{label}: the clear mark`)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["removals wait for the last end"] = function()
		local s = DelayedRemovalSeq.with("a", "b", "c", "d", "e")
		s:begin()
		local seen = {}
		for i, x in s do
			table.insert(seen, x)
			if x == "b" or x == "d" then
				assert.equal(s:removeInt(i), x, "returns the item, still there")
			end
		end
		assert.equal(seen, { "a", "b", "c", "d", "e" }, "the walk sees every item")
		assert.truthy(s:remove("a") and not s:remove("z"))
		s:begin()
		s:removeInt(1)
		s:end_()
		assert.truthy(s.size == 5 and s.iterating == 1, "an inner end removes nothing")
		assert.equal(noted(s), { 0, 1, 3 }, "noted once each, ascending")
		s:end_()
		assert.equal(s:toString(), "[c, e]")
		assert.truthy(Seq.instanceOf(s) and tostring(s) == "[c, e]")
		assert.errors(function()
			s:end_()
		end, "begin must be called before end.")
	end,

	["clear between begin and end, and the changes it forbids"] = function()
		local s = DelayedRemovalSeq.with(1, 2, 3)
		s:begin()
		assert.equal(s:clear(), s)
		assert.truthy(s.size == 3 and s.clearField == 3)
		s:end_()
		assert.truthy(s:isEmpty() and s.clearField == 0, "a clear of everything empties it")
		s:addAll({ 1, 2, 3 })
		s:begin()
		s:clear()
		s:add(4)
		s:removeInt(3)
		s:end_()
		assert.equal(s:toString(), "[]", "the items the clear covered, then the noted ones")
		s:addAll({ 5, 6 })
		s:begin()
		invalid(function()
			s:set(0, 1)
		end)
		invalid(function()
			s:insert(0, 1)
		end)
		invalid(function()
			s:swap(0, 1)
		end)
		invalid(function()
			s:pop()
		end)
		invalid(function()
			s:sort()
		end)
		invalid(function()
			s:reverse()
		end)
		invalid(function()
			s:shuffle()
		end)
		invalid(function()
			s:truncate(1)
		end)
		invalid(function()
			s:setSize(1)
		end)
		s:set(Seq.with(7))
		s:end_()
		assert.equal(s:toString(), "[7]", "set(seq) clears, delayed, then adds")
		local empty = DelayedRemovalSeq.new()
		empty:begin()
		assert.equal(
			empty:pop(function()
				return 8
			end),
			8,
			"pop(constructor) on an empty Seq never reaches pop()"
		)
		-- removeInt notes the index before get throws, and end() then removes it, as Java's does. An empty Seq with
		-- nothing cleared isn't a clear of everything.
		assert.errors(function()
			empty:removeInt(0)
		end, "index can't be >= size: 0 >= 0")
		assert.equal(noted(empty), { 0 })
		assert.errors(function()
			empty:end_()
		end, "index can't be >= size: 0 >= 0")
		assert.truthy(empty.iterating == 0 and #noted(empty) == 0)
	end,
}
