--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/DrawComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- An entity that draws itself, and how far outside the camera it still does.
local PosComp = require("./PosComp")

local DrawComp = {}

export type Fields = {}

DrawComp.fields = {} :: Fields

DrawComp.component = {
	name = "DrawComp",
	depends = { PosComp } :: { any },
	empty = { draw = true },
}

-- Float.MAX_VALUE
local FLOAT_MAX = 3.4028234663852886e38

function DrawComp.clipSize(_entity: any): number
	return FLOAT_MAX
end

function DrawComp.draw(_entity: any) end

return DrawComp
