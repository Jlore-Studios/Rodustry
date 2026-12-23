--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/Weather.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the nested WeatherStateComp as a mixin; no drawing.

-- Weather that is happening. Upstream nests the component in Weather. The @EntityDef assembles in
-- entities/WeatherState.luau.
--
-- Partial (port/status.json): draw, which has the weather draw over and under everything, errors "not yet ported" until
-- the renderer is.
local DrawComp = require("./DrawComp")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local SyncComp = require("./SyncComp")
local Time = require("../../arc/util/Time")
local Vec2 = require("../../arc/math/geom/Vec2")

local f32 = Num.f32

local WeatherStateComp = {}

export type Fields = {
	weather: any?,
	intensity: number,
	opacity: number,
	life: number,
	effectTimer: number,
	windVector: Vec2.Vec2,
}

-- How long weather takes to fade out, in ticks.
WeatherStateComp.fadeTime = 60 * 4

WeatherStateComp.fields = {
	intensity = 1,
	opacity = 0,
	life = 0,
	effectTimer = 0,
}

WeatherStateComp.component = {
	name = "WeatherStateComp",
	depends = { DrawComp, SyncComp } :: { any },
	base = true,
	nulls = { "weather" },
	fresh = {
		-- a pooled state keeps the direction it was made with
		{
			name = "windVector",
			make = function()
				return Vec2.new():setToRandomDirection()
			end,
		},
	},
}

local OPACITY_SPEED = f32(0.004)

function WeatherStateComp.init(entity: any, weather: any)
	entity.weather = weather
end

function WeatherStateComp.update(entity: any)
	if entity.life < WeatherStateComp.fadeTime then
		entity.opacity = Num.min(f32(entity.life / WeatherStateComp.fadeTime), entity.opacity)
	else
		entity.opacity = Mathf.lerpDelta(entity.opacity, 1, OPACITY_SPEED)
	end

	entity.life = f32(entity.life - Time.delta)

	entity.weather:update(entity)
	entity.weather:updateEffect(entity)

	if entity.life < 0 then
		entity:remove()
	end
end

function WeatherStateComp.draw(_entity: any)
	error("WeatherStateComp: not yet ported (rendering)", 2)
end

return WeatherStateComp
