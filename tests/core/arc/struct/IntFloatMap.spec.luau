--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's IntFloatMap (src/core/arc/struct/IntFloatMap.luau). Arc has no test of its own for it, so: 24 scripts of
-- random operations that Arc's IntFloatMap ran (data/upstream/vectors/intfloatmap.json, from
-- tools/extract/Vectors.java), with 0 and the int extremes among the keys, and -0, infinity and values that round when
-- incremented among the values. Each op's result, the size, the threshold, the key 0 and its value, and both whole
-- tables after it are held to Java's bit for bit. Then what the scripts don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local hashkeys = require("../../../hashkeys")
local json = require("../../../../tools/json")
local FloatSeq = require("../../../../src/core/arc/struct/FloatSeq")
local IntFloatMap = require("../../../../src/core/arc/struct/IntFloatMap")
local Num = require("../../../../src/core/java/Num")
local Obj = require("../../../../src/core/java/Obj")

local vectors = json.decode(fs.readFile("data/upstream/vectors/intfloatmap.json"))
local fromBits = hashkeys.fromBits

-- Each op's arguments: k an int key, f a float (its bits), n an int.
local ARGS = {
	put = "kf",
	put3 = "kff",
	putMissing = "kf",
	putMissing3 = "kff",
	putAll = "kfkf",
	get = "k",
	getDefault = "kf",
	increment1 = "k",
	increment2 = "kf",
	increment3 = "kff",
	remove = "kf",
	containsKey = "k",
	containsValue = "f",
	containsValueEpsilon = "f",
	findKey = "f",
	findKeyEpsilon = "f",
	clearMax = "n",
	shrink = "n",
	ensureCapacity = "n",
	equalsCopy = "kf",
}
-- The ops whose result is a float.
local FLOAT_RESULT = {
	put3 = true,
	putMissing3 = true,
	get = true,
	getDefault = true,
	increment1 = true,
	increment2 = true,
	increment3 = true,
	remove = true,
}

local scratch = buffer.create(4)

