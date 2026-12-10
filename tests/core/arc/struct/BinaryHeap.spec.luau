--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's BinaryHeap (src/core/arc/struct/BinaryHeap.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's BinaryHeap ran (data/upstream/vectors/binaryheap.json, from tools/extract/Vectors.java), on
-- min and max heaps over a pool of 10 nodes, replayed op by op: each op's result, the size, the array after it, and
-- every pool node's value and index. The values include repeats, both zeros, the float extremes, the infinities and
-- NaN, which take down() to the missing right child that Java dereferences. Then what the scripts don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local BinaryHeap = require("../../../../src/core/arc/struct/BinaryHeap")

local Node = BinaryHeap.Node
local vectors = json.decode(fs.readFile("data/upstream/vectors/binaryheap.json"))

local scratch = buffer.create(4)

local function fromBits(bits: number): number
	buffer.writei32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end

local function bitsOf(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readi32(scratch, 0)
end

local function place(pool: { BinaryHeap.Node }, node: BinaryHeap.Node?): number
	if node == nil then
		return -1
	end
	local at = table.find(pool, node)
	assert.truthy(at ~= nil, "a node from the pool")
	return (at :: number) - 1
end

-- One op of a script, as Vectors.binaryHeap() ran it. Returns the heap it leaves (new makes one) and its result.
local function run(
	h: BinaryHeap.BinaryHeap,
	pool: { BinaryHeap.Node },
	op: string,
	a: { number }
): (BinaryHeap.BinaryHeap, any)
	local node = if a[1] == nil then nil else pool[a[1] + 1] -- -1, null, finds pool[0]: nil
	if op == "add" then
		return h, place(pool, h:add(node))
	elseif op == "addValue" then
		return h, place(pool, h:add(node, fromBits(a[2])))
	elseif op == "peek" then
		return h, place(pool, h:peek())
	elseif op == "pop" then
		return h, place(pool, h:pop())
	elseif op == "remove" then
		return h, place(pool, h:remove(node))
	elseif op == "contains" then
		return h, h:contains(node, a[2] == 1)
	elseif op == "setValue" then
		h:setValue(node, fromBits(a[2]))
	elseif op == "clear" then
		h:clear()
	elseif op == "isEmpty" then
		return h, h:isEmpty()
	elseif op == "hashCode" then
		return h, h:hashCode()
	elseif op == "toString" then
		return h, h:toString()
	elseif op == "equalsCopy" then
		local copy = BinaryHeap.new(a[1], h.isMaxHeap)
		for j = 1, h.size do
			copy:add(Node.new((h.nodes[j] :: BinaryHeap.Node):getValue()))
		end
		local before = `{h:equals(copy)}|{copy:equals(h)}|{h:hashCode() == copy:hashCode()}`
		copy:add(Node.new(1))
		return h, `{before}|{h:equals(copy)}|{h:equals(nil)}|{h:equals(h)}`
	elseif op == "new" then
		return BinaryHeap.new(a[1], a[2] == 1), nil
	else
		error(`binaryheap.json: no op {op}`)
	end
	return h, nil
end

local function nodesOf(h: BinaryHeap.BinaryHeap, pool: { BinaryHeap.Node }): { number }
	local out = {}
	for i = 1, h.capacity do
		out[i] = place(pool, h.nodes[i])
	end
	return out
end

local function poolOf(pool: { BinaryHeap.Node }): { { number } }
	local out = {}
	for i, node in pool do
		out[i] = { bitsOf(node.value), node.index }
	end
	return out
end

return {
	["binaryheap.json: every op of every script, result, size, array and nodes, as Arc's BinaryHeap"] = function()
		local ran = 0
		for number, script in vectors.scripts do
			local h = if script.capacity < 0 then BinaryHeap.new() else BinaryHeap.new(script.capacity, script.max)
			local pool = {}
			for i, bits in script.pool do
				pool[i] = Node.new(fromBits(bits))
			end
			for n, step in script.steps do
				local label = `script {number} step {n} {step.op}({table.concat(step.args, ", ")})`
				local ok, after, result = pcall(run, h, pool, step.op, step.args)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
				else
					assert.truthy(ok, if ok then label else `{label}: {after}`)
					h = after
					assert.equal(result, step.result, label)
				end
				assert.equal(h.size, step.size, `{label}: size`)
				assert.equal(nodesOf(h, pool), step.nodes, `{label}: the array`)
				assert.equal(poolOf(pool), step.pool, `{label}: each node's value and index`)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["a min heap and a max heap pop in order"] = function()
		local h = BinaryHeap.new()
		local values = { 5, 1.5, 4, -2, 3, 1.5 }
		for _, v in values do
			h:add(Node.new(v))
		end
		assert.equal(h:toString(), "[-2.0, 1.5, 1.5, 5.0, 3.0, 4.0]")
		local out = {}
		while not h:isEmpty() do
			table.insert(out, h:pop().value)
		end
		assert.equal(out, { -2, 1.5, 1.5, 3, 4, 5 })
		local max = BinaryHeap.new(1, true)
		for _, v in { 2, 9, 4 } do
			max:add(Node.new(1), v)
		end
		assert.equal(max.capacity, 4, "a full heap doubles")
		assert.truthy(max:peek().value == 9 and max:pop():getValue() == 9 and max:pop():getValue() == 4)
		assert.truthy(BinaryHeap.instanceOf(max) and not BinaryHeap.instanceOf({}))
	end,

	["setValue, remove and contains keep each node's index"] = function()
		local h = BinaryHeap.new(4, false)
		local a, b, c = Node.new(3), Node.new(1), Node.new(2)
		h:add(a)
		h:add(b)
		h:add(c)
		assert.truthy(b.index == 0 and h:peek() == b)
		h:setValue(a, 0.1)
		assert.truthy(h:peek() == a and a.index == 0, "a smaller value moves up")
		assert.equal(a.value, 0.10000000149011612, "rounded to a float")
		h:setValue(a, 5)
		assert.truthy(h:peek() == b and h.nodes[a.index + 1] == a, "a larger value moves down")
		assert.equal(h:remove(c), c)
		assert.truthy(h.size == 2 and h:contains(a, true) and not h:contains(c, true))
		assert.truthy(h:contains(nil, true), "an empty slot holds null")
		assert.truthy(h:contains(nil, false), "null is looked for by ==, without equals")
		local full = BinaryHeap.new(1, false)
		full:add(Node.new(1))
		assert.truthy(not full:contains(nil, false), "no empty slot")
		assert.errors(function()
			h:contains(c, false)
		end, "NullPointerException")
		assert.equal(tostring(a), "5.0")
		h:clear()
		assert.truthy(h:isEmpty() and h.nodes[1] == nil)
	end,

	["empty and wedged heaps"] = function()
		local h = BinaryHeap.new(2, false)
		assert.errors(function()
			h:peek()
		end, "The heap is empty.")
		assert.errors(function()
			h:pop()
		end, "Index -1 out of bounds for length 2")
		assert.equal(h.size, -1, "Java's pop moves size before nodes[-1] throws")
		assert.errors(function()
			h:toString()
		end, "NullPointerException")
		h:clear()
		assert.equal(h.size, 0, "clear sets it back")
		local zero = BinaryHeap.new(0, false)
		assert.errors(function()
			zero:add(Node.new(1))
		end, "Index 0 out of bounds for length 0")
		assert.errors(function()
			BinaryHeap.new(-1, false)
		end, "NegativeArraySizeException: -1")
		-- A max heap's missing right child stands in as Float.MIN_VALUE, so a left child at or below it wins nothing.
		local max = BinaryHeap.new(4, true)
		max:add(Node.new(0))
		max:add(Node.new(-1))
		max:add(Node.new(-2))
		assert.errors(function()
			max:pop()
		end, "NullPointerException")
		assert.truthy(max.size == 2 and max.nodes[1] == nil, "down() stored the missing child before it threw")
		-- A min heap's stands in as Float.MAX_VALUE, not infinity: a left child of MAX_VALUE doesn't win against it.
		local min = BinaryHeap.new(4, false)
		min:add(Node.new(0))
		min:add(Node.new(3.4028234663852886e38))
		min:add(Node.new(math.huge))
		assert.errors(function()
			min:pop()
		end, "NullPointerException")
	end,

	["setValue compares the value it stores, rounded to a float"] = function()
		-- add(node, value) of a node already in the heap leaves it twice, its first copy now above a smaller child.
		local h = BinaryHeap.new(4, false)
		local a, b = Node.new(5), Node.new(1)
		h:add(a)
		h:add(b)
		h:add(b, 10)
		assert.truthy(h.nodes[1] == b and h.nodes[2] == a and h.nodes[3] == b)
		-- 5 - 1e-9 rounds to 5: no smaller than a's value, so a moves down (it can't), not up past b.
		h:setValue(a, 5 - 1e-9)
		assert.truthy(h.nodes[1] == b and h.nodes[2] == a and a.index == 1)
	end,
}
