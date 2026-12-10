--!strict
-- Rodustry: original file (GPL-3.0).
-- java.util.Random (src/core/java/JavaRandom.luau): each seed's draws as Java made them (the random list of
-- data/upstream/vectors/noise.json, from tools/extract/Vectors.java), the doubles to the bit and the longs whole.

local fs = require("@lune/fs")
local assert = require("../../assert")
local calls = require("../../calls")
local json = require("../../../tools/json")
local JavaRandom = require("../../../src/core/java/JavaRandom")

local vectors = json.decode(fs.readFile("data/upstream/vectors/noise.json"))

-- "@seed" starts a new generator; nextDouble and nextLong draw from the latest.
local current = JavaRandom.new(0, 0)
local module = {
	nextDouble = function(): number
		return current:nextDouble()
	end,
	nextLong = function(): (number, number)
		return current:nextLong()
	end,
}

return {
	["each seed draws Java's doubles and longs"] = function()
		local failures, covered = calls.replay(module, vectors.random, {
			hooks = {
				["@seed"] = function(hi: number, lo: number)
					current = JavaRandom.new(hi, lo)
				end,
			},
		})
		assert.equal(#failures, 0, calls.summary(failures))
		assert.truthy(covered.nextDouble and covered.nextLong)
	end,

	["an int seed widens as Java's does"] = function()
		for _, seed in { 0, 1, -1, 100, -2147483648, 2147483647 } do
			local a = JavaRandom.fromInt(seed)
			local b = JavaRandom.new(if seed < 0 then 0xffffffff else 0, seed % 4294967296)
			for _ = 1, 4 do
				assert.equal(a:nextDouble(), b:nextDouble())
			end
		end
	end,
}
