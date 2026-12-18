--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weather/RainWeather.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing.

-- Rain: falling streaks, and splashes on the ground and on its liquid.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": load, drawOver and drawUnder, and the
-- splash textures load finds, are rendering. splashes is Java's array of 12 nulls until load fills it, which a Luau
-- array of nils can't keep the length of: SPLASHES is that length, and the content check compares arrays without
-- their trailing nulls.
local Color = require("../../arc/graphics/Color")
local Liquids = require("../../content/Liquids")
local Weather = require("../Weather")

local RainWeather = setmetatable({}, Weather)
RainWeather.__index = RainWeather

export type RainWeather = any

local function notPorted(what: string): never
	error(`RainWeather: not yet ported ({what})`, 3)
end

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
	-- TextureRegions, which load finds: rendering.
	self.splashes = table.create(SPLASHES)
	self.color = Color.valueOf("7a95eaff")
end

function RainWeather.new(name: string): RainWeather
	local self = setmetatable({}, RainWeather)
	RainWeather.construct(self, name)
	return self
end

function RainWeather.load(_self: RainWeather)
	notPorted("rendering")
end

function RainWeather.drawOver(_self: RainWeather, _state: any)
	notPorted("rendering")
end

function RainWeather.drawUnder(_self: RainWeather, _state: any)
	notPorted("rendering")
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
