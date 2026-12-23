--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/LaunchCoreComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- A core on its way up, as a client draws it.
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawComp = require("./DrawComp")
local Drawf = require("../../graphics/Drawf")
local Fill = require("../../arc/graphics/g2d/Fill")
local Fx = require("../../content/Fx")
local Interp = require("../../arc/math/Interp")
local Interval = require("../../arc/util/Interval")
local Layer = require("../../graphics/Layer")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local TimedComp = require("./TimedComp")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32

local LaunchCoreComp = {}

export type Fields = {}

LaunchCoreComp.fields = {} :: Fields

LaunchCoreComp.component = {
	name = "LaunchCoreComp",
	depends = { DrawComp, TimedComp } :: { any },
	nulls = { "block" },
	fresh = {
		{
			name = "in",
			make = function(): any
				return Interval.new()
			end,
		},
	},
}

function LaunchCoreComp.draw(entity: any)
	local alpha = entity:foutInterp(Interp.pow5Out)
	local scale = f32(f32(f32(1 - alpha) * f32(1.4)) + 1)
	local cx, cy = entity:cx(), entity:cy()
	local rotation = f32(entity:fin() * f32(140 + Mathf.randomSeedRange(entity.id, 50)))

	Draw.z(f32(Layer.effect + f32(0.001)))

	Draw.color(Pal.engine)

	local rad = f32(f32(0.2) + entity:fslope())
	local rscl = f32((entity.block.size - 1) * f32(0.85))
	local reach = f32(f32(rad + scale) - 1)

	Fill.light(
		cx,
		cy,
		10,
		f32(f32(25 * reach) * rscl),
		Tmp.c2:set(Pal.engine):aFloat(alpha),
		Tmp.c1:set(Pal.engine):aFloat(0)
	)

	Draw.alpha(alpha)
	for i = 0, 3 do
		Drawf.tri(cx, cy, f32(6 * rscl), f32(f32(40 * reach) * rscl), f32(i * 90 + rotation))
	end

	Draw.color()

	Draw.z(Layer.weather - 1)

	local region = entity.block.fullIcon
	scale = f32(scale * region:scl())
	local rw, rh = f32(region.width * scale), f32(region.height * scale)

	Draw.alpha(alpha)
	Draw.rect(region, cx, cy, rw, rh, f32(rotation - 45))

	Tmp.v1:trns(225, f32(entity:finInterp(Interp.pow3In) * 250))

	Draw.z(Layer.flyingUnit + 1)
	Draw.color(0, 0, 0, f32(f32(0.22) * alpha))
	Draw.rect(region, f32(cx + Tmp.v1.x), f32(cy + Tmp.v1.y), rw, rh, f32(rotation - 45))

	Draw.reset()
end

function LaunchCoreComp.cx(entity: any): number
	return f32(
		entity.x + f32(entity:finInterp(Interp.pow2In) * f32(12 + Mathf.randomSeedRange(Num.int32(entity.id + 3), 4)))
	)
end

function LaunchCoreComp.cy(entity: any): number
	return f32(
		entity.y + f32(entity:finInterp(Interp.pow5In) * f32(100 + Mathf.randomSeedRange(Num.int32(entity.id + 2), 30)))
	)
end

function LaunchCoreComp.update(entity: any)
	local r = 4
	if entity["in"]:get(f32(3 - f32(entity:fin() * 2))) then
		Fx.rocketSmokeLarge:at(f32(entity:cx() + Mathf.range(r)), f32(entity:cy() + Mathf.range(r)), entity:fin())
	end
end

return LaunchCoreComp
