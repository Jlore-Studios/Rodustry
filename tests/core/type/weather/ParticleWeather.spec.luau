--!strict
-- Rodustry: original file (GPL-3.0).
-- ParticleWeather (src/core/type/weather/ParticleWeather.luau): its defaults, the wind that update would blow, and what
-- errors "not yet ported". Its base content's values after init are the content check's (tests/ContentParity.spec.luau).

local assert = require("../../../assert")
local Color = require("../../../../src/core/arc/graphics/Color")
local Num = require("../../../../src/core/java/Num")
local ParticleWeather = require("../../../../src/core/type/weather/ParticleWeather")
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars")
local Weather = require("../../../../src/core/type/Weather")
local Weathers = require("../../../../src/core/content/Weathers")

local f32 = Num.f32

return {
	["a particle weather starts with upstream's defaults, its noise the color itself"] = function()
		Vars.init()
		local weather = ParticleWeather.new("drizzle")
		assert.equal(weather.particleRegion, "circle-shadow")
		assert.equal(weather.color:toString(), "ffffffff")
		assert.truthy(weather.color ~= Color.white, "a copy")
		assert.equal(weather.noiseColor, weather.color, "the same color")
		assert.equal(weather.region, nil)
		assert.equal(weather.yspeed, -2)
		assert.equal(weather.xspeed, 0.25)
		assert.equal(weather.sizeMin, f32(2.4))
		assert.equal(weather.sizeMax, 12)
		assert.equal(weather.density, 1200)
		assert.equal(weather.force, 0)
		assert.equal(weather.noiseScale, 2000)
		assert.equal(weather.baseSpeed, f32(6.1))
		assert.equal(weather.sinSclMin, 30)
		assert.equal(weather.sinMagMax, 7)
		assert.equal(weather.drawNoise, false)
		assert.equal(weather.drawParticles, true)
		assert.equal(weather.useWindVector, false)
		assert.equal(weather.randomParticleRotation, false)
		assert.equal(weather.noiseLayers, 1)
		assert.equal(weather.noiseLayerSpeedM, f32(1.1))
		assert.equal(weather.noiseLayerAlphaM, f32(0.8))
		assert.equal(weather.noiseLayerSclM, f32(0.99))
		assert.equal(weather.noiseLayerColorM, 1)
		assert.equal(weather.noisePath, "noiseAlpha")
		assert.equal(weather.noise, nil)
		assert.equal(weather.duration, 36000, "a Weather's")
		assert.equal(weather:isHidden(), true)
	end,

	["it is a Weather, and the base game's particle weathers are ones"] = function()
		Vars.init()
		Vars.content:createBaseContent()
		local weather = ParticleWeather.new("drizzle")
		assert.truthy(ParticleWeather.instanceOf(weather))
		assert.truthy(Weather.instanceOf(weather))
		assert.equal(ParticleWeather.instanceOf(Weather.new("plain")), false)
		for _, name in { "snow", "sandstorm", "sporestorm", "fog", "suspendParticles" } do
			assert.truthy(ParticleWeather.instanceOf(Weathers[name]), name)
		end
		assert.equal(ParticleWeather.instanceOf(Weathers.rain), false)
	end,

	["update blows units only when force times intensity, per tick, is over 0.001"] = function()
		Vars.init()
		local weather = ParticleWeather.new("gust")
		local state = { intensity = 1, windVector = { x = 1, y = 0 } }
		weather:update(state)

		weather.force = f32(0.001)
		weather:update(state)
		local saved = Time.delta
		Time.delta = 1.5
		assert.errors(function()
			weather:update(state)
		end, "not yet ported (units)")
		Time.delta = saved

		weather.force = f32(0.1)
		state.intensity = f32(0.01)
		weather:update(state)
		state.intensity = f32(0.0101)
		assert.errors(function()
			weather:update(state)
		end, "not yet ported (units)")
	end,

	["drawing and loading its textures aren't ported"] = function()
		Vars.init()
		local weather = ParticleWeather.new("drizzle")
		assert.errors(function()
			weather:load()
		end, "not yet ported (rendering)")
		assert.errors(function()
			weather:drawOver({ intensity = 1, opacity = 1 })
		end, "not yet ported (rendering)")
		weather:drawUnder({})
	end,
}
