--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's ByteSeq (src/core/arc/struct/ByteSeq.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's ByteSeq ran (data/upstream/vectors/byteseq.json, from tools/extract/Vectors.java), replayed
-- op by op, each result, the size, and the whole backing array after it (what Java leaves past size too) held to
-- Java's; then what the scripts don't reach, against Java's documented behavior.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Obj = require("../../../../src/core/java/Obj")
local ByteSeq = require("../../../../src/core/arc/struct/ByteSeq")

local vectors = json.decode(fs.readFile("data/upstream/vectors/byteseq.json"))

local function show(xs: { any }): string
	local parts = {}
	for k, x in xs do
		parts[k] = tostring(x)
	end
	return table.concat(parts, ", ")
end

-- One op of a script, as Vectors.byteSeq() ran it. Returns its result, or nil for none.
local function run(s: ByteSeq.ByteSeq, op: string, a: { any }, step: number): any
	if op == "add" then
		s:add(a[1])
	elseif op == "add2" then
		s:add(a[1], a[2])
	elseif op == "add3" then
		s:add(a[1], a[2], a[3])
	elseif op == "add4" then
		s:add(a[1], a[2], a[3], a[4])
	elseif op == "addAllArray" then
		s:addAll(a)
	elseif op == "addAllRange" then
		s:addAll({ 4, 5, -128, 100, -8 }, a[1], a[2])
	elseif op == "addAllSeq" then
		s:addAll(ByteSeq.with(a[1], a[2]))
	elseif op == "addAllSeqRange" then
		s:addAll(ByteSeq.with(a[1], a[2], 3), a[3], a[4])
	elseif op == "get" then
		return s:get(a[1])
	elseif op == "set" then
		s:set(a[1], a[2])
	elseif op == "incr" then
		s:incr(a[1], a[2])
	elseif op == "mul" then
		s:mul(a[1], a[2])
	elseif op == "insert" then
		s:insert(a[1], a[2])
	elseif op == "swap" then
		s:swap(a[1], a[2])
	elseif op == "contains" then
		return s:contains(a[1])
	elseif op == "indexOf" then
		return s:indexOf(a[1])
	elseif op == "lastIndexOf" then
		return s:lastIndexOf(a[1])
	elseif op == "removeValue" then
		return s:removeValue(a[1])
	elseif op == "removeIndex" then
		return s:removeIndex(a[1])
	elseif op == "removeRange" then
		s:removeRange(a[1], a[2])
	elseif op == "removeAll" then
		return s:removeAll(ByteSeq.with(a[1], a[2]))
	elseif op == "pop" then
		return if s.size > 0 then s:pop() else nil
	elseif op == "peek" then
		return if s.size > 0 then s:peek() else nil
	elseif op == "first" then
		return s:first()
	elseif op == "clear" then
		s:clear()
	elseif op == "shrink" then
		s:shrink()
	elseif op == "ensureCapacity" then
		s:ensureCapacity(a[1])
	elseif op == "setSize" then
		s:setSize(a[1])
	elseif op == "sort" then
		s:sort()
	elseif op == "reverse" then
		s:reverse()
	elseif op == "shuffle" then
		s:shuffle()
	elseif op == "truncate" then
		s:truncate(a[1])
	elseif op == "random" then
		return s:random()
	elseif op == "hashCode" then
		return if s.ordered then s:hashCode() else "identity"
	elseif op == "toString" then
		return `{s:toString()}|{s:toString("; ")}`
	elseif op == "toArray" then
		return `[{show(s:toArray())}]`
	elseif op == "isEmpty" then
		return s:isEmpty()
	elseif op == "equalsCopy" then
		local copy = ByteSeq.new(s)
		if copy.size > 0 then
			copy:set(0, a[1])
		end
		return `{s:equals(copy)}|{copy:equals(s)}|{s:equals(s)}`
	else
		error(`byteseq.json: no op {op} (step {step})`)
	end
	return nil
end

local function values(s: ByteSeq.ByteSeq): { number }
	return s:toArray()
end

