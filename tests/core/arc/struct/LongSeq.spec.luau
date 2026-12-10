--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's LongSeq (src/core/arc/struct/LongSeq.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's LongSeq ran (data/upstream/vectors/longseq.json, from tools/extract/Vectors.java), replayed op
-- by op, each result, the size, and the whole backing array after it (what Java leaves past size too) held to Java's,
-- every long as 16 hex digits; then what the scripts don't reach, against Java's documented behavior.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Long = require("../../../../src/core/java/Long")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Obj = require("../../../../src/core/java/Obj")
local LongSeq = require("../../../../src/core/arc/struct/LongSeq")

local vectors = json.decode(fs.readFile("data/upstream/vectors/longseq.json"))

local fromHex, toHex = Long.fromHex, Long.toHex

local function show(xs: { any }): string
	local parts = {}
	for k, x in xs do
		parts[k] = tostring(x)
	end
	return table.concat(parts, ", ")
end

-- A flat array of halves, as LongSeq lays its arrays out, as a list of 16-hex-digit longs.
local function hexes(halves: { number }): { string }
	local out = {}
	for i = 1, #halves // 2 do
		out[i] = toHex(halves[2 * i], halves[2 * i - 1])
	end
	return out
end

-- A flat array of halves from 16-hex-digit longs.
local function halvesOf(xs: { string }): { number }
	local out = {}
	for i, x in xs do
		local hi, lo = fromHex(x)
		out[2 * i - 1] = lo
		out[2 * i] = hi
	end
	return out
end

local function values(s: LongSeq.LongSeq): { string }
	return hexes(s:toArray())
end

-- One op of a script, as Vectors.longSeq() ran it. Returns its result, a long as 16 hex digits, or nil for none.
local function run(s: LongSeq.LongSeq, op: string, a: { any }, step: number): any
	local function long(k: number): (number, number)
		return fromHex(a[k])
	end
	if op == "add" then
		s:add(long(1))
	elseif op == "add2" then
		local h1, l1 = long(1)
		s:add(h1, l1, long(2))
	elseif op == "add3" then
		local h1, l1 = long(1)
		local h2, l2 = long(2)
		s:add(h1, l1, h2, l2, long(3))
	elseif op == "add4" then
		local h1, l1 = long(1)
		local h2, l2 = long(2)
		local h3, l3 = long(3)
		s:add(h1, l1, h2, l2, h3, l3, long(4))
	elseif op == "addAllArray" then
		s:addAll(halvesOf(a))
	elseif op == "addAllRange" then
		s:addAll(
			halvesOf({
				"0000000000000004",
				"0000000000000005",
				"8000000000000000",
				"0000000100000000",
				"fffffffffffffff8",
			}),
			a[1],
			a[2]
		)
	elseif op == "addAllSeq" then
		local h1, l1 = long(1)
		s:addAll(LongSeq.with(h1, l1, long(2)))
	elseif op == "addAllSeqRange" then
		local h1, l1 = long(1)
		local h2, l2 = long(2)
		s:addAll(LongSeq.with(h1, l1, h2, l2, 0, 3), a[3], a[4])
	elseif op == "get" then
		return toHex(s:get(a[1]))
	elseif op == "set" then
		s:set(a[1], long(2))
	elseif op == "incr" then
		s:incr(a[1], long(2))
	elseif op == "mul" then
		s:mul(a[1], long(2))
	elseif op == "insert" then
		s:insert(a[1], long(2))
	elseif op == "swap" then
		s:swap(a[1], a[2])
	elseif op == "contains" then
		return s:contains(long(1))
	elseif op == "indexOf" then
		return s:indexOf(long(1))
	elseif op == "lastIndexOf" then
		return s:lastIndexOf(a[1])
	elseif op == "removeValue" then
		return s:removeValue(long(1))
	elseif op == "removeIndex" then
		return toHex(s:removeIndex(a[1]))
	elseif op == "removeRange" then
		s:removeRange(a[1], a[2])
	elseif op == "removeAll" then
		local h1, l1 = long(1)
		return s:removeAll(LongSeq.with(h1, l1, long(2)))
	elseif op == "pop" then
		return if s.size > 0 then toHex(s:pop()) else nil
	elseif op == "peek" then
		return if s.size > 0 then toHex(s:peek()) else nil
	elseif op == "first" then
		return toHex(s:first())
	elseif op == "clear" then
		s:clear()
	elseif op == "shrink" then
		s:shrink()
	elseif op == "ensureCapacity" then
		s:ensureCapacity(a[1])
	elseif op == "setSize" then
		s:setSize(a[1])
	elseif op == "sort" then
		s:sort()
	elseif op == "reverse" then
		s:reverse()
	elseif op == "shuffle" then
		s:shuffle()
	elseif op == "truncate" then
		s:truncate(a[1])
	elseif op == "random" then
		return toHex(s:random())
	elseif op == "hashCode" then
		return if s.ordered then s:hashCode() else "identity"
	elseif op == "toString" then
		return `{s:toString()}|{s:toString("; ")}`
	elseif op == "toArray" then
		return table.concat(hexes(s:toArray()), ",")
	elseif op == "equalsCopy" then
		local copy = LongSeq.new(s)
		if copy.size > 0 then
			copy:set(0, long(1))
		end
		return `{s:equals(copy)}|{copy:equals(s)}|{s:equals(s)}`
	else
		error(`longseq.json: no op {op} (step {step})`)
	end
	return nil
