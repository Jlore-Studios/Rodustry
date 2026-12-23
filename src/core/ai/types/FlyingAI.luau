--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/FlyingAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- A flying unit: it goes for what its type's targetFlags name, circling or standing off, and carries units there.
--
-- In targetFlags, null means "the closest target". unit.type.targetFlags is Java's array without the null at its end,
-- which no Luau array can hold (UnitType's header). Every type upstream has ends its flags in exactly one, so here the
-- end of the array counts as that null.
local AIController = require("../../entities/units/AIController")
local BlockFlag = require("../../world/meta/BlockFlag")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Rand = require("../../arc/math/Rand")
local Vars = require("../../Vars")

local f32 = Num.f32

local rand = Rand.new()
local randomTargets = {
	BlockFlag.core,
	BlockFlag.storage,
	BlockFlag.generator,
	BlockFlag.launchPad,
	BlockFlag.factory,
	BlockFlag.repair,
	BlockFlag.battery,
	BlockFlag.reactor,
	BlockFlag.drill,
}

local FlyingAI = setmetatable({}, AIController)
FlyingAI.__index = FlyingAI

function FlyingAI.new(): any
	local self = setmetatable({}, FlyingAI)
	AIController.construct(self)
	return self
end

function FlyingAI.instanceOf(x: any): boolean
	return AIController.isA(x, FlyingAI)
end

function FlyingAI.updateMovement(self: any)
	self:unloadPayloads()

	local unit, target = self.unit, self.targetField
	if target ~= nil and unit:hasWeapons() then
		if unit.type.circleTarget then
			self:circleAttack(unit.type.circleTargetRadius)
		else
			self:moveTo(target, f32(unit.type.range * f32(0.8)))
			unit:lookAt(target)
		end
	end

	local rules = Vars.state.rules
	if target == nil and rules.waves and unit.team == rules.defaultTeam then
		self:moveTo(self:getClosestSpawner(), f32(rules.dropZoneRadius + 130))
	end
end

function FlyingAI.findTarget(self: any, x: number, y: number, range: number, air: boolean, ground: boolean): any?
	local result = self:findMainTarget(x, y, range, air, ground)

	-- if the main target is in range, use it, otherwise target whatever is closest
	return if self:checkTarget(result, x, y, range) then self:target(x, y, range, air, ground) else result
end

function FlyingAI.findMainTarget(self: any, x: number, y: number, range: number, air: boolean, ground: boolean): any?
	local unit = self.unit
	local core = self:targetFlag(x, y, BlockFlag.core, true)

	if core ~= nil and Mathf.within(x, y, core:getX(), core:getY(), range) then
		return core
	end

	local state = Vars.state
	if state.rules.randomWaveAI then
		-- when there are no waves, it's just random based on the unit
		rand:setSeed(Num.int32(unit.type.id + (if state.rules.waves then state.wave else unit.id)))
		-- try a few random flags first
		for _ = 1, 5 do
			local result = self:targetFlagActive(x, y, randomTargets[rand:randomInt(#randomTargets - 1) + 1], true)
			if result ~= nil then
				return result
			end
		end
		-- try the closest target
		local result = self:target(x, y, range, air, ground)
		if result ~= nil then
			return result
		end
	else
		if ground then
			for _, flag in unit.type.targetFlags do
				local result = self:targetFlagActive(x, y, flag, true)
				if result ~= nil then
					return result
				end
			end
		end
		local result = self:target(x, y, range, air, ground)
		if result ~= nil then
			return result
		end
	end

	return core
end

return FlyingAI
