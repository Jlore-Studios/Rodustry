--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Queue (src/core/arc/struct/Queue.luau). Arc's QueueTest (tests/upstream/arc/utils/) checks the common paths;
-- this holds the rest to Java: 24 scripts of random operations that Arc's Queue ran (data/upstream/vectors/queue.json,
-- from tools/extract/Vectors.java), on queues of different capacities (0 among them) holding small ints and nil, each
-- op's result, the size, head, tail and the whole backing array after it. Then what the scripts don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Queue = require("../../../../src/core/arc/struct/Queue")

local vectors = json.decode(fs.readFile("data/upstream/vectors/queue.json"))

local function int(x: any): string
	return if x == nil then "null" else string.format("%d", x)
end

-- The backing array as Java's values: capacity slots, "null" where empty (as queue.json writes it).
local function slots(q: Queue.Queue): { any }
	local out = {}
	for i = 1, q.capacity do
		out[i] = if q.values[i] == nil then "null" else q.values[i]
	end
	return out
end

-- One op of a script, as Vectors.queue() ran it. The Queue may be replaced (new), so it returns the Queue and the
-- result, nil for none.
local function run(q: Queue.Queue, op: string, a: { any }): (Queue.Queue, any)
	local v = a[1]
	if v == "null" then
		v = nil
	end
	local result: any = nil
	if op == "addLast" then
		q:addLast(v)
	elseif op == "addFirst" then
		q:addFirst(v)
	elseif op == "add" then
		q:add(v)
	elseif op == "removeFirst" then
		result = q:removeFirst()
	elseif op == "removeLast" then
		result = q:removeLast()
	elseif op == "first" then
		result = q:first()
	elseif op == "last" then
		result = q:last()
	elseif op == "get" then
		result = q:get(v)
	elseif op == "removeIndex" then
		result = q:removeIndex(v)
	elseif op == "indexOf" then
		result = q:indexOf(v, a[2] == 1)
	elseif op == "contains" then
		result = q:contains(v)
	elseif op == "containsEquals" then
		result = q:contains(v, false)
	elseif op == "remove" then
		result = q:remove(v)
	elseif op == "removeIdentity" then
		result = q:remove(v, true)
	elseif op == "indexOfBoolf" then
		result = q:indexOfBoolf(function(x)
			return x ~= nil and x > v
		end)
	elseif op == "removeBoolf" then
		result = q:removeBoolf(function(x)
			return x ~= nil and x > v
		end)
	elseif op == "shrink" then
		q:shrink()
		result = q.capacity
	elseif op == "ensureCapacity" then
		q:ensureCapacity(v)
	elseif op == "clear" then
		q:clear()
	elseif op == "toString" then
		result = q:toString()
	elseif op == "hashCode" then
		result = q:hashCode()
	elseif op == "equalsCopy" then
		error("equalsCopy runs in the loop, which holds the Rand")
	elseif op == "each" then
		local out = {}
		q:each(function(x)
			table.insert(out, int(x) .. ";")
		end)
		result = table.concat(out)
	elseif op == "find" then
		result = q:find(function(x)
			return x ~= nil and x > v
		end)
	elseif op == "iterRemove" then
		local out = {}
		local it = q:iterator()
		local count = 0
		while it:hasNext() do
			table.insert(out, int(it:next()) .. ";")
			if count % 2 == 0 then
				it:remove()
			end
			count += 1
		end
		result = table.concat(out)
	elseif op == "iterators" then
		local a1, b, c = q:iterator(), q:iterator(), q:iterator()
		while a1:hasNext() do
			a1:next()
		end
		local d = q:iterator()
		result = `{a1 ~= b}|{c ~= a1 and c ~= b}|{d == a1}`
	elseif op == "toArray" then
		local out = {}
		local array = q:toArray()
		for i = 1, q.size do
			table.insert(out, int(array[i]))
		end
		result = table.concat(out, ";")
	elseif op == "isEmpty" then
		result = q:isEmpty()
	elseif op == "new" then
		q = if v < 0 then Queue.new() else Queue.new(math.fmod(v, 4))
	else
		error(`queue.json: no op {op}`)
	end
	return q, result
end

