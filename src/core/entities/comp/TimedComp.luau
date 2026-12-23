--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/TimedComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin; Scaled's defaults copied.

-- An entity with a lifetime, removed when it ends. Its progress is Scaled's.
local EntityComp = require("./EntityComp")
local Num = require("../../java/Num")
local Scaled = require("../../arc/math/Scaled")
local Time = require("../../arc/util/Time")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local TimedComp = {}

export type Fields = {
	time: number,
	lifetime: number,
}

TimedComp.fields = {
	time = 0,
	lifetime = 0,
} :: Fields

TimedComp.component = {
	name = "TimedComp",
	depends = { EntityComp } :: { any },
	-- called last so pooling and removal happens then.
	priority = { update = 100 },
}

TimedComp.fout = Scaled.fout
TimedComp.foutInterp = Scaled.foutInterp
TimedComp.finInterp = Scaled.finInterp
TimedComp.finpow = Scaled.finpow
TimedComp.foutpow = Scaled.foutpow
TimedComp.finpowdown = Scaled.finpowdown
TimedComp.foutpowdown = Scaled.foutpowdown
TimedComp.fslope = Scaled.fslope

function TimedComp.update(entity: any)
	entity.time = Num.min(f32(entity.time + Time.delta), entity.lifetime)

	if entity.time >= entity.lifetime then
		entity:remove()
	end
end

function TimedComp.fin(entity: any): number
	return f32(entity.time / entity.lifetime)
end

return TimedComp
