--!strict
-- Rodustry: original file (GPL-3.0).
-- Layer (src/core/graphics/Layer.luau) against Layer.java: each value, with the float ones rounded to 32 bits as
-- Java's float arithmetic does (30 + 0.1f and the rest), and end under its keyword-safe name.

local assert = require("../../assert")
local Layer = require("../../../src/core/graphics/Layer")
local Num = require("../../../src/core/java/Num")

return {
	["every layer is Java's value"] = function()
		assert.equal(Layer.min, -11)
		assert.equal(Layer.background, -10)
		assert.equal(Layer.floor, 0)
		assert.equal(Layer.scorch, 10)
		assert.equal(Layer.debris, 20)
		assert.equal(Layer.blockUnder, 29.5)
		assert.equal(Layer.block, 30)
		assert.equal(Layer.blockAdditive, 31)
		assert.equal(Layer.blockProp, 32)
		assert.equal(Layer.blockOver, 35)
		assert.equal(Layer.blockBuilding, 40)
		assert.equal(Layer.turret, 50)
		assert.equal(Layer.groundUnit, 60)
		assert.equal(Layer.power, 70)
		assert.equal(Layer.legUnit, 75)
		assert.equal(Layer.darkness, 80)
		assert.equal(Layer.plans, 85)
		assert.equal(Layer.flyingUnitLow, 90)
		assert.equal(Layer.bullet, 100)
		assert.equal(Layer.effect, 110)
		assert.equal(Layer.flyingUnit, 115)
		assert.equal(Layer.overlayUI, 120)
		assert.equal(Layer.buildBeam, 122)
		assert.equal(Layer.shields, 125)
		assert.equal(Layer.weather, 130)
		assert.equal(Layer.light, 140)
		assert.equal(Layer.playerName, 150)
		assert.equal(Layer.fogOfWar, 155)
		assert.equal(Layer.space, 160)
		assert.equal(Layer["end"], 200)
		assert.equal(Layer.endPixeled, 210)
		assert.equal(Layer.max, 220)
	end,

	["the fractional layers are Java's 32-bit floats, not doubles"] = function()
		assert.equal(Layer.blockCracks, Num.f32(30.1))
		assert.equal(Layer.blockAfterCracks, Num.f32(30.2))
		assert.equal(Layer.turretHeat, Num.f32(50.1))
		assert.truthy(Layer.blockCracks ~= 30.1, "30f + 0.1f is not the double 30.1")
		assert.truthy(Layer.blockCracks > 30 and Layer.blockCracks < 30.11, "30f + 0.1f")
	end,
}
