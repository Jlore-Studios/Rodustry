--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Noise (src/core/arc/util/noise/Noise.luau). Arc's NoiseTest only times it, so: the values Arc's Noise gave
-- (the noise list of data/upstream/vectors/noise.json, from tools/extract/Vectors.java), replayed against the port,
-- each the same number to the bit: with its tables seeded as Java's start, reseeded, and seeded back.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
local Noise = require("../../../../../src/core/arc/util/noise/Noise")

local vectors = json.decode(fs.readFile("data/upstream/vectors/noise.json"))

return {
	["every function gives Java's value, under each seed"] = function()
		local failures, covered = calls.replay(Noise, vectors.noise, {
			hooks = {
				["@seed"] = function(seed: number)
					Noise.setSeed(seed)
				end,
			},
		})
		assert.equal(#failures, 0, calls.summary(failures))
		local missing = {}
		for name in Noise do
			if not covered[name] and name ~= "setSeed" then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Noise functions the vectors never call")
	end,
}
