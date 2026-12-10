--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's IntQueue (src/core/arc/struct/IntQueue.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's IntQueue ran (data/upstream/vectors/intqueue.json, from tools/extract/Vectors.java), on
-- queues made with capacities from 0, replayed op by op: each op's result, the size, head, tail and the whole backing
-- array after it, the wedged states shrink() leaves included. Then what the scripts don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local IntQueue = require("../../../../src/core/arc/struct/IntQueue")

local vectors = json.decode(fs.readFile("data/upstream/vectors/intqueue.json"))

local function show(xs: { any }): string
	local parts = {}
	for k, x in xs do
		parts[k] = tostring(x)
	end
	return table.concat(parts, ", ")
end

-- One op of a script, as Vectors.intQueue() ran it. Returns the queue it leaves (new makes one) and its result.
local function run(q: IntQueue.IntQueue, op: string, a: { any }): (IntQueue.IntQueue, any)
	if op == "addLast" then
		q:addLast(a[1])
	elseif op == "addFirst" then
		q:addFirst(a[1])
	elseif op == "removeFirst" then
		return q, q:removeFirst()
	elseif op == "removeLast" then
		return q, q:removeLast()
	elseif op == "first" then
		return q, q:first()
	elseif op == "last" then
		return q, q:last()
	elseif op == "get" then
		return q, q:get(a[1])
	elseif op == "set" then
		q:set(a[1], a[2])
	elseif op == "removeIndex" then
		return q, q:removeIndex(a[1])
	elseif op == "indexOf" then
		return q, q:indexOf(a[1])
	elseif op == "removeValue" then
		return q, q:removeValue(a[1])
	elseif op == "ensureCapacity" then
		q:ensureCapacity(a[1])
	elseif op == "clear" then
		q:clear()
	elseif op == "shrink" then
		return q, #q:shrink()
	elseif op == "toString" then
		return q, q:toString()
	elseif op == "isEmpty" then
		return q, q:isEmpty()
	elseif op == "indexOfAt" then
		local i = a[1]
		return q, if q.size > 0 and i >= 0 and i < q.size then q:indexOf(q:get(i)) else -1
	elseif op == "new" then
		return if a[1] < 0 then IntQueue.new() else IntQueue.new(a[1] % 4), nil
	else
		error(`intqueue.json: no op {op}`)
	end
	return q, nil
end

local function values(q: IntQueue.IntQueue): { number }
	local out = {}
	for i = 0, q.size - 1 do
		out[i + 1] = q:get(i)
	end
	return out
end

return {
	["intqueue.json: every op of every script, result, size, head, tail and array, as Arc's IntQueue"] = function()
		local ran = 0
		for number, script in vectors.scripts do
			local q = if script.capacity < 0 then IntQueue.new() else IntQueue.new(script.capacity)
			for n, step in script.steps do
				local label = `script {number} step {n} {step.op}({show(step.args)})`
				local ok, after, result = pcall(run, q, step.op, step.args)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
				else
					-- The error only: a queue's tostring errors in the wedged states.
					assert.truthy(ok, if ok then label else `{label}: {after}`)
					q = after
					assert.equal(result, step.result, label)
				end
				assert.equal(q.size, step.size, `{label}: size`)
				assert.equal(q.head, step.head, `{label}: head`)
				assert.equal(q.tail, step.tail, `{label}: tail`)
				assert.equal(show(q.values), show(step.values), `{label}: the backing array`)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["a queue at both ends, wrapping around its array"] = function()
		local q = IntQueue.new(4)
		q:addLast(1)
		q:addLast(2)
		q:addFirst(0)
		q:addFirst(-1)
		assert.equal(q.values, { 1, 2, -1, 0 }, "head wrapped to the end of the array")
		assert.equal(q:toString(), "[-1, 0, 1, 2]")
		q:addLast(3)
		assert.truthy(#q.values == 8 and q.head == 0, "a full queue doubles, its ints from 0")
		assert.equal(values(q), { -1, 0, 1, 2, 3 })
		assert.equal(q:removeFirst(), -1)
		assert.equal(q:removeLast(), 3)
		assert.equal(q.values[1], 0, "removeFirst zeroes the slot it empties")
		assert.equal(q:indexOf(2), 2)
		assert.truthy(q:removeValue(1) and not q:removeValue(9))
		assert.equal(values(q), { 0, 2 })
		q:set(1, 7)
		assert.truthy(q:first() == 0 and q:last() == 7)
		q:clear()
		assert.truthy(q:isEmpty() and q:toString() == "[]")
		assert.truthy(IntQueue.instanceOf(q) and not IntQueue.instanceOf({}))
	end,

	["clear on an empty queue leaves head and tail where they are"] = function()
		local q = IntQueue.new(4)
		q:addLast(1)
		q:addLast(2)
		q:removeFirst()
		q:removeFirst()
		q:clear()
		assert.truthy(q.head == 2 and q.tail == 2, "Java's clear returns at once when size is 0")
		q:addLast(7)
		assert.equal(q.values, { 0, 0, 7, 0 }, "the next int goes where tail was")
	end,

	["empty and bad indices"] = function()
		local q = IntQueue.new()
		for _, f in { q.removeFirst, q.removeLast, q.first, q.last } do
			assert.errors(function()
				f(q)
			end, "Queue is empty.")
		end
		q:addLast(5)
		assert.errors(function()
			q:get(-1)
		end, "index can't be < 0: -1")
		assert.errors(function()
			q:set(1, 0)
		end, "index can't be >= size: 1 >= 1")
		assert.errors(function()
			q:removeIndex(1)
		end, "index can't be >= size: 1 >= 1")
		assert.errors(function()
			IntQueue.new(-1)
		end, "NegativeArraySizeException")
	end,

	["shrink on a full queue wedges it, as Java's does"] = function()
		local q = IntQueue.new(4)
		q:addLast(1)
		q:addLast(2)
		assert.equal(#q:shrink(), 2)
		assert.equal(q.tail, 2, "tail at values.length, unwrapped")
		assert.errors(function()
			q:toString()
		end, "OutOfMemoryError")
		q:addLast(3)
		assert.equal(values(q), { 1, 2, 3 }, "adding grows it, and it works again")
		local z = IntQueue.new(0)
		assert.errors(function()
			z:addLast(1)
		end, "Index 0 out of bounds for length 0")
		assert.truthy(z.tail == 1 and z.size == 0, "values[tail++] moved tail before it threw")
	end,
}
