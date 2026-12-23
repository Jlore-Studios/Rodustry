--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/TimedKillComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin; Scaled's defaults copied.

-- Basically TimedComp, but it kills instead of removing. Its progress is Scaled's.
local EntityComp = require("./EntityComp")
local HealthComp = require("./HealthComp")
local Num = require("../../java/Num")
local Scaled = require("../../arc/math/Scaled")
local Time = require("../../arc/util/Time")

local f32 = Num.f32

local TimedKillComp = {}

export type Fields = {
	time: number,
	lifetime: number,
}

TimedKillComp.fields = {
	time = 0,
	lifetime = 0,
} :: Fields

TimedKillComp.component = {
	name = "TimedKillComp",
	depends = { EntityComp, HealthComp } :: { any },
	-- called last so pooling and removal happens then.
	priority = { update = 100 },
}

TimedKillComp.fout = Scaled.fout
TimedKillComp.foutInterp = Scaled.foutInterp
TimedKillComp.finInterp = Scaled.finInterp
TimedKillComp.finpow = Scaled.finpow
TimedKillComp.foutpow = Scaled.foutpow
TimedKillComp.finpowdown = Scaled.finpowdown
TimedKillComp.foutpowdown = Scaled.foutpowdown
TimedKillComp.fslope = Scaled.fslope

function TimedKillComp.update(entity: any)
	entity.time = Num.min(f32(entity.time + Time.delta), entity.lifetime)

	if entity.time >= entity.lifetime then
		entity:kill()
	end
end

function TimedKillComp.fin(entity: any): number
	return f32(entity.time / entity.lifetime)
end

return TimedKillComp
