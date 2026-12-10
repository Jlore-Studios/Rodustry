--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's OrderedMap (src/core/arc/struct/OrderedMap.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's OrderedMap ran (data/upstream/vectors/orderedmap.json, from tools/extract/Vectors.java), as
-- ObjectMap's spec replays ObjectMap's. Each op's result, the size, the threshold, both tables and the keys Seq (its
-- items and its capacity) after it are held to Java's. Then what the scripts don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local hashkeys = require("../../../hashkeys")
local json = require("../../../../tools/json")
local Obj = require("../../../../src/core/java/Obj")
local ObjectMap = require("../../../../src/core/arc/struct/ObjectMap")
local OrderedMap = require("../../../../src/core/arc/struct/OrderedMap")
local Seq = require("../../../../src/core/arc/struct/Seq")

local vectors = json.decode(fs.readFile("data/upstream/vectors/orderedmap.json"))
local decode, encode = hashkeys.decode, hashkeys.encode

-- The ops whose result is a key or a value.
local ELEMENT = {
	put = true,
	putMissing = true,
	get = true,
	getDefault = true,
	getProv = true,
	remove = true,
	removeIndex = true,
	findKey = true,
}

local str = Obj.toString

-- One op of a script, as Vectors.orderedMap() ran it. Returns its result, or nil for none.
local function run(m: any, op: string, a: { any }): any
	if op == "put" then
		return m:put(a[1], a[2])
	elseif op == "putMissing" then
		return m:putMissing(a[1], a[2])
	elseif op == "putAllArray" then
		m:putAll({ a[1], a[2], a[3], a[4] })
	elseif op == "putAllMap" then
		m:putAll(ObjectMap.of(a[1], a[2], a[3], a[4]))
	elseif op == "putAllOrderedMap" then
		m:putAllOrderedMap(OrderedMap.of(a[1], a[2], a[3], a[4]))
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
	elseif op == "removeIndex" then
		return m:removeIndex(a[1])
	elseif op == "alter" then
		return m:alter(a[1], a[2])
	elseif op == "alterIndex" then
		return m:alterIndex(a[1], a[2])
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
		local copy = OrderedMap.new(m)
		local old = copy:put(a[1], a[2])
		return `{m:equals(copy)}|{copy:equals(m)}|{encode(old)}|{m:copy():equals(m)}|`
			.. `{copy:orderedKeys():toString()}|{m:copy():toString()}`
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
	elseif op == "partialToSeq" then
		local keys = m:keys()
		if keys:hasNext() then
			keys:next()
		end
		local values = m:values()
		if values:hasNext() then
			values:next()
		end
		return `{keys:toSeq():toString()}|{values:toSeq():toString()}`
	elseif op == "merge" then
		m:merge(OrderedMap.of(a[1], a[2], a[3], a[4]))
	elseif op == "set" then
		m:set(OrderedMap.of(a[1], a[2], a[3], a[4]))
	else
		error(`orderedmap.json: no op {op}`)
	end
	return nil
end

-- The keys of a map, in the order for _, entry in map gives them.
local function keys(m: any): { any }
	local out = {}
	for _, entry in m do
		table.insert(out, entry.key)
	end
	return out
end

