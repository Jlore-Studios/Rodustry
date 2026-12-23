--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/LogicAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- A unit a logic processor controls: ucontrol's instructions set what it does, and it goes back to its own controller
-- when none has for a while.
local AIController = require("../../entities/units/AIController")
local BuildPlan = require("../../entities/units/BuildPlan")
local LUnitControl = require("../../logic/LUnitControl")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local ObjectMap = require("../../arc/struct/ObjectMap")
local ObjectSet = require("../../arc/struct/ObjectSet")
local PosTeam = require("../../entities/PosTeam")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Vars = require("../../Vars")

local f32 = Num.f32

-- Pathfinder.fieldCore, a constant.
local fieldCore = 0

local LogicAI = setmetatable({}, AIController)
LogicAI.__index = LogicAI

-- Minimum delay between item transfers.
LogicAI.transferDelay = 60 * 1.5
-- Time after which the unit resets its controlled and reverts to a normal unit.
LogicAI.logicControlTimeout = 60 * 10

function LogicAI.construct(self: any)
	AIController.construct(self)
	self.control = LUnitControl.idle
	self.moveX = 0
	self.moveY = 0
	self.moveRad = 0
	self.controlTimer = LogicAI.logicControlTimeout
	self.targetTimer = 0
	self.controller = nil
	self.plan = BuildPlan.new()

	-- special cache for instruction to store data
	self.execCache = ObjectMap.new()

	-- type of aiming to use
	self.aimControl = LUnitControl.stop

	-- whether to use the boost (certain units only)
	self.boost = false
	-- main target set for shootP
	self.mainTarget = nil
	-- whether to shoot at all
	self.shoot = false
	-- target shoot positions for manual aiming
	self.posTarget = PosTeam.create()

	self.radars = ObjectSet.new()
end

function LogicAI.new(): any
	local self = setmetatable({}, LogicAI)
	LogicAI.construct(self)
	return self
end

function LogicAI.instanceOf(x: any): boolean
	return AIController.isA(x, LogicAI)
end

-- LogicAI state should not be reset after reading.
function LogicAI.keepState(_self: any): boolean
	return true
end

function LogicAI.updateMovement(self: any)
	local unit = self.unit
	if self.targetTimer > 0 then
		self.targetTimer = f32(self.targetTimer - Time.delta)
	else
		self.radars:clear()
		self.targetTimer = 40
	end

	-- timeout when not controlled by logic for a while
	if self.controlTimer > 0 and self.controller ~= nil and self.controller:isValid() then
		self.controlTimer = f32(self.controlTimer - Time.delta)
	else
		unit:resetController()
		return
	end

	local control = self.control
	if control == LUnitControl.move then
		self:moveTo(Tmp.v1:set(self.moveX, self.moveY), 1, 30)
	elseif control == LUnitControl.approach then
		self:moveTo(Tmp.v1:set(self.moveX, self.moveY), f32(self.moveRad - 7), 7, true, nil)
	elseif control == LUnitControl.pathfind then
		if unit:isFlying() then
			self:moveTo(Tmp.v1:set(self.moveX, self.moveY), 1, 30)
		else
			local result = (Vars :: any).controlPath:getPathPosition(unit, Tmp.v2:set(self.moveX, self.moveY))
			if result.move then
				self:moveTo(result.dest, 1, if Tmp.v2:epsilonEquals(result.dest, f32(4.1)) then 30 else 0)
			end
		end
	elseif control == LUnitControl.autoPathfind then
		local core = unit:closestEnemyCore()

		if core == nil or not unit:within(core, f32(unit:range() * 0.5)) then
			local rules = Vars.state.rules
			local move = true
			local spawner = nil

			if rules.waves and unit.team == rules.defaultTeam then
				spawner = self:getClosestSpawner()
				if spawner ~= nil and unit:within(spawner, f32(rules.dropZoneRadius + 120)) then
					move = false
				end
			end

			if move then
				if unit:isFlying() then
					local target = if core == nil then spawner else core
					if target ~= nil then
						self:moveTo(target, f32(unit:range() * 0.5))
					end
				else
					self:pathfind(fieldCore)
				end
			end
		end
	elseif control == LUnitControl.stop then
		unit:clearBuilding()
	end

	if unit.type.canBoost and not unit.type.flying then
		local shouldBoost = self.boost or unit:onSolid() or (unit:isFlying() and not unit:canLand())
		unit.elevation = Mathf.approachDelta(
			unit.elevation,
			Mathf.num(shouldBoost),
			if shouldBoost then unit.type.riseSpeed else unit.type.descentSpeed
		)
	end

	-- look where moving if there's nothing to aim at
	if not self.shoot or not unit.type.omniMovement then
		unit:lookAt(unit:prefRotation())
	elseif unit:hasWeapons() and #unit.mounts > 0 and not unit.mounts[1].weapon.ignoreRotation then
		-- if there is, look at the object
		unit:lookAt(unit.mounts[1].aimX, unit.mounts[1].aimY)
	end
end

function LogicAI.checkTargetTimer(self: any, radar: any): boolean
	return self.radars:add(radar)
end

function LogicAI.checkTarget(_self: any, _target: any?, _x: number, _y: number, _range: number): boolean
	return false
end

-- always retarget
function LogicAI.retarget(_self: any): boolean
	return true
end

function LogicAI.invalid(_self: any, _target: any?): boolean
	return false
end

function LogicAI.shouldShoot(self: any): boolean
	return self.shoot and not (self.unit.type.canBoost and self.boost)
end

-- always aim for the main target
function LogicAI.target(self: any, _x: number, _y: number, _range: number, _air: boolean, _ground: boolean): any?
	if self.aimControl == LUnitControl.target then
		return self.posTarget
	elseif self.aimControl == LUnitControl.targetp then
		return self.mainTarget
	end
	return nil
end

return LogicAI
