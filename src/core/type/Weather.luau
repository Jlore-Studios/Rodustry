--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/Weather.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: WeatherState is a module of its own.

-- A kind of weather: rain, a sandstorm. Each one that is happening is a weather entity (a WeatherState), which the rules'
-- weather entries (WeatherEntry, below) start.
--
-- Upstream nests the entity's component, WeatherStateComp, in this file. It is entities/comp/WeatherStateComp.luau here,
-- and the class it generates is entities/WeatherState.luau.
local Angles = require("../arc/math/Angles")
local Attributes = require("../world/blocks/Attributes")
local ContentType = require("../ctype/ContentType")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Groups = require("../gen/Groups")
local Lines = require("../arc/graphics/g2d/Lines")
local Mathf = require("../arc/math/Mathf")
local Noise = require("../arc/util/noise/Noise")
local NoiseEffect = require("../entities/effect/NoiseEffect")
local Num = require("../java/Num")
local Rand = require("../arc/math/Rand")
local Sounds = require("../gen/Sounds")
local StatusEffects = require("../content/StatusEffects")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local UnlockableContent = require("../ctype/UnlockableContent")
local Weathers = require("../content/Weathers")
local WeatherState = require("../entities/WeatherState")

local f32 = Num.f32

local Weather = setmetatable({}, UnlockableContent)
Weather.__index = Weather

export type Weather = any

-- Global random variable used for rendering. (Java's seeds from the clock, which the port's Rand never reads; the
-- drawing that uses it sets its seed first.)
Weather.rand = Rand.new()

local BOUND_MAX = 10000 * 8

local function vars(): any
	return (require :: any)("../Vars")
end

-- What drawParticles, drawRain and drawSplashes begin with: Tmp.r1 is the screen at the least zoom, grown by padding,
-- which the particles repeat over; Tmp.r2 is the camera's bounds, outside which they aren't drawn.
local function viewBounds(padding: number)
	local renderer = vars().renderer
	Tmp.r1:setCentered(
		Core.camera.position.x,
		Core.camera.position.y,
		f32(Core.graphics:getWidth() / renderer:minScale()),
		f32(Core.graphics:getHeight() / renderer:minScale())
	)
	Tmp.r1:grow(padding)
	Core.camera:bounds(Tmp.r2)
end

-- And what each particle of theirs does: moves (x, y) into Tmp.r1, wrapping round at its edges.
local function wrap(x: number, y: number): (number, number)
	local r1 = Tmp.r1
	x = Mathf.mod(f32(x - r1.x), r1.width)
	y = Mathf.mod(f32(y - r1.y), r1.height)
	return f32(x + r1.x), f32(y + r1.y)
end

-- The port's: which share of the flakes, drops and splashes there are, as a client may have it while its frames are late (src/view/Sparing). They
-- come from the same seed in each picture, so those that stay are where they were, and the last FADING of them fade.
Weather.share = nil :: (() -> number)?
local FADING = 12

-- How many there are of so many, and how much of its color the one with a number has, from 1.
local function shownOf(total: number): number
	local share = if Weather.share ~= nil then Weather.share() else 1
	return if share < 1 then (total + FADING) * share else total + FADING
end
local function strength(shown: number, i: number): number
	local left = shown - i
	return if left >= FADING then 1 else left / FADING
end

-- Weather(name, type), and Weather(name), whose type is WeatherState::create.
function Weather.construct(self: Weather, name: string, type: (() -> any)?)
	UnlockableContent.construct(self, name)
	-- Default duration of this weather event in ticks.
	self.duration = f32(10 * Time.toMinutes)
	self.opacityMultiplier = 1
	self.attrs = Attributes.new()
	-- Sounds.none (the header).
	self.sound = Sounds.none
	self.soundVol = f32(0.1)
	self.soundVolMin = 0
	self.soundVolOscMag = 0
	self.soundVolOscScl = 20
	self.hidden = false

	-- internals
	self.type = WeatherState.create
	self.status = StatusEffects.none
	self.statusDuration = 60 * 2
	self.statusAir = true
	self.statusGround = true

	-- The constructor's body.
	if type ~= nil then
		self.type = type
	end
end

function Weather.new(name: string, type: (() -> any)?): Weather
	local self = setmetatable({}, Weather)
	Weather.construct(self, name, type)
	return self
end

-- create(), create(intensity) and create(intensity, duration): a weather entity of this weather.
function Weather.create(self: Weather, intensity: number?, duration: number?): any
	local entity = self.type()
	entity.intensity = Mathf.clamp(if intensity ~= nil then intensity else 1)
	entity:init(self)
	entity.life = if duration ~= nil then duration else self.duration
	entity:add()
	return entity
end

-- The weather entity of this weather that is happening, if any.
function Weather.instance(self: Weather): any?
	return Groups.weather:find(function(w: any): boolean
		return w.weather == self
	end)
end

function Weather.isActive(self: Weather): boolean
	return self:instance() ~= nil
end

