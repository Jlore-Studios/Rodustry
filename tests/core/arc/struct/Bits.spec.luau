--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Bits (src/core/arc/struct/Bits.luau). Arc's BitsTest (tests/upstream/arc/utils/) checks four things; this
-- holds the rest to Java: 24 scripts of random operations on two Bits that Arc's Bits ran
-- (data/upstream/vectors/bits.json, from tools/extract/Vectors.java), each op's result and both word arrays after it,
-- with indices at the edges of words, past the end and negative. Then what the scripts don't reach.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Bits = require("../../../../src/core/arc/struct/Bits")
local Obj = require("../../../../src/core/java/Obj")

local vectors = json.decode(fs.readFile("data/upstream/vectors/bits.json"))

-- A Bits's words as Java's longs, each 16 hex digits.
local function words(b: Bits.Bits): { string }
	local out = {}
	for w = 0, #b.bits // 2 - 1 do
		table.insert(out, string.format("%08x%08x", b.bits[2 * w + 2], b.bits[2 * w + 1]))
	end
	return out
end

local function newBits(size: number): Bits.Bits
	return if size < 0 then Bits.new() else Bits.new(size)
end

-- One op of a script, as Vectors.bits() ran it, on both[target + 1]. Returns its result, or nil for none.
local function run(both: { Bits.Bits }, target: number, op: string, a: { number }): any
	local s, o = both[target + 1], both[2 - target]
	if op == "set" then
		s:set(a[1])
	elseif op == "setRange" then
		s:set(a[1], a[2])
	elseif op == "setBool" then
		s:setBool(a[1], a[2] == 1)
	elseif op == "clear" then
		s:clear(a[1])
	elseif op == "clearAll" then
		s:clear()
	elseif op == "get" then
		return s:get(a[1])
	elseif op == "getAndClear" then
		return s:getAndClear(a[1])
	elseif op == "getAndSet" then
		return s:getAndSet(a[1])
	elseif op == "flip" then
		s:flip(a[1])
	elseif op == "numBits" then
		return s:numBits()
	elseif op == "length" then
		return s:length()
	elseif op == "isEmpty" then
		return s:isEmpty()
	elseif op == "nextSetBit" then
		return s:nextSetBit(a[1])
	elseif op == "nextClearBit" then
		return s:nextClearBit(a[1])
	elseif op == "and" then
		s:andBits(o)
	elseif op == "andNot" then
		s:andNot(o)
	elseif op == "or" then
		s:orBits(o)
	elseif op == "xor" then
		s:xor(o)
	elseif op == "intersects" then
		return s:intersects(o)
	elseif op == "containsAll" then
		return s:containsAll(o)
	elseif op == "hashCode" then
		return s:hashCode()
	elseif op == "equals" then
		return `{s:equals(o)}|{o:equals(s)}|{s:equals(s)}|{s:equals(nil)}`
	elseif op == "setBits" then
		s:setBits(o)
	elseif op == "andSelf" then
		s:andBits(s)
		s:orBits(s)
		return `{s:intersects(s)}|{s:containsAll(s)}`
	elseif op == "xorSelf" then
		s:xor(s)
	elseif op == "new" then
		both[target + 1] = newBits(a[1])
	else
		error(`bits.json: no op {op}`)
	end
	return nil
end

