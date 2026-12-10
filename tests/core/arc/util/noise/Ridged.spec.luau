--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Ridged and the VectorTable it reads (src/core/arc/util/noise/). Arc has no test of its own for them, so: the
-- values Arc's Ridged gave (the ridged list of data/upstream/vectors/noise.json, from tools/extract/Vectors.java),
-- replayed against the port, each the same number to the bit, its package-private helpers included.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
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