function Weather.remove(self: Weather)
	local e = self:instance()
	if e ~= nil then
		e:remove()
	end
end

function Weather.update(_self: Weather, _state: any) end

-- Applies the status to the units it reaches, and loops the sound.
function Weather.updateEffect(self: Weather, state: any)
	if self.status ~= StatusEffects.none then
		if state.effectTimer <= 0 then
			state.effectTimer = f32(self.statusDuration - 5)

			Groups.unit:each(function(u: any)
				if u:checkTarget(self.statusAir, self.statusGround) then
					u:apply(self.status, self.statusDuration)
				end
			end)
		else
			state.effectTimer = f32(state.effectTimer - Time.delta)
		end
	end

	if self.sound ~= Sounds.none and not vars().headless and vars().control ~= nil then
		local noise = if self.soundVolOscMag > 0
			then f32(f32(math.abs(Noise.rawNoise(f32(Time.time / self.soundVolOscScl)))) * self.soundVolOscMag)
			else 0
		vars().control.sound:loop(
			self.sound,
			Num.max(f32(f32(self.soundVol + noise) * state.opacity), self.soundVolMin)
		)
	end
end

function Weather.drawOver(_self: Weather, _state: any) end

function Weather.drawUnder(_self: Weather, _state: any) end

function Weather.drawParticles(
	region: any,
	color: any,
	sizeMin: number,
	sizeMax: number,
	density: number,
	intensity: number,
	opacity: number,
	windx: number,
	windy: number,
	minAlpha: number,
	maxAlpha: number,
	sinSclMin: number,
	sinSclMax: number,
	sinMagMin: number,
	sinMagMax: number,
	randomParticleRotation: boolean
)
	local rand = Weather.rand
	rand:setSeed(0)
	viewBounds(f32(sizeMax * 1.5))
	local total = Num.toInt(f32(f32(Tmp.r1:area() / density) * intensity))
	Draw.color(color, opacity)

	local shown = shownOf(total)
	for i = 1, math.min(total, math.ceil(shown) - 1) do
		local scl = rand:random(0.5, 1)
		local scl2 = rand:random(0.5, 1)
		local size = rand:random(sizeMin, sizeMax)
		local x = f32(rand:random(0, BOUND_MAX) + f32(f32(Time.time * windx) * scl2))
		local y = f32(rand:random(0, BOUND_MAX) + f32(f32(Time.time * windy) * scl))
		local alpha = rand:random(minAlpha, maxAlpha)
		local rotation = if randomParticleRotation then rand:random(0, 360) else 0

		local sinScl = rand:random(sinSclMin, sinSclMax)
		x = f32(x + Mathf.sin(y, sinScl, rand:random(sinMagMin, sinMagMax)))

		x, y = wrap(x, y)

		if Tmp.r3:setCentered(x, y, size):overlaps(Tmp.r2) then
			Draw.alpha(f32(alpha * opacity) * strength(shown, i))
			Draw.rect(region, x, y, size, size, rotation)
		end
	end

	Draw.reset()
end

function Weather.drawRain(
	sizeMin: number,
	sizeMax: number,
	xspeed: number,
	yspeed: number,
	density: number,
	intensity: number,
	stroke: number,
	color: any
)
	local rand = Weather.rand
	rand:setSeed(0)
	viewBounds(f32(sizeMax * f32(0.9)))
	local total = Num.toInt(f32(f32(Tmp.r1:area() / density) * intensity))
	Lines.stroke(stroke)
	local alpha = Draw.getColorAlpha()
	Draw.color(color)

	local shown = shownOf(total)
	for i = 1, math.min(total, math.ceil(shown) - 1) do
		local scl = rand:random(0.5, 1)
		local scl2 = rand:random(0.5, 1)
		local size = rand:random(sizeMin, sizeMax)
		local x = f32(rand:random(0, BOUND_MAX) + f32(f32(Time.time * xspeed) * scl2))
		local y = f32(rand:random(0, BOUND_MAX) - f32(f32(Time.time * yspeed) * scl))
		local tint = f32(rand:random(1) * alpha)

		x, y = wrap(x, y)

		if Tmp.r3:setCentered(x, y, size):overlaps(Tmp.r2) then
			Draw.alpha(tint * strength(shown, i))
			Lines.lineAngle(x, y, Angles.angle(f32(xspeed * scl2), f32(-yspeed * scl)), f32(size / 2))
		end
	end
end