return {
	["bits.json: every op of every script, its result and both word arrays, as Arc's Bits"] = function()
		local ran, errors = 0, 0
		local seen: { [string]: boolean } = {}
		for number, script in vectors.scripts do
			local both = { newBits(script.sizeA), newBits(script.sizeB) }
			for n, step in script.steps do
				local label = `script {number} step {n} {step.op}({table.concat(step.args, ", ")}) on {step.target}`
				local ok, result = pcall(run, both, step.target, step.op, step.args)
				if step.result == "error" then
					assert.truthy(not ok, `{label} throws in Java`)
					errors += 1
				else
					assert.truthy(ok, `{label}: {result}`)
					assert.equal(result, step.result, label)
				end
				assert.equal(words(both[1]), step.a, `{label}: a's words`)
				assert.equal(words(both[2]), step.b, `{label}: b's words`)
				seen[step.op] = true
				ran += 1
			end
		end
		assert.equal(ran, 24 * 80)
		assert.truthy(errors > 0, "some steps throw in Java")
		for _, op in { "setRange", "hashCode", "equals", "or", "xor", "and", "nextClearBit", "getAndSet" } do
			assert.truthy(seen[op], `the scripts run {op}`)
		end
	end,

	["new Bits(nbits) holds nbits >>> 6, plus one, words"] = function()
		assert.equal(#Bits.new().bits, 2)
		assert.equal(#Bits.new(0).bits, 2)
		assert.equal(#Bits.new(63).bits, 2)
		assert.equal(#Bits.new(64).bits, 4)
		assert.equal(#Bits.new(129).bits, 6)
		assert.equal(Bits.new(129):numBits(), 192)
		assert.truthy(Bits.new(129):isEmpty())
	end,

	["bits 31, 32 and 63 sit in the right halves"] = function()
		local b = Bits.new()
		b:set(31)
		b:set(32)
		b:set(63)
		assert.equal(words(b), { "8000000180000000" })
		assert.equal(b:length(), 64)
		assert.equal(b:nextSetBit(0), 31)
		assert.equal(b:nextSetBit(32), 32)
		assert.equal(b:nextSetBit(33), 63)
		assert.equal(b:nextClearBit(31), 33)
		b:flip(32)
		assert.truthy(not b:get(32) and b:get(31) and b:get(63))
		assert.truthy(b:getAndClear(63), "was set")
		assert.truthy(not b:getAndClear(63), "no longer")
		assert.truthy(not b:getAndSet(0), "wasn't set")
		assert.truthy(b:getAndSet(0), "already set")
		assert.equal(b:length(), 32)
	end,

	["set(from, to) fills whole words between, and errors where Java reads past its array"] = function()
		local b = Bits.new()
		b:set(60, 200)
		assert.equal(words(b), { "f000000000000000", "ffffffffffffffff", "ffffffffffffffff", "00000000000000ff" })
		assert.equal(b:length(), 200)
		assert.equal(b:nextClearBit(60), 200)
		local c = Bits.new()
		c:set(5, 5)
		assert.equal(words(c), { "0000000000000000" }, "an empty range")
		local wide = Bits.new(200)
		wide:set(64, 64)
		assert.truthy(
			wide:isEmpty(),
			"from == to sets nothing, even on a word's edge, where to - 1 is in the word before"
		)
		c:set(40, 3)
		assert.equal(words(c), { "0000000000000000" }, "from past to in one word sets nothing")
		assert.errors(function()
			c:set(100, 5)
		end, "Index 1 out of bounds for length 1")
		c:set(0, 128)
		c:set(100, 5)
		assert.equal(words(c), { "ffffffffffffffff", "ffffffffffffffff" }, "with the words there, it ORs both ends")
	end,

	["hashCode errors as Java does when the last word's top bit is set"] = function()
		local b = Bits.new()
		b:set(63)
		assert.errors(function()
			b:hashCode()
		end, "Index 1 out of bounds for length 1")
		b:set(64)
		b:clear(64)
		assert.equal(b:hashCode(), -2147483648, "with a second word there to read, 127 * -2^31 wraps to -2^31")
		local one = Bits.new()
		one:set(0)
		assert.equal(one:hashCode(), 1)
		local high = Bits.new()
		high:set(32)
		assert.equal(high:hashCode(), 1)
		high:set(0)
		assert.equal(high:hashCode(), 0, "lo xor hi")
		local two = Bits.new()
		two:set(64)
		assert.equal(two:hashCode(), 1)
		two:set(0)
		assert.equal(two:hashCode(), 128)
	end,

	["negative indices shift right unsigned, far past the end"] = function()
		local b = Bits.new()
		b:set(0, 64)
		assert.truthy(not b:get(-1))
		assert.truthy(not b:getAndClear(-1))
		b:clear(-1)
		assert.equal(b:nextSetBit(-1), -1)
		assert.equal(b:nextClearBit(-1), 64)
		assert.equal(words(b), { "ffffffffffffffff" })
	end,

	["or and xor grow to one word past the other's; and clears the words past it"] = function()
		local a, b = Bits.new(), Bits.new()
		b:set(130)
		a:orBits(b)
		assert.equal(#a.bits // 2, 4, "b's three words plus one")
		assert.truthy(a:get(130))
		local c = Bits.new()
		c:set(1)
		c:xor(b)
		assert.equal(#c.bits // 2, 4)
		assert.truthy(c:get(1) and c:get(130))
		c:andBits(Bits.new())
		assert.truthy(c:isEmpty())
		assert.equal(#c.bits // 2, 4, "and doesn't shrink")
		local d = Bits.new()
		d:set(1)
		d:set(70)
		local e = Bits.new()
		e:set(70)
		d:andNot(e)
		assert.truthy(d:get(1) and not d:get(70))
		assert.truthy(e:intersects(b) == false and a:intersects(b))
		assert.truthy(a:containsAll(b) and not b:containsAll(d))
	end,

	["equals ignores trailing empty words, needs a Bits, and Obj uses it"] = function()
		local a, b = Bits.new(), Bits.new(300)
		a:set(5)
		b:set(5)
		assert.truthy(a:equals(b) and b:equals(a))
		assert.truthy(Obj.equals(a, b))
		assert.equal(Obj.hashCode(a), a:hashCode())
		assert.truthy(not a:equals(nil) and not a:equals(5) and not a:equals({ bits = { 32, 0 } }))
		b:set(299)
		assert.truthy(not a:equals(b) and not b:equals(a))
		assert.truthy(Bits.instanceOf(a) and not Bits.instanceOf({}) and not Bits.instanceOf(nil))
	end,

	["setBits copies the words both have"] = function()
		local a, b = Bits.new(), Bits.new(200)
		b:set(3)
		b:set(150)
		a:setBits(b)
		assert.equal(words(a), { "0000000000000008" })
		b:setBits(Bits.new())
		assert.truthy(not b:get(3) and b:get(150))
	end,
}
