--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/LegsComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: resetLegs' two are one method.

-- A unit on many legs: each foot stays where it stands while the body moves, until its group steps.
--
--   - resetLegs() and resetLegs(legLength) are one method. The arrays legs and Java's index i keep their meaning, i
--     from 0: legs[i + 1] is Java's legs[i].
local Angles = require("../../arc/math/Angles")
local Color = require("../../arc/graphics/Color")
local Effect: any = require("../Effect")
local EntityCollisions = require("../EntityCollisions")
local Fx: any = require("../../content/Fx")
local HitboxComp = require("./HitboxComp")
local InverseKinematics = require("../../graphics/InverseKinematics")
local Leg = require("../Leg")
local LegDestroyData = require("../LegDestroyData")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local RotComp = require("./RotComp")
local Rules = require("../../game/Rules")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local UnitComp = require("./UnitComp")
local Vec2 = require("../../arc/math/geom/Vec2")
local lazy = require("../../java/lazy")

local damage = lazy(function(): any
	return (require :: any)("../Damage")
end)
local blocks = lazy(function(): any
	return (require :: any)("../../content/Blocks")
end)
local constructBlock = lazy(function(): any
	return (require :: any)("../../world/blocks/ConstructBlock")
end)

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local straightVec = Vec2.new()

-- vec.sub(x, y).clampLength(min, max).add(x, y), in numbers: each leg's joint and foot are held twice an update.
local function hold(vec: any, x: number, y: number, min: number, max: number)
	local dx, dy = f32(vec.x - x), f32(vec.y - y)
	local len2, min2, max2 = f32(f32(dx * dx) + f32(dy * dy)), f32(min * min), f32(max * max)
	local scale = 1
	if len2 >= max2 then
		scale = if len2 > max2 then f32(math.sqrt(f32(max2 / len2))) else 1
	elseif len2 <= min2 and len2 ~= 0 then
		scale = f32(math.sqrt(f32(min2 / len2)))
	end
	vec.x = f32(f32(dx * scale) + x)
	vec.y = f32(f32(dy * scale) + y)
end

local LegsComp = {}

export type Fields = {
	legs: { Leg.Leg },
	totalLength: number,
	moveSpace: number,
	baseRotation: number,
	lastDeepFloor: any,
	curMoveOffset: any,
}

LegsComp.fields = {
	totalLength = 0,
	moveSpace = 0,
	baseRotation = 0,
}

LegsComp.component = {
	name = "LegsComp",
	depends = { PosComp, RotComp, HitboxComp, UnitComp } :: { any },
	nulls = { "lastDeepFloor" },
	fresh = {
		{
			name = "legs",
			make = function(): any
				return {}
			end,
		},
		{
			name = "curMoveOffset",
			make = function(): any
				return Vec2.new()
			end,
		},
	},
	replace = { solidity = true, drownFloor = true },
	priority = { destroy = -1 },
}

local vars = lazy(function(): any
	return (require :: any)("../../Vars")
end)

function LegsComp.solidity(entity: any): ((number, number) -> boolean)?
	if entity:ignoreSolids() then
		return nil
	end
	return if entity.type.allowLegStep then EntityCollisions.legsSolid else EntityCollisions.solid
end

function LegsComp.drownFloor(entity: any): any
	return entity.lastDeepFloor
end

function LegsComp.add(entity: any)
	entity:resetLegs()
end

function LegsComp.unloaded(entity: any)
	entity:resetLegs(1)
end

function LegsComp.destroy(entity: any)
	local Vars = vars()
	if not entity:isAdded() or Vars.headless then
		return
	end

	local Damage = damage()
	local type = entity.type
	local legExplodeRad = f32(f32(type.legRegion.height / 4) / f32(1.45))

	--create effects for legs being destroyed
	for i, l in entity.legs do
		local base = entity:legOffset(Tmp.v1, i - 1):add(entity.x, entity.y)

		Tmp.v2:set(l.base):sub(l.joint):inv():setLength(type.legExtension)

		for _, vec in { base, l.joint, l.base } do
			Damage.dynamicExplosion(
				vec.x,
				vec.y,
				0,
				0,
				0,
				legExplodeRad,
				Vars.state.rules.damageExplosions,
				false,
				entity.team,
				type.deathExplosionEffect
			)
		end

		Fx.legDestroy:at(base.x, base.y, 0, LegDestroyData.new(base:cpy(), l.joint, type.legRegion))
		Fx.legDestroy:at(
			l.joint.x,
			l.joint.y,
			0,
			LegDestroyData.new(l.joint:cpy():add(Tmp.v2), l.base, type.legBaseRegion)
		)
	end
