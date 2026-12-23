--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's ObjectSet (src/core/arc/struct/ObjectSet.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's ObjectSet ran (data/upstream/vectors/objectset.json, from tools/extract/Vectors.java), on sets
-- of different capacities and load factors, with keys whose hashes collide. Each op's result, the size, the threshold
-- and the whole key table after it are held to Java's, so the slots keys sit in, and the order a set iterates in,
-- are Java's. Then what the scripts don't reach, against Java's documented behavior.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local hashkeys = require("../../../hashkeys")
local json = require("../../../../tools/json")
local IntFloatMap = require("../../../../src/core/arc/struct/IntFloatMap")
local IntIntMap = require("../../../../src/core/arc/struct/IntIntMap")
local IntMap = require("../../../../src/core/arc/struct/IntMap")
local IntSet = require("../../../../src/core/arc/struct/IntSet")
local Long = require("../../../../src/core/java/Long")
local Rand = require("../../../../src/core/arc/math/Rand")
local ObjectSet = require("../../../../src/core/arc/struct/ObjectSet")
local Obj = require("../../../../src/core/java/Obj")
local Seq = require("../../../../src/core/arc/struct/Seq")

local vectors = json.decode(fs.readFile("data/upstream/vectors/objectset.json"))
local decode, encode = hashkeys.decode, hashkeys.encode

-- The ops whose result is a key.
local ELEMENT = { get = true, first = true, find = true }
-- The ops whose arguments are plain ints.
local INT_ARGS = { clearMax = true, shrink = true, ensureCapacity = true }

local function str(x: any): string
	return Obj.toString(x)
end

-- One op of a script, as Vectors.objectSet() ran it. Returns its result, or nil for none.
local function run(s: ObjectSet.ObjectSet, op: string, a: { any }): any
	if op == "add" then
		return s:add(a[1])
	elseif op == "addAllArray" then
		return s:addAll({ a[1], a[2] })
	elseif op == "addAllSeq" then
		s:addAll(Seq.with(a[1], a[2]))
	elseif op == "addAllSet" then
		s:addAll(ObjectSet.with(a[1], a[2]))
	elseif op == "remove" then
		return s:remove(a[1])
	elseif op == "removeAllArray" then
		s:removeAll({ a[1], a[2] })
	elseif op == "contains" then
		return s:contains(a[1])
	elseif op == "get" then
		return s:get(a[1])
	elseif op == "first" then
		return s:first()
	elseif op == "clear" then
		s:clear()
	elseif op == "clearMax" then
		s:clear(a[1])
	elseif op == "shrink" then
		s:shrink(a[1])
	elseif op == "ensureCapacity" then
		s:ensureCapacity(a[1])
	elseif op == "hashCode" then
		return s:hashCode()
	elseif op == "toString" then
		return `{s:toString()}|{s:toString("; ")}`
	elseif op == "equalsCopy" then
		local copy = s:copy()
		local added = copy:add(a[1])
		return `{s:equals(copy)}|{copy:equals(s)}|{added}|{ObjectSet.new(s):equals(s)}`
	elseif op == "iterRemove" then
		local out = {}
		local it = s:iterator()
		local count = 0
		while it:hasNext() do
			local key = it:next()
			table.insert(out, str(key) .. ";")
			if count % 2 == 0 then
				it:remove()
			end
			count += 1
		end
		return table.concat(out)
	elseif op == "select" then
		local picked = s:select(function(key)
			return type(key) == "number" and key == math.floor(key)
		end)
		return `{picked:toString()}|{s:toSeq():toString()}`
	elseif op == "find" then
		return s:find(function(key)
			return type(key) == "string"
		end)
	else
		error(`objectset.json: no op {op}`)
	end
	return nil
end

-- The ints the keys of a set are, in the order for _, key in set gives them.
local function keys(s: ObjectSet.ObjectSet): { any }
	local out = {}
	for _, key in s do
		table.insert(out, key)
	end
	return out
end

