--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's ObjectFloatMap (src/core/arc/struct/ObjectFloatMap.luau). Arc has no test of its own for it, so: 24 scripts of
-- random operations that Arc's ObjectFloatMap ran (data/upstream/vectors/objectfloatmap.json, from
-- tools/extract/Vectors.java), on maps of different capacities and load factors, with keys whose hashes collide and
-- values that round when incremented. Each op's result, the size, the threshold and both whole tables after it (a
-- removed key's stale value too) are held to Java's bit for bit. Then what the scripts don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local hashkeys = require("../../../hashkeys")
local json = require("../../../../tools/json")
local Num = require("../../../../src/core/java/Num")
local ObjectFloatMap = require("../../../../src/core/arc/struct/ObjectFloatMap")
local Obj = require("../../../../src/core/java/Obj")

local vectors = json.decode(fs.readFile("data/upstream/vectors/objectfloatmap.json"))
local decode, encode, fromBits = hashkeys.decode, hashkeys.encode, hashkeys.fromBits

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
-- The ops whose result is a float; their arguments other than keys are floats too, as are every op's but these.
local FLOAT_RESULT = { put3 = true, putMissing3 = true, getDefault = true, increment = true, remove = true }
local INT_ARGS = { clearMax = true, shrink = true, ensureCapacity = true }

local scratch = buffer.create(4)

-- A float's bits, as a signed int.
local function bits(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readi32(scratch, 0)
end

-- One op of a script, as Vectors.objectFloatMap() ran it. Returns its result, or nil for none.
local function run(m: ObjectFloatMap.ObjectFloatMap, op: string, a: { any }): any
	if op == "put" then
		m:put(a[1], a[2])
	elseif op == "put3" then
		return m:put(a[1], a[2], a[3])
	elseif op == "putMissing" then
		m:putMissing(a[1], a[2])
	elseif op == "putMissing3" then
		return m:putMissing(a[1], a[2], a[3])
	elseif op == "putAllArray" then
		assert.equal(m:putAll({ a[1], a[2], a[3], a[4] }), m, "putAll(Object...) returns the map")
	elseif op == "putAllMap" then
		local other = ObjectFloatMap.new()
		other:put(a[1], a[2])
		other:put(a[3], a[4])
		m:putAll(other)
	elseif op == "getDefault" then
		return m:get(a[1], a[2])
	elseif op == "increment" then
		return m:increment(a[1], a[2], a[3])
	elseif op == "remove" then
		return m:remove(a[1], a[2])
	elseif op == "containsKey" then
		return m:containsKey(a[1])
	elseif op == "containsValue" then
		return `{m:containsValue(a[1])}|{m:containsValue(a[1], 1)}`
	elseif op == "findKey" then
		return `{encode(m:findKey(a[1]))}|{encode(m:findKey(a[1], 0.5))}`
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
		return `{m:equals(copy)}|{copy:equals(m)}|{ObjectFloatMap.new(m):equals(m)}`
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
		local each = {}
		m:each(function(e)
			table.insert(each, tostring(e) .. ";")
		end)
		return `{m:keys():toSeq():toString()}|{m:values():toSeq():toString()}|{table.concat(each)}`
	elseif op == "valuesRemove" then
		local out = {}
		local it = m:values()
		while it:hasNext() do
			local value = it:next()
			table.insert(out, Num.floatToString(value) .. ";")
			if value < 1 then
				it:remove()
			end
		end
		return table.concat(out)
	else
		error(`objectfloatmap.json: no op {op}`)
	end
	return nil
end

return {
	["objectfloatmap.json: every op of every script, result, size, threshold and tables, as Arc's ObjectFloatMap"] = function()
		local ran = 0
		for number, script in vectors.scripts do
			local m = ObjectFloatMap.new(script.capacity, fromBits(script.loadFactor))
			for n, step in script.steps do
				local args = {}
				for k, x in step.args do
					args[k] = if type(x) == "string" then decode(x) elseif INT_ARGS[step.op] then x else fromBits(x)
				end
				local label = `script {number} step {n} {step.op}({table.concat(step.args, ", ")})`
				local ok, result = pcall(run, m, step.op, args)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
				else
					assert.truthy(ok, `{label}: {result}`)
					if FLOAT_RESULT[step.op] then
						assert.equal(bits(result), step.result, label)
					elseif not VOID[step.op] then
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
				local got = table.create(m.mask + 1)
				for i = 1, m.mask + 1 do
					got[i] = bits(m.valueTable[i])
				end
				assert.equal(got, step.values, `{label}: value table`)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["values are floats, rounded as they are stored and as they are incremented"] = function()
		local m = ObjectFloatMap.new()
		m:put("a", 0.1)
		assert.equal(m:get("a", 0), Num.f32(0.1))
		assert.truthy(m:containsValue(0.1) and m:findKey(0.1) == "a", "a double argument is rounded as Java's float")
		m:put("big", 16777216)
		m:increment("big", 0, 1)
		assert.equal(m:get("big", 0), 16777216, "2^24 + 1 rounds back to 2^24")
		assert.equal(m:increment("new", 0.1, 0.2), Num.f32(0.1))
		assert.equal(m:get("new", 0), Num.f32(Num.f32(0.1) + Num.f32(0.2)))
		assert.equal(m:get(nil, 0.3), Num.f32(0.3), "get(null) is the default")
		assert.equal(m:remove("z", 0.7), Num.f32(0.7))
		assert.equal(m:put("c", 1, 0.9), Num.f32(0.9))
		assert.equal(m:putMissing("c", 2, 0.9), 1)
		assert.truthy(m:containsValue(1.4, 0.5) and not m:containsValue(1.6, 0.5))
	end,

	["equals, hashCode by raw bits, toString and Obj"] = function()
		local m = ObjectFloatMap.new()
		m:put("Aa", 1)
		m:put("BB", -0.0)
		local other = ObjectFloatMap.new()
		other:put("BB", 0)
		other:put("Aa", 1)
		assert.truthy(m:equals(other) and Obj.equals(other, m), "-0 == 0")
		assert.equal(m:hashCode(), Num.int32(2 + 2112 + 0x3f800000 + 2112 + -2147483648), "-0's raw bits")
		assert.truthy(m:hashCode() ~= other:hashCode())
		local nan = ObjectFloatMap.new()
		nan:put("x", 0 / 0)
		assert.truthy(not nan:equals(ObjectFloatMap.new(nan)), "NaN != NaN")
		assert.equal(tostring(ObjectFloatMap.new()), "{}")
		local one = ObjectFloatMap.new()
		one:put("k", 2.5)
		assert.equal(one:toString(), "{k=2.5}")
		assert.equal(one:toString(" "), "k=2.5")
	end,
}
