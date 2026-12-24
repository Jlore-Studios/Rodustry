--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Simplex (src/core/arc/util/noise/Simplex.luau). Arc's NoiseTest only times it, so: the values Arc's Simplex
-- gave (the simplex list of data/upstream/vectors/noise.json, from tools/extract/Vectors.java), replayed against the
-- port, each the same number to the bit, its package-private helpers included.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
local Num = require("../../../../../src/core/java/Num")
local Rand = require("../../../../../src/core/arc/math/Rand")
local Simplex = require("../../../../../src/core/arc/util/noise/Simplex")

local vectors = json.decode(fs.readFile("data/upstream/vectors/noise.json"))

-- The tables are data the functions read, not functions.
local TABLES = { grad3 = true, grad4 = true, simplex = true }

return {
	["every function gives Java's value"] = function()
		local failures, covered = calls.replay(Simplex, vectors.simplex)
		assert.equal(#failures, 0, calls.summary(failures))
		local missing = {}
		for name in Simplex do
			if not covered[name] and not TABLES[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Simplex functions the vectors never call")
	end,

	["noise3d is the sum of raw3d's octaves, for many seeds, near and far"] = function()
		local rand = Rand.new(7)
		local reach = { 1, 60, 5000, 9e7, 4e8 }
		-- More seeds than it keeps the tables of, and some of them again later.
		for i = 1, 4000 do
			local far = reach[i % #reach + 1]
			local x, y, z = rand:range(far), rand:range(far), rand:range(far)
			if i % 7 == 0 then
				x, y, z = Num.toInt(x), Num.toInt(y), if i % 14 == 0 then 0 else Num.toInt(z)
			end
			local seed = if i % 3 == 0 then rand:nextInt() else i % 150
			local octaves, falloff, scale = i % 5 + 1, 0.6, if i % 4 == 0 then 1 else 0.3
			local total, amplitude, most, at = 0, 1, 0, scale
			for _ = 1, octaves do
				total += (Simplex.raw3d(seed, x * at, y * at, z * at) + 1) / 2 * amplitude
				at *= 2
				most += amplitude
				amplitude *= falloff
			end
			assert.equal(
				Simplex.noise3d(seed, octaves, falloff, scale, x, y, z),
				Num.f32(total / most),
				`{seed}: {x}, {y}, {z}, {octaves} octaves`
			)
		end
	end,

	["raw3d stays well inside of -1 to 1, so that noise3d is never below 0"] = function()
		-- SerpuloPlanetGenerator leaves out a term that would count only if a height weren't a number: one is, where the
		-- noise it takes a root of isn't negative.
		local rand = Rand.new(5)
		for _ = 1, 100000 do
			local value = Simplex.raw3d(rand:randomInt(20), rand:range(200), rand:range(200), rand:range(200))
			assert.truthy(value > -0.99 and value < 0.99, tostring(value))
		end
	end,

	["the tables have Java's shapes"] = function()
		assert.equal(#Simplex.grad3, 12)
		assert.equal(#Simplex.grad4, 32)
		assert.equal(#Simplex.simplex, 64)
		for _, row in Simplex.simplex do
			assert.equal(#row, 4)
		end
	end,
}
