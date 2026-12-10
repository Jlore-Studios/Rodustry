--!strict
-- Rodustry: derived from Arc arc-core/test/math/NoiseTest.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: a seeded Rand for Math.random; os.clock and print for Time and Log.

-- Java's test only times the two noises, so it passes unless one errors. Math.random is unseeded, and the port's
-- tests draw from a seeded Rand instead, so a failure repeats. Arc's Time.mark and Log.info read the clock and write
-- to the log: the test reads os.clock and prints.
local Noise = require("../../../../src/core/arc/util/noise/Noise")
local Rand = require("../../../../src/core/arc/math/Rand")
local Simplex = require("../../../../src/core/arc/util/noise/Simplex")

return {
	perfcomp = function()
		local iterations = 1000000
		local random = Rand.new(7)

		for _ = 1, iterations do
			Simplex.raw2d(1, random:nextDouble(), random:nextDouble())
			Noise.rawNoise(random:nextDouble(), random:nextDouble())
		end

		local mark = os.clock()

		for _ = 1, iterations do
			Noise.rawNoise(random:nextDouble(), random:nextDouble())
		end

		print(`Perlin: {(os.clock() - mark) * 1000}`)

		mark = os.clock()

		for _ = 1, iterations do
			Simplex.raw2d(1, random:nextDouble(), random:nextDouble())
		end

		print(`Simplex: {(os.clock() - mark) * 1000}`)
	end,
}
