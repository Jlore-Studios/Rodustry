--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/DecalComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- A mark on the ground, a scorch or rubble, that fades at the end of its life. Only a client has them (Effect.decal).
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawComp = require("./DrawComp")
local Layer = require("../../graphics/Layer")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local RotComp = require("./RotComp")
local TimedComp = require("./TimedComp")

local f32 = Num.f32

local DecalComp = {}

export type Fields = {}

DecalComp.fields = {} :: Fields

DecalComp.component = {
	name = "DecalComp",
	depends = { DrawComp, TimedComp, RotComp, PosComp } :: { any },
	base = true,
	nulls = { "region" },
	fresh = {
		{
			name = "color",
			make = function(): any
				return Color.new(1, 1, 1, 1)
			end,
		},
	},
	replace = { clipSize = true },
}

function DecalComp.draw(entity: any)
	Draw.z(Layer.scorch)

	Draw.mixcol(entity.color, entity.color.a)
	Draw.alpha(f32(1 - Mathf.curve(entity:fin(), f32(0.98))))
	Draw.rect(entity.region, entity.x, entity.y, entity.rotation)
	Draw.reset()
end

function DecalComp.clipSize(entity: any): number
	return entity.region.width * 2
end

return DecalComp
