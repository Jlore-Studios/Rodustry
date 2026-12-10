--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's OrderedSet (src/core/arc/struct/OrderedSet.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's OrderedSet ran (data/upstream/vectors/orderedset.json, from tools/extract/Vectors.java), as
-- ObjectSet's spec replays ObjectSet's. Each op's result, the size, the threshold, the whole key table and the items
-- Seq (its items and its capacity) after it are held to Java's. Then what the scripts don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local hashkeys = require("../../../hashkeys")
local json = require("../../../../tools/json")
local Obj = require("../../../../src/core/java/Obj")
local ObjectSet = require("../../../../src/core/arc/struct/ObjectSet")
local OrderedSet = require("../../../../src/core/arc/struct/OrderedSet")
local Seq = require("../../../../src/core/arc/struct/Seq")

local vectors = json.decode(fs.readFile("data/upstream/vectors/orderedset.json"))
local decode, encode = hashkeys.decode, hashkeys.encode

-- The ops whose result is a key.
local ELEMENT = { get = true, first = true, find = true, removeIndex = true }

local str = Obj.toString

-- One op of a script, as Vectors.orderedSet() ran it. Returns its result, or nil for none.
local function run(s: any, op: string, a: { any }): any
	if op == "add" then
		return s:add(a[1])
	elseif op == "addIndex" then
		return s:add(a[1], a[2])
	elseif op == "addAllArray" then
		return s:addAll({ a[1], a[2] })
	elseif op == "addAllSeq" then
		s:addAll(Seq.with(a[1], a[2]))
	elseif op == "addAllSet" then
		s:addAll(ObjectSet.with(a[1], a[2]))
	elseif op == "addAllOrderedSet" then
		s:addAllOrderedSet(OrderedSet.with(a[1], a[2]))
	elseif op == "remove" then
		return s:remove(a[1])
	elseif op == "removeIndex" then
		return s:removeIndex(a[1])
	elseif op == "alter" then
		return s:alter(a[1], a[2])
	elseif op == "alterIndex" then
		return s:alterIndex(a[1], a[2])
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
		local copy = OrderedSet.new(s)
		local added = copy:add(a[1])
		return `{s:equals(copy)}|{copy:equals(s)}|{added}|{s:copy():equals(s)}|{s:copy():equals(copy)}|`
			.. `{copy:orderedItems():toString()}|{s:copy():toString()}`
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
	elseif op == "iterToSeq" then
		local it = s:iterator()
		if it:hasNext() then
			it:next()
		end
		return it:toSeq():toString()
	elseif op == "find" then
		return s:find(function(key)
			return type(key) == "string"
		end)
	else
		error(`orderedset.json: no op {op}`)
	end
	return nil
end

-- The keys of a set, in the order for _, key in set gives them.
local function keys(s: any): { any }
	local out = {}
	for _, key in s do
		table.insert(out, key)
	end
	return out
end

