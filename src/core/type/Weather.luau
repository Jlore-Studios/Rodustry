--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/Weather.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing or sound; WeatherState is a module of its own.

-- A kind of weather: rain, a sandstorm. Each one that is happening is a weather entity (a WeatherState), which the rules'
-- weather entries (WeatherEntry, below) start.
--
-- Upstream nests the entity's component, WeatherStateComp, in this file. It is entities/comp/WeatherStateComp.luau here,
-- and the class it generates is entities/WeatherState.luau.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Drawing: the static drawParticles, drawRain, drawSplashes, drawNoiseLayers and drawNoise. drawOver and drawUnder,
--     empty here as upstream's are, are for a subclass to override.
--   - sound, a Sound, is nil, and so are the base weathers': the sounds aren't ported (LICENSES.md). A client that has
--     one would loop it in updateEffect.
local Attributes = require("../world/blocks/Attributes")
local ContentType = require("../ctype/ContentType")
local Groups = require("../gen/Groups")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Rand = require("../arc/math/Rand")
local StatusEffects = require("../content/StatusEffects")
local Time = require("../arc/util/Time")
local UnlockableContent = require("../ctype/UnlockableContent")
local WeatherState = require("../entities/WeatherState")
local Weathers = require("../content/Weathers")

local f32 = Num.f32

local Weather = setmetatable({}, UnlockableContent)
Weather.__index = Weather

export type Weather = any

local function notPorted(what: string): never
	error(`Weather: not yet ported ({what})`, 3)
end

-- Global random variable used for rendering. (Java's seeds from the clock, which the port's Rand never reads; the
-- drawing that uses it sets its seed first.)
Weather.rand = Rand.new()

local function vars(): any
	return (require :: any)("../Vars")
end

-- Weather(name, type), and Weather(name), whose type is WeatherState::create.
function Weather.construct(self: Weather, name: string, type: (() -> any)?)
	UnlockableContent.construct(self, name)
	-- Default duration of this weather event in ticks.
	self.duration = f32(10 * Time.toMinutes)
	self.opacityMultiplier = 1
	self.attrs = Attributes.new()
	-- Sounds.none (the header).
	self.sound = nil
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

	if self.sound ~= nil and not vars().headless then
		notPorted("sounds")
	end
end

function Weather.drawOver(_self: Weather, _state: any) end

function Weather.drawUnder(_self: Weather, _state: any) end

function Weather.drawParticles(
	_region: any,
	_color: any,
	_sizeMin: number,
	_sizeMax: number,
	_density: number,
	_intensity: number,
	_opacity: number,
	_windx: number,
	_windy: number,
	_minAlpha: number,
	_maxAlpha: number,
	_sinSclMin: number,
	_sinSclMax: number,
	_sinMagMin: number,
	_sinMagMax: number,
	_randomParticleRotation: boolean
)
	notPorted("rendering")
end

function Weather.drawRain(
	_sizeMin: number,
	_sizeMax: number,
	_xspeed: number,
	_yspeed: number,
	_density: number,
	_intensity: number,
	_stroke: number,
	_color: any
)
	notPorted("rendering")
end

function Weather.drawSplashes(
	_splashes: { any },
	_padding: number,
	_density: number,
	_intensity: number,
	_opacity: number,
	_timeScale: number,
	_stroke: number,
	_color: any,
	_splasher: any
)
	notPorted("rendering")
end

function Weather.drawNoiseLayers(
	_noise: any,
	_color: any,
	_noisescl: number,
	_opacity: number,
	_baseSpeed: number,
	_intensity: number,
	_vwindx: number,
	_vwindy: number,
	_layers: number,
	_layerSpeedM: number,
	_layerAlphaM: number,
	_layerSclM: number,
	_layerColorM: number
)
	notPorted("rendering")
end

function Weather.drawNoise(
	_noise: any,
	_color: any,
	_noisescl: number,
	_opacity: number,
	_baseSpeed: number,
	_intensity: number,
	_vwindx: number,
	_vwindy: number,
	_offset: number
)
	notPorted("rendering")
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
