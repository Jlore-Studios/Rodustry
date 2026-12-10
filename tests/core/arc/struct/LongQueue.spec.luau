--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's LongQueue (src/core/arc/struct/LongQueue.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's LongQueue ran (data/upstream/vectors/longqueue.json, from tools/extract/Vectors.java), as
-- IntQueue's spec replays IntQueue's, every long as 16 hex digits. Then what the scripts don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Long = require("../../../../src/core/java/Long")
local LongQueue = require("../../../../src/core/arc/struct/LongQueue")

local vectors = json.decode(fs.readFile("data/upstream/vectors/longqueue.json"))
local fromHex, toHex = Long.fromHex, Long.toHex

local function show(xs: { any }): string
	local parts = {}
	for k, x in xs do
		parts[k] = tostring(x)
	end
	return table.concat(parts, ", ")
end

-- A flat array of halves as 16-hex-digit longs.
local function hexes(halves: { number }): { string }
	local out = {}
	for i = 1, #halves // 2 do
		out[i] = toHex(halves[2 * i], halves[2 * i - 1])
	end
	return out
end

-- One op of a script, as Vectors.longQueue() ran it. Returns the queue it leaves (new makes one) and its result, a
-- long as 16 hex digits.
local function run(q: LongQueue.LongQueue, op: string, a: { any }): (LongQueue.LongQueue, any)
	if op == "addLast" then
		q:addLast(fromHex(a[1]))
	elseif op == "addFirst" then
		q:addFirst(fromHex(a[1]))
	elseif op == "removeFirst" then
		return q, toHex(q:removeFirst())
	elseif op == "removeLast" then
		return q, toHex(q:removeLast())
	elseif op == "first" then
		return q, toHex(q:first())
	elseif op == "last" then
		return q, toHex(q:last())
	elseif op == "get" then
		return q, toHex(q:get(a[1]))
	elseif op == "set" then
		local hi, lo = fromHex(a[2])
		q:set(a[1], hi, lo)
	elseif op == "removeIndex" then
		return q, toHex(q:removeIndex(a[1]))
	elseif op == "indexOf" then
		local hi, lo = fromHex(a[1])
		return q, q:indexOf(hi, lo, a[2] == 1)
	elseif op == "removeValue" then
		local hi, lo = fromHex(a[1])
		return q, q:removeValue(hi, lo, a[2] == 1)
	elseif op == "ensureCapacity" then
		q:ensureCapacity(a[1])
	elseif op == "clear" then
		q:clear()
	elseif op == "shrink" then
		return q, #q:shrink() // 2
	elseif op == "toString" then
		return q, q:toString()
	elseif op == "isEmpty" then
		return q, q:isEmpty()
	elseif op == "indexOfAt" then
		local i = a[1]
		if q.size > 0 and i >= 0 and i < q.size then
			local hi, lo = q:get(i)
			return q, q:indexOf(hi, lo, false)
		end
		return q, -1
	elseif op == "toArray" then
		return q, table.concat(hexes(q:toArray()), ";")
	elseif op == "newArray" then
		local array = {}
		for j = 0, a[1] - 1 do
			-- j * 0x100000001L - 3
			local hi, lo = Long.sub(j, j, 0, 3)
			array[2 * j + 1] = lo
			array[2 * j + 2] = hi
		end
		return LongQueue.new(array), nil
	elseif op == "new" then
		return if a[1] < 0 then LongQueue.new() else LongQueue.new(a[1] % 4), nil
	else
		error(`longqueue.json: no op {op}`)
	end
	return q, nil
end

local function values(q: LongQueue.LongQueue): { string }
	return hexes(q:toArray())
end

return {
	["longqueue.json: every op of every script, result, size, head, tail and array, as Arc's LongQueue"] = function()
		local ran = 0
		for number, script in vectors.scripts do
			local q = if script.capacity < 0 then LongQueue.new() else LongQueue.new(script.capacity)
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
				assert.equal(show(hexes(q.values)), show(step.values), `{label}: the backing array`)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["a queue of longs at both ends, wrapping around its array"] = function()
		local q = LongQueue.new(4)
		q:addLast(0, 1)
		q:addLast(1, 0)
		q:addFirst(0, 0)
		q:addFirst(0xffffffff, 0xffffffff)
		assert.equal(q:toString(), "[-1, 0, 1, 4294967296]")
		q:addLast(0x80000000, 0)
		assert.truthy(#q.values == 16 and q.head == 0, "a full queue doubles, its longs from 0")
		local hi, lo = q:removeFirst()
		assert.truthy(hi == 0xffffffff and lo == 0xffffffff)
		hi, lo = q:removeLast()
		assert.truthy(hi == 0x80000000 and lo == 0)
		assert.equal(q:indexOf(1, 0, false), 2)
		assert.equal(q:indexOf(0, 1, true), 1, "identity changes nothing for longs")
		assert.equal(q:indexOf(1, 1), -1, "both halves must match")
		assert.truthy(q:removeValue(0, 1) and not q:removeValue(0, 1))
		assert.equal(values(q), { "0000000000000000", "0000000100000000" })
		q:set(0, 0, 7)
		hi, lo = q:first()
		assert.truthy(hi == 0 and lo == 7)
		hi, lo = q:last()
		assert.truthy(hi == 1 and lo == 0)
		q:clear()
		assert.truthy(q:isEmpty() and q:toString() == "[]")
		assert.truthy(LongQueue.instanceOf(q) and not LongQueue.instanceOf({}))
	end,

	["clear on an empty queue leaves head and tail where they are"] = function()
		local q = LongQueue.new(4)
		q:addLast(0, 1)
		q:addLast(0, 2)
		q:removeFirst()
		q:removeFirst()
		q:clear()
		assert.truthy(q.head == 2 and q.tail == 2, "Java's clear returns at once when size is 0")
		q:addLast(3, 7)
		assert.equal(q.values, { 0, 0, 0, 0, 7, 3, 0, 0 }, "the next long goes where tail was, low half first")
	end,

	["new(array) takes room for 16 or the array, and adds each long"] = function()
		local q = LongQueue.new({ 5, 0, 6, 1 })
		assert.truthy(#q.values == 32 and q.size == 2)
		assert.equal(values(q), { "0000000000000005", "0000000100000006" })
		local big = {}
		for i = 1, 40 do
			big[i] = i
		end
		assert.equal(#LongQueue.new(big).values, 40, "20 longs: room for 20")
		assert.errors(function()
			LongQueue.new({ 1, 2, 3 })
		end, "is odd")
	end,

	["empty, bad indices, and the wedged states"] = function()
		local q = LongQueue.new()
		for _, f in { q.removeFirst, q.removeLast, q.first, q.last } do
			assert.errors(function()
				f(q)
			end, "Queue is empty.")
		end
		q:addLast(0, 5)
		assert.errors(function()
			q:get(-1)
		end, "index can't be < 0: -1")
		assert.errors(function()
			q:removeIndex(1)
		end, "index can't be >= size: 1 >= 1")
		q:addLast(0, 6)
		assert.equal(#q:shrink(), 4)
		assert.errors(function()
			q:toString()
		end, "OutOfMemoryError")
		local z = LongQueue.new(0)
		assert.errors(function()
			z:addLast(0, 1)
		end, "Index 0 out of bounds for length 0")
		assert.truthy(z.tail == 1 and z.size == 0, "values[tail++] moved tail before it threw")
	end,
}
