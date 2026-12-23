--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/WaterMoveComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: no trails, which only drawing reads.

-- A unit that floats: anything but deep enough water stops it.
--
-- Partial (port/status.json): tleft and tright, the wake, are nil until the view lane's Trail. Only draw() reads them,
-- so update() and add(), which only keep them, do nothing, and draw() errors "not yet ported".
local EntityCollisions = require("../EntityCollisions")
local HitboxComp = require("./HitboxComp")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local UnitComp = require("./UnitComp")
local VelComp = require("./VelComp")
local lazy = require("../../java/lazy")

local f32 = Num.f32

local WaterMoveComp = {}

local blocks = lazy(function(): any
	return (require :: any)("../../content/Blocks")
end)

local function noTrail(): any
	return nil
end

WaterMoveComp.fields = {}

WaterMoveComp.component = {
	name = "WaterMoveComp",
	depends = { PosComp, VelComp, HitboxComp, UnitComp } :: { any },
	fresh = {
		{ name = "tleft", make = noTrail },
		{ name = "tright", make = noTrail },
		{
			name = "trailColor",
			make = function(): any
				return blocks().water.mapColor:cpy():mul(1.5)
			end,
		},
	},
	replace = { solidity = true, onSolid = true, floorSpeedMultiplier = true },
}

function WaterMoveComp.update(_entity: any) end

function WaterMoveComp.add(_entity: any) end

function WaterMoveComp.draw(_entity: any)
	error("WaterMoveComp: not yet ported (Trail)", 2)
end

function WaterMoveComp.solidity(entity: any): ((number, number) -> boolean)?
	return if entity:isFlying() or entity:ignoreSolids() then nil else EntityCollisions.waterSolid
end

function WaterMoveComp.onSolid(entity: any): boolean
	return EntityCollisions.waterSolid(entity:tileX(), entity:tileY())
end

function WaterMoveComp.floorSpeedMultiplier(entity: any): number
	local on = if entity:isFlying() then blocks().air:asFloor() else entity:floorOn()
	return f32((if on.shallow then 1 else f32(1.3)) * entity.speedMultiplier)
end

function WaterMoveComp.onLiquid(entity: any): boolean
	local tile = entity:tileOn()
	return tile ~= nil and tile:floor().isLiquid
end

return WaterMoveComp
