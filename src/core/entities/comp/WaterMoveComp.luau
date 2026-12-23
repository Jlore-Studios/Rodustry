--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/WaterMoveComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- A unit that floats: anything but deep enough water stops it.
local Angles = require("../../arc/math/Angles")
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local EntityCollisions = require("../EntityCollisions")
local HitboxComp = require("./HitboxComp")
local Layer = require("../../graphics/Layer")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Trail = require("../../graphics/Trail")
local UnitComp = require("./UnitComp")
local VelComp = require("./VelComp")
local lazy = require("../../java/lazy")

local f32 = Num.f32

local WaterMoveComp = {}

local blocks = lazy(function(): any
	return (require :: any)("../../content/Blocks")
end)

local vars = lazy(function(): any
	return (require :: any)("../../Vars")
end)

local function newTrail(): any
	return Trail.new(1)
end

WaterMoveComp.fields = {}

WaterMoveComp.component = {
	name = "WaterMoveComp",
	depends = { PosComp, VelComp, HitboxComp, UnitComp } :: { any },
	fresh = {
		{ name = "tleft", make = newTrail },
		{ name = "tright", make = newTrail },
		{
			name = "trailColor",
			make = function(): any
				return blocks().water.mapColor:cpy():mul(1.5)
			end,
		},
	},
	replace = { solidity = true, onSolid = true, floorSpeedMultiplier = true },
}

function WaterMoveComp.update(entity: any)
	local world = vars().world
	local type = entity.type
	local flying = entity:isFlying()
	local facing = f32(entity.rotation - 90)
	for i = 0, 1 do
		local t = if i == 0 then entity.tleft else entity.tright
		t.length = type.trailLength

		local side = if i == 0 then -type.waveTrailX else type.waveTrailX
		local cx = f32(Angles.trnsx(facing, side, type.waveTrailY) + entity.x)
		local cy = f32(Angles.trnsy(facing, side, type.waveTrailY) + entity.y)
		t:update(cx, cy, if world:floorWorld(cx, cy).isLiquid and not flying then 1 else 0)
	end
end

function WaterMoveComp.add(entity: any)
	entity.tleft:clear()
	entity.tright:clear()
end

function WaterMoveComp.draw(entity: any)
	--TODO: move to UnitType
	local z = Draw.z()

	Draw.z(Layer.debris)

	local tile = entity:tileOn()
	local floor = if tile == nil then blocks().air:asFloor() else tile:floor()
	local color =
		Tmp.c1:set(if floor.mapColor:equals(Color.black) then blocks().water.mapColor else floor.mapColor):mul(1.5)
	entity.trailColor:lerp(color, Mathf.clamp(f32(Time.delta * f32(0.04))))

	entity.tleft:draw(entity.trailColor, entity.type.trailScl)
	entity.tright:draw(entity.trailColor, entity.type.trailScl)

	Draw.z(z)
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
