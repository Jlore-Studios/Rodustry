--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's ObjectIntMap (src/core/arc/struct/ObjectIntMap.luau). Arc has no test of its own for it, so: 24 scripts of
-- random operations that Arc's ObjectIntMap ran (data/upstream/vectors/objectintmap.json, from
-- tools/extract/Vectors.java), on maps of different capacities and load factors, with keys whose hashes collide and
-- increments that wrap. Each op's result, the size, the threshold and both whole tables after it (a removed key's
-- stale value too) are held to Java's. Then what the scripts don't reach, against Java's documented behavior.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local hashkeys = require("../../../hashkeys")
local json = require("../../../../tools/json")
local ObjectIntMap = require("../../../../src/core/arc/struct/ObjectIntMap")
local Obj = require("../../../../src/core/java/Obj")

local vectors = json.decode(fs.readFile("data/upstream/vectors/objectintmap.json"))
local decode, encode = hashkeys.decode, hashkeys.encode

-- The ops that return nothing in Java.
local VOID = {
	put = true,
	putMissing = true,
	putAllArray = true,
	putAllMap = true,
	clear = true,
	clearMax = true,
	shrink = true,
	ensureCapacity = true,
}

-- One op of a script, as Vectors.objectIntMap() ran it. Returns its result, or nil for none.
local function run(m: ObjectIntMap.ObjectIntMap, op: string, a: { any }): any
	if op == "put" then
		m:put(a[1], a[2])
	elseif op == "put3" then
		return m:put(a[1], a[2], a[3])
	elseif op == "putMissing" then
		m:putMissing(a[1], a[2])
	elseif op == "putMissing3" then
		return m:putMissing(a[1], a[2], a[3])
	elseif op == "putAllArray" then
		m:putAll({ a[1], a[2], a[3], a[4] })
	elseif op == "putAllMap" then
		local other = ObjectIntMap.new()
		other:put(a[1], a[2])
		other:put(a[3], a[4])
		m:putAll(other)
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
		return encode(m:findKey(a[1]))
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
		return `{m:toString()}|{m:toString("; ")}`
	elseif op == "equalsCopy" then
		local copy = m:copy()
		copy:put(a[1], a[2])
		return `{m:equals(copy)}|{copy:equals(m)}|{ObjectIntMap.new(m):equals(m)}`
	elseif op == "entriesRemove" then
		local out = {}
		local it = m:entries()
		local count = 0
		while it:hasNext() do
			table.insert(out, tostring(it:next()) .. ";")
			if count % 2 == 1 then
				it:remove()
			end
			count += 1
		end
		return table.concat(out)
	elseif op == "keysValues" then
		return `{m:keys():toSeq():toString()}|{m:values():toSeq():toString()}|{m:entries():toArray():toString()}`
	elseif op == "valuesRemove" then
		local out = {}
		local it = m:values()
		while it:hasNext() do
			local value = it:next()
			table.insert(out, `{value};`)
			if value < 3 then
				it:remove()
			end
		end
		return table.concat(out)
	else
		error(`objectintmap.json: no op {op}`)
	end
	return nil
end

local function values(t: { number }, n: number): string
	local parts = table.create(n)
	for i = 1, n do
		parts[i] = string.format("%d", t[i])
	end
	return table.concat(parts, ", ")
end

