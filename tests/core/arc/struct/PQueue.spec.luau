--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's PQueue (src/core/arc/struct/PQueue.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's PQueue ran (data/upstream/vectors/pqueue.json, from tools/extract/Vectors.java), on queues
-- made with different capacities and comparators, replayed op by op: each op's result, the size, the array's length
-- and the whole array after it, which pins where every element sits in the heap, ties included. Then what the
-- scripts don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local PQueue = require("../../../../src/core/arc/struct/PQueue")

local vectors = json.decode(fs.readFile("data/upstream/vectors/pqueue.json"))

-- Vectors.pQueueComparator's comparators, by id.
local comparators: { [number]: ((number, number) -> number)? } = {
	[1] = function(_a, _b)
		return 0
	end,
	[2] = function(a, b)
		return b - a
	end,
	[3] = function(a, b)
		local x, y = math.abs(a) % 4, math.abs(b) % 4
		return if x < y then -1 elseif x > y then 1 else 0
	end,
}

local function show(xs: { any }, n: number): string
	local parts = {}
	for i = 1, n do
		parts[i] = if xs[i] == nil then "null" else tostring(xs[i])
	end
	return table.concat(parts, ", ")
end

local function arg(x: any): any
	return if x == "null" then nil else x
end

-- One op of a script, as Vectors.pQueue() ran it. Returns the queue it leaves (new makes one) and its result.
local function run(q: PQueue.PQueue, op: string, a: { any }): (PQueue.PQueue, any)
	if op == "add" then
		return q, q:add(arg(a[1]))
	elseif op == "poll" then
		return q, q:poll()
	elseif op == "peek" then
		return q, q:peek()
	elseif op == "get" then
		return q, q:get(a[1])
	elseif op == "size" then
		return q, q:size()
	elseif op == "empty" then
		return q, q:empty()
	elseif op == "clear" then
		q:clear()
	elseif op == "new" then
		return PQueue.new(a[1], comparators[a[2]]), nil
	else
		error(`pqueue.json: no op {op}`)
	end
	return q, nil
end

local function drain(q: PQueue.PQueue): { any }
	local out = {}
	while not q:empty() do
		table.insert(out, q:poll())
	end
	return out
end

return {
	["pqueue.json: every op of every script, result, size and array, as Arc's PQueue"] = function()
		local ran = 0
		local grown = {}
		for number, script in vectors.scripts do
			local q = if script.capacity < 0
				then PQueue.new()
				else PQueue.new(script.capacity, comparators[script.comparator])
			for n, step in script.steps do
				local label = `script {number} step {n} {step.op}({show(step.args, #step.args)})`
				local ok, after, result = pcall(run, q, step.op, step.args)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
				else
					assert.truthy(ok, if ok then label else `{label}: {after}`)
					q = after
					assert.equal(result, step.result, label)
				end
				assert.equal(q.sizeField, step.size, `{label}: size`)
				assert.equal(q.capacity, step.capacity, `{label}: the array's length`)
				assert.equal(show(q.queue, q.capacity), show(step.queue, step.capacity), `{label}: the array`)
				grown[q.capacity] = true
				ran += 1
			end
		end
		assert.equal(ran, 24 * 100)
		assert.truthy(grown[82] and grown[96], "both of growToSize's ratios, (n + 1) * 2 and n * 1.5")
	end,

	["polls in order, by the comparator or the natural order"] = function()
		local q = PQueue.new()
		for _, x in { 5, 1, 4, 2, 3, 1 } do
			assert.equal(q:add(x), true)
		end
		assert.truthy(q:size() == 6 and q:peek() == 1)
		assert.equal(drain(q), { 1, 1, 2, 3, 4, 5 })
		assert.truthy(q:poll() == nil and q:peek() == nil and q:empty())
		local words = PQueue.new()
		for _, w in { "pear", "apple", "fig" } do
			words:add(w)
		end
		assert.equal(drain(words), { "apple", "fig", "pear" }, "strings by String.compareTo")
		local reversed = PQueue.new(2, function(a, b)
			return b - a
		end)
		for _, x in { 3, 9, 1 } do
			reversed:add(x)
		end
		assert.equal(reversed.capacity, 6, "(2 + 1) * 2")
		assert.equal(drain(reversed), { 9, 3, 1 })
		assert.truthy(PQueue.instanceOf(q) and not PQueue.instanceOf({}) and not PQueue.instanceOf(5))
	end,

	["growToSize rounds the new length as a float"] = function()
		local same = function(_a: any, _b: any)
			return 0
		end
		-- 2^24 + 1 is no float: it rounds to 2^24 before Java multiplies it by 1.5.
		local q = PQueue.new(16777217, same)
		q.sizeField = 16777217
		q:add(1)
		assert.equal(q.capacity, 25165824)
		local small = PQueue.new(0, same)
		small:add(1)
		assert.equal(small.capacity, 2, "(0 + 1) * 2")
	end,

	["null, bad indices and clear"] = function()
		local q = PQueue.new()
		assert.errors(function()
			q:add(nil)
		end, "Element cannot be null.")
		assert.errors(function()
			q:get(-1)
		end, "Index -1 out of bounds for length 12")
		assert.equal(q:get(0), nil, "an index past size is nil")
		q:add(2)
		q:add(1)
		q:clear()
		assert.truthy(q:empty() and q.queue[1] == nil and q.queue[2] == nil, "clear empties every slot it used")
		assert.errors(function()
			PQueue.new(-1)
		end, "NegativeArraySizeException: -1")
	end,
}
