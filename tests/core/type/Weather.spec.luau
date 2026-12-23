--!strict
-- Rodustry: original file (GPL-3.0).
-- Weather (src/core/type/Weather.luau): its constructors and defaults, what it says of itself, the rules' weather
-- entries, and what errors "not yet ported". Its base content's values after init are the content check's
-- (tests/ContentParity.spec.luau).

local assert = require("../../assert")
local Attributes = require("../../../src/core/world/blocks/Attributes")
local ContentType = require("../../../src/core/ctype/ContentType")
local Liquids = require("../../../src/core/content/Liquids")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local Rand = require("../../../src/core/arc/math/Rand")
local StatusEffects = require("../../../src/core/content/StatusEffects")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local Weather = require("../../../src/core/type/Weather")
local WeatherState = require("../../../src/core/entities/WeatherState")
local Weathers = require("../../../src/core/content/Weathers")

local f32 = Num.f32
local WeatherEntry = Weather.WeatherEntry

local function build()
	Vars.init()
	Vars.content:createBaseContent()
end

-- Mathf.random(a, b) after Mathf.rand:setSeed(seed), from a Rand of its own.
local function randomFrom(seed: number, a: number, b: number): number
	local rand = Rand.new(seed)
	return f32(a + f32(rand:nextFloat() * f32(b - a)))
end

