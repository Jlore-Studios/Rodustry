--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's LongMap (src/core/arc/struct/LongMap.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's LongMap ran (data/upstream/vectors/longmap.json, from tools/extract/Vectors.java), as IntMap's
-- spec replays IntMap's, with null among the values and every key as 16 hex digits. Each op's result, the size, the
-- threshold, the key 0 and its value, and both tables after it are held to Java's. Then what the scripts don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local hashkeys = require("../../../hashkeys")
local json = require("../../../../tools/json")
local Long = require("../../../../src/core/java/Long")
local LongMap = require("../../../../src/core/arc/struct/LongMap")
local LongSeq = require("../../../../src/core/arc/struct/LongSeq")
local Obj = require("../../../../src/core/java/Obj")
local ObjectMap = require("../../../../src/core/arc/struct/ObjectMap")
local Seq = require("../../../../src/core/arc/struct/Seq")

local vectors = json.decode(fs.readFile("data/upstream/vectors/longmap.json"))
local decode, encode = hashkeys.decode, hashkeys.encode
local fromHex, toHex, toDecimal = Long.fromHex, Long.toHex, Long.toDecimal

-- The ops whose result is a value.
local VALUE = { put = true, putMissing = true, get = true, getDefault = true, remove = true }

local str = Obj.toString

-- A key table, as 16-hex-digit longs.
local function hexTable(keyTable: { number }): { string }
	local out = {}
	for i = 1, #keyTable // 2 do
		out[i] = toHex(keyTable[2 * i], keyTable[2 * i - 1])
	end
	return out
end

-- One op of a script, as Vectors.longMap() ran it. Returns its result, or nil for none.
local function run(m: LongMap.LongMap, op: string, a: { any }): any
	local function key(k: number): (number, number)
		return fromHex(a[k])
	end
	if op == "put" then
		local hi, lo = key(1)
		return m:put(hi, lo, a[2])
	elseif op == "putMissing" then
		local hi, lo = key(1)
		return m:putMissing(hi, lo, a[2])
	elseif op == "putAll" then
		local other = LongMap.new()
		local hi, lo = key(1)
		other:put(hi, lo, a[2])
		hi, lo = key(3)
		other:put(hi, lo, a[4])
		m:putAll(other)
	elseif op == "get" then
		return m:get(key(1))
	elseif op == "getDefault" then
		local hi, lo = key(1)
		return m:get(hi, lo, a[2])
	elseif op == "eachValue" then
		local out = {}
		m:eachValue(function(x)
			table.insert(out, str(x) .. ";")
		end)
		return table.concat(out)
	elseif op == "remove" then
		return m:remove(key(1))
	elseif op == "containsKey" then
		return m:containsKey(key(1))
	elseif op == "containsValue" then
		return `{m:containsValue(a[1], false)}|{m:containsValue(a[1], true)}`
	elseif op == "findKey" then
		local nfHi, nfLo = Long.fromNumber(-99)
		return `{toHex(m:findKey(a[1], false, nfHi, nfLo))}|{toHex(m:findKey(a[1], true, nfHi, nfLo))}`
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
		local copy = LongMap.new(m)
		local hi, lo = key(1)
		local old = copy:put(hi, lo, a[2])
		return `{m:equals(copy)}|{copy:equals(m)}|{encode(old)}|{LongMap.new(m):equals(m)}|`
			.. `{m:equalsIdentity(LongMap.new(m))}|{m:equalsIdentity(copy)}|{copy:toString()}`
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
			local hi, lo = it:next()
			table.insert(out, toDecimal(hi, lo) .. ";")
			if lo % 2 == 0 then -- Java's key % 2 == 0: the low bit decides, whatever the sign.
				it:remove()
			end
		end
		return table.concat(out)
	elseif op == "forEach" then
		local out = {}
		for _, e in m do
			table.insert(out, `{toDecimal(e.keyHi, e.keyLo)}:{str(e.value)};`)
		end
		return table.concat(out)
	else
		error(`longmap.json: no op {op}`)
	end
	return nil
end

-- The keys of a map, as decimal text, in the order for _, entry in map gives them.
local function keys(m: LongMap.LongMap): { string }
	local out = {}
	for _, e in m do
		table.insert(out, toDecimal(e.keyHi, e.keyLo))
	end
	return out
end

