--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/LegsComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-25. Changes: only what a foot that comes down does, the first branch of update()'s loop.

-- A foot of a unit on many legs comes down where it is. LegsComp.update() has it so, and on a client whose sheets show an insect's legs
-- src/view/Treads does, which has the rest of that update shorter.
local Color = require("../arc/graphics/Color")
local Effect: any = require("./Effect")
local Fx: any = require("../content/Fx")
local Leg = require("./Leg")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Rules = require("../game/Rules")
local lazy = require("../java/lazy")

local f32 = Num.f32

local damage = lazy(function(): any
	return (require :: any)("./Damage")
end)
local blocks = lazy(function(): any
	return (require :: any)("../content/Blocks")
end)
local constructBlock = lazy(function(): any
	return (require :: any)("../world/blocks/ConstructBlock")
end)
local vars = lazy(function(): any
	return (require :: any)("../Vars")
end)

local Footfall = {}

function Footfall.lands(entity: any, l: Leg.Leg)
	local Vars = vars()
	local type = entity.type
	local tile = Vars.world:tileWorld(l.base.x, l.base.y)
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

return Footfall
