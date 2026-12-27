--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's ObjectMap (src/core/arc/struct/ObjectMap.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's ObjectMap ran (data/upstream/vectors/objectmap.json, from tools/extract/Vectors.java), on maps
-- of different capacities and load factors, with keys whose hashes collide and values that may be null. Each op's
-- result, the size, the threshold and both whole tables after it are held to Java's, so the slots entries sit in, and
-- the order a map iterates in, are Java's. Then what the scripts don't reach, against Java's documented behavior.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local hashkeys = require("../../../hashkeys")
local json = require("../../../../tools/json")
local ObjectMap = require("../../../../src/core/arc/struct/ObjectMap")
local Obj = require("../../../../src/core/java/Obj")

local vectors = json.decode(fs.readFile("data/upstream/vectors/objectmap.json"))
local decode, encode = hashkeys.decode, hashkeys.encode

-- The ops whose result is a key or a value.
local ELEMENT =
	{ put = true, putMissing = true, get = true, getDefault = true, getProv = true, remove = true, findKey = true }
-- The ops whose arguments are plain ints.
local INT_ARGS = { clearMax = true, shrink = true, ensureCapacity = true }

local str = Obj.toString

-- One op of a script, as Vectors.objectMap() ran it. Returns its result, or nil for none.
local function run(m: ObjectMap.ObjectMap, op: string, a: { any }): any
	if op == "put" then
		return m:put(a[1], a[2])
	elseif op == "putMissing" then
		return m:putMissing(a[1], a[2])
	elseif op == "putAllArray" then
		m:putAll({ a[1], a[2], a[3], a[4] })
	elseif op == "putAllMap" then
		m:putAll(ObjectMap.of(a[1], a[2], a[3], a[4]))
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
		return m:findKey(a[1], false)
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
		return `{m:toString()}|{m:toString("; ")}|{m:toString("/", true)}`
	elseif op == "equalsCopy" then
		local copy = m:copy()
		local old = copy:put(a[1], a[2])
		return `{m:equals(copy)}|{copy:equals(m)}|{encode(old)}|{ObjectMap.new(m):equals(m)}`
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
		return `{m:keys():toSeq():toString()}|{m:values():toSeq():toString()}`
	elseif op == "each" then
		local out = {}
		m:each(function(key, value)
			table.insert(out, `{str(key)}:{str(value)};`)
		end)
		return table.concat(out)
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
		while it:hasNext() do
			local key = it:next()
			table.insert(out, str(key) .. ";")
			if type(key) == "string" then
				it:remove()
			end
		end
		return table.concat(out)
	else
		error(`objectmap.json: no op {op}`)
	end
	return nil
end