return {
	["queue.json: every op of every script, result, size, head, tail and backing array, as Arc's Queue"] = function()
		local ran, errors = 0, 0
		for number, script in vectors.scripts do
			local q = if script.capacity < 0 then Queue.new() else Queue.new(script.capacity)
			for n, step in script.steps do
				local args = {}
				for i, x in step.args do
					args[i] = if x == "null" then x else int(x)
				end
				local label = `script {number} step {n} {step.op}({table.concat(args, ", ")})`
				local ok, newQueue, result
				if step.op == "equalsCopy" then
					-- The copy's capacity came from Java's Rand: it doesn't matter to equals, so any will do.
					ok, result = pcall(function()
						local copy = Queue.new(3)
						for j = 0, q.size - 1 do
							copy:addFirst(q:get(q.size - 1 - j))
						end
						local before = q:equals(copy) and copy:equals(q) and q:hashCode() == copy:hashCode()
						copy:addLast(step.args[1])
						return `{before}|{q:equals(copy)}|{copy:equals(q)}|{q:equals(nil)}|{q:equals(q)}`
					end)
					newQueue = q
				else
					ok, newQueue, result = pcall(run, q, step.op, step.args)
				end
				if ok then
					q = newQueue
				end
				local expected = step.result
				if expected == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
					errors += 1
				else
					-- Only an error message goes in the label: a wedged Queue's __tostring errors, as its toString would.
					assert.truthy(ok, if ok then label else `{label}: {newQueue}`)
					assert.equal(result, expected, label)
				end
				assert.equal(q.size, step.size, `{label}: size`)
				assert.equal(q.head, step.head, `{label}: head`)
				assert.equal(q.tail, step.tail, `{label}: tail`)
				assert.equal(slots(q), step.values, `{label}: values`)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
		assert.truthy(errors > 0, "some steps throw in Java")
	end,

	["for i, item in queue walks head to tail with i from 0, through iterator()"] = function()
		local q = Queue.new(4)
		for _, x in { 3, 4, 5 } do
			q:addLast(x)
		end
		q:addFirst(2)
		q:addFirst(1)
		local seen = {}
		for i, item in q do
			table.insert(seen, `{i}={item}`)
		end
		assert.equal(table.concat(seen, " "), "0=1 1=2 2=3 3=4 4=5")
		-- A loop that runs to the end hands its iterator back; one that breaks keeps it, as Java's does.
		local first = q:iterator()
		while first:hasNext() do
			first:next()
		end
		assert.truthy(rawequal(q:iterator(), first), "the finished iterator is handed out again")
		local second = q:iterator()
		assert.truthy(not rawequal(second, first))
		local third = q:iterator()
		assert.truthy(not rawequal(third, first) and not rawequal(third, second), "a third walk gets a new one")
		for _, item in q do
			assert.equal(item, 1)
			break
		end
		assert.truthy(rawequal(third:iterator(), third), "an iterator is its own Iterable")
		while second:hasNext() do
			second:next()
		end
		assert.truthy(rawequal(q:iterator(), second), "the second, once finished, is handed out again too")
	end,

	["each keeps the array it started with when its callback makes the queue grow"] = function()
		local q = Queue.new(2)
		q:addLast(1)
		q:addLast(2)
		local seen = {}
		q:each(function(x)
			table.insert(seen, x)
			if #seen == 1 then
				q:addLast(3)
			end
		end)
		assert.equal(seen, { 1, 2, 1 }, "the third step wraps around the old array of 2")
		local found = {}
		q:find(function(x)
			table.insert(found, x)
			if #found == 1 then
				q:addLast(4)
				q:addLast(5)
			end
			return false
		end)
		-- addLast(4) fills the old array's last slot; addLast(5) then finds it full and moves to a new one.
		assert.equal(found, { 1, 2, 3, 4, 1 }, "find walks the old array of 4 the same way")
	end,

	["ensureCapacity grows only past the capacity, so a wrapped queue stays wrapped at it"] = function()
		local q = Queue.new(4)
		q:addLast(0)
		q:removeFirst()
		q:addLast(1)
		q:addLast(2)
		assert.truthy(q.head == 1 and q.tail == 3)
		q:ensureCapacity(2)
		assert.truthy(q.capacity == 4 and q.head == 1, "size + 2 == capacity: no resize")
		q:ensureCapacity(3)
		assert.truthy(q.capacity == 5 and q.head == 0 and q.tail == 2)
	end,

	["removeIndex in the wrapped part of a full queue leaves a stale copy, which head < tail's path later clears"] = function()
		local q = Queue.new(4)
		q:addLast(0)
		q:addLast(0)
		q:removeFirst()
		q:removeFirst()
		for x = 1, 4 do
			q:addLast(x)
		end
		assert.truthy(q.head == 2 and q.tail == 2 and q.size == 4, "full, wrapped")
		assert.equal(q:removeIndex(3), 4)
		assert.equal(q.values[2], 1, "Java's arraycopy pulls the head's item into the emptied slot")
		assert.equal(q:removeFirst(), 1)
		assert.equal(q:removeFirst(), 2)
		assert.truthy(q.head == 0 and q.tail == 1 and q.values[2] == 1, "the stale copy sits at tail")
		assert.equal(q:removeIndex(0), 3)
		assert.truthy(q.values[1] == 1 and q.values[2] == nil and q.size == 0, "copied down, then tail's slot cleared")
	end,

	["an iterator's next past the end and remove without next error as Java's do"] = function()
		local q = Queue.new()
		q:addLast(7)
		local it = q:iterator()
		assert.equal(it:next(), 7)
		assert.errors(function()
			it:next()
		end, "NoSuchElementException: 1")
		local fresh = Queue.QueueIterable.new(q):iterator()
		assert.errors(function()
			fresh:remove()
		end, "index can't be < 0: -1")
		assert.equal(fresh.index, -1, "index moved back before removeIndex threw")
		local readOnly = Queue.QueueIterable.new(q, false):iterator()
		readOnly:next()
		assert.errors(function()
			readOnly:remove()
		end, "Remove not allowed.")
		readOnly:reset()
		assert.equal(readOnly.index, 0)
		local count = 0
		for _, item in Queue.QueueIterable.new(q, false) do
			assert.equal(item, 7)
			count += 1
		end
		assert.equal(count, 1)
	end,

	["shrink() on a full queue leaves tail at the end of the array, where Java's paths throw or loop"] = function()
		local q = Queue.new(4)
		for x = 1, 3 do
			q:addLast(x)
		end
		assert.equal(q:shrink(), q.values)
		assert.truthy(q.capacity == 3 and q.head == 0 and q.tail == 3, "tail isn't wrapped to 0")
		assert.errors(function()
			q:toString()
		end, "OutOfMemoryError")
		assert.equal(q:removeFirst(), 1)
		assert.errors(function()
			q:addLast(9)
		end, "Index 3 out of bounds for length 3")
		assert.truthy(q.tail == 4 and q.size == 2, "tail++ ran before the store threw; size didn't change")
		assert.errors(function()
			q:last()
		end, "Index 3 out of bounds for length 3")
		assert.errors(function()
			q:removeIndex(0)
		end, "arraycopy")
		assert.truthy(q.size == 2 and q.tail == 4, "nothing changed")
		assert.errors(function()
			q:clear()
		end, "Index 3 out of bounds for length 3")
		assert.truthy(q.size == 2 and q.values[2] == nil and q.values[3] == nil, "the slots before the bad one cleared")
	end,

	["a queue of capacity 0 throws on every add, and new(-1) on construction"] = function()
		local q = Queue.new(0)
		assert.errors(function()
			q:addLast(1)
		end, "Index 0 out of bounds for length 0")
		assert.equal(q.tail, 1)
		local r = Queue.new(0)
		assert.errors(function()
			r:addFirst(1)
		end, "Index -1 out of bounds for length 0")
		assert.truthy(r.head == 0 and r.size == 0)
		assert.errors(function()
			Queue.new(-1)
		end, "NegativeArraySizeException: -1")
		assert.equal(Queue.new().capacity, 16)
		local empty = Queue.new(2)
		empty:shrink()
		assert.equal(empty.capacity, 0, "shrinking an empty queue leaves no room")
		empty:ensureCapacity(3)
		empty:addLast(5)
		assert.truthy(empty.capacity == 3 and empty:first() == 5)
	end,

	["nil items: found by identity, skipped by hashCode, equal only to nil"] = function()
		local q = Queue.new()
		q:addLast(1)
		q:addLast(nil)
		q:addLast(2)
		assert.equal(q.size, 3)
		assert.equal(q:indexOf(nil), 1)
		assert.truthy(q:contains(nil) and q:contains(nil, false))
		assert.equal(q:toString(), "[1, null, 2]")
		assert.equal(q:hashCode(), ((4 * 31 + 1) * 31) * 31 + 2)
		local p = Queue.new(3)
		p:addLast(1)
		p:addLast(0)
		p:addLast(2)
		assert.truthy(not q:equals(p) and not p:equals(q))
		p:removeIndex(1)
		p:removeIndex(0)
		p:addFirst(nil)
		p:addFirst(1)
		assert.truthy(q:equals(p) and p:equals(q) and q:hashCode() == p:hashCode())
		assert.truthy(q:remove(nil) and q.size == 2 and q:get(1) == 2)
		assert.truthy(Queue.instanceOf(q) and not Queue.instanceOf({}) and not Queue.instanceOf("q"))
		assert.truthy(not q:equals({ size = 2 }))
		assert.equal(tostring(q), "[1, 2]")
	end,

	["contains is by identity unless told otherwise; remove is by equals unless told otherwise"] = function()
		local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")
		local a, b = Vec2.new(1, 2), Vec2.new(1, 2)
		local q = Queue.new()
		q:addLast(a)
		assert.truthy(q:contains(a) and not q:contains(b), "identity")
		assert.truthy(q:contains(b, false), "equals")
		assert.equal(q:indexOf(b), 0, "indexOf without identity uses equals")
		assert.equal(q:indexOf(b, true), -1)
		assert.truthy(not q:remove(b, true) and q.size == 1)
		assert.truthy(q:remove(b) and q.size == 0)
	end,
}