return {
	["a weather starts with upstream's defaults, its status the holder's none"] = function()
		build()
		local weather = Weather.new("probe")
		assert.equal(weather.duration, 36000, "10 minutes of ticks")
		assert.equal(weather.opacityMultiplier, 1)
		assert.equal(weather.soundVol, f32(0.1))
		assert.equal(weather.soundVolMin, 0)
		assert.equal(weather.soundVolOscMag, 0)
		assert.equal(weather.soundVolOscScl, 20)
		assert.equal(weather.hidden, false)
		assert.equal(weather.status, StatusEffects.none)
		assert.equal(weather.statusDuration, 120)
		assert.equal(weather.statusAir, true)
		assert.equal(weather.statusGround, true)
		assert.equal(getmetatable(weather.attrs), Attributes)
		for _, value in weather.attrs.arr do
			assert.equal(value, 0)
		end
		assert.truthy(weather.attrs ~= Weather.new("other").attrs, "its own")
		assert.equal(weather.sound, nil, "Sounds.none")
		assert.equal(weather.id, Weathers.suspendParticles.id + 1, "the next weather id")
		assert.equal(Vars.content:getByName(ContentType.weather, "probe"), weather)
	end,

	["Weather(name, type) takes its entity's maker, and Weather(name)'s is WeatherState's"] = function()
		Vars.init()
		local maker = function(): any
			return "a state"
		end
		assert.equal(Weather.new("made", maker).type, maker)
		assert.equal(Weather.new("plain").type, WeatherState.create)
	end,

	["a weather is always hidden, whatever its hidden field says"] = function()
		Vars.init()
		local weather = Weather.new("shown")
		assert.equal(weather.hidden, false)
		assert.equal(weather:isHidden(), true)
		assert.equal(weather:logicVisible(), false)
		assert.equal(weather:getContentType(), ContentType.weather)
		assert.equal(weather:toString(), "shown")
	end,

	["instanceOf is true of a weather and its subclasses only"] = function()
		build()
		assert.truthy(Weather.instanceOf(Weather.new("w")))
		assert.truthy(Weather.instanceOf(Weathers.rain))
		assert.truthy(Weather.instanceOf(Weathers.fog))
		assert.equal(Weather.instanceOf(Liquids.water), false)
		assert.equal(Weather.instanceOf({}), false)
		assert.equal(Weather.instanceOf(nil), false)
	end,

	["an entry for a weather spaces its events from 2 to 6 durations and lasts half to one and a half"] = function()
		build()
		local sandstorm = Weathers.sandstorm
		assert.equal(sandstorm.duration, 25200, "7 minutes")
		Mathf.rand:setSeed(7)
		local entry = WeatherEntry.new(sandstorm)
		assert.equal(entry.weather, sandstorm)
		assert.equal(entry.minFrequency, 50400)
		assert.equal(entry.maxFrequency, 151200)
		assert.equal(entry.minDuration, 12600)
		assert.equal(entry.maxDuration, 37800)
		assert.equal(entry.cooldown, randomFrom(7, 50400, 151200))
		assert.equal(entry.intensity, 1)
		assert.equal(entry.always, false)

		local odd = Weather.new("odd")
		local duration = f32(0.7)
		odd.duration = duration
		entry = WeatherEntry.new(odd)
		assert.equal(entry.minFrequency, duration * 2)
		assert.truthy(f32(duration * 6) ~= duration * 6, "0.7f * 6 isn't a float")
		assert.equal(entry.maxFrequency, f32(duration * 6), "rounded to a float")
		assert.equal(entry.minDuration, duration / 2)
		assert.equal(entry.maxDuration, f32(duration * 1.5), "rounded to a float")
	end,

	["an entry's cooldown is a random float between its frequencies, by Mathf.rand"] = function()
		build()
		Mathf.rand:setSeed(12)
		local entry = WeatherEntry.new(Weathers.snow, f32(0.5), f32(9.7), 3, 4)
		assert.equal(entry.weather, Weathers.snow)
		assert.equal(entry.minFrequency, f32(0.5))
		assert.equal(entry.maxFrequency, f32(9.7))
		assert.equal(entry.minDuration, 3)
		assert.equal(entry.maxDuration, 4)
		local cooldown = randomFrom(12, f32(0.5), f32(9.7))
		assert.equal(entry.cooldown, cooldown)
		assert.truthy(cooldown >= f32(0.5) and cooldown < f32(9.7))
	end,

	["an entry for mods is rain, with nothing else set"] = function()
		build()
		local entry = WeatherEntry.new()
		assert.equal(entry.weather, Weathers.rain)
		assert.equal(entry.minFrequency, 0)
		assert.equal(entry.maxFrequency, 0)
		assert.equal(entry.minDuration, 0)
		assert.equal(entry.maxDuration, 0)
		assert.equal(entry.cooldown, 0)
		assert.equal(entry.intensity, 1)
		assert.equal(entry.always, false)
	end,

	["a state is at full intensity, fades in the last 240 ticks, and ends below 0"] = function()
		Vars.init()
		local delta = Time.delta
		local state = WeatherState.create()
		assert.equal(state.intensity, 1)
		assert.equal(WeatherState.fadeTime, 240)
		state:init(Weather.new("fading"))
		Time.delta = 1
		state.opacity = 0.5
		state.life = 240
		state:update()
		assert.equal(state.opacity, f32(0.5 + f32(0.5 * f32(0.004))), "still growing at 240")
		state.opacity = 0.5
		state.life = 60
		state:update()
		assert.equal(state.opacity, 0.25)
		state:add()
		state.life = 1
		state:update()
		assert.equal(state.life, 0)
		assert.truthy(state:isAdded(), "0 isn't below 0")
		state:update()
		assert.equal(state:isAdded(), false)
		Time.delta = delta
	end,

	["what isn't ported errors, and what upstream leaves empty is empty"] = function()
		Vars.init()
		local weather = Weather.new("thing")
		assert.errors(function()
			WeatherState.create():draw()
		end, "not yet ported (rendering)")
		-- a client loops the sound, and a server has none to loop
		local headless = Vars.headless
		weather.sound = {}
		Vars.headless = true
		weather:updateEffect({ effectTimer = 0 })
		Vars.headless = false
		assert.errors(function()
			weather:updateEffect({ effectTimer = 0 })
		end, "not yet ported (sounds)")
		weather.sound = nil
		weather:updateEffect({ effectTimer = 0 })
		Vars.headless = headless
		for _, call in
			{
				function()
					Weather.drawParticles(nil, nil, 1, 2, 3, 1, 1, 0, 0, 0, 1, 1, 2, 1, 2, false)
				end,
				function()
					Weather.drawRain(1, 2, 0, 1, 3, 1, 1, nil)
				end,
				function()
					Weather.drawSplashes({}, 1, 3, 1, 1, 1, 1, nil, nil)
				end,
				function()
					Weather.drawNoiseLayers(nil, nil, 1, 1, 1, 1, 0, 0, 1, 1, 1, 1, 1)
				end,
				function()
					Weather.drawNoise(nil, nil, 1, 1, 1, 1, 0, 0, 0)
				end,
			}
		do
			assert.errors(call, "not yet ported (rendering)")
		end
		weather:update({})
		weather:drawOver({})
		weather:drawUnder({})
		assert.truthy(Weather.rand ~= nil and type(Weather.rand.nextFloat) == "function", "a Rand")
	end,
}
