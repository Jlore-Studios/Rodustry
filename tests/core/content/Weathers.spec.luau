--!strict
-- Rodustry: original file (GPL-3.0).
-- Weathers (src/core/content/Weathers.luau): load() builds the base game's weathers in upstream's order, each a holder
-- field and an instance of its class. Their values after init are the content check's (tests/ContentParity.spec.luau).

local assert = require("../../assert")
local ContentType = require("../../../src/core/ctype/ContentType")
local ParticleWeather = require("../../../src/core/type/weather/ParticleWeather")
local RainWeather = require("../../../src/core/type/weather/RainWeather")
local StatusEffects = require("../../../src/core/content/StatusEffects")
local Vars = require("../../../src/core/Vars")
local Weathers = require("../../../src/core/content/Weathers")

return {
	["the weathers are upstream's, in its order, each its holder's field"] = function()
		Vars.init()
		Vars.content:createBaseContent()
		local expected = {
			{ "snow", "snowing" },
			{ "rain", "rain" },
			{ "sandstorm", "sandstorm" },
			{ "sporestorm", "sporestorm" },
			{ "fog", "fog" },
			{ "suspendParticles", "suspend-particles" },
		}
		local all = Vars.content:getBy(ContentType.weather)
		assert.equal(all.size, #expected)
		for i, pair in expected do
			local weather = Weathers[pair[1]]
			assert.equal(weather, all:get(i - 1), pair[1])
			assert.equal(weather.id, i - 1)
			assert.equal(weather.name, pair[2])
			assert.equal(Vars.content:getByName(ContentType.weather, pair[2]), weather)
		end
		assert.truthy(RainWeather.instanceOf(Weathers.rain))
		assert.truthy(ParticleWeather.instanceOf(Weathers.fog))
	end,

	["each load builds new weathers with upstream's values"] = function()
		Vars.init()
		Vars.content:createBaseContent()
		local first = Weathers.sporestorm
		Vars.init()
		Vars.content:createBaseContent()
		assert.truthy(Weathers.sporestorm ~= first)
		local sporestorm = Weathers.sporestorm
		assert.equal(sporestorm.status, StatusEffects.sporeSlowed)
		assert.equal(sporestorm.statusGround, false)
		assert.equal(sporestorm.particleRegion, "circle-small")
		assert.equal(sporestorm.duration, 25200)
		assert.equal(sporestorm.color:toString(), "7457ceff")
		assert.equal(Weathers.suspendParticles.hidden, true)
		assert.equal(Weathers.fog.noiseLayers, 3)
		assert.equal(Weathers.fog.drawParticles, false)
	end,
}
