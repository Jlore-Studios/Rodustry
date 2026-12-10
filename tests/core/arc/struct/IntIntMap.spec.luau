--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's IntIntMap (src/core/arc/struct/IntIntMap.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's IntIntMap ran (data/upstream/vectors/intintmap.json, from tools/extract/Vectors.java), with 0
-- and the int extremes among the keys and values that wrap when incremented. Each op's result, the size, the
-- threshold, the key 0 and its value, and both whole tables after it (a removed key's value stays in its slot) are
-- held to Java's. Then what the scripts don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local hashkeys = require("../../../hashkeys")
local json = require("../../../../tools/json")
local IntIntMap = require("../../../../src/core/arc/struct/IntIntMap")
local IntSeq = require("../../../../src/core/arc/struct/IntSeq")
local Obj = require("../../../../src/core/java/Obj")

local vectors = json.decode(fs.readFile("data/upstream/vectors/intintmap.json"))

local function int(x: number): string
	return string.format("%d", x)
end

-- One op of a script, as Vectors.intIntMap() ran it. Returns its result, or nil for none.
local function run(m: IntIntMap.IntIntMap, op: string, a: { number }): any
	if op == "put" then
		m:put(a[1], a[2])
	elseif op == "put3" then
		return m:put(a[1], a[2], a[3])
	elseif op == "putMissing" then
		return m:putMissing(a[1], a[2])
	elseif op == "putMissing3" then
		return m:putMissing(a[1], a[2], a[3])
	elseif op == "putAll" then
		m:putAll(IntIntMap.of(a[1], a[2], a[3], a[4]))
	elseif op == "get" then
		return m:get(a[1])
	elseif op == "getDefault" then
		return m:get(a[1], a[2])
	elseif op == "increment1" then
		return m:increment(a[1])
	elseif op == "increment2" then
		return m:increment(a[1], a[2])
	elseif op == "increment3" then
		return m:increment(a[1], a[2], a[3])
	elseif op == "remove" then
		return m:remove(a[1])
	elseif op == "removeDefault" then
		return m:remove(a[1], a[2])
	elseif op == "containsKey" then
		return m:containsKey(a[1])
	elseif op == "containsValue" then
		return m:containsValue(a[1])
	elseif op == "findKey" then
		return m:findKey(a[1], -99)
	elseif op == "clear" then
		m:clear()
	elseif op == "clearMax" then
		m:clear(a[1])
	elseif op == "shrink" then
		m:shrink(a[1])
	elseif op == "ensureCapacity" then
		m:ensureCapacity(a[1])
	elseif op == "hashCode" then
		return m:hashCode()
	elseif op == "toString" then
		return m:toString()
	elseif op == "equalsCopy" then
		local copy = IntIntMap.new(m)
		copy:put(a[1], a[2])
		return `{m:equals(copy)}|{copy:equals(m)}|{IntIntMap.new(m):equals(m)}|{copy:toString()}`
	elseif op == "entriesRemove" then
		local out = {}
		local it = m:entries()
		local count = 0
		while it:hasNext() do
			local e = it:next()
			table.insert(out, tostring(e) .. ";")
			if count % 2 == 1 then
				it:remove()
			end
			count += 1
		end
		return table.concat(out)
	elseif op == "keysValues" then
		return `{m:keys():toArray():toString()}|{m:values():toArray():toString()}`
	elseif op == "valuesRemove" then
		local out = {}
		local it = m:values()
		while it:hasNext() do
			local value = it:next()
			table.insert(out, int(value) .. ";")
			if value < 3 then
				it:remove()
			end
		end
		return table.concat(out)
	elseif op == "forEach" then
		local out = {}
		for _, e in m do
			table.insert(out, `{int(e.key)}:{int(e.value)};`)
		end
		return table.concat(out)
	else
		error(`intintmap.json: no op {op}`)
	end
	return nil
end

return {
	["intintmap.json: every op of every script, result, size, threshold, key 0 and tables, as Arc's"] = function()
		local ran = 0
		for number, script in vectors.scripts do
			local m = IntIntMap.new(script.capacity, hashkeys.fromBits(script.loadFactor))
			for n, step in script.steps do
				local label = `script {number} step {n} {step.op}({table.concat(step.args, ", ")})`
				local ok, result = pcall(run, m, step.op, step.args)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
				else
					assert.truthy(ok, `{label}: {result}`)
					assert.equal(result, step.result, label)
				end
				assert.equal(m.size, step.size, `{label}: size`)
				assert.equal(m.threshold, step.threshold, `{label}: threshold`)
				assert.equal(m.hasZeroValue, step.hasZeroValue, `{label}: hasZeroValue`)
				assert.equal(m.zeroValue, step.zeroValue, `{label}: zeroValue`)
				assert.equal(m.keyTable, step.keys, `{label}: key table`)
				assert.equal(m.valueTable, step.values, `{label}: value table`)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["of, the copy constructor and instanceOf"] = function()
		local o = IntIntMap.of(0, 5, 3, 4)
		assert.truthy(o.size == 2 and o:get(0) == 5 and o:get(3) == 4)
		assert.errors(function()
			IntIntMap.of(1, 2, 3)
		end, "Index 3 out of bounds for length 3")
		local copy = IntIntMap.new(o)
		assert.truthy(copy:equals(o) and copy.mask == o.mask and copy.zeroValue == 5)
		assert.truthy(IntIntMap.instanceOf(o) and not IntIntMap.instanceOf({}) and Obj.equals(o, copy))
		assert.equal(Obj.hashCode(o), o:hashCode())
		assert.equal(tostring(IntIntMap.new()), "[]")
	end,

	["removed values stay, and the key 0's value outlives clear"] = function()
		local m = IntIntMap.new()
		m:put(0, 9)
		m:put(4, 8)
		assert.equal(m:remove(0), 9)
		assert.truthy(not m.hasZeroValue and m.zeroValue == 9, "Java's remove leaves zeroValue")
		assert.equal(m:remove(0, -1), -1)
		m:put(0, 7)
		m:clear()
		assert.truthy(m.size == 0 and not m.hasZeroValue and m.zeroValue == 7)
		assert.truthy(table.find(m.valueTable, 8) ~= nil, "and clear leaves the table's values")
		assert.equal(m:get(4), 0)
		assert.equal(m:findKey(8, -1), -1, "a value in an empty slot isn't found")
	end,

	["increment wraps, the key 0 too"] = function()
		local m = IntIntMap.new()
		assert.equal(m:increment(0, 2147483647, 1), 2147483647)
		assert.equal(m.zeroValue, -2147483648)
		assert.equal(m:increment(0, -1), -2147483648)
		assert.equal(m.zeroValue, 2147483647)
		assert.equal(m:increment(5, -2147483648, -1), -2147483648)
		assert.equal(m:get(5), 2147483647)
	end,

	["equals: a value of 0 against a missing key"] = function()
		local a = IntIntMap.of(1, 0, 2, 3)
		local b = IntIntMap.of(1, 0, 2, 3)
		assert.truthy(a:equals(b))
		local c = IntIntMap.of(5, 0, 2, 3)
		assert.truthy(not a:equals(c), "1 -> 0 isn't 1 missing")
		assert.truthy(not IntIntMap.of(0, 1):equals(IntIntMap.of(0, 2)))
		assert.truthy(not IntIntMap.of(0, 1, 4, 4):equals(IntIntMap.of(3, 1, 4, 4)), "only one holds 0")
	end,

	["iterators: two in turn, nested use errors, toArray into a given IntSeq"] = function()
		local m = IntIntMap.of(1, 10, 2, 20, 0, 5)
		local outer = m:values()
		local inner = m:values()
		assert.errors(function()
			outer:hasNext()
		end, "#iterator() cannot be used nested.")
		assert.errors(function()
			inner:remove()
		end, "next must be called before remove.")
		assert.equal(inner:next(), 5, "the key 0's value first")
		local into = IntSeq.with(-1)
		assert.equal(inner:toArray(into), into)
		assert.equal(into.size, 3)
		assert.errors(function()
			inner:next()
		end, "NoSuchElementException")
		local keys = m:keys()
		assert.equal(keys:next(), 0)
		keys:remove()
		assert.truthy(not m:containsKey(0) and m.size == 2)
		local seen = {}
		for index, e in m:entries() do
			table.insert(seen, `{index}:{e.key}={e.value}`)
		end
		assert.equal(#seen, 2)
	end,
}