-- A float's bits, as a signed int.
local function bits(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readi32(scratch, 0)
end

local function bitsOf(t: { number }): { number }
	local out = table.create(#t)
	for i, x in t do
		out[i] = bits(x)
	end
	return out
end

local function int(x: number): string
	return string.format("%d", x)
end

-- One op of a script, as Vectors.intFloatMap() ran it. Returns its result, or nil for none.
local function run(m: IntFloatMap.IntFloatMap, op: string, a: { number }): any
	if op == "put" then
		m:put(a[1], a[2])
	elseif op == "put3" then
		return m:put(a[1], a[2], a[3])
	elseif op == "putMissing" then
		m:putMissing(a[1], a[2])
	elseif op == "putMissing3" then
		return m:putMissing(a[1], a[2], a[3])
	elseif op == "putAll" then
		local other = IntFloatMap.new()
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
		return m:remove(a[1], a[2])
	elseif op == "containsKey" then
		return m:containsKey(a[1])
	elseif op == "containsValue" then
		return m:containsValue(a[1])
	elseif op == "containsValueEpsilon" then
		return m:containsValue(a[1], 0.5)
	elseif op == "findKey" then
		return m:findKey(a[1], -99)
	elseif op == "findKeyEpsilon" then
		return m:findKey(a[1], 0.5, -99)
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
		local copy = IntFloatMap.new(m)
		copy:put(a[1], a[2])
		return `{m:equals(copy)}|{copy:equals(m)}|{IntFloatMap.new(m):equals(m)}|{copy:toString()}`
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
			table.insert(out, Num.floatToString(value) .. ";")
			if value < 1.5 then
				it:remove()
			end
		end
		return table.concat(out)
	elseif op == "forEach" then
		local out = {}
		for _, e in m do
			table.insert(out, `{int(e.key)}:{Num.floatToString(e.value)};`)
		end
		return table.concat(out)
	else
		error(`intfloatmap.json: no op {op}`)
	end
	return nil
end

return {
	["intfloatmap.json: every op of every script, result, size, threshold, key 0 and tables, as Arc's"] = function()
		local ran = 0
		for number, script in vectors.scripts do
			local m = IntFloatMap.new(script.capacity, fromBits(script.loadFactor))
			for n, step in script.steps do
				local kinds = ARGS[step.op] or ""
				local args = {}
				for k, x in step.args do
					args[k] = if string.sub(kinds, k, k) == "f" then fromBits(x) else x
				end
				local label = `script {number} step {n} {step.op}({table.concat(step.args, ", ")})`
				local ok, result = pcall(run, m, step.op, args)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
				else
					assert.truthy(ok, `{label}: {result}`)
					if FLOAT_RESULT[step.op] then
						assert.equal(bits(result), step.result, label)
					else
						assert.equal(result, step.result, label)
					end
				end
				assert.equal(m.size, step.size, `{label}: size`)
				assert.equal(m.threshold, step.threshold, `{label}: threshold`)
				assert.equal(m.hasZeroValue, step.hasZeroValue, `{label}: hasZeroValue`)
				assert.equal(bits(m.zeroValue), step.zeroValue, `{label}: zeroValue`)
				assert.equal(m.keyTable, step.keys, `{label}: key table`)
				assert.equal(bitsOf(m.valueTable), step.values, `{label}: value table`)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["every float is rounded as Java's float[] stores it"] = function()
		local m = IntFloatMap.new()
		m:put(1, 0.1)
		assert.equal(m:get(1), Num.f32(0.1))
		assert.equal(m:put(2, 1, 0.1), Num.f32(0.1), "the default too")
		assert.equal(m:increment(3, 16777216, 1), 16777216)
		assert.equal(m:get(3), 16777216, "2^24 + 1 rounds back")
		assert.equal(m:remove(9, 0.1), Num.f32(0.1))
		assert.equal(m:get(9, 0.1), Num.f32(0.1))
		assert.equal(m:putMissing(11, 5), nil, "a new key without a default: nothing, as Java's void form")
		assert.equal(m:putMissing(11, 6), 5, "a key already there: its value")
		assert.truthy(m:containsValue(0.1) and m:findKey(0.1, -1) == 1)
		assert.truthy(m:containsValue(0.3, 0.25) and m:findKey(0.3, 0.25, -1) == 1)
		assert.truthy(not m:containsValue(0.5, 0.25) and m:findKey(0.5, 0.25, -1) == -1)
		-- Java's float parameters: 1.00000001 is 1, so 2^24 + 1 rounds to even, back to 2^24.
		m:put(20, 16777216)
		assert.equal(m:increment(20, 1.00000001), 16777216)
		assert.equal(m:get(20), 16777216)
		-- And an epsilon of 0.1 is (float)0.1, just wide enough for (float)0.2 - (float)0.1.
		local near = IntFloatMap.new()
		near:put(4, 0.1)
		assert.truthy(near:containsValue(0.2, 0.1) and near:findKey(0.2, 0.1, -1) == 4)
	end,

	["the key 0, hashCode by bits, equals and toString"] = function()
		local m = IntFloatMap.new()
		m:put(0, -0)
		assert.truthy(m.hasZeroValue and m.size == 1)
		assert.equal(m:hashCode(), 1 + -2147483648, "-0's raw bits")
		assert.equal(Obj.hashCode(m), m:hashCode())
		local positive = IntFloatMap.new()
		positive:put(0, 0)
		assert.truthy(m:equals(positive), "-0 == 0, as Java's float compare is")
		m:put(7, 2.5)
		assert.truthy(not m:equals(positive))
		local copy = IntFloatMap.new(m)
		assert.truthy(copy:equals(m) and Obj.equals(copy, m))
		assert.equal(m:toString(), "[0=-0.0, 7=2.5]")
		assert.equal(tostring(IntFloatMap.new()), "[]")
		local e = m:entries():next()
		assert.equal(tostring(e), "0=-0.0")
	end,

	["iterators: Values and Keys make a FloatSeq and an IntSeq"] = function()
		local m = IntFloatMap.new()
		m:put(4, 1.5)
		m:put(0, 3)
		local values = m:values():toArray()
		assert.truthy(FloatSeq.instanceOf(values))
		assert.equal(values:toString(), "[3.0, 1.5]")
		assert.equal(m:keys():toArray():toString(), "[0, 4]")
		local outer = m:values()
		local inner = m:values()
		assert.errors(function()
			outer:next()
		end, "#iterator() cannot be used nested.")
		assert.equal(inner:next(), 3)
		inner:remove()
		assert.truthy(not m.hasZeroValue and m.zeroValue == 3, "the key 0's value stays")
	end,
}
