--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/OwnerComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- An entity that another one made.
local EntityComp = require("./EntityComp")

local OwnerComp = {}

export type Fields = {
	owner: any?,
}

OwnerComp.fields = {}

OwnerComp.component = {
	name = "OwnerComp",
	depends = { EntityComp } :: { any },
	nulls = { "owner" },
}

return OwnerComp
