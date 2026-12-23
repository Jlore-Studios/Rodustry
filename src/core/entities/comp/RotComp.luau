--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/RotComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- An entity that faces a direction, in degrees.
local EntityComp = require("./EntityComp")

local RotComp = {}

export type Fields = {
	rotation: number,
}

RotComp.fields = {
	rotation = 0,
} :: Fields

RotComp.component = {
	name = "RotComp",
	depends = { EntityComp } :: { any },
	sync = { rotation = "slerp" },
	syncLocal = { rotation = true },
}

return RotComp
