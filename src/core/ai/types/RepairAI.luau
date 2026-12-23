--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/RepairAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: whole, but for calls to Units, not yet ported.

-- A unit that repairs: it goes to the nearest damaged friendly building, and back to the core when enemies come near
-- while there is nothing to repair.
local AIController = require("../../entities/units/AIController")
local Building = require("../../entities/Building")
local ConstructBlock = require("../../world/blocks/ConstructBlock")
local Num = require("../../java/Num")
local Pending = require("../Pending")
local Time = require("../../arc/util/Time")
local UnitStance = require("../UnitStance")

local Units = Pending.module("Units")

local f32 = Num.f32
local timerTarget, timerTarget4 = AIController.timerTarget, AIController.timerTarget4

local RepairAI = setmetatable({}, AIController)
RepairAI.__index = RepairAI

RepairAI.retreatDst = 160
RepairAI.fleeRange = 310
RepairAI.retreatDelay = Time.toSeconds * 3

function RepairAI.construct(self: any)
	AIController.construct(self)
	self.avoid = nil
	self.retreatTimer = 0
	self.damagedTarget = nil
end

function RepairAI.new(): any
	local self = setmetatable({}, RepairAI)
	RepairAI.construct(self)
	return self
end

function RepairAI.instanceOf(x: any): boolean
	return AIController.isA(x, RepairAI)
end

function RepairAI.updateMovement(self: any)
	local unit, target = self.unit, self.targetField
	local isBuilding = Building.instanceOf(target)
	if isBuilding then
		local shoot = false

		if target:within(unit, unit.type.range) then
			unit:aim(target)
			shoot = true
		end

		unit:controlWeapons(shoot)
	elseif target == nil then
		unit:controlWeapons(false)
	end

	local hold = self:hasStance(UnitStance.holdPosition)

	if isBuilding and target.team == unit.team then
		if not hold then
			local near = f32(unit.type.range * f32(0.65))
			if unit.type.circleTarget then
				self:circleAttack(unit.type.circleTargetRadius)
			elseif not target:within(unit, near) then
				self:moveTo(target, near)
			end
		end

		if not unit.type.circleTarget then
			unit:lookAt(target)
		end
	end

	-- not repairing
	if not isBuilding and not hold then
		if self.timer:get(timerTarget4, 40) then
			self.avoid = self:target(unit.x, unit.y, RepairAI.fleeRange, true, true)
		end

		self.retreatTimer = f32(self.retreatTimer + Time.delta)
		if self.retreatTimer >= RepairAI.retreatDelay then
			-- fly away from enemy when not doing anything
			if self.avoid ~= nil then
				local core = unit:closestCore()
				if core ~= nil and not unit:within(core, RepairAI.retreatDst) then
					self:moveTo(core, RepairAI.retreatDst)
				end
			end
		end
	else
		self.retreatTimer = 0
	end
end

function RepairAI.updateTargeting(self: any)
	local unit = self.unit
	if self.timer:get(timerTarget, 15) then
		self.damagedTarget = Units.findDamagedTile(unit.team, unit.x, unit.y)
		if AIController.isBuild(self.damagedTarget, ConstructBlock, "ConstructBuild") then
			self.damagedTarget = nil
		end
	end

	if self.damagedTarget == nil then
		AIController.updateTargeting(self)
	else
		self.targetField = self.damagedTarget
	end
end

return RepairAI