return {
	["orderedset.json: every op of every script, result, size, threshold, key table and items, as Arc's"] = function()
		local ran = 0
		for number, script in vectors.scripts do
			local s = OrderedSet.new(script.capacity, hashkeys.fromBits(script.loadFactor))
			for n, step in script.steps do
				local args = {}
				local labels = {}
				for k, x in step.args do
					args[k] = if type(x) == "number" then x else decode(x)
					labels[k] = tostring(x)
				end
				local label = `script {number} step {n} {step.op}({table.concat(labels, ", ")})`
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
				local items = s:orderedItems()
				assert.equal(hashkeys.table(items.items, items.size), table.concat(step.items, ", "), `{label}: items`)
				assert.equal(items.capacity, step.capacity, `{label}: items' capacity`)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["constructors, with, instanceOf and the inherited statics"] = function()
		local s = OrderedSet.new()
		assert.truthy(s.mask + 1 == 64 and s.threshold == 51 and s:orderedItems().capacity == 16)
		local sized = OrderedSet.new(4, 0.5)
		assert.truthy(sized.mask + 1 == 8 and sized.loadFactor == 0.5 and sized:orderedItems().capacity == 4)
		assert.equal(OrderedSet.new(10):orderedItems().capacity, 10)
		local w = OrderedSet.with("c", "a", "b", "a")
		assert.equal(keys(w), { "c", "a", "b" })
		local copy = OrderedSet.new(w)
		assert.equal(keys(copy), { "c", "a", "b" })
		assert.truthy(copy.mask == w.mask and copy:orderedItems() ~= w:orderedItems(), "its own items")
		assert.truthy(OrderedSet.instanceOf(w) and ObjectSet.instanceOf(w))
		assert.truthy(not OrderedSet.instanceOf(ObjectSet.new()) and not OrderedSet.instanceOf(Seq.new()))
		-- Java's OrderedSet.with(Seq) is ObjectSet's static with(Seq): an ObjectSet.
		assert.truthy(not OrderedSet.instanceOf(OrderedSet.withSeq(Seq.with(1, 2))))
		assert.equal(OrderedSet.tableSize, ObjectSet.tableSize)
	end,

	["add at an index moves a key that is there, and the order survives resizes"] = function()
		local s = OrderedSet.new(2)
		for i = 1, 40 do
			s:add(41 - i)
		end
		assert.equal(s:first(), 40)
		assert.truthy(not s:add(1, 0), "1 was there")
		assert.truthy(s:add(99, 1))
		assert.equal({ keys(s)[1], keys(s)[2], keys(s)[3] }, { 1, 99, 40 })
		assert.truthy(not s:add(99, 1), "already at 1: nothing moves")
		assert.equal(s:orderedItems():get(1), 99)
		assert.errors(function()
			s:add(500, 50)
		end, "index can't be > size: 50 > 41")
		assert.truthy(s:contains(500) and s:orderedItems():indexOf(500) == -1, "Java's leaves the key in the table")
	end,

	["alter and alterIndex keep the position"] = function()
		local s = OrderedSet.with("a", "b", "c")
		assert.truthy(s:alter("b", "x"))
		assert.equal(keys(s), { "a", "x", "c" })
		assert.truthy(not s:alter("a", "c"), "after is there")
		assert.truthy(not s:alter("q", "r"), "before isn't")
		assert.truthy(s:alterIndex(2, "z"))
		assert.equal(keys(s), { "a", "x", "z" })
		assert.truthy(not s:alterIndex(3, "w") and not s:alterIndex(-1, "w") and not s:alterIndex(0, "x"))
		assert.truthy(not s:contains("c") and s:contains("z"))
		assert.equal(s:removeIndex(1), "x")
		assert.equal(keys(s), { "a", "z" })
	end,

	["iterators: two in turn, nested use errors, remove takes the one returned"] = function()
		local s = OrderedSet.with(3, 1, 2)
		local outer = s:iterator()
		local inner = s:iterator()
		assert.truthy(outer ~= inner and getmetatable(inner) == OrderedSet.OrderedSetIterator)
		assert.errors(function()
			outer:next()
		end, "#iterator() cannot be used nested.")
		assert.equal(inner:next(), 3)
		inner:remove()
		assert.equal(keys(s), { 1, 2 })
		local seen = {}
		for index, key in s:iterator() do
			table.insert(seen, `{index}:{key}`)
		end
		assert.equal(seen, { "0:1", "1:2" })
		local it = s:iterator()
		it:next()
		it:next()
		assert.errors(function()
			it:next()
		end, "NoSuchElementException")
		local into = Seq.with("x")
		local rest = s:iterator()
		rest:next()
		assert.equal(rest:toSeq(into), into)
		assert.equal(into:toString(), "[x, 2]")
		assert.truthy(not rest:hasNext())
	end,

	["hashCode, equals, toString and Obj"] = function()
		local s = OrderedSet.with("Aa", "BB")
		assert.equal(s:hashCode(), 2 + 2112 + 2112)
		assert.equal(Obj.hashCode(s), s:hashCode())
		assert.truthy(Obj.equals(s, ObjectSet.with("BB", "Aa")) and ObjectSet.with("BB", "Aa"):equals(s))
		assert.truthy(not s:equals(Seq.with("Aa", "BB")))
		assert.equal(tostring(s), "{Aa, BB}")
		assert.equal(s:toString("|"), "Aa|BB")
		assert.equal(tostring(OrderedSet.new()), "{}")
		assert.equal(OrderedSet.new():toString(", "), "")
		assert.errors(function()
			OrderedSet.new():first()
		end, "Array is empty.")
	end,
}