return {
	["objectmap.json: every op of every script, result, size, threshold and tables, as Arc's ObjectMap"] = function()
		local ran = 0
		for number, script in vectors.scripts do
			local m = ObjectMap.new(script.capacity, hashkeys.fromBits(script.loadFactor))
			for n, step in script.steps do
				local args = {}
				for k, x in step.args do
					args[k] = if INT_ARGS[step.op] then x else decode(x)
				end
				local label = `script {number} step {n} {step.op}({table.concat(step.args, ", ")})`
				local ok, result = pcall(run, m, step.op, args)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
				else
					assert.truthy(ok, `{label}: {result}`)
					if ELEMENT[step.op] or result == nil then
						assert.equal(encode(result), step.result, label)
					else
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

	["get with and without a default, getThrow and null keys"] = function()
		local m = ObjectMap.of("a", 1, "b", nil)
		assert.equal(m.size, 2)
		assert.equal(m:get("a"), 1)
		assert.equal(m:get("z"), nil)
		assert.equal(m:get("z", 5), 5)
		assert.equal(m:get("b", 5), nil, "a key mapped to null gives null, not the default")
		assert.equal(m:get(nil, 5), 5, "get(K, V) takes a null key")
		assert.equal(m:get(nil, nil), nil)
		assert.errors(function()
			m:get(nil)
		end, "key cannot be null.")
		assert.errors(function()
			m:put(nil, 1)
		end, "key cannot be null.")
		assert.equal(
			m:getThrow("a", function()
				return "missing"
			end),
			1
		)
		assert.errors(function()
			m:getThrow("z", function()
				return "missing z"
			end)
		end, "missing z")
		assert.equal(
			m:getProv("b", function()
				return 9
			end),
			9,
			"getProv fills a null value too"
		)
		assert.equal(m:get("b"), 9)
	end,

	["putAll, merge, set, copy and the copy constructor"] = function()
		local m = ObjectMap.new()
		m:putAll({ "x", 1, "y", 2 })
		local other = ObjectMap.of("y", 3, "z", 4)
		assert.equal(m:merge(other), m)
		assert.equal(m:toString(), ObjectMap.of("x", 1, "y", 3, "z", 4):toString())
		local copy = m:copy()
		assert.truthy(copy:equals(m) and copy.mask == m.mask and copy ~= m)
		assert.equal(copy:toString(), m:toString(), "a copy keeps the slots")
		copy:set(ObjectMap.of("q", 0))
		assert.equal(copy:toString(), "{q=0}")
		assert.truthy(not copy:equals(m))
		local small = ObjectMap.new(0)
		assert.equal(small.mask + 1, 2)
		assert.errors(function()
			ObjectMap.new(4, 0)
		end, "loadFactor must be > 0 and < 1: 0.0")
	end,

	["equals, hashCode, toString and Obj"] = function()
		local a = ObjectMap.of("Aa", 1, "BB", nil)
		local b = ObjectMap.of("BB", nil, "Aa", 1)
		assert.truthy(a:equals(b) and b:equals(a) and Obj.equals(a, b))
		assert.equal(a:hashCode(), 2 + 2112 + 1 + 2112)
		assert.equal(Obj.hashCode(a), a:hashCode())
		assert.truthy(not a:equals(ObjectMap.of("Aa", 1, "c", nil)), "a null value needs the same key mapped to null")
		assert.truthy(not a:equals(ObjectMap.of("Aa", 1)))
		assert.equal(tostring(ObjectMap.new()), "{}")
		assert.equal(ObjectMap.new():toString("; "), "")
		local loop = ObjectMap.new()
		loop:put(loop, loop)
		assert.equal(loop:toString(), "{(this)=(this)}")
		assert.truthy(a:containsValue(nil, false) and a:findKey(nil, true) == "BB")
		local t = {}
		local identity = ObjectMap.of("k", t)
		assert.truthy(identity:containsValue(t, true))
		assert.truthy(not identity:containsValue({}, true))
		local nested = ObjectMap.of("inner", ObjectMap.of(1, 2))
		assert.equal(nested:findKey(ObjectMap.of(1, 2), false), "inner", "by equals")
		assert.equal(nested:findKey(ObjectMap.of(1, 2), true), nil, "by identity")
		assert.truthy(not nested:containsValue(ObjectMap.of(1, 2), true))
	end,

	["iterators: two of each kind in turn, one Entry, and for loops"] = function()
		local m = ObjectMap.of(1, "a", 2, "b", 3, nil)
		local first = m:entries()
		local second = m:entries()
		assert.errors(function()
			first:hasNext()
		end, "#iterator() cannot be used nested.")
		local e1 = second:next()
		local e2 = second:next()
		assert.equal(e1, e2, "one Entry, changed as it goes")
		local values = m:values()
		local keys = m:keys()
		assert.truthy(values:hasNext() and keys:hasNext(), "each kind has its own pair")
		assert.errors(function()
			keys:remove()
		end, "next must be called before remove.")
		local seen = {}
		for _, entry in m do
			seen[entry.key] = entry.value or "null"
		end
		assert.equal(seen, { "a", "b", "null" })
		local count = 0
		for _, value in m:values() do
			count += 1
			assert.truthy(value == nil or type(value) == "string")
		end
		assert.equal(count, 3, "a null value doesn't end the loop")
		local keySum = 0
		for _, key in m:keys() do
			keySum += key
		end
		assert.equal(keySum, 6)
		assert.errors(function()
			local it = m:keys()
			while true do
				it:next()
			end
		end, "NoSuchElementException")
	end,

	["a key that is taken out isn't held on to, and one that moved is found where it is"] = function()
		local map = ObjectMap.new()
		local keys = {}
		for i = 1, 200 do
			keys[i] = { place = i }
			map:put(keys[i], i)
		end
		-- each is found once, and so remembered
		for i, key in keys do
			assert.equal(map:get(key), i)
		end
		for i = 1, 200, 2 do
			map:remove(keys[i])
			assert.equal(map.found[keys[i]], nil, `key {i} is held`)
			assert.equal(map:get(keys[i]), nil)
		end
		for i = 2, 200, 2 do
			assert.equal(map:get(keys[i]), i)
		end
		map:clear()
		assert.equal(next(map.found), nil)
		assert.equal(map:get(keys[2]), nil)
	end,
}
