--!strict
-- Rodustry: original file (GPL-3.0).
-- Env (src/core/world/meta/Env.luau) against Env.java: the eight flags and the any/none masks.

local assert = require("../../../assert")
local Env = require("../../../../src/core/world/meta/Env")

return {
	["the flags are Java's single bits, any is -1 and none is 0"] = function()
		assert.equal(Env.terrestrial, 1)
		assert.equal(Env.space, 2)
		assert.equal(Env.underwater, 4)
		assert.equal(Env.spores, 8)
		assert.equal(Env.scorching, 16)
		assert.equal(Env.groundOil, 32)
		assert.equal(Env.groundWater, 64)
		assert.equal(Env.oxygen, 128)
		assert.equal(Env.any, -1)
		assert.equal(Env.none, 0)
	end,
}
