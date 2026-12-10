--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's IntSet (src/core/arc/struct/IntSet.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's IntSet ran (data/upstream/vectors/intset.json, from tools/extract/Vectors.java), on sets of
-- different capacities and load factors, with 0 (which lives outside the table) and the int extremes among the
-- keys. Each op's result, the size, the threshold, whether the set holds 0 and the whole key table after it are held
-- to Java's. Then what the scripts don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local IntSeq = require("../../../../src/core/arc/struct/IntSeq")
local IntSet = require("../../../../src/core/arc/struct/IntSet")
local Seq = require("../../../../src/core/arc/struct/Seq")

local vectors = json.decode(fs.readFile("data/upstream/vectors/intset.json"))

local function int(x: number): string
	return string.format("%d", x)
end

-- One op of a script, as Vectors.intSet() ran it. Returns its result, or nil for none.
local function run(s: IntSet.IntSet, op: string, a: { number }): any
	if op == "add" then
		return s:add(a[1])
	elseif op == "addAllArray" then
		s:addAll({ a[1], a[2] })
	elseif op == "addAllSeq" then
		s:addAll(IntSeq.with(a[1], a[2]))
	elseif op == "addAllSeqRange" then
		s:addAll(IntSeq.with(a[1], a[2], a[1]), 1, 2)
	elseif op == "addAllSet" then
		s:addAll(IntSet.with(a[1], a[2]))
	elseif op == "remove" then
		return s:remove(a[1])
	elseif op == "contains" then
		return s:contains(a[1])
	elseif op == "first" then
		return s:first()
	elseif op == "clear" then
		s:clear()
	elseif op == "clearMax" then
		s:clear(a[1])
	elseif op == "shrink" then
		s:shrink(a[1])
	elseif op == "ensureCapacity" then
		s:ensureCapacity(a[1])
	elseif op == "hashCode" then
		return s:hashCode()
	elseif op == "toString" then
		return s:toString()
	elseif op == "equalsCopy" then
		local copy = IntSet.new(s)
		local added = copy:add(a[1])
		return `{s:equals(copy)}|{copy:equals(s)}|{added}|{IntSet.new(s):equals(s)}|{copy:toString()}`
	elseif op == "iterRemove" then
		local out = {}
		local it = s:iterator()
		local count = 0
		while it.hasNext do
			local key = it:next()
			table.insert(out, int(key) .. ";")
			if count % 2 == 0 then
				it:remove()
			end
			count += 1
		end
		return table.concat(out)
	elseif op == "toArray" then
		local it = s:iterator()
		if it.hasNext then
			it:next()
		end
		return it:toArray():toString()
	elseif op == "each" then
		local out = {}
		s:each(function(key)
			table.insert(out, int(key) .. ";")
		end)
		return table.concat(out)
	else
		error(`intset.json: no op {op}`)
	end
	return nil
end

-- The keys of a set, in its iterator's order.
local function keys(s: IntSet.IntSet): { number }
	local out = {}
	s:each(function(key)
		table.insert(out, key)
	end)
	return out
end