end

return {
	["longseq.json: every op of every script, result, size and backing array, as Arc's LongSeq"] = function()
		local ran = 0
		for _, script in vectors.scripts do
			Mathf.rand:setSeed(script.seed)
			local s = LongSeq.new(script.ordered, 4)
			for n, step in script.steps do
				local label = `script {script.seed} step {n} {step.op}({show(step.args)})`
				local ok, result = pcall(run, s, step.op, step.args, n - 1)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
				else
					assert.truthy(ok, `{label}: {result}`)
					assert.equal(result, step.result, label)
				end
				assert.equal(s.size, step.size, `{label}: size`)
				assert.equal(show(hexes(s.items)), show(step.items), `{label}: the backing array`)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["constructors and with"] = function()
		local a = LongSeq.new()
		assert.truthy(a.ordered and a.size == 0 and #a.items == 32, "16 longs, two halves each")
		assert.equal(#LongSeq.new(5).items, 10)
		local b = LongSeq.new(false, 7)
		assert.truthy(not b.ordered and #b.items == 14)
		local c = LongSeq.new({ 1, 0, 2, 0, 3, 0 })
		assert.truthy(c.ordered and c.size == 3 and #c.items == 6)
		assert.equal(values(c), { "0000000000000001", "0000000000000002", "0000000000000003" })
		local d = LongSeq.new(false, halvesOf({ "09", "08", "07", "06" }), 1, 2)
		assert.equal(values(d), { "0000000000000008", "0000000000000007" })
		assert.truthy(not d.ordered and #d.items == 4)
		b:add(0, 4, 0, 5)
		local copy = LongSeq.new(b)
		assert.equal(values(copy), { "0000000000000004", "0000000000000005" })
		assert.truthy(not copy.ordered and #copy.items == 4, "a copy has room for its values alone")
		assert.equal(values(LongSeq.with(0, 3, 0xffffffff, 0xffffffff)), { "0000000000000003", "ffffffffffffffff" })
		assert.errors(function()
			LongSeq.with(1, 2, 3)
		end, "is odd")
		assert.errors(function()
			LongSeq.new({ 1, 2, 3 })
		end, "is odd")
	end,

	["add takes one to four longs, as Java's overloads do"] = function()
		local s = LongSeq.new(0)
		s:add(0, 1)
		assert.equal(#s.items, 16, "an empty array grows to 8 longs")
		s:add(0, 2, 0, 3, 0, 4, 0, 5)
		assert.equal(s.size, 5)
		assert.errors(function()
			s:add(1)
		end, "not 1 numbers")
		assert.errors(function()
			s:add(1, 2, 3)
		end, "not 3 numbers")
		assert.errors(function()
			s:add(1, 2, 3, 4, 5, 6, 7, 8, 9, 10)
		end, "not 10 numbers")
		assert.equal(s.size, 5, "a bad add changes nothing")
		-- Size 5 in an array of 8: add of four grows by Java's 1.8 to 9, not 1.75's 8, which wouldn't hold them.
		s:add(0, 6, 0, 7, 0, 8, 0, 9)
		assert.equal(#s.items, 18)
		assert.equal(s.size, 9)
	end,

	["long arithmetic carries between the halves and wraps at 64 bits"] = function()
		local s = LongSeq.with(0, 0xffffffff, 0x7fffffff, 0xffffffff, 0, 3)
		s:incr(0, 0, 1)
		assert.equal(toHex(s:get(0)), "0000000100000000", "the low half carries into the high")
		s:incr(1, 0, 1)
		assert.equal(toHex(s:get(1)), "8000000000000000", "MAX + 1 is MIN")
		s:mul(2, fromHex("5555555555555556"))
		assert.equal(toHex(s:get(2)), "0000000000000002", "3 * 0x5555555555555556 wraps to 2")
		s:sort()
		assert.equal(values(s), { "8000000000000000", "0000000000000002", "0000000100000000" }, "signed")
		assert.equal(
			LongSeq.with(0x7fffffff, 0xffffffff):hashCode(),
			-2147483617,
			"31 + (int)(lo ^ hi), and lo ^ hi is MIN"
		)
	end,

	["pop on an empty LongSeq errors and leaves size at -1, as Java's does"] = function()
		local s = LongSeq.new()
		assert.errors(function()
			s:pop()
		end, "out of bounds")
		assert.equal(s.size, -1)
		assert.errors(function()
			s:add(0, 1)
		end, "out of bounds")
		assert.equal(s.size, 0, "Java's items[size++] counts before it throws")
		s.size = -1
		assert.errors(function()
			s:add(0, 1, 0, 2)
		end, "out of bounds")
		assert.equal(s.size, -1, "Java's add(long, long) throws before it counts")
		assert.errors(function()
			LongSeq.new():peek()
		end, "out of bounds")
		-- With size at -1, Java's resize throws in arraycopy before it replaces the array; new long[-1] in shrink
		-- throws before that.
		local r = LongSeq.new(0)
		assert.errors(function()
			r:pop()
		end, "out of bounds")
		assert.errors(function()
			r:add(0, 1, 0, 2)
		end, "arraycopy: length -1 is negative")
		assert.equal(#r.items, 0, "the array stays as it was")
		assert.errors(function()
			r:ensureCapacity(5)
		end, "arraycopy: length -1 is negative")
		assert.errors(function()
			r:setSize(3)
		end, "arraycopy: length -1 is negative")
		assert.equal(r.size, -1, "setSize throws before it sets the size")
		assert.errors(function()
			r:shrink()
		end, "NegativeArraySizeException: -1")
		assert.equal(#r.items, 0)
		assert.errors(function()
			LongSeq.new():first()
		end, "Array is empty.")
		local hi, lo = LongSeq.new():random()
		assert.truthy(hi == 0 and lo == 0, "random on an empty LongSeq is 0")
		-- After a failed pop, Java's toString writes items[0] before it looks at size again, and addAll's arraycopy
		-- refuses a negative destination even for no longs.
		local t = LongSeq.with(0, 5, 0, 6)
		t:clear()
		assert.errors(function()
			t:pop()
		end, "out of bounds")
		assert.equal(t:toString(), "[5]")
		assert.equal(t:toString(";"), "5")
		assert.errors(function()
			t:addAll({})
		end, "out of bounds")
		assert.errors(function()
			t:addAll({ 7, 0 })
		end, "out of bounds")
		assert.equal(t.size, -1)
		assert.equal(values(LongSeq.new(t.items)), { "0000000000000005", "0000000000000006" }, "nothing written")
		local empty = LongSeq.new(0)
		assert.errors(function()
			empty:pop()
		end, "out of bounds")
		assert.errors(function()
			empty:toString()
		end, "Index 0 out of bounds for length 0")
	end,

	["negative indices error without changing anything"] = function()
		local s = LongSeq.with(0, 1, 0, 2, 0, 3)
		for _, f in
			{
				function()
					s:get(-1)
				end,
				function()
					s:set(-1, 0, 0)
				end,
				function()
					s:incr(-1, 0, 1)
				end,
				function()
					s:mul(-1, 0, 2)
				end,
				function()
					s:swap(0, -1)
				end,
				function()
					s:removeIndex(-1)
				end,
				function()
					s:removeRange(-1, 1)
				end,
				function()
					s:insert(-1, 0, 9)
				end,
			}
		do
			assert.errors(f, "out of bounds for length")
			assert.equal(values(s), { "0000000000000001", "0000000000000002", "0000000000000003" })
		end
		assert.equal(#s.items, 16, "insert grew the array to 8 longs before it threw, as Java's does")
	end,

	["lastIndexOf takes a char, compared with each long as Java widens it"] = function()
		local s = LongSeq.with(0, 65, 1, 65, 0, 65, 0xffffffff, 0xffffffff)
		assert.equal(s:lastIndexOf(65), 2)
		assert.equal(s:indexOf(1, 65), 1)
		assert.equal(s:lastIndexOf(0xffff), -1, "a char is never negative")
		assert.equal(s:indexOf(0xffffffff, 0xffffffff), 3)
	end,

	["toString in decimal, toArray, and a LongSeq as Obj sees it"] = function()
		local s = LongSeq.with(0, 1, 0x80000000, 0, 0xffffffff, 0xfffffffe)
		assert.equal(s:toString(), "[1, -9223372036854775808, -2]")
		assert.equal(Obj.toString(s), "[1, -9223372036854775808, -2]")
		assert.equal(s:toString("|"), "1|-9223372036854775808|-2")
		assert.equal(tostring(LongSeq.new()), "[]")
		assert.equal(LongSeq.new():toString(","), "")
		local array = s:toArray()
		array[1] = 9
		assert.equal(toHex(s:get(0)), "0000000000000001", "toArray copies")
		assert.equal(Obj.hashCode(LongSeq.with(0, 1, 0, 2)), 994, "31 * (31 + 1) + 2")
		assert.truthy(Obj.equals(LongSeq.with(0, 1, 0, 2), LongSeq.with(0, 1, 0, 2)))
		assert.truthy(not Obj.equals(LongSeq.with(0, 1, 0, 2), LongSeq.with(0, 1, 1, 2)), "the high half counts")
		assert.truthy(not Obj.equals(LongSeq.with(0, 1, 0, 2), LongSeq.with(0, 1, 0, 2, 0, 3)))
		assert.truthy(not Obj.equals(LongSeq.with(0, 1), LongSeq.new(false, { 1, 0 }, 0, 1)))
		assert.truthy(not LongSeq.new(false, { 1, 0 }, 0, 1):equals(LongSeq.with(0, 1)), "an unordered one, either way")
		local u = LongSeq.new(false, 4)
		assert.equal(u:hashCode(), Obj.identityHashCode(u), "unordered hashes by identity")
		assert.truthy(not u:equals(LongSeq.new(false, 4)) and u:equals(u))
		assert.truthy(LongSeq.instanceOf(u) and not LongSeq.instanceOf({}))
	end,

	["addAll checks its range"] = function()
		local s = LongSeq.new()
		assert.errors(function()
			s:addAll(LongSeq.with(0, 1, 0, 2), 1, 2)
		end, "offset + length must be <= size: 1 + 2 <= 2")
		assert.errors(function()
			s:addAll({ 1, 0, 2, 0 }, 1, 2)
		end, "out of bounds")
		s:addAll(LongSeq.with(0, 1, 0, 2, 0, 3), 1, 2)
		s:addAll(halvesOf({ "07", "08", "09" }), 2, 1)
		assert.equal(values(s), { "0000000000000002", "0000000000000003", "0000000000000009" })
		s:addAll(s)
		assert.equal(#values(s), 6, "a LongSeq can add itself")
		assert.equal(values(s)[4], "0000000000000002")
	end,
}
