--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's IntMap (src/core/arc/struct/IntMap.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's IntMap ran (data/upstream/vectors/intmap.json, from tools/extract/Vectors.java), as IntSet's
-- spec replays IntSet's, with null among the values. Each op's result, the size, the threshold, the key 0 and its
-- value, and both tables after it are held to Java's. Then what the scripts don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local hashkeys = require("../../../hashkeys")
local json = require("../../../../tools/json")
local IntMap = require("../../../../src/core/arc/struct/IntMap")
local IntSeq = require("../../../../src/core/arc/struct/IntSeq")
local Obj = require("../../../../src/core/java/Obj")
local ObjectMap = require("../../../../src/core/arc/struct/ObjectMap")
local Seq = require("../../../../src/core/arc/struct/Seq")

local vectors = json.decode(fs.readFile("data/upstream/vectors/intmap.json"))
local decode, encode = hashkeys.decode, hashkeys.encode

-- The ops whose result is a value.
local VALUE = { put = true, putMissing = true, get = true, getDefault = true, getProv = true, remove = true }

local str = Obj.toString

local function int(x: number): string
	return string.format("%d", x)
end

-- One op of a script, as Vectors.intMap() ran it. Returns its result, or nil for none.
local function run(m: IntMap.IntMap, op: string, a: { any }): any
	if op == "put" then
		return m:put(a[1], a[2])
	elseif op == "putMissing" then
		return m:putMissing(a[1], a[2])
	elseif op == "putAll" then
		m:putAll(IntMap.of(a[1], a[2], a[3], a[4]))
	elseif op == "get" then
		return m:get(a[1])
	elseif op == "getDefault" then
		return m:get(a[1], a[2])
	elseif op == "getProv" then
		return m:getProv(a[1], function()
			return 7
		end)
	elseif op == "remove" then
		return m:remove(a[1])
	elseif op == "containsKey" then
		return m:containsKey(a[1])
	elseif op == "containsValue" then
		return `{m:containsValue(a[1], false)}|{m:containsValue(a[1], true)}`
	elseif op == "findKey" then
		return `{int(m:findKey(a[1], false, -99))}|{int(m:findKey(a[1], true, -99))}`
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
		local copy = IntMap.new(m)
		local old = copy:put(a[1], a[2])
		return `{m:equals(copy)}|{copy:equals(m)}|{encode(old)}|{IntMap.new(m):equals(m)}|`
			.. `{m:equalsIdentity(IntMap.new(m))}|{m:equalsIdentity(copy)}|{copy:toString()}`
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
		return `{m:keys():toSeq():toString()}|{m:values():toArray():toString()}`
	elseif op == "valuesRemove" then
		local out = {}
		local it = m:values()
		while it:hasNext() do
			local value = it:next()
			table.insert(out, str(value) .. ";")
			if value == nil or value < 4 then
				it:remove()
			end
		end
		return table.concat(out)
	elseif op == "keysRemove" then
		local out = {}
		local it = m:keys()
		while it.hasNextField do
			local key = it:next()
			table.insert(out, int(key) .. ";")
			if key % 2 == 0 then
				it:remove()
			end
		end
		return table.concat(out)
	elseif op == "forEach" then
		local out = {}
		for _, e in m do
			table.insert(out, `{int(e.key)}:{str(e.value)};`)
		end
		return table.concat(out)
	else
		error(`intmap.json: no op {op}`)
	end
	return nil
end

-- The keys of a map, in the order for _, entry in map gives them.
local function keys(m: IntMap.IntMap): { number }
	local out = {}
	for _, e in m do
		table.insert(out, e.key)
	end
	return out
end

