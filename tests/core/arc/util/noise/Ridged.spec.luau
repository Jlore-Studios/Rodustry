--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Ridged and the VectorTable it reads (src/core/arc/util/noise/). Arc has no test of its own for them, so: the
-- values Arc's Ridged gave (the ridged list of data/upstream/vectors/noise.json, from tools/extract/Vectors.java),
-- replayed against the port, each the same number to the bit, its package-private helpers included.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
local Num = require("../../../../../src/core/java/Num")
local Rand = require("../../../../../src/core/arc/math/Rand")
local Ridged = require("../../../../../src/core/arc/util/noise/Ridged")
local VectorTable = require("../../../../../src/core/arc/util/noise/VectorTable")

local vectors = json.decode(fs.readFile("data/upstream/vectors/noise.json"))

return {
	["every function gives Java's value"] = function()
		local failures, covered = calls.replay(Ridged, vectors.ridged)
		assert.equal(#failures, 0, calls.summary(failures))
		local missing = {}
		for name, value in Ridged do
			if type(value) == "function" and not covered[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Ridged functions the vectors never call")
	end,

	["noise3d is what its small functions make of it, near and far"] = function()
		local rand = Rand.new(11)
		local gradient, lerp, scurve5 = Ridged.gradientNoise3D, Ridged.lerp, Ridged.scurve5
		-- An octave as Java has it: the eight vertices of the cube around the point, one after the other.
		local function octave(x: number, y: number, z: number, seed: number): number
			x, y, z = Ridged.range(x), Ridged.range(y), Ridged.range(z)
			local function corner(n: number): number
				return if n > 0 then Num.toInt(n) else Num.toInt(n) - 1
			end
			local x0, y0, z0 = corner(x), corner(y), corner(z)
			local xs, ys, zs = scurve5(x - x0), scurve5(y - y0), scurve5(z - z0)
			local function side(iz: number): number
				local function edge(iy: number): number
					return lerp(gradient(x, y, z, x0, iy, iz, seed), gradient(x, y, z, x0 + 1, iy, iz, seed), xs)
				end
				return lerp(edge(y0), edge(y0 + 1), ys)
			end
			return lerp(side(z0), side(z0 + 1), zs)
		end
		-- noise3d works them out in place within a million of 0.
		local reach = { 1, 40, 5000, 9e5, 3e6, 5e8 }
		for i = 1, 3000 do
			local far = reach[i % #reach + 1]
			local x, y, z = rand:range(far), rand:range(far), rand:range(far)
			if i % 7 == 0 then
				-- Whole coordinates, where Java's corner is one lower for those that aren't positive.
				x, y, z = Num.toInt(x), Num.toInt(y), if i % 14 == 0 then 0 else Num.toInt(z)
			end
			local seed = if i % 3 == 0 then i else rand:nextInt()
			local octaves, frequency = i % 4 + 1, if i % 5 == 0 then 1 else 0.37
			local value, weight, scale = 0, 1, 1
			local at = frequency
			for o = 0, octaves - 1 do
				local signal = 1 - math.abs(octave(x * at, y * at, z * at, bit32.band(Num.int32(seed + o), 0x7fffffff)))
				signal = signal * signal * weight
				weight = math.clamp(signal * 2, 0, 1)
				value += signal * scale
				scale *= 0.5
				at *= 2
			end
			assert.equal(
				Ridged.noise3d(seed, x, y, z, octaves, frequency),
				Num.f32(value * 1.25 - 1),
				`{seed}: {x}, {y}, {z}, {octaves} octaves`
			)
		end
	end,

	["the constants and the vector table are Java's"] = function()
		assert.equal(Ridged.X_NOISE_GEN, 1619)
		assert.equal(Ridged.Y_NOISE_GEN, 31337)
		assert.equal(Ridged.Z_NOISE_GEN, 6971)
		assert.equal(Ridged.SEED_NOISE_GEN, 1013)
		assert.equal(Ridged.SHIFT_NOISE_GEN, 8)
		assert.equal(Ridged.quality, 2)
		-- 256 vectors of three, and the one number more Java's array ends with.
		assert.equal(#VectorTable.randomVectors, 769)
		assert.equal(VectorTable.randomVectors[769], 0)
	end,
}
