--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's ArrayMap (src/core/arc/struct/ArrayMap.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's ArrayMap ran (data/upstream/vectors/arraymap.json, from tools/extract/Vectors.java), on
-- ordered and unordered maps of small Integers (and now and then null), replayed op by op: each op's result, the size
-- and both whole arrays after it, the exceptions Java's array accesses throw included. Then what the scripts don't
-- reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Obj = require("../../../../src/core/java/Obj")
local ArrayMap = require("../../../../src/core/arc/struct/ArrayMap")
local Seq = require("../../../../src/core/arc/struct/Seq")

local vectors = json.decode(fs.readFile("data/upstream/vectors/arraymap.json"))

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

-- One op of a script, as Vectors.arrayMap() ran it. Returns its result.
local function run(m: ArrayMap.ArrayMap, op: string, a: { any }): any
	local x, y, z = arg(a[1]), arg(a[2]), arg(a[3])
	if op == "put" then
		return m:put(x, y)
	elseif op == "putAt" then
		return m:put(x, y, z)
	elseif op == "get" then
		return m:get(x)
	elseif op == "getKey" then
		return m:getKey(x, y == 1)
	elseif op == "getKeyAt" then
		return m:getKeyAt(x)
	elseif op == "getValueAt" then
		return m:getValueAt(x)
	elseif op == "firstKey" then
		return m:firstKey()
	elseif op == "firstValue" then
		return m:firstValue()
	elseif op == "setKey" then
		m:setKey(x, y)
	elseif op == "setValue" then
		m:setValue(x, y)
	elseif op == "insert" then
		m:insert(x, y, z)
	elseif op == "containsKey" then
		return m:containsKey(x)
	elseif op == "containsValue" then
		return m:containsValue(x, y == 1)
	elseif op == "indexOfKey" then
		return m:indexOfKey(x)
	elseif op == "indexOfValue" then
		return m:indexOfValue(x, y == 1)
	elseif op == "removeKey" then
		return m:removeKey(x)
	elseif op == "removeValue" then
		return m:removeValue(x, y == 1)
	elseif op == "removeIndex" then
		m:removeIndex(x)
	elseif op == "peekKey" then
		return m:peekKey()
	elseif op == "peekValue" then
		return m:peekValue()
	elseif op == "clear" then
		m:clear()
	elseif op == "clearMax" then
		m:clear(x)
	elseif op == "shrink" then
		m:shrink()
	elseif op == "ensureCapacity" then
		m:ensureCapacity(x)
	elseif op == "reverse" then
		m:reverse()
	elseif op == "shuffle" then
		m:shuffle()
	elseif op == "truncate" then
		m:truncate(x)
	elseif op == "hashCode" then
		return m:hashCode()
	elseif op == "toString" then
		return m:toString()
	elseif op == "equalsCopy" then
		local copy, reversed = ArrayMap.new(m), ArrayMap.new(not m.ordered, 2)
		for j = m.size, 1, -1 do
			reversed:put(m.keysField[j], m.valuesField[j])
		end
		local before = `{m:equals(copy)}|{copy:equals(m)}|{m:hashCode() == copy:hashCode()}|{m:equals(reversed)}`
		copy:put(x, y)
		return `{before}|{m:equals(copy)}|{copy:equals(m)}|{m:equals(nil)}|{m:equals(m)}`
	elseif op == "putAllCopy" then
		m:putAll(ArrayMap.new(m), x, y)
	elseif op == "entries" then
		local out = {}
		local it = m:entries()
		local count = 0
		while it:hasNext() do
			local e = it:next()
			table.insert(out, `{Obj.toString(e.key)}={Obj.toString(e.value)};`)
			if x == 1 then
				if count % 2 == 0 then
					it:remove()
				end
				count += 1
			end
		end
		return table.concat(out)
	elseif op == "toArrays" then
		local keys, values = m:keys(), m:values()
		local j = 0
		while j < x and keys:hasNext() do
			keys:next()
			values:next()
			j += 1
		end
		return `{keys:toArray():toString()}|{values:toArray(Seq.with(99)):toString()}`
	elseif op == "nested" then
		local first = m:keys()
		m:keys()
		return tostring(first:hasNext())
	else
		error(`arraymap.json: no op {op}`)
	end
	return nil
end

