--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/EffectStateComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- An effect in the world: what Effect.create makes. The @EntityDef, with ChildComp, assembles in
-- entities/EffectState.luau.
local ChildComp = require("./ChildComp")
local Color = require("../../arc/graphics/Color")
local DrawComp = require("./DrawComp")
local PosComp = require("./PosComp")
local RotComp = require("./RotComp")
local TimedComp = require("./TimedComp")

local EffectStateComp = {}

export type Fields = {
	color: any,
	effect: any?,
	data: any?,
}

EffectStateComp.fields = {}

EffectStateComp.component = {
	name = "EffectStateComp",
	depends = { PosComp, DrawComp, TimedComp, RotComp, ChildComp } :: { any },
	base = true,
	fresh = {
		{
			name = "color",
			make = function()
				return Color.new(Color.white)
			end,
		},
	},
	nulls = { "effect", "data" },
	replace = { clipSize = true },
}

function EffectStateComp.draw(entity: any)
	entity.lifetime = entity.effect:render(
		entity.id,
		entity.color,
		entity.time,
		entity.lifetime,
		entity.rotation,
		entity.x,
		entity.y,
		entity.data
	)
end

function EffectStateComp.clipSize(entity: any): number
	return entity.effect.clip
end

return EffectStateComp