return {
	["intmap.json: every op of every script, result, size, threshold, key 0 and tables, as Arc's IntMap"] = function()
		local ran = 0
		for number, script in vectors.scripts do
			local m = IntMap.new(script.capacity, hashkeys.fromBits(script.loadFactor))
			for n, step in script.steps do
				local args = {}
				for k, x in step.args do
					args[k] = if type(x) == "number" then x else decode(x)
				end
				local labels = {}
				for k, x in step.args do
					labels[k] = tostring(x)
				end
				local label = `script {number} step {n} {step.op}({table.concat(labels, ", ")})`
				local ok, result = pcall(run, m, step.op, args)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
				else
					assert.truthy(ok, `{label}: {result}`)
					if VALUE[step.op] then
						assert.equal(encode(result), step.result, label)
					else
						assert.equal(result, step.result, label)
					end
				end
				assert.equal(m.size, step.size, `{label}: size`)
				assert.equal(m.threshold, step.threshold, `{label}: threshold`)
				assert.equal(m.hasZeroValue, step.hasZeroValue, `{label}: hasZeroValue`)
				assert.equal(encode(m.zeroValue), step.zeroValue, `{label}: zeroValue`)
				assert.equal(m.keyTable, step.keys, `{label}: key table`)
				assert.equal(
					hashkeys.table(m.valueTable, m.mask + 1),
					table.concat(step.values, ", "),
					`{label}: value table`
				)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["constructors, of with chars, and instanceOf"] = function()
		local m = IntMap.new()
		assert.truthy(m.mask + 1 == 64 and m.threshold == 51)
		local o = IntMap.of("a", "x", 0, "zero", 98, "b")
		assert.truthy(o.size == 3 and o:get(97) == "x" and o:get(0) == "zero" and o:get(98) == "b")
		local copy = IntMap.new(o)
		assert.truthy(copy:equals(o) and copy.mask == o.mask and copy.zeroValue == "zero")
		assert.equal(keys(copy), keys(o), "a copy keeps the slots")
		assert.truthy(IntMap.instanceOf(o) and not IntMap.instanceOf(ObjectMap.new()) and not IntMap.instanceOf(nil))
	end,

	["the key 0: put, putMissing, get, remove and iteration"] = function()
		local m = IntMap.new()
		assert.equal(m:get(0), nil)
		assert.equal(m:get(0, "d"), "d")
		assert.equal(m:put(0, nil), nil)
		assert.truthy(m.hasZeroValue and m.size == 1)
		assert.equal(m:get(0, "d"), nil, "a key mapped to null gives null, not the default")
		assert.equal(m:putMissing(0, "p"), nil, "putMissing returns the old value, null, and leaves it")
		assert.truthy(m:containsValue(nil, false) and m:findKey(nil, false, -1) == 0)
		assert.equal(m:put(0, "z"), nil)
		assert.equal(m:putMissing(0, "p"), "z")
		m:put(5, "five")
		assert.equal(keys(m), { 0, 5 })
		assert.equal(m:toString(), "[0=z, 5=five]")
		assert.equal(m:remove(0), "z")
		assert.truthy(not m.hasZeroValue and m.zeroValue == nil and m.size == 1)
		assert.equal(m:remove(0), nil)
		assert.equal(
			m:getProv(0, function()
				return "made"
			end),
			"made"
		)
		local it = m:values()
		assert.equal(it:next(), "made")
		it:remove()
		assert.truthy(not m:containsKey(0) and m.zeroValue == nil and m.size == 1)
	end,

	["equals, equalsIdentity and hashCode"] = function()
		local a, b = {}, {}
		local m = IntMap.of(1, a, 2, nil)
		local same = IntMap.of(2, nil, 1, a)
		assert.truthy(m:equals(same) and m:equalsIdentity(same) and Obj.equals(m, same))
		local other = IntMap.of(1, b, 2, nil)
		assert.truthy(not m:equalsIdentity(other))
		assert.truthy(not m:equals(IntMap.of(1, a, 3, nil)), "2 mapped to null isn't a missing 2")
		assert.truthy(not m:equals(IntMap.of(1, a, 2, nil, 0, nil)))
		assert.truthy(m:equals(m) and not m:equals(ObjectMap.new()))
		local h = IntMap.of(0, "Aa", 7, nil, -2147483648, 1)
		-- 3 + "Aa".hashCode() + 7 * 31 + (int)(MIN_VALUE * 31) + 1: the product wraps, as Java's int does.
		assert.equal(h:hashCode(), 3 + 2112 + 217 + -2147483648 + 1)
		assert.equal(Obj.hashCode(h), h:hashCode())
	end,

	["iterators: two in turn, nested use errors, Keys and Values toSeq"] = function()
		local m = IntMap.of(1, "a", 2, "b", 0, "z")
		local outer = m:entries()
		local inner = m:entries()
		assert.errors(function()
			outer:hasNext()
		end, "#iterator() cannot be used nested.")
		assert.errors(function()
			inner:remove()
		end, "next must be called before remove.")
		local e = inner:next()
		assert.truthy(e.key == 0 and e.value == "z" and tostring(e) == "0=z")
		local seen = {}
		for index, entry in inner do
			table.insert(seen, `{index}:{entry.key}`)
		end
		assert.equal(#seen, 2)
		assert.errors(function()
			inner:next()
		end, "NoSuchElementException")
		local ks = m:keys()
		assert.equal(ks:next(), 0)
		local into = IntSeq.with(9)
		assert.equal(ks:toSeq(into), into)
		assert.equal(into.size, 3)
		local values = m:values():toArray()
		assert.truthy(Seq.instanceOf(values) and values:first() == "z")
		assert.equal(tostring(IntMap.new()), "[]")
		assert.equal(m:findKey("nothing", false, -7), -7)
	end,
}
