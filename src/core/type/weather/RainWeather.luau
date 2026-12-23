--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weather/RainWeather.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: none.

-- Rain: falling streaks, and splashes on the ground and on its liquid.
--
-- The translation: splashes is Java's array of 12 nulls until load fills it, which a Luau
-- array of nils can't keep the length of: SPLASHES is that length, and the content check compares arrays without
-- their trailing nulls.
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Liquids = require("../../content/Liquids")
local Weather = require("../Weather")

local RainWeather = setmetatable({}, Weather)
RainWeather.__index = RainWeather

export type RainWeather = any

-- How many splash frames rain has: Java's splashes.length.
local SPLASHES = 12

function RainWeather.construct(self: RainWeather, name: string)
	Weather.construct(self, name)
	self.yspeed = 5
	self.xspeed = 1.5
	self.padding = 16
	self.density = 1200
	self.stroke = 0.75
	self.sizeMin = 8
	self.sizeMax = 40
	self.splashTimeScale = 22
	self.liquid = Liquids.water
	-- TextureRegions, which load finds.
	self.splashes = table.create(SPLASHES)
	self.color = Color.valueOf("7a95eaff")
end

function RainWeather.new(name: string): RainWeather
	local self = setmetatable({}, RainWeather)
	RainWeather.construct(self, name)
	return self
end

function RainWeather.load(self: RainWeather)
	Weather.load(self)

	for i = 0, SPLASHES - 1 do
		self.splashes[i + 1] = Core.atlas:find("splash-" .. i)
	end
end

function RainWeather.drawOver(self: RainWeather, state: any)
	Weather.drawRain(
		self.sizeMin,
		self.sizeMax,
		self.xspeed,
		self.yspeed,
		self.density,
		state.intensity,
		self.stroke,
		self.color
	)
end

function RainWeather.drawUnder(self: RainWeather, state: any)
	Weather.drawSplashes(
		self.splashes,
		self.sizeMax,
		self.density,
		state.intensity,
		state.opacity,
		self.splashTimeScale,
		self.stroke,
		self.color,
		self.liquid
	)
end

function RainWeather.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == RainWeather then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return RainWeather
