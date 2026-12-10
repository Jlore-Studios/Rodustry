--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's FloatSeq (src/core/arc/struct/FloatSeq.luau). Arc has no test of its own for it, so: 24 scripts of random
-- operations that Arc's FloatSeq ran (data/upstream/vectors/floatseq.json, from tools/extract/Vectors.java), replayed
-- op by op, each result, the size, and the whole backing array after it (what Java leaves past size too) held to
-- Java's bit for bit; then what the scripts don't reach, against Java's documented behavior. The scripts write each
-- float as its bits. A NaN's bits other than its being a NaN are not compared: Java keeps a NaN's payload and Rodustry
-- doesn't promise to.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Num = require("../../../../src/core/java/Num")
local Obj = require("../../../../src/core/java/Obj")
local FloatSeq = require("../../../../src/core/arc/struct/FloatSeq")

local vectors = json.decode(fs.readFile("data/upstream/vectors/floatseq.json"))

local scratch = buffer.create(4)

local function fromBits(bits: number): number
	buffer.writeu32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end

-- A float's bits, as the scripts write them, or "NaN".
local function bitsOf(x: number): any
	if x ~= x then
		return "NaN"
	end
	buffer.writef32(scratch, 0, x)
	return buffer.readu32(scratch, 0)
end

local function canonical(bits: any): any
	return if type(bits) == "number" and fromBits(bits) ~= fromBits(bits) then "NaN" else bits
end

local function show(xs: { any }): string
	local parts = {}
	for k, x in xs do
		parts[k] = tostring(x)
	end
	return table.concat(parts, ", ")
end

-- Which of each op's arguments are floats; the rest are ints.
local FLOAT_ARGS: { [string]: { [number]: boolean } } = {
	add = { true },
	add2 = { true, true },
	add3 = { true, true, true },
	add4 = { true, true, true, true },
	addAllSeq = { true, true },
	set = { false, true },
	incr = { false, true },
	mul = { false, true },
	insert = { false, true },
	contains = { true },
	indexOf = { true },
	lastIndexOf = { true },
	removeValue = { true },
	removeAll = { true, true },
	equalsCopy = { true },
}

-- The ops whose result is a float.
local FLOAT_RESULT =
	{ get = true, removeIndex = true, pop = true, peek = true, first = true, random = true, sum = true }

-- One op of a script, as Vectors.floatSeq() ran it. Returns its result, or nil for none.
local function run(s: FloatSeq.FloatSeq, op: string, a: { any }): any
	if op == "add" then
		s:add(a[1])
	elseif op == "add2" then
		s:add(a[1], a[2])
	elseif op == "add3" then
		s:add(a[1], a[2], a[3])
	elseif op == "add4" then
		s:add(a[1], a[2], a[3], a[4])
	elseif op == "addAllArray" then
		s:addAll(a)
	elseif op == "addAllRange" then
		s:addAll({ 4, 5.5, 6, -7, 8.25 }, a[1], a[2])
	elseif op == "addAllSeq" then
		s:addAll(FloatSeq.with(a[1], a[2]))
	elseif op == "get" then
		return s:get(a[1])
	elseif op == "set" then
		s:set(a[1], a[2])
	elseif op == "incr" then
		s:incr(a[1], a[2])
	elseif op == "mul" then
		s:mul(a[1], a[2])
	elseif op == "insert" then
		s:insert(a[1], a[2])
	elseif op == "swap" then
		s:swap(a[1], a[2])
	elseif op == "contains" then
		return s:contains(a[1])
	elseif op == "indexOf" then
		return s:indexOf(a[1])
	elseif op == "lastIndexOf" then
		return s:lastIndexOf(a[1])
	elseif op == "removeValue" then
		return s:removeValue(a[1])
	elseif op == "removeIndex" then
		return s:removeIndex(a[1])
	elseif op == "removeRange" then
		s:removeRange(a[1], a[2])
	elseif op == "removeAll" then
		return s:removeAll(FloatSeq.with(a[1], a[2]))
	elseif op == "pop" then
		return if s.size > 0 then s:pop() else nil
	elseif op == "peek" then
		return if s.size > 0 then s:peek() else nil
	elseif op == "first" then
		return s:first()
	elseif op == "clear" then
		s:clear()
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
		return s:random()
	elseif op == "hashCode" then
		return if s.ordered then s:hashCode() else "identity"
	elseif op == "toString" then
		return `{s:toString()}|{s:toString("; ")}`
	elseif op == "sum" then
		return s:sum()
	elseif op == "toVec2Array" then
		local out = {}
		for _, p in s:toVec2Array() do
			table.insert(out, `{p};`)
		end
		return table.concat(out)
	elseif op == "equalsCopy" then
		local copy = FloatSeq.new(s)
		if copy.size > 0 then
			copy:set(0, a[1])
		end
		return `{s:equals(copy)}|{copy:equals(s)}|{s:equals(s)}|{s:equals(copy, 1)}|{copy:equals(s, 0.5)}`
	else
		error(`floatseq.json: no op {op}`)
	end
	return nil
end

local function values(s: FloatSeq.FloatSeq): { number }
	return s:toArray()
end