return {
	["objectset.json: every op of every script, result, size, threshold and key table, as Arc's ObjectSet"] = function()
		local ran = 0
		for number, script in vectors.scripts do
			local s = ObjectSet.new(script.capacity, hashkeys.fromBits(script.loadFactor))
			for n, step in script.steps do
				local args = {}
				for k, x in step.args do
					args[k] = if INT_ARGS[step.op] then x else decode(x)
				end
				local label = `script {number} step {n} {step.op}({table.concat(step.args, ", ")})`
				local ok, result = pcall(run, s, step.op, args)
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
				assert.equal(s.size, step.size, `{label}: size`)
				assert.equal(s.threshold, step.threshold, `{label}: threshold`)
				assert.equal(
					hashkeys.table(s.keyTable, s.mask + 1),
					table.concat(step.keys, ", "),
					`{label}: key table`
				)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["the maps with int keys place a key where the long product does, to its last bit"] = function()
		local rand = Rand.new(64)
		local wrong = {}
		for i = 1, 20000 do
			local key = if i % 2 == 0 then rand:nextInt() else rand:nextInt(200000) - 100000
			local high = Long.mul(if key < 0 then 0xFFFFFFFF else 0, key % 2 ^ 32, 0x9E3779B9, 0x7F4A7C15)
			local shift = 33 + i % 31
			local want = bit32.rshift(high, shift - 32)
			for name, class in
				{
					ObjectSet = ObjectSet,
					IntSet = IntSet,
					IntMap = IntMap,
					IntIntMap = IntIntMap,
					IntFloatMap = IntFloatMap,
				} :: { [string]: any }
			do
				if class.place({ shift = shift }, key) ~= want then
					table.insert(wrong, `{name}: {key} >>> {shift}`)
				end
			end
		end
		assert.none(wrong, "keys placed elsewhere")
	end,

	["fibonacci is Java's (int)(hash * 0x9E3779B97F4A7C15L >>> shift)"] = function()
		-- { hash, shift, Java's result }, from JDK 21.
		for _, case in
			{
				{ 0, 33, 0 },
				{ 1, 33, 1327217884 },
				{ 1, 40, 10368889 },
				{ 1, 58, 39 },
				{ 1, 63, 1 },
				{ -1, 33, 820265763 },
				{ -1, 40, 6408326 },
				{ -1, 58, 24 },
				{ -1, 63, 0 },
				{ 99162322, 33, 857622184 },
				{ -2147483648, 33, 539844858 },
				{ -2147483648, 58, 16 },
				{ 2147483647, 33, 280420904 },
				{ 2147483647, 40, 2190788 },
				{ 2112, 33, 618011949 },
				{ -123456789, 33, 549918717 },
				{ -123456789, 40, 4296239 },
				{ 1056964608, 33, 1395239492 },
				{ 1056964608, 58, 41 },
			}
		do
			assert.equal(ObjectSet.fibonacci(case[1], case[2]), case[3], `{case[1]} >>> {case[2]}`)
		end
	end,

	["constructors, with, tableSize and the load factor"] = function()
		local s = ObjectSet.new()
		assert.truthy(s.mask + 1 == 64 and s.threshold == 51, "51 keys at 0.8 need 64 slots")
		assert.equal(ObjectSet.new(0).mask + 1, 2, "never below 2")
		assert.equal(ObjectSet.tableSize(100, 0.8), 128)
		assert.errors(function()
			ObjectSet.tableSize(-1, 0.8)
		end, "capacity must be >= 0: -1")
		assert.equal(ObjectSet.tableSize(2 ^ 30, 0.8), -2147483648, "Java's nextPowerOfTwo wraps past 2^30")
		assert.errors(function()
			ObjectSet.new(2 ^ 30)
		end)
		assert.errors(function()
			ObjectSet.new(4, 1)
		end, "loadFactor must be > 0 and < 1: 1.0")
		local w = ObjectSet.with("a", "b", "a")
		assert.equal(w.size, 2)
		local fromSeq = ObjectSet.withSeq(Seq.with(1, 2, 2, 3))
		assert.equal(fromSeq.size, 3)
		local copy = ObjectSet.new(fromSeq)
		assert.truthy(copy:equals(fromSeq) and copy.mask == fromSeq.mask)
		assert.equal(keys(copy), keys(fromSeq), "a copy keeps the slots")
	end,

	["null keys, addAll's range and removeAll"] = function()
		local s = ObjectSet.new()
		assert.truthy(not s:add(nil :: any), "add(null) is false")
		assert.errors(function()
			s:contains(nil :: any)
		end, "key cannot be null.")
		assert.errors(function()
			s:remove(nil :: any)
		end, "key cannot be null.")
		assert.truthy(s:addAll({ 1, 2, 3, 4 }, 1, 2))
		assert.truthy(s:contains(2) and s:contains(3) and s.size == 2)
		assert.truthy(not s:addAll({ 2 }), "nothing new")
		assert.errors(function()
			s:addAll(Seq.with(1, 2), 1, 2)
		end, "offset + length must be <= size: 1 + 2 <= 2")
		s:addAll(Seq.with(7, 8, 9), 1, 2)
		assert.truthy(s:contains(8) and s:contains(9) and not s:contains(7))
		s:removeAll(Seq.with(8, 9))
		s:removeAll({ 2, 5, 3 }, 1, 2)
		assert.equal(keys(s), { 2 })
		assert.truthy(s:any() and s:notEmpty() and not s:isEmpty())
	end,

	["iterators: two in turn, nested use errors, remove needs next"] = function()
		local s = ObjectSet.with(1, 2, 3)
		local outer = s:iterator()
		local inner = s:iterator()
		assert.truthy(outer ~= inner)
		assert.errors(function()
			outer:hasNext()
		end, "#iterator() cannot be used nested.")
		assert.truthy(inner:hasNext())
		assert.errors(function()
			inner:remove()
		end, "next must be called before remove.")
		local seen = {}
		for _, key in inner do
			table.insert(seen, key)
		end
		assert.equal(#seen, 3)
		assert.errors(function()
			inner:next()
		end, "NoSuchElementException")
		assert.equal(s:iterator(), outer, "the first again, once the second is in use")
		assert.equal(s:toSeq().size, 3)
	end,

	["hashCode, equals, toString and Obj"] = function()
		local s = ObjectSet.with("Aa", "BB")
		assert.equal(s:hashCode(), 2 + 2112 + 2112)
		assert.equal(Obj.hashCode(s), s:hashCode())
		assert.truthy(Obj.equals(s, ObjectSet.with("BB", "Aa")))
		assert.truthy(not s:equals(ObjectSet.with("Aa")))
		assert.truthy(not s:equals(Seq.with("Aa", "BB")))
		assert.equal(tostring(ObjectSet.new()), "{}")
		assert.equal(ObjectSet.new():toString(", "), "")
		local self = ObjectSet.new()
		self:add(self)
		assert.equal(self:toString(), "{(this)}")
		assert.errors(function()
			ObjectSet.new():first()
		end, "ObjectSet is empty.")
	end,
}