end

function LegsComp.resetLegs(entity: any, length: number?)
	local type = entity.type
	local legLength = if length == nil then type.legLength else length
	local count = type.legCount

	-- a new array of Java's length: legAngle reads that, not how many are filled
	entity.legs = table.create(count)
	for i = 1, count do
		entity.legs[i] = Leg.new()
	end

	if type.lockLegBase then
		entity.baseRotation = entity.rotation
	end

	for i = 0, count - 1 do
		local l = entity.legs[i + 1]

		local dstRot = entity:legAngle(i)
		local baseOffset = entity:legOffset(Tmp.v5, i):add(entity.x, entity.y)

		l.joint:trns(dstRot, f32(legLength / 2)):add(baseOffset)
		l.base:trns(dstRot, legLength):add(baseOffset)
	end
	entity.totalLength = Mathf.random(100)
end

function LegsComp.update(entity: any)
	local Vars = vars()
	local type = entity.type
	local deltaX, deltaY = entity.deltaX, entity.deltaY
	if Mathf.dst(deltaX, deltaY) > f32(0.001) then
		entity.baseRotation = Angles.moveToward(entity.baseRotation, Mathf.angle(deltaX, deltaY), type.rotateSpeed)
	end

	if type.lockLegBase then
		entity.baseRotation = entity.rotation
	end

	local legLength = type.legLength

	--set up initial leg positions
	if #entity.legs ~= type.legCount then
		entity:resetLegs()
	end

	local legs = entity.legs
	local count = #legs
	local half = Num.idiv(count, 2)
	local moveSpeed = type.legSpeed
	local div = math.max(Num.idiv(count, type.legGroupSize), 2)
	entity.moveSpace = f32(f32(f32(legLength / f32(1.6)) / f32(div / 2)) * type.legMoveSpace)
	--TODO should move legs even when still, based on speed. also, to prevent "slipping", make sure legs move when they are
	--too far from their destination
	entity.totalLength = f32(
		entity.totalLength
			+ (
				if type.legContinuousMove
					then f32(f32(type.speed * entity.speedMultiplier) * Time.delta)
					else Mathf.dst(deltaX, deltaY)
			)
	)

	local trns = f32(f32(entity.moveSpace * f32(0.85)) * type.legForwardScl)

	--rotation + offset vector
	local moving = entity:moving()
	local moveOffset = if not moving then Tmp.v4:setZero() else Tmp.v4:trns(Angles.angle(deltaX, deltaY), trns)
	--make it smooth, not jumpy
	moveOffset = entity.curMoveOffset:lerpDelta(moveOffset, f32(0.1))

	entity.lastDeepFloor = nil
	local deeps = 0

	local minLength, maxLength = f32(type.legMinLength * legLength), f32(type.legMaxLength * legLength)

	for i = 0, count - 1 do
		local dstRot = entity:legAngle(i)
		local baseOffset = entity:legOffset(Tmp.v5, i):add(entity.x, entity.y)
		local l = legs[i + 1]

		local baseX, baseY = baseOffset.x, baseOffset.y
		local joint, foot = l.joint, l.base

		--TODO is limiting twice necessary?
		hold(joint, baseX, baseY, f32(minLength / 2), f32(maxLength / 2))
		hold(foot, baseX, baseY, minLength, maxLength)

		local stageF = f32(f32(entity.totalLength + f32(i * type.legPairOffset)) / entity.moveSpace)
		local stage = Num.toInt(stageF)
		local group = Num.imod(stage, div)
		local move = i % div == group
		local side = i < half
		--back legs have reversed directions
		local backLeg = math.abs(i + 0.5 - count / 2) <= f32(0.501)
		if backLeg and type.flipBackLegs then
			side = not side
		end
		if type.flipLegSide then
			side = not side
		end

		l.moving = move
		l.stage = if moving then math.fmod(stageF, 1) else Mathf.lerpDelta(l.stage, 0, f32(0.1))

		local tile = Vars.world:tileWorld(l.base.x, l.base.y)

		if tile ~= nil and tile:isDeep() then
			deeps += 1
			entity.lastDeepFloor = tile:floor()
		end

		if l.group ~= group then
			--create effect when transitioning to a group it can't move in
			if not move and (moving or not type.legContinuousMove) and i % div == l.group then
				if not Vars.headless and Vars.player ~= nil and not entity:inFogTo(Vars.player.team) then
					local floor = if tile == nil then blocks().air:asFloor() else tile:floor()
					local floorColor = if tile == nil then Color.clear else tile:getFloorColor()
					if floor.isLiquid and tile ~= nil and tile:block() == blocks().air then
						floor.walkEffect:at(l.base.x, l.base.y, type.rippleScale, floorColor)
						floor.walkSound:at(entity.x, entity.y, 1, floor.walkSoundVolume)
					else
						Fx.unitLandSmall:at(l.base.x, l.base.y, type.rippleScale, floorColor)
						type.stepSound:at(
							l.base.x,
							l.base.y,
							f32(type.stepSoundPitch + Mathf.range(type.stepSoundPitchRange)),
							type.stepSoundVolume
						)
					end

					--shake when legs contact ground
					if type.stepShake > 0 then
						Effect.shake(type.stepShake, type.stepShake, l.base)
					end
				end

				if type.legSplashDamage > 0 and not entity.disarmed then
					local Damage = damage()
					local splash = f32(type.legSplashDamage * Rules.unitDamage(Vars.state.rules, entity.team))
					Damage.damage(entity.team, l.base.x, l.base.y, type.legSplashRange, splash, false, true)

					if tile ~= nil and tile:block().unitMoveBreakable then
						local ConstructBlock = constructBlock()
						ConstructBlock.deconstructFinish(tile, tile:block(), entity)
					end
				end
			end

			l.group = group
		end

		--join destination
		local jointDest, target = Tmp.v2, Tmp.v6
		local segment = f32(legLength / 2)
		target.x, target.y = f32(foot.x - baseX), f32(foot.y - baseY)
		InverseKinematics.solve(segment, segment, target, side, jointDest)
		local jointX, jointY = f32(jointDest.x + baseX), f32(jointDest.y + baseY)

		if move then
			local moveFract = math.fmod(stageF, 1)
			--leg destination
			local legDest = Tmp.v1:trns(dstRot, f32(legLength * type.legLengthScl))

			foot:lerpDelta(
				f32(f32(legDest.x + baseX) + moveOffset.x),
				f32(f32(legDest.y + baseY) + moveOffset.y),
				moveFract
			)
			joint:lerpDelta(jointX, jointY, f32(moveFract / 2))
		end

		joint:lerpDelta(jointX, jointY, f32(moveSpeed / 4))

		--limit again after updating
		hold(joint, baseX, baseY, f32(minLength / 2), f32(maxLength / 2))
		hold(foot, baseX, baseY, minLength, maxLength)
	end

	--when at least 1 leg is touching land, it can't drown
	if deeps ~= count or not entity:floorOn():isDeep() then
		entity.lastDeepFloor = nil
	end
end

function LegsComp.legOffset(entity: any, out: any, index: number): any
	local type = entity.type
	out:trns(entity:defaultLegAngle(index), type.legBaseOffset)

	if type.legStraightness > 0 then
		straightVec:trns(f32(entity:defaultLegAngle(index) - entity.baseRotation), type.legBaseOffset)
		straightVec.y = f32(f32(Mathf.sign(straightVec.y) * type.legBaseOffset) * type.legStraightLength)
		straightVec:rotate(entity.baseRotation)
		out:lerp(straightVec, type.baseLegStraightness)
	end

	return out
end

-- @return outwards facing angle of leg at the specified index.
function LegsComp.legAngle(entity: any, index: number): number
	local straightness = entity.type.legStraightness
	if straightness > 0 then
		local side = if index >= Num.idiv(#entity.legs, 2) then -90 else 90
		return Mathf.slerp(entity:defaultLegAngle(index), f32(side + entity.baseRotation), straightness)
	end
	return entity:defaultLegAngle(index)
end

function LegsComp.defaultLegAngle(entity: any, index: number): number
	local step = f32(360 / #entity.legs)
	return f32(f32(entity.baseRotation + f32(step * index)) + f32(step / 2))
end

return LegsComp