return {
	["floatseq.json: every op of every script, result, size and backing array, as Arc's FloatSeq"] = function()
		local ran = 0
		for _, script in vectors.scripts do
			Mathf.rand:setSeed(script.seed)
			local s = FloatSeq.new(script.ordered, 4)
			for n, step in script.steps do
				local floats = FLOAT_ARGS[step.op] or {}
				local args = {}
				for k, x in step.args do
					args[k] = if step.op == "addAllArray" or floats[k] then fromBits(x) else x
				end
				local label = `script {script.seed} step {n} {step.op}({show(step.args)})`
				local ok, result = pcall(run, s, step.op, args)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
				else
					assert.truthy(ok, `{label}: {result}`)
					if FLOAT_RESULT[step.op] and result ~= nil then
						assert.equal(bitsOf(result), canonical(step.result), label)
					else
						assert.equal(result, step.result, label)
					end
				end
				assert.equal(s.size, step.size, `{label}: size`)
				local items, expected = {}, {}
				for k, x in s.items do
					items[k] = bitsOf(x)
				end
				for k, bits in step.items do
					expected[k] = canonical(bits)
				end
				assert.equal(show(items), show(expected), `{label}: the backing array`)
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
	end,

	["values are floats, rounded as they are stored and at every step"] = function()
		local s = FloatSeq.with(0.1, 16777216)
		assert.equal(s:get(0), Num.f32(0.1))
		assert.truthy(s:contains(0.1) and s:indexOf(0.1) == 0, "a double argument is rounded as Java's float parameter")
		s:incr(1, 1)
		assert.equal(s:get(1), 16777216, "2^24 + 1 rounds back to 2^24")
		s:mul(0, 3)
		assert.equal(s:get(0), Num.f32(Num.f32(0.1) * 3))
		assert.equal(FloatSeq.with(16777216, 1, 1):sum(), 16777216, "each step rounds")
		s:addAll({ 0.2 }, 0, 1)
		s:insert(0, 0.3)
		s:set(1, 0.4)
		assert.equal(values(s), { Num.f32(0.3), Num.f32(0.4), 16777216, Num.f32(0.2) })
		local t = FloatSeq.new()
		t:add(0.1)
		t:add(0.2, 0.3)
		t:add(0.4, 0.5, 0.6)
		t:add(0.7, 0.8, 0.9, 1.1)
		for i, x in values(t) do
			assert.equal(x, Num.f32(x), `add stores value {i} as a float`)
		end
	end,

	["sort puts -0 before 0 and NaN last, and equality is Java's float =="] = function()
		local s = FloatSeq.with(0, 0 / 0, -0.0, 1, -math.huge, -1)
		s:sort()
		local sorted = values(s)
		assert.equal(sorted[1], -math.huge)
		assert.equal(sorted[2], -1)
		assert.truthy(sorted[3] == 0 and 1 / sorted[3] < 0, "-0 first")
		assert.truthy(sorted[4] == 0 and 1 / sorted[4] > 0)
		assert.equal(sorted[5], 1)
		assert.truthy(sorted[6] ~= sorted[6], "NaN last")
		assert.truthy(not s:contains(0 / 0), "NaN equals nothing")
		assert.equal(s:indexOf(0), 2, "0 == -0")
		assert.truthy(not FloatSeq.with(0 / 0):equals(FloatSeq.with(0 / 0)))
		assert.truthy(FloatSeq.with(0 / 0):equals(FloatSeq.with(1), 0.5), "Java's epsilon check lets NaN through")
		assert.truthy(FloatSeq.with(1, 2):equals(FloatSeq.with(1.25, 2), 0.25))
		assert.truthy(not FloatSeq.with(1, 2):equals(FloatSeq.with(1.25, 2), 0.2))
	end,

	["hashCode, toString and toVec2Array"] = function()
		assert.equal(FloatSeq.with(1, -0.0):hashCode(), Num.int32((31 + 0x3f800000) * 31 + Num.floatToIntBits(-0.0)))
		assert.equal(FloatSeq.with(0 / 0):hashCode(), 31 + 0x7fc00000, "every NaN hashes as Java's one NaN")
		assert.equal(Obj.toString(FloatSeq.with(1, 2.5, 1e10)), "[1.0, 2.5, 1.0E10]")
		assert.equal(FloatSeq.with(1, 2):toString(" "), "1.0 2.0")
		assert.equal(tostring(FloatSeq.new()), "[]")
		local u = FloatSeq.new(false, 4)
		assert.equal(u:hashCode(), Obj.identityHashCode(u), "unordered hashes by identity")
		local points = FloatSeq.with(1, 2, 3, 4):toVec2Array()
		assert.equal(points.size, 2)
		assert.equal(tostring(points:get(1)), "(3.0,4.0)")
		local odd = FloatSeq.new()
		odd:add(5, 6, 7)
		odd:truncate(1)
		assert.equal(tostring(odd:toVec2Array():get(0)), "(5.0,6.0)", "an odd size reads one past it, as Java does")
		assert.errors(function()
			FloatSeq.with(1):toVec2Array()
		end, "out of bounds")
	end,

	["pop on an empty FloatSeq errors and leaves size at -1, as Java's does"] = function()
		local s = FloatSeq.new()
		assert.errors(function()
			s:pop()
		end, "out of bounds")
		assert.equal(s.size, -1)
		assert.errors(function()
			s:add(1, 2)
		end, "out of bounds")
		assert.equal(s.size, -1)
		assert.errors(function()
			FloatSeq.new():first()
		end, "Array is empty.")
		-- With size at -1, Java's resize throws in arraycopy before it replaces the array; new float[-1] in shrink
		-- throws before that.
		local r = FloatSeq.new(0)
		assert.errors(function()
			r:pop()
		end, "out of bounds")
		assert.errors(function()
			r:add(1, 2)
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
	end,
}
