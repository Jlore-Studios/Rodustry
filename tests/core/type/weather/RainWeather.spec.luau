--!strict
-- Rodustry: original file (GPL-3.0).
-- RainWeather (src/core/type/weather/RainWeather.luau): its defaults, its liquid the holder's at the time, and what
-- errors "not yet ported". Its base content's values after init are the content check's (tests/ContentParity.spec.luau).

local assert = require("../../../assert")
local Liquids = require("../../../../src/core/content/Liquids")
local RainWeather = require("../../../../src/core/type/weather/RainWeather")
local StatusEffects = require("../../../../src/core/content/StatusEffects")
local Vars = require("../../../../src/core/Vars")
local Weather = require("../../../../src/core/type/Weather")
local Weathers = require("../../../../src/core/content/Weathers")

local function build()
	Vars.init()
	Vars.content:createBaseContent()
end

return {
	["rain starts with upstream's defaults, its liquid the holder's water"] = function()
		build()
		local rain = RainWeather.new("drizzle")
		assert.equal(rain.yspeed, 5)
		assert.equal(rain.xspeed, 1.5)
		assert.equal(rain.padding, 16)
		assert.equal(rain.density, 1200)
		assert.equal(rain.stroke, 0.75)
		assert.equal(rain.sizeMin, 8)
		assert.equal(rain.sizeMax, 40)
		assert.equal(rain.splashTimeScale, 22)
		assert.equal(rain.liquid, Liquids.water)
		assert.equal(rain.color:toString(), "7a95eaff")
		assert.equal(next(rain.splashes), nil, "no splash textures until load")
		assert.equal(rain.status, StatusEffects.none, "a Weather's")
		assert.equal(rain:isHidden(), true)
	end,

	["it is a Weather, and the base game's rain is one, wet and on water"] = function()
		build()
		Vars.content:init()
		local rain = Weathers.rain
		assert.truthy(RainWeather.instanceOf(rain))
		assert.truthy(Weather.instanceOf(rain))
		assert.equal(RainWeather.instanceOf(Weathers.snow), false)
		assert.equal(rain.status, StatusEffects.wet)
		assert.equal(rain.liquid, Liquids.water)
		assert.equal(rain.soundVol, 0.25)
		assert.equal(rain.databaseCategory, "weather")
	end,

	["drawing and loading its splashes aren't ported"] = function()
		Vars.init()
		local rain = RainWeather.new("drizzle")
		assert.errors(function()
			rain:load()
		end, "not yet ported (rendering)")
		assert.errors(function()
			rain:drawOver({ intensity = 1, opacity = 1 })
		end, "not yet ported (rendering)")
		assert.errors(function()
			rain:drawUnder({ intensity = 1, opacity = 1 })
		end, "not yet ported (rendering)")
		rain:update({ intensity = 1 })
	end,
}
