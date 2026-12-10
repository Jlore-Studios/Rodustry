--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's ShortSeq (src/core/arc/struct/ShortSeq.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's ShortSeq ran (data/upstream/vectors/shortseq.json, from tools/extract/Vectors.java), replayed
-- op by op, each result, the size, and the whole backing array after it (what Java leaves past size too) held to
-- Java's; then what the scripts don't reach, against Java's documented behavior.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Obj = require("../../../../src/core/java/Obj")
local ShortSeq = require("../../../../src/core/arc/struct/ShortSeq")

local vectors = json.decode(fs.readFile("data/upstream/vectors/shortseq.json"))

local function show(xs: { any }): string
	local parts = {}
	for k, x in xs do
		parts[k] = tostring(x)
	end
	return table.concat(parts, ", ")
end

-- One op of a script, as Vectors.shortSeq() ran it. Returns its result, or nil for none.
local function run(s: ShortSeq.ShortSeq, op: string, a: { any }, step: number): any
	if op == "add" then
		s:add(a[1])
	elseif op == "add2" then
		s:add(a[1], a[2])
	elseif op == "add3" then
		s:add(a[1], a[2], a[3])
	elseif op == "add4" then
		s:add(a[1], a[2], a[3], a[4])
	elseif op == "addInt" then
		s:addInt(a[1])
	elseif op == "addAllArray" then
		s:addAll(a)
	elseif op == "addAllRange" then
		s:addAll({ 4, 5, -32768, 300, -8 }, a[1], a[2])
	elseif op == "addAllSeq" then
		s:addAll(ShortSeq.with(a[1], a[2]))
	elseif op == "addAllSeqRange" then
		s:addAll(ShortSeq.with(a[1], a[2], 3), a[3], a[4])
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
		return s:removeAll(ShortSeq.with(a[1], a[2]))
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
		local copy = ShortSeq.new(s)
		if copy.size > 0 then
			copy:set(0, a[1])
		end
		return `{s:equals(copy)}|{copy:equals(s)}|{s:equals(s)}`
	else
		error(`shortseq.json: no op {op} (step {step})`)
	end
	return nil
end

local function values(s: ShortSeq.ShortSeq): { number }
	return s:toArray()
end

return {
	["shortseq.json: every op of every script, result, size and backing array, as Arc's ShortSeq"] = function()
		local ran = 0
		for _, script in vectors.scripts do
			Mathf.rand:setSeed(script.seed)
			local s = ShortSeq.new(script.ordered, 4)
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
		local a = ShortSeq.new()
		assert.truthy(a.ordered and a.size == 0 and #a.items == 16)
		assert.equal(#ShortSeq.new(5).items, 5)
		local b = ShortSeq.new(false, 7)
		assert.truthy(not b.ordered and #b.items == 7)
		local c = ShortSeq.new({ 1, 2, 3 })
		assert.truthy(c.ordered and c.size == 3 and #c.items == 3)
		local d = ShortSeq.new(false, { 9, 8, 7, 6 }, 1, 2)
		assert.equal(values(d), { 8, 7 })
		assert.truthy(not d.ordered and #d.items == 2)
		b:add(4, 5)
		local copy = ShortSeq.new(b)
		assert.equal(values(copy), { 4, 5 })
		assert.truthy(not copy.ordered and #copy.items == 2, "a copy has room for its values alone")
		assert.equal(values(ShortSeq.with(3, 1, 2)), { 3, 1, 2 })
	end,

	["short arithmetic wraps at 16 bits; addInt casts"] = function()
		local s = ShortSeq.with(32767, 300, 5)
		s:incr(0, 1)
		assert.equal(s:get(0), -32768)
		s:mul(1, 300)
		assert.equal(s:get(1), 24464, "(short)90000")
		s:addInt(70000)
		s:addInt(-32769)
		s:addInt(65535)
		assert.equal(values(s), { -32768, 24464, 5, 4464, 32767, -1 })
		assert.equal(ShortSeq.with(32767, 32767):hashCode(), 1049505, "(31 + 32767) * 31 + 32767, no wrap at 16 bits")
	end,

	["pop on an empty ShortSeq errors and leaves size at -1, as Java's does"] = function()
		local s = ShortSeq.new()
		assert.errors(function()
			s:pop()
		end, "out of bounds")
		assert.equal(s.size, -1)
		assert.errors(function()
			s:addInt(1)
		end, "out of bounds")
		assert.equal(s.size, 0, "Java's items[size++] counts before it throws")
		assert.errors(function()
			ShortSeq.new():peek()
		end, "out of bounds")
		assert.errors(function()
			ShortSeq.new():first()
		end, "Array is empty.")
		assert.equal(ShortSeq.new():random(), 0)
		-- With size at -1, Java's resize throws in arraycopy before it replaces the array; new short[-1] in shrink
		-- throws before that.
		local r = ShortSeq.new(0)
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
		local s = ShortSeq.with(1, 2, 3)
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

	["lastIndexOf takes a char, compared as Java widens both to int"] = function()
		local s = ShortSeq.with(65, -1, 65, 32767)
		assert.equal(s:lastIndexOf(65), 2)
		assert.equal(s:lastIndexOf(0xffff), -1, "the char 0xffff is 65535, never the short -1")
		assert.equal(s:lastIndexOf(0x7fff), 3)
	end,

	["toArray and a ShortSeq as Obj sees it"] = function()
		local s = ShortSeq.with(1, -2, 3)
		local array = s:toArray()
		array[1] = 9
		assert.equal(s:get(0), 1, "toArray copies")
		assert.equal(Obj.toString(s), "[1, -2, 3]")
		assert.equal(s:toString("|"), "1|-2|3")
		assert.equal(tostring(ShortSeq.new()), "[]")
		assert.equal(Obj.hashCode(ShortSeq.with(1, 2)), 994, "31 * (31 + 1) + 2")
		assert.truthy(Obj.equals(ShortSeq.with(1, 2), ShortSeq.with(1, 2)))
		assert.truthy(not Obj.equals(ShortSeq.with(1, 2), ShortSeq.new(false, { 1, 2 }, 0, 2)))
		assert.truthy(not ShortSeq.new(false, { 1, 2 }, 0, 2):equals(ShortSeq.with(1, 2)))
		local u = ShortSeq.new(false, 4)
		assert.equal(u:hashCode(), Obj.identityHashCode(u), "unordered hashes by identity")
		assert.truthy(not u:equals(ShortSeq.new(false, 4)) and u:equals(u))
		assert.truthy(ShortSeq.instanceOf(u) and not ShortSeq.instanceOf({}))
	end,

	["addAll checks its range"] = function()
		local s = ShortSeq.new()
		assert.errors(function()
			s:addAll(ShortSeq.with(1, 2), 1, 2)
		end, "offset + length must be <= size: 1 + 2 <= 2")
		assert.errors(function()
			s:addAll({ 1, 2 }, 1, 2)
		end, "out of bounds")
		s:addAll(ShortSeq.with(1, 2, 3), 1, 2)
		s:addAll({ 7, 8, 9 }, 2, 1)
		assert.equal(values(s), { 2, 3, 9 })
		s:addAll(s)
		assert.equal(values(s), { 2, 3, 9, 2, 3, 9 }, "a ShortSeq can add itself")
	end,
}