return {
	["arraymap.json: every op of every script, result, size and both arrays, as Arc's ArrayMap"] = function()
		local ran = 0
		for number, script in vectors.scripts do
			local m = if script.capacity < 0 then ArrayMap.new() else ArrayMap.new(script.ordered, script.capacity)
			Mathf.rand:setSeed(number - 1)
			for n, step in script.steps do
				local label = `script {number} step {n} {step.op}({show(step.args, #step.args)})`
				local ok, result = pcall(run, m, step.op, step.args)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
				else
					assert.truthy(ok, if ok then label else `{label}: {result}`)
					assert.equal(result, step.result, label)
				end
				assert.equal(m.size, step.size, `{label}: size`)
				assert.equal(m.capacity, #step.keys, `{label}: capacity`)
				assert.equal(show(m.keysField, m.capacity), show(step.keys, #step.keys), `{label}: keys`)
				assert.equal(show(m.valuesField, m.capacity), show(step.values, #step.values), `{label}: values`)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["keys and values by index, and for loops"] = function()
		local m = ArrayMap.new()
		assert.equal(m:put("a", 1), 0)
		assert.equal(m:put("b", 2), 1)
		assert.equal(m:put("a", 3), 0, "an existing key keeps its index")
		assert.equal(m:put("c", 4, 0), 0)
		assert.equal(m:toString(), "{c=4, a=3, b=2}")
		assert.truthy(m:getKeyAt(1) == "a" and m:getValueAt(2) == 2 and m:firstKey() == "c" and m:peekValue() == 2)
		local seen = {}
		for i, entry in m do
			seen[i + 1] = tostring(entry)
		end
		assert.equal(seen, { "c=4", "a=3", "b=2" })
		local keys = {}
		for _, key in m:keys() do
			table.insert(keys, key)
		end
		assert.equal(keys, { "c", "a", "b" })
		assert.equal(m:values():toArray():toString(), "[4, 3, 2]")
		assert.errors(function()
			m:getKeyAt(3)
		end, "IndexOutOfBoundsException: 3")
		assert.errors(function()
			m:getKeyAt(-1)
		end, "Index -1 out of bounds for length 16")
		assert.truthy(ArrayMap.instanceOf(m) and not ArrayMap.instanceOf({}) and tostring(m) == m:toString())
	end,

	["growth, putAll, and the arrays clear and shrink keep"] = function()
		local m = ArrayMap.new(true, 8)
		for k = 1, 8 do
			m:put(k, k)
		end
		m:put(9, 9)
		assert.equal(m.capacity, 14, "(int)(8 * 1.75f)")
		local half = ArrayMap.new(true, 4)
		half:put("a", 1)
		half:put("b", 2)
		local two = ArrayMap.new(true, 4)
		two:put("c", 3)
		two:put("d", 4)
		half:putAll(two)
		assert.truthy(half.capacity == 8 and half:toString() == "{a=1, b=2, c=3, d=4}", "exactly full grows too")
		assert.errors(function()
			half:putAll(two, 0, 3)
		end, "offset + length must be <= size: 0 + 3 <= 2")
		local keys = half.keysField
		half:clear(8)
		assert.truthy(rawequal(half.keysField, keys), "no longer than the maximum: the same arrays, emptied")
		half:put("e", 5)
		half:ensureCapacity(7)
		keys = half.keysField
		half:shrink()
		assert.truthy(half.capacity == 1 and not rawequal(half.keysField, keys))
		keys = half.keysField
		half:shrink()
		assert.truthy(rawequal(half.keysField, keys), "already the size: kept")
	end,

	["equals, getKey and the iterators' ends"] = function()
		local a, b = ArrayMap.new(), ArrayMap.new()
		a:put("x", nil)
		a:put("y", 1)
		b:put("z", nil)
		b:put("y", 1)
		assert.truthy(not a:equals(b), "a nil value needs its key in the other map")
		b:removeKey("z")
		b:put("x", nil)
		assert.truthy(a:equals(b) and b:equals(a) and a:hashCode() == b:hashCode(), "in any order")
		a:put("w", 1)
		assert.equal(a:getKey(1), "w", "from the last value")
		local it = a:keys()
		while it:hasNext() do
			it:next()
		end
		assert.errors(function()
			it:next()
		end, "NoSuchElementException: 3")
		-- removeIndex(-1) moves size to -1 before Java's array access throws; toString then writes entry 0.
		local wedged = ArrayMap.new(false, 2)
		assert.errors(function()
			wedged:removeIndex(-1)
		end, "Index -1 out of bounds for length 2")
		assert.truthy(wedged.size == -1 and wedged:toString() == "{null=null}")
		local none = ArrayMap.new(false, 0)
		pcall(none.removeIndex, none, -1)
		assert.errors(function()
			none:toString()
		end, "Index 0 out of bounds for length 0")
	end,

	["nested iterators, and an unordered map's removals"] = function()
		local m = ArrayMap.new(false, 4)
		for _, k in { 1, 2, 3, 4 } do
			m:put(k, k * 10)
		end
		local outer = m:values()
		outer:next()
		m:values()
		assert.errors(function()
			outer:hasNext()
		end, "#iterator() cannot be used nested.")
		m:removeIndex(0)
		assert.equal(m:toString(), "{4=40, 2=20, 3=30}", "the last entry fills the gap")
		m:insert(1, 9, 90)
		assert.equal(m:toString(), "{4=40, 9=90, 3=30, 2=20}", "the entry at the index moves to the end")
		assert.equal(m.capacity, 4)
		m:put(5, 50)
		assert.equal(m.capacity, 8, "a full map grows to max(8, size * 1.75)")
		local it = m:keys()
		it:next()
		m:clear(2)
		assert.truthy(m.capacity == 2 and m:isEmpty())
		assert.errors(function()
			it:toArray()
		end, "NegativeArraySizeException: -1")
		assert.errors(function()
			m:ensureCapacity(-1)
		end, "additionalCapacity must be >= 0: -1")
		assert.errors(function()
			ArrayMap.new(-1)
		end, "NegativeArraySizeException: -1")
	end,
}