return {
	["orderedmap.json: every op of every script, result, size, threshold, tables and order, as Arc's"] = function()
		local ran = 0
		for number, script in vectors.scripts do
			local m = OrderedMap.new(script.capacity, hashkeys.fromBits(script.loadFactor))
			for n, step in script.steps do
				local args = {}
				local labels = {}
				for k, x in step.args do
					args[k] = if type(x) == "number" then x else decode(x)
					labels[k] = tostring(x)
				end
				local label = `script {number} step {n} {step.op}({table.concat(labels, ", ")})`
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
				local order = m:orderedKeys()
				assert.equal(hashkeys.table(order.items, order.size), table.concat(step.order, ", "), `{label}: order`)
				assert.equal(order.capacity, step.capacity, `{label}: order's capacity`)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["constructors, of, instanceOf and copy"] = function()
		local m = OrderedMap.new()
		assert.truthy(m.mask + 1 == 64 and m.threshold == 51 and m:orderedKeys().capacity == 16)
		local sized = OrderedMap.new(4, 0.5)
		assert.truthy(sized.mask + 1 == 8 and sized.loadFactor == 0.5 and sized:orderedKeys().capacity == 4)
		assert.equal(OrderedMap.new(10):orderedKeys().capacity, 10)
		local o = OrderedMap.of("c", 1, "a", 2, "b", 3, "a", 4)
		assert.equal(keys(o), { "c", "a", "b" })
		assert.equal(o:get("a"), 4)
		local copy = OrderedMap.new(o)
		assert.equal(keys(copy), { "c", "a", "b" })
		assert.truthy(copy.mask == o.mask and copy:orderedKeys() ~= o:orderedKeys(), "its own keys")
		assert.truthy(OrderedMap.instanceOf(o) and ObjectMap.instanceOf(o))
		assert.truthy(not OrderedMap.instanceOf(ObjectMap.new()) and not OrderedMap.instanceOf(Seq.new()))
		assert.truthy(not OrderedMap.instanceOf(o:copy()), "Java's copy() is ObjectMap's: an ObjectMap")
		-- The method keys() is still a method: the field is keysField.
		assert.truthy(getmetatable(o:keys()) == OrderedMap.OrderedMapKeys)
	end,

	["putAll by the argument's static type: ObjectMap's iterates the table, putAllOrderedMap the order"] = function()
		local source = OrderedMap.of("b", 1, "a", 2, "c", 3)
		local byTable = OrderedMap.new()
		byTable:putAll(source)
		local byOrder = OrderedMap.new()
		byOrder:putAllOrderedMap(source)
		assert.equal(keys(byOrder), { "b", "a", "c" })
		local slots = {}
		for i = 1, source.mask + 1 do
			if source.keyTable[i] ~= nil then
				table.insert(slots, source.keyTable[i])
			end
		end
		assert.equal(keys(byTable), slots)
		local merged = OrderedMap.new()
		merged:merge(source)
		assert.equal(keys(merged), slots, "merge passes on an ObjectMap")
	end,

	["remove, removeIndex, alter and alterIndex"] = function()
		local m = OrderedMap.of("a", 1, "b", 2, "c", 3)
		assert.equal(m:remove("b"), 2)
		assert.equal(keys(m), { "a", "c" })
		assert.equal(m:remove("z"), nil)
		assert.equal(m:removeIndex(1), 3)
		assert.equal(keys(m), { "a" })
		assert.errors(function()
			m:removeIndex(1)
		end, "index can't be >= size: 1 >= 1")
		m:putAll({ "b", 2, "c", 3 })
		assert.truthy(m:alter("b", "x"))
		assert.equal(keys(m), { "a", "x", "c" })
		assert.equal(m:get("x"), 2)
		assert.truthy(not m:alter("a", "c") and not m:alter("q", "r"))
		assert.truthy(m:alterIndex(2, "z"))
		assert.equal(keys(m), { "a", "x", "z" })
		assert.equal(m:get("z"), 3)
		assert.truthy(not m:alterIndex(3, "w") and not m:alterIndex(-1, "w") and not m:alterIndex(0, "x"))
		m:clear(0)
		assert.truthy(m.size == 0 and m:orderedKeys().size == 0 and m.mask + 1 == 2)
	end,

	["iterators: in order, two in turn, nested use errors, remove"] = function()
		local m = OrderedMap.of("c", 3, "a", 1, "b", 2)
		local outer = m:entries()
		local inner = m:entries()
		assert.truthy(outer ~= inner and getmetatable(inner) == OrderedMap.OrderedMapEntries)
		assert.errors(function()
			outer:next()
		end, "#iterator() cannot be used nested.")
		assert.errors(function()
			inner:remove()
		end, "next must be called before remove.")
		local e = inner:next()
		assert.truthy(e.key == "c" and e.value == 3)
		inner:remove()
		assert.equal(keys(m), { "a", "b" })
		local seen = {}
		for index, value in m:values() do
			table.insert(seen, `{index}:{value}`)
		end
		assert.equal(seen, { "0:1", "1:2" })
		local ks = m:keys()
		assert.equal(ks:next(), "a")
		ks:remove()
		assert.equal(keys(m), { "b" })
		assert.equal(ks:next(), "b")
		assert.errors(function()
			ks:next()
		end, "NoSuchElementException")
		local into = Seq.with("x")
		local vs = m:values()
		assert.equal(vs:toSeq(into), into)
		assert.equal(into:toString(), "[x, 2]")
		assert.truthy(not vs:hasNext())
	end,

	["toString, hashCode and equals"] = function()
		local m = OrderedMap.of("b", 1, "a", 2)
		assert.equal(tostring(m), "{b=1, a=2}")
		assert.equal(m:toString("; "), "b=1; a=2")
		assert.equal(m:toString("/", true), "{b=1/a=2}")
		assert.equal(tostring(OrderedMap.new()), "{}")
		assert.equal(OrderedMap.new():toString("; "), "")
		-- A map that is its own key overflows the stack in toString, as Java's does: get(key) hashes the map.
		local self = OrderedMap.new()
		self:put("k", self)
		assert.equal(self:toString(), "{k=(this)}")
		local plain = ObjectMap.of("a", 2, "b", 1)
		assert.truthy(m:equals(plain) and plain:equals(m) and m:hashCode() == plain:hashCode())
		assert.truthy(Obj.equals(m, plain))
	end,
}
