--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Seq (src/core/arc/struct/Seq.luau). Arc has no test of its own for it, so: 30 scripts of random operations
-- that Arc's Seq ran (data/upstream/vectors/seq.json, from tools/extract/Vectors.java), replayed op by op, each
-- result, and the items and the capacity after it, held to Java's; then what the scripts don't reach, against Java's
-- documented behavior.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local keep = require("../../../keep")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Num = require("../../../../src/core/java/Num")
local Rand = require("../../../../src/core/arc/math/Rand")
local Obj = require("../../../../src/core/java/Obj")
local Seq = require("../../../../src/core/arc/struct/Seq")

local vectors = json.decode(fs.readFile("data/upstream/vectors/seq.json"))
local selects = json.decode(fs.readFile("data/upstream/vectors/select.json")).selects

-- seq.json writes a null element as -1.
local function el(x: any): any
	return if x == -1 then nil else x
end

local function enc(x: any): any
	return if x == nil then -1 else x
end

local function els(args: { any }, from: number): { any }
	local out = {}
	for k = from, #args do
		out[k - from + 1] = el(args[k])
	end
	return out
end

-- The ops whose result is an element, so nil is written -1. Void ops' results are written -1 too, and not compared.
local ELEMENT = {
	removeInt = true,
	pop = true,
	peek = true,
	first = true,
	random = true,
	randomExclude = true,
	get = true,
	minFloatf = true,
	maxFloatf = true,
	min = true,
}
local VOID = {
	add = true,
	add2 = true,
	add4 = true,
	addAllArray = true,
	addAllRange = true,
	addAllSeq = true,
	removeRange = true,
	insert = true,
	swap = true,
	set = true,
	truncate = true,
	setSize = true,
	reverse = true,
	shuffle = true,
	removeAllLess = true,
}

