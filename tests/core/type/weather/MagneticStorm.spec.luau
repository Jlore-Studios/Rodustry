--!strict
-- Rodustry: original file (GPL-3.0).
-- MagneticStorm (src/core/type/weather/MagneticStorm.luau): a Weather and nothing more, as upstream's is.

local assert = require("../../../assert")
local ContentType = require("../../../../src/core/ctype/ContentType")
local MagneticStorm = require("../../../../src/core/type/weather/MagneticStorm")
local ParticleWeather = require("../../../../src/core/type/weather/ParticleWeather")
local Vars = require("../../../../src/core/Vars")
local Weather = require("../../../../src/core/type/Weather")

return {
	["it is a Weather with a Weather's defaults"] = function()
		Vars.init()
		local weather = MagneticStorm.new("storm")
		assert.truthy(MagneticStorm.instanceOf(weather))
		assert.truthy(Weather.instanceOf(weather))
		assert.equal(ParticleWeather.instanceOf(weather), false)
		assert.equal(MagneticStorm.instanceOf(Weather.new("plain")), false)
		assert.equal(weather.name, "storm")
		assert.equal(weather.id, 0)
		assert.equal(weather.duration, 36000)
		assert.equal(weather:getContentType(), ContentType.weather)
		assert.equal(Vars.content:getByName(ContentType.weather, "storm"), weather)
		weather:update({})
		weather:drawOver({})
	end,
}
