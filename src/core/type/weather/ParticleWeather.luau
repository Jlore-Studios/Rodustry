--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weather/ParticleWeather.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: none.

-- Weather drawn as particles, a noise texture or both: snow, a sandstorm, fog.
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Groups = require("../../gen/Groups")
local Num = require("../../java/Num")
local Texture = require("../../arc/graphics/Texture")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Weather = require("../Weather")

local f32 = Num.f32

local ParticleWeather = setmetatable({}, Weather)
ParticleWeather.__index = ParticleWeather

export type ParticleWeather = any

-- The least wind, per tick, that pushes units.
local MIN_WIND = f32(0.001)

function ParticleWeather.construct(self: ParticleWeather, name: string)
	Weather.construct(self, name)
	self.particleRegion = "circle-shadow"
	self.color = Color.white:cpy()
	-- A TextureRegion, which load finds.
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
	-- A Texture, which drawOver takes from the assets that load asked for.
	self.noise = nil
end

function ParticleWeather.new(name: string): ParticleWeather
	local self = setmetatable({}, ParticleWeather)
	ParticleWeather.construct(self, name)
	return self
end

function ParticleWeather.load(self: ParticleWeather)
	Weather.load(self)

	self.region = Core.atlas:find(self.particleRegion)

	-- load noise texture
	if self.drawNoise and Core.assets ~= nil then
		Core.assets:load("sprites/" .. self.noisePath .. ".png", Texture)
	end
end

function ParticleWeather.update(self: ParticleWeather, state: any)
	local speed = f32(f32(self.force * state.intensity) * Time.delta)
	if speed > MIN_WIND then
		local windx, windy = f32(state.windVector.x * speed), f32(state.windVector.y * speed)

		for _, unit in Groups.unit do
			unit:impulse(windx, windy)
		end
	end
end

function ParticleWeather.drawOver(self: ParticleWeather, state: any)
	local windx, windy
	if self.useWindVector then
		local speed = f32(self.baseSpeed * state.intensity)
		windx = f32(state.windVector.x * speed)
		windy = f32(state.windVector.y * speed)
	else
		windx = self.xspeed
		windy = self.yspeed
	end

	if self.drawNoise then
		if self.noise == nil then
			self.noise = Core.assets:get("sprites/" .. self.noisePath .. ".png", Texture)
			self.noise:setWrap(Texture.TextureWrap["repeat"])
			self.noise:setFilter(Texture.TextureFilter.linear)
		end

		local sspeed, sscl, salpha, offset = 1, 1, 1, 0
		local col = Tmp.c1:set(self.noiseColor)
		for _ = 1, self.noiseLayers do
			-- noiseColor, as upstream passes it: col, darker by each layer, goes unused.
			Weather.drawNoise(
				self.noise,
				self.noiseColor,
				f32(self.noiseScale * sscl),
				f32(f32(state.opacity * salpha) * self.opacityMultiplier),
				f32(sspeed * (if self.useWindVector then 1 else self.baseSpeed)),
				state.intensity,
				windx,
				windy,
				offset
			)
			sspeed = f32(sspeed * self.noiseLayerSpeedM)
			salpha = f32(salpha * self.noiseLayerAlphaM)
			sscl = f32(sscl * self.noiseLayerSclM)
			offset = f32(offset + f32(0.29))
			col:mul(self.noiseLayerColorM)
		end
	end

	if self.drawParticles then
		Weather.drawParticles(
			self.region,
			self.color,
			self.sizeMin,
			self.sizeMax,
			self.density,
			state.intensity,
			state.opacity,
			windx,
			windy,
			self.minAlpha,
			self.maxAlpha,
			self.sinSclMin,
			self.sinSclMax,
			self.sinMagMin,
			self.sinMagMax,
			self.randomParticleRotation
		)
	end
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