local function run(s: Seq.Seq, op: string, a: { any }): any
	if op == "add" then
		s:add(el(a[1]))
	elseif op == "add2" then
		s:add(el(a[1]), el(a[2]))
	elseif op == "add4" then
		s:add(el(a[1]), el(a[2]), el(a[3]), el(a[4]))
	elseif op == "addAllArray" then
		local array = els(a, 1)
		s:addAll(array, 0, #a)
	elseif op == "addAllRange" then
		s:addAll(els(a, 3), a[1], a[2])
	elseif op == "addAllSeq" then
		s:addAll(Seq.new(true, els(a, 1), 0, #a))
	elseif op == "removeInt" then
		return s:removeInt(a[1])
	elseif op == "remove" then
		return s:remove(el(a[1]))
	elseif op == "removeIdentity" then
		return s:remove(el(a[1]), true)
	elseif op == "removeRange" then
		s:removeRange(a[1], a[2])
	elseif op == "removeAllSeq" then
		return s:removeAll(Seq.new(true, els(a, 1), 0, #a))
	elseif op == "removeAllSeqIdentity" then
		return s:removeAll(Seq.new(true, els(a, 1), 0, #a), true)
	elseif op == "insert" then
		s:insert(a[1], el(a[2]))
	elseif op == "swap" then
		s:swap(a[1], a[2])
	elseif op == "set" then
		s:set(a[1], el(a[2]))
	elseif op == "replace" then
		return s:replace(el(a[1]), el(a[2]))
	elseif op == "indexOf" then
		return s:indexOf(el(a[1]))
	elseif op == "lastIndexOf" then
		return s:lastIndexOf(el(a[1]), false)
	elseif op == "contains" then
		return s:contains(el(a[1]))
	elseif op == "pop" then
		return s:pop()
	elseif op == "peek" then
		return s:peek()
	elseif op == "first" then
		return s:first()
	elseif op == "truncate" then
		s:truncate(a[1])
	elseif op == "setSize" then
		s:setSize(a[1])
	elseif op == "reverse" then
		s:reverse()
	elseif op == "shuffle" then
		s:shuffle()
	elseif op == "random" then
		return s:random()
	elseif op == "randomExclude" then
		return s:randomExclude(el(a[1]))
	elseif op == "get" then
		return s:get(a[1])
	elseif op == "hashCode" then
		if not s.ordered then
			return if s:hashCode() == Obj.identityHashCode(s) then "identity" else "other"
		end
		return s:hashCode()
	elseif op == "toString" then
		return s:toString() .. "|" .. s:toString("; ")
	elseif op == "addUnique" then
		return s:addUnique(el(a[1]))
	elseif op == "removeBoolfEq" then
		local v = el(a[1])
		return s:removeBoolf(function(x)
			return x == v
		end)
	elseif op == "removeAllLess" then
		local v = el(a[1])
		s:removeAll(function(x)
			return x ~= nil and v ~= nil and x < v
		end)
	elseif op == "countLess" then
		local v = el(a[1])
		return s:count(function(x)
			return x ~= nil and v ~= nil and x < v
		end)
	elseif op == "indexOfBoolfEq" then
		local v = el(a[1])
		return s:indexOfBoolf(function(x)
			return x == v
		end)
	elseif op == "sum" then
		return s:sum(function(x)
			return if x == nil then 100 else x
		end)
	elseif op == "minFloatf" then
		return s:minFloatf(function(x)
			return if x == nil then 4.5 else x
		end)
	elseif op == "maxFloatf" then
		return s:maxFloatf(function(x)
			return if x == nil then 4.5 else x
		end)
	elseif op == "min" then
		return s:min(function(x, y)
			local p, q = if x == nil then 5 else x, if y == nil then 5 else y
			return if p < q then -1 elseif p > q then 1 else 0
		end)
	elseif op == "equalsCopy" then
		local copy = Seq.new(s)
		local v = el(a[1])
		if v ~= nil and copy.size > 0 then
			copy:set(0, v)
		end
		return `{s:equals(copy)}|{copy:equals(s)}|{s:equals(s)}`
	else
		error(`seq.json: no op {op}`)
	end
	return nil
end

local function itemsOf(s: Seq.Seq): string
	local parts = {}
	for k = 1, s.size do
		parts[k] = tostring(enc(s.items[k]))
	end
	return table.concat(parts, ", ")
end

local function show(xs: { any }): string
	local parts = {}
	for k, x in xs do
		parts[k] = tostring(x)
	end
	return table.concat(parts, ", ")
end

local function collect(s: Seq.Seq): { any }
	local out = {}
	for i, item in s do
		out[i + 1] = item
	end
	return out
end

return keep({}, {
	["seq.json: every op of every script, result and items, as Arc's Seq"] = function()
		local ran = 0
		for _, script in vectors.scripts do
			Mathf.rand:setSeed(script.seed)
			local s = Seq.new(script.ordered, 4)
			for n, step in script.steps do
				local label = `script {script.seed} step {n} {step.op}({show(step.args)})`
				local before = itemsOf(s)
				local ok, result = pcall(run, s, step.op, step.args)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
					assert.equal(itemsOf(s), before, `{label} throws before it changes anything`)
				else
					assert.truthy(ok, `{label}: {result}`)
					if ELEMENT[step.op] then
						assert.equal(enc(result), step.result, label)
					elseif not VOID[step.op] then
						assert.equal(result, step.result, label)
					end
				end
				assert.equal(itemsOf(s), show(step.items), `{label}: items`)
				assert.equal(s.capacity, step.capacity, `{label}: capacity`)
				for k = s.capacity + 1, s.capacity + 8 do
					assert.equal(s.items[k], nil, `{label}: nothing past capacity`)
				end
				ran += 1
			end
		end
		assert.equal(ran, 30 * 80)
	end,

	["capacity grows, shrinks and drops what removeRange left behind, as Java's array does"] = function()
		assert.equal(Seq.new().capacity, 16)
		assert.equal(Seq.new(5).capacity, 5)
		assert.equal(Seq.new(false, 7).capacity, 7)
		assert.equal(Seq.with(1, 2, 3).capacity, 3, "the elements' count")
		assert.equal(Seq.new(Seq.with(1, 2)).capacity, 2)

		local s = Seq.with(1, 2, 3)
		s:add(4)
		assert.equal(s.capacity, 8, "(int)(3 * 1.75f), at least 8")
		s:add(5)
		s:add(6, 7, 8, 9)
		assert.equal(s.capacity, 9, "add of four grows by 1.8: 1.75 isn't enough when size=5")
		s:add(10)
		assert.equal(s.capacity, 15, "(int)(9 * 1.75f)")
		s:shrink()
		assert.equal(s.capacity, 10)
		s:ensureCapacity(5)
		assert.equal(s.capacity, 15)
		assert.errors(function()
			s:add(1, 2, 3, 4, 5)
		end, "add takes one to four values")

		local full = Seq.new(0)
		assert.errors(function()
			full:insert(-1, "x")
		end, "Index -1 out of bounds for length 8")
		assert.truthy(full.capacity == 8 and full.size == 0, "Java's insert grows a full array, then throws on -1")
		assert.errors(function()
			full:insert(1, "x")
		end, "index can't be > size: 1 > 0")

		local u = Seq.new(false, 4)
		u:add(3, 7, 8, 2)
		u:removeRange(1, 2)
		assert.equal(collect(u), { 3, 2 })
		u:setSize(3)
		assert.equal(collect(u), { 3, 2, 8 }, "setSize brings back what removeRange left")
		u:truncate(2)
		u:setSize(3)
		assert.equal(collect(u), { 3, 2, nil :: any }, "truncate clears it")
		u:clear()
		u:add(1)
		u:removeRange(0, 0)
		u:setSize(9)
		assert.equal(u:get(0), nil, "growing the array drops it")
	end,

	["constructors and statics"] = function()
		local a = Seq.new()
		assert.truthy(a.ordered and a.size == 0)
		assert.truthy(Seq.new(16).ordered, "capacity is dropped")
		assert.truthy(not Seq.new(false).ordered)
		assert.truthy(not Seq.new(false, 16).ordered)
		local b = Seq.new({ 1, 2, 3 })
		assert.equal(collect(b), { 1, 2, 3 })
		local c = Seq.new(Seq.new(false):add(4, 5))
		assert.truthy(not c.ordered, "a copy keeps ordered")
		assert.equal(collect(c), { 4, 5 })
		assert.equal(collect(Seq.new(true, { 1, 2, 3, 4, 5 }, 1, 3)), { 2, 3, 4 })

		local w = Seq.with(1, nil, 3)
		assert.equal(w.size, 3, "with counts nils")
		assert.equal(w:get(1), nil)
		assert.equal(Seq.with().size, 0)
		assert.equal(collect(Seq.withArrays(1, Seq.with(2, 3), 4)), { 1, 2, 3, 4 })
		assert.equal(collect(Seq.withIterable(Seq.with(5, 6))), { 5, 6 })
		assert.equal(
			collect(Seq.mapArray({ 1, 2 }, function(x)
				return x * 10
			end)),
			{ 10, 20 }
		)
		assert.equal(
			collect(Seq.selectArray({ 1, 2, 3, 4 }, function(x)
				return x % 2 == 0
			end)),
			{ 2, 4 }
		)
		assert.equal(Seq.iteratorsAllocated, 0)
	end,

	["instanceOf, for Seq and a class that extends it"] = function()
		local Sub = setmetatable({}, Seq)
		Sub.__index = Sub
		local sub = setmetatable(Seq.new(), Sub) :: any
		assert.truthy(Seq.instanceOf(Seq.new()))
		assert.truthy(Seq.instanceOf(sub))
		assert.truthy(not Seq.instanceOf({}))
		assert.truthy(not Seq.instanceOf(3))
		sub:add(1)
		assert.truthy(Seq.with(1):equals(sub), "equals takes a subclass, as instanceof does")
		assert.equal(collect(Seq.new():addAll(sub)), { 1 })
	end,

	["each, map, flatten, select, reduce and the other queries"] = function()
		local s = Seq.with(3, 1, 4, 1, 5)
		local seen = {}
		s:each(function(x)
			table.insert(seen, x)
		end)
		assert.equal(seen, { 3, 1, 4, 1, 5 })
		local odd = {}
		s:each(function(x)
			return x % 2 == 1
		end, function(x)
			table.insert(odd, x)
		end)
		assert.equal(odd, { 3, 1, 1, 5 })

		assert.equal(
			collect(s:map(function(x)
				return x * 2
			end)),
			{ 6, 2, 8, 2, 10 }
		)
		assert.equal(collect(Seq.with(Seq.with(1, 2), Seq.with(), Seq.with(3)):flatten()), { 1, 2, 3 })
		assert.equal(
			collect(s:flatMap(function(x)
				return Seq.with(x, x)
			end)),
			{ 3, 3, 1, 1, 4, 4, 1, 1, 5, 5 }
		)
		assert.equal(
			collect(s:select(function(x)
				return x > 2
			end)),
			{ 3, 4, 5 }
		)
		assert.equal(
			s:reduce(0, function(x, acc)
				return acc * 10 + x
			end),
			31415
		)
		assert.truthy(s:allMatch(function(x)
			return x > 0
		end))
		assert.truthy(not s:allMatch(function(x)
			return x > 1
		end))
		assert.truthy(s:containsBoolf(function(x)
			return x == 4
		end))
		assert.equal(
			s:find(function(x)
				return x > 3
			end),
			4
		)
		assert.equal(
			s:find(function(x)
				return x > 9
			end),
			nil
		)
		assert.equal(
			s:min(function(x)
				return x ~= 3
			end, function(x, y)
				return x - y
			end),
			1,
			"min(Boolf, Comparator)"
		)
		assert.equal(
			s:max(function(x, y)
				return x - y
			end),
			5
		)
		assert.equal(
			s:minFloatf(function(x)
				return x > 1
			end, function(x)
				return x
			end),
			3,
			"min(Boolf, Floatf)"
		)
		assert.equal(
			Seq.with(16777216, 1, 1):sumf(function(x)
				return x
			end),
			16777216,
			"each step rounded to a float: 2^24 + 1 is 2^24"
		)
		assert.equal(
			Seq.with(2147483647, 1):sum(function(x)
				return x
			end),
			-2147483648,
			"int sum wraps"
		)

		local tagged = Seq.new()
		assert.truthy(rawequal(
			tagged:withCons(function(t)
				t:add(1)
			end),
			tagged
		))
		assert.equal(tagged.size, 1)
		assert.truthy(s:containsAll(Seq.with(5, 3)))
		assert.truthy(not s:containsAll(Seq.with(5, 9)))
	end,

	["replace(mapper), set(seq), getFrac, list, toArray, selectFrom, retainAll"] = function()
		local s = Seq.with(1, 2, 3)
		s:replace(function(x)
			return x * x
		end)
		assert.equal(collect(s), { 1, 4, 9 })
		local t = Seq.with(7)
		t:set(s)
		assert.equal(collect(t), { 1, 4, 9 })
		t:set({ 5, 6 })
		assert.equal(collect(t), { 5, 6 })
		t:set(t)
		assert.equal(collect(t), { 5, 6 }, "set(this) keeps the items")

		assert.equal(Seq.new():getFrac(0.5), nil)
		assert.equal(s:getFrac(0), 1)
		assert.equal(s:getFrac(0.5), 4, "(int)(0.5 * 3) is 1")
		assert.equal(s:getFrac(1), 9, "clamped")

		local list = s:list()
		list[1] = 100
		assert.equal(s:get(0), 1, "list() is a copy")
		assert.equal(s:toArray(), { 1, 4, 9 })

		local into = Seq.with(0)
		into:selectFrom(s, function(x)
			return x > 1
		end)
		assert.equal(collect(into), { 4, 9 })
		s:retainAll(function(x)
			return x ~= 4
		end)
		assert.equal(collect(s), { 1, 9 })
	end,

	["pop(constructor), firstOpt, isEmpty, any, clear and the capacity methods"] = function()
		local s = Seq.new()
		assert.equal(
			s:pop(function()
				return "made"
			end),
			"made"
		)
		assert.equal(s:firstOpt(), nil)
		assert.truthy(s:isEmpty() and not s:any())
		s:add(1, 2, 3)
		assert.equal(
			s:pop(function()
				return "made"
			end),
			3
		)
		assert.equal(s:firstOpt(), 1)
		assert.truthy(rawequal(s:shrink(), s.items))
		assert.truthy(rawequal(s:ensureCapacity(10), s.items))
		assert.errors(function()
			s:ensureCapacity(-1)
		end, "additionalCapacity must be >= 0")

		local items = s.items
		local resized = s:resize(1)
		assert.truthy(not rawequal(resized, items), "resize makes a new array, as SnapshotSeq needs")
		assert.equal(resized, { 1 })
		s:clear()
		assert.equal(s.size, 0)
		assert.equal(s.items[1], nil)
		assert.truthy(s:as() == s)
	end,

	["hashCode, equals and toString, as Java's List does"] = function()
		local s = Seq.with("a", 7, nil, 1.5, true)
		assert.equal(s:hashCode(), -1085344792, "java.util.List's hashCode of [a, 7, null, 1.5f, true]")
		assert.equal(s:toString(), "[a, 7, null, 1.5, true]")
		assert.equal(tostring(s), "[a, 7, null, 1.5, true]")
		assert.equal(Seq.new():toString(), "[]")
		assert.equal(Seq.new():toString(","), "")
		assert.equal(
			Seq.with(1, 2):toString("-", function(x)
				return `<{x}>`
			end),
			"<1>-<2>"
		)
		assert.equal(Seq.with(-0):toString(), "[-0.0]")

		assert.truthy(Seq.with(1, nil):equals(Seq.with(1, nil)))
		assert.truthy(not Seq.with(1):equals(Seq.with(1, 2)))
		assert.truthy(not Seq.with(0):equals(Seq.with(-0)), "Float's equals")
		assert.truthy(not Seq.with(1):equals({ 1 }))
		local unordered = Seq.new(false):add(1)
		assert.truthy(unordered:equals(unordered))
		assert.truthy(not unordered:equals(Seq.new(false):add(1)), "an unordered Seq equals only itself")
		assert.truthy(not Seq.with(1):equals(unordered))

		Obj.resetIdentities()
		assert.equal(Seq.new(false):hashCode(), 1, "an unordered Seq hashes by identity")
		assert.equal(Seq.with(Seq.with(1)):hashCode(), 31 + (31 + 1), "a Seq in a Seq hashes by its items")
	end,

	["iteration reads size as it goes, as Java's iterator does"] = function()
		local s = Seq.with(1, 2, 3)
		local seen = {}
		for i, item in s do
			table.insert(seen, `{i}:{item}`)
			if item == 1 then
				s:add(4)
			end
		end
		assert.equal(seen, { "0:1", "1:2", "2:3", "3:4" })

		local withNil = Seq.with(nil, 2)
		local count = 0
		for _ in withNil do
			count += 1
		end
		assert.equal(count, 2, "a nil item doesn't end the loop")
	end,

	["addAll forms and their bounds"] = function()
		local s = Seq.with(1)
		s:addAll({ 2, 3 })
		s:addAll(Seq.with(4, 5, 6), 1, 2)
		s:addSeq(Seq.with(7))
		s:addArray({ 8 })
		assert.equal(collect(s), { 1, 2, 3, 5, 6, 7, 8 })
		assert.errors(function()
			s:addAll(Seq.with(1, 2), 1, 2)
		end, "start + count must be <= size: 1 + 2 <= 2")
		assert.errors(function()
			s:removeRange(2, 1)
		end, "start can't be > end")
		assert.errors(function()
			s:get(7)
		end, "index can't be >= size: 7 >= 7")
	end,

	["asMap, groupBy, groupByCount, asSet and distinct, in Java's order"] = function()
		-- Each expected string is what Arc's Seq gave on JDK 21.
		assert.equal(Seq.with(5, 3, 5, 1, 3, 20, -4):distinct():toString(), "[5, 20, -4, 1, 3]")
		assert.equal(Seq.with("a", "bb", "cc", "d", "Aa", "BB"):distinct():toString(), "[bb, Aa, BB, d, cc, a]")
		local function length(x: string): number
			return #x
		end
		assert.equal(Seq.with("a", "bb", "cc", "d"):groupBy(length):toString(), "{1=[a, d], 2=[bb, cc]}")
		assert.equal(Seq.with("a", "bb", "cc", "d", "eee"):groupByCount(length):toString(), "{3=1, 1=2, 2=2}")
		assert.equal(Seq.with("a", "bb", "cc"):asMap(length):toString(), "{1=a, 2=cc}")
		assert.equal(
			Seq.with("a", "bb", "cc")
				:asMap(function(x)
					return x
				end, length)
				:toString(),
			"{a=1, cc=2, bb=2}"
		)
		assert.equal(Seq.with(9, 8, 7, 1, 100):asSet():toString(), "{8, 100, 1, 9, 7}")
		local s = Seq.with(1, 1)
		assert.equal(s:distinct(), s, "distinct mutates and returns the Seq")
	end,

	["mapInt and mapFloat make an IntSeq and a FloatSeq"] = function()
		local s = Seq.with("a", "bbb", "cc")
		local lengths = s:mapInt(function(x)
			return #x
		end)
		assert.equal(lengths:toArray(), { 1, 3, 2 })
		assert.equal(#lengths.items, 3, "new IntSeq(size)")
		local long = s:mapInt(function(x)
			return #x
		end, function(x)
			return #x > 1
		end)
		assert.equal(long:toArray(), { 3, 2 })
		local tenths = s:mapFloat(function(x)
			return #x / 10
		end)
		assert.equal(tenths:toArray(), { Num.f32(0.1), Num.f32(0.3), Num.f32(0.2) }, "as floats")
		assert.equal(Seq.new():mapFloat(tostring :: any).size, 0)
	end,

	["sort, sortFloatf and sortComparing, stable, through Sort"] = function()
		local s = Seq.with(3, 1, 2, 1)
		s:sort()
		assert.equal(collect(s), { 1, 1, 2, 3 }, "Comparable's order")
		local words = Seq.with("bb", "a", "cc", "d")
		words:sort(function(x, y)
			return #y - #x
		end)
		assert.equal(collect(words), { "bb", "cc", "a", "d" }, "longest first, stable")

		local floats = Seq.with(0.5, 0 / 0, -0, 0, -1)
		floats:sortFloatf(function(x)
			return x
		end)
		local shown = floats:map(function(x)
			return Num.floatToString(x)
		end)
		assert.equal(shown:toString(), "[-1.0, -0.0, 0.0, 0.5, NaN]", "Float.compare: -0 below 0, NaN last")
		local near = Seq.with("b", "a")
		near:sortFloatf(function(x)
			return if x == "a" then 1 + 2 ^ -30 else 1
		end)
		assert.equal(collect(near), { "b", "a" }, "keys rounded to floats are equal, so the sort is stable")

		local byLength = Seq.with("ccc", "a", "bb")
		byLength:sortComparing(function(x)
			return #x
		end)
		assert.equal(collect(byLength), { "a", "bb", "ccc" })
		assert.truthy(rawequal(byLength:sort(), byLength), "returns this")
	end,

	["select.json: selectRankedIndex returns, compares and reorders as Arc's"] = function()
		local calls, callHash = 0, 0
		for _, case in selects do
			local n = case.n
			local r = Rand.new(case.seed)
			local keys = table.create(n, 0)
			for i = 0, n - 1 do
				local key
				if case.pattern == "random" then
					key = r:randomInt(0, 1000000)
				elseif case.pattern == "few" then
					key = r:randomInt(0, 4)
				elseif case.pattern == "ascending" then
					key = i
				elseif case.pattern == "descending" then
					key = n - i
				elseif case.pattern == "equal" then
					key = 7
				else
					key = math.min(i, n - i)
				end
				keys[i + 1] = key
			end
			local s = Seq.new()
			for i = 0, n - 1 do
				s:add(i)
			end
			calls, callHash = 0, 0
			local index = s:selectRankedIndex(function(x, y)
				calls += 1
				callHash = Num.int32(31 * callHash + 4096 * x + y)
				local kx, ky = keys[x + 1], keys[y + 1]
				return if kx < ky then -1 elseif kx > ky then 1 else 0
			end, case.k)
			local order = 0
			for i = 0, n - 1 do
				order = Num.int32(31 * order + s:get(i))
			end
			local label = `{case.pattern} n={n} k={case.k}`
			assert.equal(index, case.index, label)
			assert.equal(calls, case.calls, `{label}: comparisons`)
			assert.equal(callHash, case.callHash, `{label}: the comparisons, in order`)
			assert.equal(order, case.orderHash, `{label}: the order it left`)
		end
	end,

	["selectRanked returns the item, and checks its rank"] = function()
		local s = Seq.with(5, 3, 9, 1)
		local function byValue(x: number, y: number): number
			return x - y
		end
		assert.equal(s:selectRanked(byValue, 1), 1)
		assert.equal(s:selectRanked(byValue, 4), 9)
		assert.equal(s:selectRanked(byValue, 2), 3)
		assert.errors(function()
			s:selectRanked(byValue, 0)
		end, "nth_lowest must be greater than 0")
		assert.errors(function()
			s:selectRankedIndex(byValue, 5)
		end, "Kth rank is larger than size. k: 5, size: 4")
		assert.errors(function()
			Seq.new():selectRanked(byValue, 1)
		end, "cannot select from empty array")
	end,

	["a negative count throws before anything changes, as Java's arrays do"] = function()
		assert.errors(function()
			Seq.new(true, { 1, 2 }, 2, -1)
		end, "NegativeArraySizeException: -1")
		local s = Seq.with(1, 2, 3)
		assert.errors(function()
			s:addAll({ 4, 5 }, 1, -1)
		end, "arraycopy: length -1 is negative")
		assert.errors(function()
			s:addAll({ 4, 5 }, -1, 1)
		end, "arraycopy: source index -1")
		assert.truthy(s.size == 3 and s:toString() == "[1, 2, 3]")
	end,

	["iterator: hasNext, next and remove, as Java's SeqIterator"] = function()
		local s = Seq.with(1, 2, 3, 4)
		local it = s:iterator()
		local seen = {}
		while it:hasNext() do
			local x = it:next()
			table.insert(seen, x)
			if x % 2 == 0 then
				it:remove()
			end
		end
		assert.equal(seen, { 1, 2, 3, 4 })
		assert.equal(collect(s), { 1, 3 })
		assert.errors(function()
			it:next()
		end, "NoSuchElementException: 2")
	end,
})
