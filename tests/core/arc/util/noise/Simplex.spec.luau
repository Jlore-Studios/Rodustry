--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Simplex (src/core/arc/util/noise/Simplex.luau). Arc's NoiseTest only times it, so: the values Arc's Simplex
-- gave (the simplex list of data/upstream/vectors/noise.json, from tools/extract/Vectors.java), replayed against the
-- port, each the same number to the bit, its package-private helpers included.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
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

	["the tables have Java's shapes"] = function()
		assert.equal(#Simplex.grad3, 12)
		assert.equal(#Simplex.grad4, 32)
		assert.equal(#Simplex.simplex, 64)
		for _, row in Simplex.simplex do
			assert.equal(#row, 4)
		end
	end,
}
