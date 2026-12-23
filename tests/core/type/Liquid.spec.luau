--!strict
-- Rodustry: original file (GPL-3.0).
-- Liquid (src/core/type/Liquid.luau): its constructors and defaults, a gas's init, setStats (held to
-- Java's contentstats vectors, stats.json), and what it says of itself. Its
-- base content's values after init are the content check's (tests/ContentParity.spec.luau).

local LAccess = require("../../../src/core/logic/LAccess")
local Senseable = require("../../../src/core/logic/Senseable")
local assert = require("../../assert")
local Attribute = require("../../../src/core/world/meta/Attribute")
local Color = require("../../../src/core/arc/graphics/Color")
local ContentType = require("../../../src/core/ctype/ContentType")
local Fx = require("../../../src/core/content/Fx")
local Liquid = require("../../../src/core/type/Liquid")
local Liquids = require("../../../src/core/content/Liquids")
local Num = require("../../../src/core/java/Num")
local StatusEffects = require("../../../src/core/content/StatusEffects")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local statshape = require("../../statshape")

local function build()
	Vars.init()
	Vars.content:createBaseContent()
end

return {
	["Liquid(name, color) copies the color, and Liquid(name) is black"] = function()
		Vars.init()
		local color = Color.valueOf("596ab8")
		local liquid = Liquid.new("wet", color)
		assert.truthy(liquid.color ~= color)
		assert.equal(liquid.color:toString(), "596ab8ff")
		assert.equal(Liquid.new("plain").color:toString(), "000000ff")
	end,

	["a liquid starts with upstream's defaults, its effects the holders' at the time"] = function()
		build()
		local liquid = Liquid.new("probe")
		assert.equal(liquid.effect, StatusEffects.none)
		assert.equal(liquid.particleEffect, Fx.none)
		assert.equal(liquid.vaporEffect, Fx.vapor)
		assert.equal(liquid.gasColor:toString(), "bfbfbfff")
		assert.truthy(liquid.gasColor ~= Color.lightGray, "a copy")
		assert.equal(liquid.lightColor:toString(), "00000000")
		assert.equal(liquid.barColor, nil)
		assert.equal(liquid.temperature, 0.5)
		assert.equal(liquid.boilPoint, 2)
		assert.equal(liquid.particleSpacing, 60)
		assert.equal(liquid.canStayOn.size, 0)
		assert.equal(liquid:getContentType(), ContentType.liquid)
		assert.equal(liquid:toString(), "probe")
	end,

	["a gas boils always, its color goes translucent on a copy, and its bar and gas colors follow"] = function()
		build()
		local ozone = Liquids.ozone
		local before = ozone.color
		Vars.content:init()
		assert.equal(ozone.boilPoint, -1)
		assert.truthy(ozone.color ~= before, "a copy")
		assert.equal(before.a, 1, "the old color is untouched")
		assert.equal(ozone.color.a, Num.f32(0.6))
		assert.equal(ozone.gasColor, ozone.color)
		assert.equal(ozone.barColor:toString(), "d699f0ff", "upstream gives ozone its own")
		assert.equal(ozone:getBarColor(), ozone.barColor)

		Vars.init()
		local gas = Liquid.new("gas", Color.valueOf("9eabf7"))
		gas.gas = true
		gas:init()
		assert.equal(gas.color.a, Num.f32(0.6))
		assert.equal(gas.barColor:toString(), "9eabf7ff", "the color, opaque")
		assert.truthy(gas.barColor ~= gas.color)
		assert.equal(gas.color:toString(), "9eabf799")
	end,

	["a liquid that isn't a gas keeps its values through init, and its bar is its color"] = function()
		build()
		Vars.content:init()
		local water = Liquids.water
		assert.equal(water.boilPoint, 0.5)
		assert.equal(water.barColor, nil)
		assert.equal(water:getBarColor(), water.color)
		assert.equal(water.color.a, 1)
	end,

	["it puts out fire when it's barely flammable and no hotter than the room"] = function()
		build()
		assert.equal(Liquids.water:canExtinguish(), true)
		assert.equal(Liquids.slag:canExtinguish(), false, "too hot")
		assert.equal(Liquids.oil:canExtinguish(), false, "flammable")
		assert.equal(Liquids.cryofluid:canExtinguish(), true)
		Vars.init()
		local liquid = Liquid.new("edge")
		liquid.flammability = Num.f32(0.1)
		assert.equal(liquid:canExtinguish(), false, "0.1f isn't below 0.1f")
		liquid.flammability = Num.f32(0.099999994)
		assert.equal(liquid:canExtinguish(), true)
		liquid.temperature = Num.f32(0.50000006)
		assert.equal(liquid:canExtinguish(), false)
	end,

	["its animation frame follows the clock, gases slower, offset by id"] = function()
		build()
		local saved = Time.time
		Time.time = 1000
		-- (int)(1000 / 230f * 50 + 0) % 50 = 217 % 50
		assert.equal(Liquids.water:getAnimationFrame(), 17)
		-- (int)(1000 / 190f * 50 + 7 * 5) % 50 = 298 % 50
		assert.equal(Liquids.ozone.id, 7)
		assert.equal(Liquids.ozone:getAnimationFrame(), 48)
		Time.time = 0
		assert.equal(Liquids.slag:getAnimationFrame(), 5)
		Time.time = saved
	end,

	["setStats adds Java's entries"] = function()
		Vars.init()
		-- Vectors.java's contentstats: the liquid allocated with the five percents set.
		local liquid = Liquid.new("statshape-liquid")
		liquid.explosiveness = Num.f32(0.5)
		liquid.flammability = Num.f32(0.25)
		liquid.temperature = Num.f32(0.75)
		liquid.heatCapacity = Num.f32(0.4)
		liquid.viscosity = Num.f32(0.6)

		local vectors = json.decode(fs.readFile("data/upstream/vectors/stats.json"))
		local seen = 0
		for _, want in vectors.contentstats do
			if want.name ~= "liquid" then
				continue -- the other types' cases are their own specs'
			end
			liquid:setStats()
			assert.equal(statshape.shape(liquid.stats), want.shape, want.name)
			seen += 1
		end
		assert.equal(seen, 1, "the Java liquid case replayed")
	end,

	["logic senses its color and name"] = function()
		Vars.init()
		local liquid = Liquid.new("thing", Color.white)
		assert.equal(liquid:sense(LAccess.color), Color.white:toDoubleBits())
		assert.truthy(liquid:sense(LAccess.health) ~= liquid:sense(LAccess.health), "NaN for what a liquid hasn't")
		assert.equal(liquid:senseObject(LAccess.name), "thing")
		assert.truthy(rawequal(liquid:senseObject(LAccess.color), Senseable.noSensed))
	end,

	["what isn't ported errors, and what upstream leaves empty is empty"] = function()
		Vars.init()
		local liquid = Liquid.new("thing")
		-- it boils once the environment's heat reaches its boiling point
		liquid.boilPoint = 0.5
		assert.equal(liquid:willBoil(), false)
		Vars.state.envAttrs:set(Attribute.heat, 0.5)
		assert.equal(liquid:willBoil(), true)
		assert.errors(function()
			liquid:drawPuddle(nil)
		end, "not yet ported (rendering)")
		liquid:update(nil)
		assert.equal(liquid:react(liquid, 1, nil, 0, 0), 0)
		assert.equal(liquid:isHidden(), false)
		assert.truthy(Liquid.instanceOf(liquid))
	end,
}
