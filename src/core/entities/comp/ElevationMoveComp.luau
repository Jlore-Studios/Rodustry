--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/ElevationMoveComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- A unit that walks: solid tiles stop it unless it flies.
local EntityCollisions = require("../EntityCollisions")
local HitboxComp = require("./HitboxComp")
local PosComp = require("./PosComp")
local UnitComp = require("./UnitComp")
local VelComp = require("./VelComp")

local ElevationMoveComp = {}

ElevationMoveComp.fields = {}

ElevationMoveComp.component = {
	name = "ElevationMoveComp",
	depends = { VelComp, PosComp, HitboxComp, UnitComp } :: { any },
	replace = { solidity = true },
}

function ElevationMoveComp.solidity(entity: any): ((number, number) -> boolean)?
	return if entity:isFlying() or entity:ignoreSolids() then nil else EntityCollisions.solid
end

return ElevationMoveComp
