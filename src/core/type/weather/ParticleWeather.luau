--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weather/ParticleWeather.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing, and no wind on units yet.

-- Weather drawn as particles, a noise texture or both: snow, a sandstorm, fog.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": load, drawOver and the textures they keep
-- (region, noise) are rendering, and update's wind, which pushes every unit when it blows hard enough, waits for units.
local Color = require("../../arc/graphics/Color")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")
local Weather = require("../Weather")

local f32 = Num.f32

local ParticleWeather = setmetatable({}, Weather)
ParticleWeather.__index = ParticleWeather

export type ParticleWeather = any

local function notPorted(what: string): never
	error(`ParticleWeather: not yet ported ({what})`, 3)
end

-- The least wind, per tick, that pushes units.
local MIN_WIND = f32(0.001)

function ParticleWeather.construct(self: ParticleWeather, name: string)
	Weather.construct(self, name)
	self.particleRegion = "circle-shadow"
	self.color = Color.white:cpy()
	-- A TextureRegion, which load finds: rendering.
	self.region = nil
	self.yspeed = -2
	self.xspeed = 0.25
	self.padding = 16
	self.sizeMin = f32(2.4)
	self.sizeMax = 12
	self.density = 1200
	self.minAlpha = 1
	self.maxAlpha = 1
	self.force = 0
	self.noiseScale = 2000
	self.baseSpeed = f32(6.1)
	self.sinSclMin = 30
	self.sinSclMax = 80
	self.sinMagMin = 1
	self.sinMagMax = 7

	self.noiseColor = self.color
	self.drawNoise = false
	self.drawParticles = true
	self.useWindVector = false
	self.randomParticleRotation = false
	self.noiseLayers = 1
	self.noiseLayerSpeedM = f32(1.1)
	self.noiseLayerAlphaM = f32(0.8)
	self.noiseLayerSclM = f32(0.99)
	self.noiseLayerColorM = 1
	self.noisePath = "noiseAlpha"
	-- A Texture, which drawOver loads: rendering.
	self.noise = nil
end

function ParticleWeather.new(name: string): ParticleWeather
	local self = setmetatable({}, ParticleWeather)
	ParticleWeather.construct(self, name)
	return self
end

function ParticleWeather.load(_self: ParticleWeather)
	notPorted("rendering")
end

function ParticleWeather.update(self: ParticleWeather, state: any)
	local speed = f32(f32(self.force * state.intensity) * Time.delta)
	if speed > MIN_WIND then
		-- Every unit takes an impulse of the wind vector times the speed.
		notPorted("units")
	end
end

function ParticleWeather.drawOver(_self: ParticleWeather, _state: any)
	notPorted("rendering")
end

function ParticleWeather.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ParticleWeather then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ParticleWeather
