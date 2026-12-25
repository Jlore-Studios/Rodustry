--!strict
-- Rodustry: original file (GPL-3.0).
-- The exact Rand (src/core/arc/math/Rand.luau) against sequences Arc's Rand wrote for the same seeds
-- (data/upstream/vectors/rand.json, from tools/extract/Vectors.java): every long, int, float, double and helper.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Long = require("../../../../src/core/java/Long")
local Num = require("../../../../src/core/java/Num")
local Rand = require("../../../../src/core/arc/math/Rand")

local vectors = json.decode(fs.readFile("data/upstream/vectors/rand.json"))

local function seeded(entry: any): Rand.Rand
	local r = Rand.new()
	r:setSeedLong(Long.fromHex(entry.seed))
	return r
end

local function state(r: Rand.Rand): { string }
	return { Long.toHex(r:getState(0)), Long.toHex(r:getState(1)) }
end

local function f32s(values: { number }): { number }
	local out = {}
	for i, v in values do
		out[i] = Num.f32(v)
	end
	return out
end

return {
	["setSeed hashes the seed into Java's state"] = function()
		for _, entry in vectors.seeds do
			assert.equal(state(seeded(entry)), entry.state, `seed {entry.seed}`)
		end
	end,

	["nextLong is Java's sequence"] = function()
		for _, entry in vectors.seeds do
			local r = seeded(entry)
			local got = {}
			for i = 1, #entry.nextLong do
				got[i] = Long.toHex(r:nextLong())
			end
			assert.equal(got, entry.nextLong, `seed {entry.seed}`)
		end
	end,

	["nextInt, bounded or not, is Java's sequence"] = function()
		for _, entry in vectors.seeds do
			local r = seeded(entry)
			local got = {}
			for i = 1, #entry.nextInt do
				got[i] = r:nextInt()
			end
			assert.equal(got, entry.nextInt, `nextInt(), seed {entry.seed}`)

			r = seeded(entry)
			for _, pair in entry.nextIntBounded do
				local bound, expected = pair[1], pair[2]
				local values = {}
				for i = 1, #expected do
					values[i] = r:nextInt(bound)
				end
				assert.equal(values, expected, `nextInt({bound}), seed {entry.seed}`)
			end
		end
	end,

	["nextFloat, nextDouble and nextBoolean are Java's sequences"] = function()
		for _, entry in vectors.seeds do
			local r = seeded(entry)
			local floats = {}
			for i = 1, #entry.nextFloat do
				floats[i] = r:nextFloat()
			end
			assert.equal(floats, f32s(entry.nextFloat), `nextFloat, seed {entry.seed}`)

			r = seeded(entry)
			local doubles = {}
			for i = 1, #entry.nextDouble do
				doubles[i] = r:nextDouble()
			end
			assert.equal(doubles, entry.nextDouble, `nextDouble, seed {entry.seed}`)

			r = seeded(entry)
			local bools = {}
			for i = 1, #entry.nextBoolean do
				bools[i] = r:nextBoolean()
			end
			assert.equal(bools, entry.nextBoolean, `nextBoolean, seed {entry.seed}`)
		end
	end,

	["the helpers match Java's, call for call"] = function()
		for _, entry in vectors.seeds do
			local h = entry.helpers
			local r = seeded(entry)
			local label = `seed {entry.seed}`
			assert.equal({ r:range(5), r:range(Num.f32(0.3)), r:range(1000) }, f32s(h.range), `range, {label}`)
			assert.equal({ r:random(5), r:random(Num.f32(0.3)), r:random(1000) }, f32s(h.random), `random, {label}`)
			assert.equal(
				{ r:random(-2, 7.5), r:random(10, 10.5), r:random(0, 1) },
				f32s(h.randomMinMax),
				`random(min, max), {label}`
			)
			assert.equal({ r:randomInt(9), r:randomInt(0), r:randomInt(1000) }, h.randomInt, `randomInt, {label}`)
			assert.equal(
				{ r:randomInt(-5, 5), r:randomInt(3, 3), r:randomInt(10, 2) },
				h.randomIntMinMax,
				`randomInt(min, max), {label}`
			)
			assert.equal({ r:rangeInt(4), r:rangeInt(0), r:rangeInt(100) }, h.rangeInt, `rangeInt, {label}`)
			assert.equal({ r:chance(0.5), r:chance(0.01), r:chance(0.99) }, h.chance, `chance, {label}`)
			local bytes = buffer.create(13)
			r:nextBytes(bytes)
			local got = {}
			for i = 0, 12 do
				got[i + 1] = buffer.readu8(bytes, i)
			end
			assert.equal(got, h.nextBytes13, `nextBytes, {label}`)
			assert.equal(state(r), h.after, `state after, {label}`)
		end
	end,

	["setSeed with a number is setSeedLong of its long, and Rand.new() is Java's new Rand(0)"] = function()
		local a, b = Rand.new(-987654321), Rand.new()
		b:setSeedLong(Long.fromNumber(-987654321))
		assert.equal(state(a), state(b))
		assert.equal(state(Rand.new()), state(Rand.new(0)))
	end,

	["setState and fromState restore a sequence"] = function()
		local r = Rand.new(42)
		r:nextLong()
		local s0hi, s0lo = r:getState(0)
		local s1hi, s1lo = r:getState(1)
		local copy = Rand.fromState(s0hi, s0lo, s1hi, s1lo)
		assert.equal(Long.toHex(copy:nextLong()), Long.toHex(r:nextLong()))
	end,

	["nextFloatBelow says what nextFloat would be, and takes it only if it isn't below"] = function()
		local plain, short, below = Rand.new(7), Rand.new(7), 0
		for i = 1, 20000 do
			local limit = if i % 3 == 0 then 0.5 else i % 100 / 1000
			local before = state(plain)
			if plain:nextFloat() < limit then
				below += 1
				assert.equal(short:nextFloatBelow(limit), true)
				assert.equal(state(short), before)
				short:nextFloat()
			else
				assert.equal(short:nextFloatBelow(limit), false)
			end
			assert.equal(state(short), state(plain))
		end
		assert.truthy(below > 3000, `{below}`)
		-- at the very number
		local value = Rand.new(9):nextFloat()
		assert.equal(Rand.new(9):nextFloatBelow(value), false)
		assert.equal(Rand.new(9):nextFloatBelow(value + 1e-9), true)
	end,
}
