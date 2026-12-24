--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/MechComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- A unit on two legs: its base turns apart from its body, and large ones wade.
local Angles = require("../../arc/math/Angles")
local Effect: any = require("../Effect")
local ElevationMoveComp = require("./ElevationMoveComp")
local Geometry = require("../../arc/math/geom/Geometry")
local HitboxComp = require("./HitboxComp")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local UnitComp = require("./UnitComp")
local lazy = require("../../java/lazy")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

-- Vars.tilesize
local tilesize = 8

local MechComp = {}

export type Fields = {
	baseRotation: number,
	walkTime: number,
	walkExtension: number,
	walked: boolean,
}

MechComp.fields = {
	baseRotation = 0,
	walkTime = 0,
	walkExtension = 0,
	walked = false,
} :: Fields

MechComp.component = {
	name = "MechComp",
	depends = { PosComp, HitboxComp, UnitComp, ElevationMoveComp } :: { any },
	sync = { baseRotation = "slerp" },
	syncLocal = { baseRotation = true },
	replace = { drownFloor = true, rotateMove = true },
}

local vars = lazy(function(): any
	return (require :: any)("../../Vars")
end)

function MechComp.update(entity: any)
	local Vars = vars()
	local type = entity.type
	--trigger animation only when walking manually
	if entity.walked or Vars.net:client() or entity:isRemote() then
		local len = entity:deltaLen()
		local pace = Mathf.clamp(f32(f32(len / type.speed) / Time.delta))
		entity.baseRotation = Angles.moveToward(
			entity.baseRotation,
			entity:deltaAngle(),
			f32(f32(type.baseRotateSpeed * pace) * Time.delta)
		)
		entity.walkTime = f32(entity.walkTime + len)
		entity.walked = false
	end

	--update mech effects
	local extend = entity:walkExtend(false)
	local base = entity:walkExtend(true)
	local extendScl = math.fmod(base, 1)

	local lastExtend = entity.walkExtension

	if
		not Vars.headless
		and extendScl < lastExtend
		and math.fmod(base, 2) > 1
		and not entity:isFlying()
		and Vars.player ~= nil
		and not entity:inFogTo(Vars.player.team)
	then
		local side = -Mathf.sign(extend)
		local width, length = f32(f32(entity.hitSize / 2) * side), f32(type.mechStride * f32(1.35))

		local cx = f32(entity.x + Angles.trnsx(entity.baseRotation, length, width))
		local cy = f32(entity.y + Angles.trnsy(entity.baseRotation, length, width))

		if type.stepShake > 0 then
			Effect.shake(type.stepShake, type.stepShake, cx, cy)
		end

		if type.mechStepParticles then
			Effect.floorDust(cx, cy, f32(entity.hitSize / 8))
		end
		type.stepSound:at(cx, cy, f32(type.stepSoundPitch + Mathf.range(f32(0.1))), type.stepSoundVolume)
	end

	entity.walkExtension = extendScl
end

function MechComp.drownFloor(entity: any): any
	--large mechs can only drown when all the nearby floors are deep
	if entity.hitSize >= 12 and entity:canDrown() then
		-- nor where the one below isn't, which saves asking for the eight
		if not entity:floorOn():isDeep() then
			return nil
		end
		local world = vars().world
		for _, p in Geometry.d8Field do
			local f = world:floorWorld(f32(entity.x + p.x * tilesize), f32(entity.y + p.y * tilesize))
			if not f:isDeep() then
				return nil
			end
		end
	end
	return entity:floorOn()
end

function MechComp.walkExtend(entity: any, scaled: boolean): number
	local stride = entity.type.mechStride
	--now ranges from -maxExtension to maxExtension*3
	local raw = math.fmod(entity.walkTime, f32(stride * 4))

	if scaled then
		return f32(raw / stride)
	end

	if raw > f32(stride * 3) then
		raw = f32(raw - f32(stride * 4))
	elseif raw > stride then
		-- upstream's branches for one and for two strides are the same
		raw = f32(f32(stride * 2) - raw)
	end

	return raw
end

function MechComp.rotateMove(entity: any, vec: any)
	--mechs use baseRotation to rotate, not rotation.
	entity:moveAt(Tmp.v2:trns(entity.baseRotation, vec:len()))

	if not vec:isZero() then
		entity.baseRotation =
			Angles.moveToward(entity.baseRotation, vec:angle(), f32(entity.type.rotateSpeed * Num.max(Time.delta, 1)))
	end
end

function MechComp.moveAt(entity: any, vector: any, _acceleration: number?)
	--mark walking state when moving in a controlled manner
	if not vector:isZero() then
		entity.walked = true
	end
end

function MechComp.approach(entity: any, vector: any)
	--mark walking state when moving in a controlled manner
	if not vector:isZero(f32(0.001)) then
		entity.walked = true
	end
end

return MechComp