return {
	["longmap.json: every op of every script, result, size, threshold, key 0 and tables, as Arc's LongMap"] = function()
		local ran = 0
		for number, script in vectors.scripts do
			local m = LongMap.new(script.capacity, hashkeys.fromBits(script.loadFactor))
			for n, step in script.steps do
				local args = {}
				for k, x in step.args do
					-- A number (a capacity), a key (16 hex digits, decoded where the op uses it) or a value.
					args[k] = if type(x) == "number" or string.match(x, "^%x+$") and #x == 16 then x else decode(x)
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
				assert.equal(hexTable(m.keyTable), step.keys, `{label}: key table`)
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

	["constructors, a copy, and instanceOf"] = function()
		local m = LongMap.new()
		assert.truthy(m.mask + 1 == 64 and m.threshold == 51 and #m.keyTable == 128)
		local o = LongMap.new()
		o:put(0, 97, "x")
		o:put(0, 0, "zero")
		o:put(1, 97, "b")
		assert.truthy(o.size == 3 and o:get(0, 97) == "x" and o:get(0, 0) == "zero" and o:get(1, 97) == "b")
		local copy = LongMap.new(o)
		assert.truthy(copy:equals(o) and copy.mask == o.mask and copy.zeroValue == "zero")
		assert.equal(keys(copy), keys(o), "a copy keeps the slots")
		assert.truthy(LongMap.instanceOf(o) and not LongMap.instanceOf(ObjectMap.new()) and not LongMap.instanceOf(nil))
	end,

	["keys that share a half are different keys"] = function()
		local m = LongMap.new()
		m:put(0, 5, "low")
		m:put(5, 0, "high")
		m:put(5, 5, "both")
		assert.equal(m.size, 3)
		assert.truthy(m:get(0, 5) == "low" and m:get(5, 0) == "high" and m:get(5, 5) == "both")
		assert.equal(m:remove(5, 0), "high")
		assert.truthy(m:get(0, 5) == "low" and m:get(5, 5) == "both" and not m:containsKey(5, 0))
		assert.equal(m:get(0x80000000, 0), nil)
		-- A key whose low half is 0 isn't the key 0, which lives outside the tables.
		m:put(1, 0, "one high")
		assert.truthy(m:containsKey(1, 0) and not m:containsKey(0, 0) and not m.hasZeroValue)
		m:put(0, 0, "zero")
		m:remove(1, 0)
		assert.truthy(not m:containsKey(1, 0) and m:containsKey(0, 0))
	end,

	["the key 0: put, putMissing, get, remove and iteration"] = function()
		local m = LongMap.new()
		assert.equal(m:get(0, 0), nil)
		assert.equal(m:get(0, 0, "d"), "d")
		assert.equal(m:put(0, 0, nil), nil)
		assert.truthy(m.hasZeroValue and m.size == 1)
		assert.equal(m:get(0, 0, "d"), nil, "a key mapped to null gives null, not the default")
		assert.equal(m:putMissing(0, 0, "p"), nil, "putMissing returns the old value, null, and leaves it")
		assert.truthy(m:containsValue(nil, false))
		local hi, lo = m:findKey(nil, false, 0xffffffff, 0xffffffff)
		assert.truthy(hi == 0 and lo == 0)
		assert.equal(m:put(0, 0, "z"), nil)
		assert.equal(m:putMissing(0, 0, "p"), "z")
		m:put(0xffffffff, 0xfffffffb, "minus five")
		assert.equal(keys(m), { "0", "-5" })
		assert.equal(m:toString(), "[0=z, -5=minus five]")
		assert.equal(m:remove(0, 0), "z")
		assert.truthy(not m.hasZeroValue and m.zeroValue == nil and m.size == 1)
		assert.equal(m:remove(0, 0), nil)
		m:put(0, 0, "made")
		local it = m:values()
		assert.equal(it:next(), "made")
		it:remove()
		assert.truthy(not m:containsKey(0, 0) and m.zeroValue == nil and m.size == 1)
	end,

	["equals, equalsIdentity and hashCode"] = function()
		local a, b = {}, {}
		local m = LongMap.new()
		m:put(0, 1, a)
		m:put(1, 2, nil)
		local same = LongMap.new()
		same:put(1, 2, nil)
		same:put(0, 1, a)
		assert.truthy(m:equals(same) and m:equalsIdentity(same) and Obj.equals(m, same))
		local other = LongMap.new()
		other:put(0, 1, b)
		other:put(1, 2, nil)
		assert.truthy(not m:equalsIdentity(other))
		local missing = LongMap.new()
		missing:put(0, 1, a)
		missing:put(0, 2, nil)
		assert.truthy(not m:equals(missing), "(1, 2) mapped to null isn't a missing (1, 2)")
		assert.truthy(m:equals(m) and not m:equals(ObjectMap.new()))
		local h = LongMap.new()
		h:put(0, 0, "Aa")
		h:put(7, 7, nil)
		h:put(0x80000000, 0x80000000, 1)
		-- 3 + "Aa".hashCode() + (int)(key * 31) for each other key, plus 1: only the low half of key * 31 reaches h.
		assert.equal(h:hashCode(), 3 + 2112 + 217 + -2147483648 + 1)
		assert.equal(Obj.hashCode(h), h:hashCode())
	end,

	["iterators: two in turn, nested use errors, Keys and Values toSeq, eachValue"] = function()
		local m = LongMap.new()
		m:put(0, 1, "a")
		m:put(0, 2, "b")
		m:put(0, 0, "z")
		local outer = m:entries()
		local inner = m:entries()
		assert.errors(function()
			outer:hasNext()
		end, "#iterator() cannot be used nested.")
		assert.errors(function()
			inner:remove()
		end, "next must be called before remove.")
		local e = inner:next()
		assert.truthy(e.keyHi == 0 and e.keyLo == 0 and e.value == "z" and tostring(e) == "0=z")
		local seen = {}
		for index, entry in inner do
			table.insert(seen, `{index}:{entry.keyLo}`)
		end
		assert.equal(#seen, 2)
		assert.errors(function()
			inner:next()
		end, "NoSuchElementException")
		local ks = m:keys()
		local hi, lo = ks:next()
		assert.truthy(hi == 0 and lo == 0)
		local into = LongSeq.with(0, 9)
		assert.equal(ks:toSeq(into), into)
		assert.equal(into.size, 3)
		local values = m:values():toSeq()
		assert.truthy(Seq.instanceOf(values) and values:first() == "z")
		local each = {}
		m:put(0, 3, nil)
		m:eachValue(function(v)
			table.insert(each, v)
		end)
		assert.equal(#each, 3, "eachValue skips a null value in the table")
		assert.equal(each[1], "z", "the key 0's value comes first")
		assert.equal(tostring(LongMap.new()), "[]")
		local nfHi, nfLo = m:findKey("nothing", false, 0, 7)
		assert.truthy(nfHi == 0 and nfLo == 7)
	end,
}
