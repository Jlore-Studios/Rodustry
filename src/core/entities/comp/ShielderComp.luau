--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/ShielderComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- An entity a shield can absorb.
local DamageComp = require("./DamageComp")
local PosComp = require("./PosComp")
local TeamComp = require("./TeamComp")

local ShielderComp = {}

export type Fields = {}

ShielderComp.fields = {} :: Fields

ShielderComp.component = {
	name = "ShielderComp",
	depends = { DamageComp, TeamComp, PosComp } :: { any },
	empty = { absorb = true },
}

function ShielderComp.absorb(_entity: any) end

return ShielderComp