return {
	["objectintmap.json: every op of every script, result, size, threshold and tables, as Arc's ObjectIntMap"] = function()
		local ran = 0
		for number, script in vectors.scripts do
			local m = ObjectIntMap.new(script.capacity, hashkeys.fromBits(script.loadFactor))
			for n, step in script.steps do
				local args = {}
				for k, x in step.args do
					args[k] = if type(x) == "string" then decode(x) else x
				end
				local label = `script {number} step {n} {step.op}({table.concat(step.args, ", ")})`
				local ok, result = pcall(run, m, step.op, args)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
				else
					assert.truthy(ok, `{label}: {result}`)
					if not VOID[step.op] then
						assert.equal(result, step.result, label)
					end
				end
				assert.equal(m.size, step.size, `{label}: size`)
				assert.equal(m.threshold, step.threshold, `{label}: threshold`)
				assert.equal(
					hashkeys.table(m.keyTable, m.mask + 1),
					table.concat(step.keys, ", "),
					`{label}: key table`
				)
				local expected = {}
				for k, x in step.values do
					expected[k] = string.format("%d", x)
				end
				assert.equal(values(m.valueTable, m.mask + 1), table.concat(expected, ", "), `{label}: value table`)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["defaults, null keys and increment's overloads"] = function()
		local m = ObjectIntMap.new()
		assert.equal(m:get("a"), 0)
		assert.equal(m:get(nil), 0, "get(null) is the default, 0")
		assert.equal(m:get(nil, 4), 4)
		assert.errors(function()
			m:put(nil, 1)
		end, "key cannot be null.")
		assert.equal(m:increment("a"), 0)
		assert.equal(m:increment("a", 5), 1)
		assert.equal(m:increment("b", 10, 2), 10)
		assert.equal(m:get("a"), 6)
		assert.equal(m:get("b"), 12)
		assert.equal(m:put("a", 7, -1), 6)
		assert.equal(m:put("c", 7, -1), -1)
		assert.equal(m:putMissing("c", 8, -1), 7)
		assert.equal(m:remove("z"), 0)
		assert.equal(m:remove("z", 3), 3)
		assert.equal(m:remove("c"), 7)
		m:put("max", 2147483647)
		m:increment("max")
		assert.equal(m:get("max"), -2147483648, "wraps as Java's int")
	end,

	["copy, set, putAll, equals, hashCode and toString"] = function()
		local m = ObjectIntMap.new()
		m:putAll({ "Aa", 1, "BB", 2 })
		local copy = m:copy()
		assert.truthy(copy:equals(m) and Obj.equals(m, copy) and copy.mask == m.mask)
		assert.equal(m:hashCode(), 2 + 2112 + 1 + 2112 + 2)
		assert.equal(Obj.hashCode(m), m:hashCode())
		local other = ObjectIntMap.new()
		other:put("Aa", 1)
		other:put("c", 0)
		other:put("BB", 2)
		assert.truthy(not m:equals(other))
		other:remove("c")
		assert.truthy(m:equals(other))
		local zero = ObjectIntMap.new()
		zero:put("Aa", 1)
		zero:put("q", 0)
		local withZero = ObjectIntMap.new()
		withZero:put("Aa", 1)
		withZero:put("r", 0)
		assert.truthy(not zero:equals(withZero), "a 0 value needs the same key")
		copy:set(zero)
		assert.truthy(copy:equals(zero))
		assert.equal(tostring(ObjectIntMap.new()), "{}")
		assert.equal(ObjectIntMap.new():toString("; "), "")
		local one = ObjectIntMap.new()
		one:put("k", -3)
		assert.equal(one:toString(), "{k=-3}")
		assert.equal(one:toString("; "), "k=-3")
	end,

	["iterators: pairs of each kind, one Entry, for loops"] = function()
		local m = ObjectIntMap.new()
		m:put(1, 10)
		m:put(2, 20)
		local first = m:entries()
		local second = m:entries()
		assert.errors(function()
			first:next()
		end, "#iterator() cannot be used nested.")
		assert.equal(second:next(), second:next(), "one Entry, changed as it goes")
		local sum = 0
		for _, entry in m do
			sum += entry.key * entry.value
		end
		assert.equal(sum, 50)
		local total = 0
		for _, value in m:values() do
			total += value
		end
		assert.equal(total, 30)
		local copies = m:entries():toArray()
		assert.truthy(copies:get(0) ~= copies:get(1), "toArray copies each Entry")
		assert.errors(function()
			m:keys():remove()
		end, "next must be called before remove.")
	end,
}
