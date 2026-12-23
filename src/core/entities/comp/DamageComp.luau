--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/DamageComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- An entity that deals damage.
local EntityComp = require("./EntityComp")

local DamageComp = {}

export type Fields = {
	damage: number,
}

DamageComp.fields = {
	damage = 0,
} :: Fields

DamageComp.component = {
	name = "DamageComp",
	depends = { EntityComp } :: { any },
}

return DamageComp