return {
	["intset.json: every op of every script, result, size, threshold, 0 and key table, as Arc's IntSet"] = function()
		local scratch = buffer.create(4)
		local ran = 0
		for number, script in vectors.scripts do
			buffer.writei32(scratch, 0, script.loadFactor)
			local s = IntSet.new(script.capacity, buffer.readf32(scratch, 0))
			for n, step in script.steps do
				local label = `script {number} step {n} {step.op}({table.concat(step.args, ", ")})`
				local ok, result = pcall(run, s, step.op, step.args)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
				else
					assert.truthy(ok, `{label}: {result}`)
					assert.equal(result, step.result, label)
				end
				assert.equal(s.size, step.size, `{label}: size`)
				assert.equal(s.threshold, step.threshold, `{label}: threshold`)
				assert.equal(s.hasZeroValue, step.hasZeroValue, `{label}: hasZeroValue`)
				assert.equal(s.keyTable, step.keys, `{label}: key table`)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["constructors, with and the load factor"] = function()
		local s = IntSet.new()
		assert.truthy(s.mask + 1 == 64 and s.threshold == 51)
		assert.equal(IntSet.new(0).mask + 1, 2)
		assert.errors(function()
			IntSet.new(4, 0)
		end, "loadFactor must be > 0 and < 1: 0.0")
		local w = IntSet.with(0, 5, 5, -3)
		assert.truthy(w.size == 3 and w.hasZeroValue and w.mask + 1 == 8, "sized for the four given")
		local copy = IntSet.new(w)
		assert.truthy(copy:equals(w) and copy.mask == w.mask and copy.hasZeroValue)
		assert.equal(keys(copy), keys(w), "a copy keeps the slots")
		assert.truthy(IntSet.instanceOf(w) and not IntSet.instanceOf(Seq.new()) and not IntSet.instanceOf(5))
	end,

	["0 lives outside the table, first and the iterator return it first"] = function()
		local s = IntSet.new()
		s:add(7)
		assert.equal(s:first(), 7)
		assert.truthy(s:add(0) and not s:add(0))
		assert.truthy(s.size == 2 and s:contains(0))
		assert.equal(s:first(), 0)
		assert.equal(keys(s), { 0, 7 })
		assert.equal(s:toString(), "[0, 7]")
		assert.equal(s:hashCode(), 2 + 7, "0 adds nothing but the size")
		local it = s:iterator()
		assert.equal(it:next(), 0)
		it:remove()
		assert.truthy(not s:contains(0) and s.size == 1)
		assert.truthy(not s:remove(0))
		s:add(0)
		local stale = s:iterator()
		assert.equal(stale:next(), 0)
		s:remove(0)
		assert.errors(function()
			stale:remove()
		end, "next must be called before remove.")
		assert.equal(s.size, 1, "the 0 it returned is gone already")
		assert.truthy(not s:equals(IntSet.with(0, 7)) and s:equals(IntSet.with(7)))
		assert.truthy(not IntSet.with(0, 5):equals(IntSet.with(5, 7)), "same size, but only one holds 0")
	end,

	["addAll's forms and range, clear and its capacity"] = function()
		local s = IntSet.new()
		s:addAll({ 1, 2, 3, 4 }, 1, 2)
		assert.truthy(s:contains(2) and s:contains(3) and s.size == 2)
		assert.errors(function()
			s:addAll(IntSeq.with(1, 2), 1, 2)
		end, "offset + length must be <= size: 1 + 2 <= 2")
		s:addAll(IntSeq.with(7, 8, 9), 1, 2)
		assert.truthy(s:contains(8) and s:contains(9) and not s:contains(7))
		s:addAll(IntSet.with(0, 100))
		assert.truthy(s:contains(0) and s:contains(100) and s.size == 6)
		s:clear(0)
		assert.truthy(s.size == 0 and not s.hasZeroValue and s.mask + 1 == 2)
		assert.truthy(s:isEmpty() and not s:notEmpty())
		assert.errors(function()
			s:first()
		end, "IntSet is empty.")
		s:add(5)
		assert.equal(s.mask + 1, 4, "one key reaches a threshold of (int)(2 * 0.8f)")
		s:clear()
		assert.equal(s.keyTable, { 0, 0, 0, 0 }, "clear fills the table with 0s")
	end,

	["iterators: two in turn, nested use errors, remove needs next"] = function()
		local s = IntSet.with(1, 2, 3)
		local outer = s:iterator()
		local inner = s:iterator()
		assert.truthy(outer ~= inner)
		assert.errors(function()
			outer:next()
		end, "#iterator() cannot be used nested.")
		assert.errors(function()
			inner:remove()
		end, "next must be called before remove.")
		local all = inner:toArray()
		assert.truthy(IntSeq.instanceOf(all) and all.size == 3)
		assert.errors(function()
			inner:next()
		end, "NoSuchElementException")
		assert.equal(s:iterator(), outer, "the first again, once the second is in use")
		assert.equal(tostring(IntSet.new()), "[]")
	end,
}