return {
	["byteseq.json: every op of every script, result, size and backing array, as Arc's ByteSeq"] = function()
		local ran = 0
		for _, script in vectors.scripts do
			Mathf.rand:setSeed(script.seed)
			local s = ByteSeq.new(script.ordered, 4)
			for n, step in script.steps do
				local label = `script {script.seed} step {n} {step.op}({show(step.args)})`
				local ok, result = pcall(run, s, step.op, step.args, n - 1)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
				else
					assert.truthy(ok, `{label}: {result}`)
					assert.equal(result, step.result, label)
				end
				assert.equal(s.size, step.size, `{label}: size`)
				assert.equal(show(s.items), show(step.items), `{label}: the backing array`)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["constructors and with"] = function()
		local a = ByteSeq.new()
		assert.truthy(a.ordered and a.size == 0 and #a.items == 16)
		assert.equal(#ByteSeq.new(5).items, 5)
		local b = ByteSeq.new(false, 7)
		assert.truthy(not b.ordered and #b.items == 7)
		local c = ByteSeq.new({ 1, 2, 3 })
		assert.truthy(c.ordered and c.size == 3 and #c.items == 3)
		local d = ByteSeq.new(false, { 9, 8, 7, 6 }, 1, 2)
		assert.equal(values(d), { 8, 7 })
		assert.truthy(not d.ordered and #d.items == 2)
		b:add(4, 5)
		local copy = ByteSeq.new(b)
		assert.equal(values(copy), { 4, 5 })
		assert.truthy(not copy.ordered and #copy.items == 2, "a copy has room for its values alone")
		assert.equal(values(ByteSeq.with(3, 1, 2)), { 3, 1, 2 })
	end,

	["byte arithmetic wraps at 8 bits"] = function()
		local s = ByteSeq.with(127, 100, -128)
		s:incr(0, 1)
		assert.equal(s:get(0), -128)
		s:mul(1, 100)
		assert.equal(s:get(1), 16, "(byte)10000")
		s:mul(2, -1)
		assert.equal(s:get(2), -128, "(byte)128")
		assert.equal(ByteSeq.with(127, 127):hashCode(), 5025, "(31 + 127) * 31 + 127, no wrap at 8 bits")
	end,

	["pop on an empty ByteSeq errors and leaves size at -1, as Java's does"] = function()
		local s = ByteSeq.new()
		assert.errors(function()
			s:pop()
		end, "out of bounds")
		assert.equal(s.size, -1)
		assert.errors(function()
			s:add(1)
		end, "out of bounds")
		assert.equal(s.size, 0, "Java's items[size++] counts before it throws")
		assert.errors(function()
			ByteSeq.new():peek()
		end, "out of bounds")
		assert.errors(function()
			ByteSeq.new():first()
		end, "Array is empty.")
		assert.equal(ByteSeq.new():random(), 0)
		-- With size at -1, Java's resize throws in arraycopy before it replaces the array; new byte[-1] in shrink
		-- throws before that.
		local r = ByteSeq.new(0)
		assert.errors(function()
			r:pop()
		end, "out of bounds")
		assert.errors(function()
			r:add(1, 2)
		end, "arraycopy: length -1 is negative")
		assert.equal(#r.items, 0, "the array stays as it was")
		assert.errors(function()
			r:shrink()
		end, "NegativeArraySizeException: -1")
	end,

	["negative indices error without changing anything"] = function()
		local s = ByteSeq.with(1, 2, 3)
		for _, f in
			{
				function()
					s:get(-1)
				end,
				function()
					s:set(-1, 0)
				end,
				function()
					s:incr(-1, 1)
				end,
				function()
					s:mul(-1, 2)
				end,
				function()
					s:swap(0, -1)
				end,
				function()
					s:removeIndex(-1)
				end,
				function()
					s:removeRange(-1, 1)
				end,
				function()
					s:insert(-1, 9)
				end,
			}
		do
			assert.errors(f, "out of bounds")
			assert.equal(values(s), { 1, 2, 3 })
		end
		assert.equal(#s.items, 8, "insert grew the array before it threw, as Java's does")
	end,

	["lastIndexOf takes a byte"] = function()
		local s = ByteSeq.with(65, -1, 65, 127)
		assert.equal(s:lastIndexOf(65), 2)
		assert.equal(s:lastIndexOf(-1), 1)
		assert.equal(s:lastIndexOf(3), -1)
	end,

	["toArray and a ByteSeq as Obj sees it"] = function()
		local s = ByteSeq.with(1, -2, 3)
		local array = s:toArray()
		array[1] = 9
		assert.equal(s:get(0), 1, "toArray copies")
		assert.equal(Obj.toString(s), "[1, -2, 3]")
		assert.equal(s:toString("|"), "1|-2|3")
		assert.equal(tostring(ByteSeq.new()), "[]")
		assert.equal(Obj.hashCode(ByteSeq.with(1, 2)), 994, "31 * (31 + 1) + 2")
		assert.truthy(Obj.equals(ByteSeq.with(1, 2), ByteSeq.with(1, 2)))
		assert.truthy(not Obj.equals(ByteSeq.with(1, 2), ByteSeq.new(false, { 1, 2 }, 0, 2)))
		assert.truthy(not ByteSeq.new(false, { 1, 2 }, 0, 2):equals(ByteSeq.with(1, 2)))
		local u = ByteSeq.new(false, 4)
		assert.equal(u:hashCode(), Obj.identityHashCode(u), "unordered hashes by identity")
		assert.truthy(not u:equals(ByteSeq.new(false, 4)) and u:equals(u))
		assert.truthy(ByteSeq.instanceOf(u) and not ByteSeq.instanceOf({}))
	end,

	["addAll checks its range"] = function()
		local s = ByteSeq.new()
		assert.errors(function()
			s:addAll(ByteSeq.with(1, 2), 1, 2)
		end, "offset + length must be <= size: 1 + 2 <= 2")
		assert.errors(function()
			s:addAll({ 1, 2 }, 1, 2)
		end, "out of bounds")
		s:addAll(ByteSeq.with(1, 2, 3), 1, 2)
		s:addAll({ 7, 8, 9 }, 2, 1)
		assert.equal(values(s), { 2, 3, 9 })
		s:addAll(s)
		assert.equal(values(s), { 2, 3, 9, 2, 3, 9 }, "a ByteSeq can add itself")
	end,
}
