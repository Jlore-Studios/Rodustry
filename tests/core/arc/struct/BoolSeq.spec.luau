--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's BoolSeq (src/core/arc/struct/BoolSeq.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's BoolSeq ran (data/upstream/vectors/boolseq.json, from tools/extract/Vectors.java), replayed op
-- by op, each result, the size, and the whole backing array after it (what Java leaves past size too) held to Java's;
-- then what the scripts don't reach, against Java's documented behavior.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Obj = require("../../../../src/core/java/Obj")
local BoolSeq = require("../../../../src/core/arc/struct/BoolSeq")

local vectors = json.decode(fs.readFile("data/upstream/vectors/boolseq.json"))

local function show(xs: { any }): string
	local parts = {}
	for k, x in xs do
		parts[k] = tostring(x)
	end
	return table.concat(parts, ", ")
end

-- One op of a script, as Vectors.boolSeq() ran it. Returns its result, or nil for none.
local function run(s: BoolSeq.BoolSeq, op: string, a: { any }, step: number): any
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
		s:addAll({ true, false, false, true, true }, a[1], a[2])
	elseif op == "addAllSeq" then
		s:addAll(BoolSeq.with(a[1], a[2]))
	elseif op == "addAllSeqRange" then
		s:addAll(BoolSeq.with(a[1], a[2], true), a[3], a[4])
	elseif op == "get" then
		return s:get(a[1])
	elseif op == "set" then
		s:set(a[1], a[2])
	elseif op == "insert" then
		s:insert(a[1], a[2])
	elseif op == "swap" then
		s:swap(a[1], a[2])
	elseif op == "removeIndex" then
		return s:removeIndex(a[1])
	elseif op == "removeRange" then
		s:removeRange(a[1], a[2])
	elseif op == "removeAll" then
		return s:removeAll(BoolSeq.with(a[1], a[2]))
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
	elseif op == "equalsCopy" then
		local copy = BoolSeq.new(s)
		if copy.size > 0 then
			copy:set(0, a[1])
		end
		return `{s:equals(copy)}|{copy:equals(s)}|{s:equals(s)}`
	else
		error(`boolseq.json: no op {op} (step {step})`)
	end
	return nil
end

local function values(s: BoolSeq.BoolSeq): { boolean }
	return s:toArray()
end

return {
	["boolseq.json: every op of every script, result, size and backing array, as Arc's BoolSeq"] = function()
		local ran = 0
		for _, script in vectors.scripts do
			Mathf.rand:setSeed(script.seed)
			local s = BoolSeq.new(script.ordered, 4)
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
		local a = BoolSeq.new()
		assert.truthy(a.ordered and a.size == 0 and #a.items == 16 and a.items[16] == false)
		assert.equal(#BoolSeq.new(5).items, 5)
		local b = BoolSeq.new(false, 7)
		assert.truthy(not b.ordered and #b.items == 7)
		local c = BoolSeq.new({ true, false, true })
		assert.truthy(c.ordered and c.size == 3 and #c.items == 3)
		local d = BoolSeq.new(false, { false, true, false, true }, 1, 2)
		assert.equal(values(d), { true, false })
		assert.truthy(not d.ordered and #d.items == 2)
		b:add(false, true)
		local copy = BoolSeq.new(b)
		assert.equal(values(copy), { false, true })
		assert.truthy(not copy.ordered and #copy.items == 2, "a copy has room for its values alone")
		assert.equal(values(BoolSeq.with(true, false, false)), { true, false, false })
	end,

	["add counts a false value as a value"] = function()
		local s = BoolSeq.new()
		s:add(false, false, false, false)
		assert.equal(s.size, 4)
		s:add(false)
		s:add(true, false)
		assert.equal(values(s), { false, false, false, false, false, true, false })
	end,

	["pop on an empty BoolSeq errors and leaves size at -1, as Java's does"] = function()
		local s = BoolSeq.new()
		assert.errors(function()
			s:pop()
		end, "out of bounds")
		assert.equal(s.size, -1)
		assert.errors(function()
			s:add(true)
		end, "out of bounds")
		assert.equal(s.size, 0, "Java's items[size++] counts before it throws")
		assert.errors(function()
			BoolSeq.new():peek()
		end, "out of bounds")
		assert.errors(function()
			BoolSeq.new():first()
		end, "Array is empty.")
		assert.equal(BoolSeq.new():random(), false)
		-- With size at -1, Java's resize throws in arraycopy before it replaces the array; new boolean[-1] in shrink
		-- throws before that.
		local r = BoolSeq.new(0)
		assert.errors(function()
			r:pop()
		end, "out of bounds")
		assert.errors(function()
			r:add(true, true)
		end, "arraycopy: length -1 is negative")
		assert.equal(#r.items, 0, "the array stays as it was")
		assert.errors(function()
			r:shrink()
		end, "NegativeArraySizeException: -1")
	end,

	["negative indices error without changing anything"] = function()
		local s = BoolSeq.with(true, false, true)
		for _, f in
			{
				function()
					s:get(-1)
				end,
				function()
					s:set(-1, false)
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
					s:insert(-1, false)
				end,
			}
		do
			assert.errors(f, "out of bounds")
			assert.equal(values(s), { true, false, true })
		end
		assert.equal(#s.items, 8, "insert grew the array before it threw, as Java's does")
	end,

	["toString, hashCode, and a BoolSeq as Obj sees it"] = function()
		local s = BoolSeq.with(true, false, true)
		local array = s:toArray()
		array[1] = false
		assert.equal(s:get(0), true, "toArray copies")
		assert.equal(Obj.toString(s), "[true, false, true]")
		assert.equal(s:toString("|"), "true|false|true")
		assert.equal(tostring(BoolSeq.new()), "[]")
		assert.equal(Obj.hashCode(BoolSeq.with(true, false)), 40359, "(31 + 1231) * 31 + 1237")
		assert.truthy(Obj.equals(BoolSeq.with(true, false), BoolSeq.with(true, false)))
		assert.truthy(not Obj.equals(BoolSeq.with(true, false), BoolSeq.with(true, true)))
		assert.truthy(not Obj.equals(BoolSeq.with(true, false), BoolSeq.new(false, { true, false }, 0, 2)))
		assert.truthy(not BoolSeq.new(false, { true, false }, 0, 2):equals(BoolSeq.with(true, false)))
		local u = BoolSeq.new(false, 4)
		assert.equal(u:hashCode(), Obj.identityHashCode(u), "unordered hashes by identity")
		assert.truthy(not u:equals(BoolSeq.new(false, 4)) and u:equals(u))
		assert.truthy(BoolSeq.instanceOf(u) and not BoolSeq.instanceOf({}))
		local long = BoolSeq.new()
		for _ = 1, 8 do
			long:add(true)
		end
		assert.equal(long:hashCode(), -238745983, "wraps at 32 bits, as Java's int does")
	end,

	["addAll checks its range"] = function()
		local s = BoolSeq.new()
		assert.errors(function()
			s:addAll(BoolSeq.with(true, false), 1, 2)
		end, "offset + length must be <= size: 1 + 2 <= 2")
		assert.errors(function()
			s:addAll({ true, false }, 1, 2)
		end, "out of bounds")
		s:addAll(BoolSeq.with(true, false, true), 1, 2)
		s:addAll({ false, false, true }, 2, 1)
		assert.equal(values(s), { false, true, true })
		s:addAll(s)
		assert.equal(values(s), { false, true, true, false, true, true }, "a BoolSeq can add itself")
	end,
}