function Weather.drawSplashes(
	splashes: { any },
	padding: number,
	density: number,
	intensity: number,
	opacity: number,
	timeScale: number,
	stroke: number,
	color: any,
	splasher: any
)
	viewBounds(padding)
	local total = Num.idiv(Num.toInt(f32(f32(Tmp.r1:area() / density) * intensity)), 2)
	Lines.stroke(stroke)
	local rand = Weather.rand
	rand:setSeed(0)

	local t = f32(Time.time / timeScale)

	local shown = shownOf(total)
	for i = 1, math.min(total, math.ceil(shown) - 1) do
		local offset = rand:random(0, 1)
		local now = f32(t + offset)

		local pos = Num.toInt(now)
		local life = math.fmod(now, 1)
		local x = f32(rand:random(0, BOUND_MAX) + f32(Num.int32(pos * 953)))
		local y = f32(rand:random(0, BOUND_MAX) - f32(Num.int32(pos * 453)))

		x, y = wrap(x, y)

		if Tmp.r3:setCentered(x, y, f32(life * 4)):overlaps(Tmp.r2) then
			local tile = vars().world:tileWorld(x, y)

			-- only create splashes on specific liquid.
			if tile ~= nil and tile:floor().liquidDrop == splasher then
				Draw.color(Tmp.c1:set(tile:floor().mapColor):mul(1.5):aFloat(opacity * strength(shown, i)))
				Draw.rect(splashes[Num.toInt(f32(life * (#splashes - 1))) + 1], x, y)
			elseif tile ~= nil and tile:floor().liquidDrop == nil and not tile:floor().solid then
				Draw.color(color)
				Draw.alpha(f32(Mathf.slope(life) * opacity) * strength(shown, i))

				local space = 45
				for _, j in Mathf.signs do
					Tmp.v1:trns(90 + j * space, f32(1 + f32(5 * life)))
					Lines.lineAngle(f32(x + Tmp.v1.x), f32(y + Tmp.v1.y), 90 + j * space, f32(3 * f32(1 - life)))
				end
			end
		end
	end
end

function Weather.drawNoiseLayers(
	noise: any,
	color: any,
	noisescl: number,
	opacity: number,
	baseSpeed: number,
	intensity: number,
	vwindx: number,
	vwindy: number,
	layers: number,
	layerSpeedM: number,
	layerAlphaM: number,
	layerSclM: number,
	layerColorM: number
)
	NoiseEffect.drawNoiseLayers(
		noise,
		color,
		noisescl,
		opacity,
		baseSpeed,
		intensity,
		vwindx,
		vwindy,
		layers,
		layerSpeedM,
		layerAlphaM,
		layerSclM,
		layerColorM
	)
end

function Weather.drawNoise(
	noise: any,
	color: any,
	noisescl: number,
	opacity: number,
	baseSpeed: number,
	intensity: number,
	vwindx: number,
	vwindy: number,
	offset: number
)
	NoiseEffect.drawNoise(noise, color, noisescl, opacity, baseSpeed, intensity, vwindx, vwindy, offset)
end

function Weather.isHidden(_self: Weather): boolean
	return true
end

function Weather.getContentType(_self: Weather): any
	return ContentType.weather
end

-- Starts a weather event, its wind blowing (windX, windY). Upstream's server calls it on every client (@Remote).
function Weather.createWeather(weather: Weather, intensity: number, duration: number, windX: number, windY: number)
	weather:create(intensity, duration).windVector:set(windX, windY)
end

function Weather.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Weather then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- A kind of weather that a map's rules let happen, and how often (Rules.weather).
local WeatherEntry = {}
WeatherEntry.__index = WeatherEntry
Weather.WeatherEntry = WeatherEntry

export type WeatherEntry = typeof(setmetatable(
	{} :: {
		-- The type of weather used.
		weather: Weather?,
		-- Minimum and maximum spacing between weather events. Does not include the time of the event itself.
		minFrequency: number,
		maxFrequency: number,
		minDuration: number,
		maxDuration: number,
		-- Cooldown time before the next weather event takes place This is *state*, not configuration.
		cooldown: number,
		-- Intensity of the weather produced.
		intensity: number,
		-- If true, this weather is always active.
		always: boolean,
	},
	WeatherEntry
))

-- WeatherEntry(weather, minFrequency, maxFrequency, minDuration, maxDuration), whose cooldown is something random
-- between the frequencies; WeatherEntry(weather), which creates a weather entry with some approximate weather values;
-- and WeatherEntry(), for mods, told apart by arity.
function WeatherEntry.new(
	weather: Weather?,
	minFrequency: number?,
	maxFrequency: number?,
	minDuration: number?,
	maxDuration: number?
): WeatherEntry
	local self = setmetatable({
		weather = Weathers.rain,
		minFrequency = 0,
		maxFrequency = 0,
		minDuration = 0,
		maxDuration = 0,
		cooldown = 0,
		intensity = 1,
		always = false,
	}, WeatherEntry)
	if weather == nil and minFrequency == nil then
		return self
	end
	if minFrequency == nil then
		local duration = (weather :: Weather).duration
		minFrequency = f32(duration * 2)
		maxFrequency = f32(duration * 6)
		minDuration = f32(duration / 2)
		maxDuration = f32(duration * 1.5)
	end
	self.weather = weather
	self.minFrequency = minFrequency :: number
	self.maxFrequency = maxFrequency :: number
	self.minDuration = minDuration :: number
	self.maxDuration = maxDuration :: number
	-- specifies cooldown to something random
	self.cooldown = Mathf.random(minFrequency, maxFrequency)
	return self
end

return Weather
