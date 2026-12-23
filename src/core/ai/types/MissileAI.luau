--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/MissileAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: whole, but for calls to Units, not yet ported.

-- A missile unit: it flies forward forever, turns to where its shooter aims, and dies on the first enemy building.
local AIController = require("../../entities/units/AIController")
local EntityProcess = require("../../entities/EntityProcess")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pending = require("../Pending")
local Vars = require("../../Vars")

local Units = Pending.module("Units")

local f32 = Num.f32
local vec = AIController.vec
local timerTarget = AIController.timerTarget

local MissileAI = setmetatable({}, AIController)
MissileAI.__index = MissileAI

function MissileAI.construct(self: any)
	AIController.construct(self)
	self.shooter = nil
end

function MissileAI.new(): any
	local self = setmetatable({}, MissileAI)
	MissileAI.construct(self)
	return self
end

function MissileAI.instanceOf(x: any): boolean
	return AIController.isA(x, MissileAI)
end

function MissileAI.resetTimers(self: any)
	self.timer:reset(timerTarget, 5)
end

function MissileAI.updateMovement(self: any)
	self:unloadPayloads()

	local unit = self.unit
	local shooter = self.shooter
	local flown = if EntityProcess.is(unit, "TimedKillComp") then unit.time else 1000000

	if flown >= unit.type.homingDelay and shooter ~= nil and not shooter.dead then
		unit:lookAt(shooter.aimX, shooter.aimY)
	end

	-- move forward forever
	local accelTime = unit.type.missileAccelTime
	unit:moveAt(
		vec:trns(
			unit.rotation,
			if accelTime <= 0
				then unit:speed()
				else f32(Mathf.pow(Num.min(f32(flown / accelTime), 1), 2) * unit:speed())
		)
	)

	local build = unit:buildOn()

	-- kill instantly on enemy building contact
	if
		build ~= nil
		and unit.type.targetGround
		and build.team ~= unit.team
		and (build == self.targetField or not build.block.underBullets)
	then
		unit.hasTarget = true
		unit:kill()
	end
end

function MissileAI.target(self: any, x: number, y: number, range: number, air: boolean, ground: boolean): any?
	return Units.closestTarget(self.unit.team, x, y, range, function(u: any): boolean
		return u:checkTarget(air, ground) and not u:isMissile()
	end, function(t: any): boolean
		local shooter = self.shooter
		return ground
			and (
				not t.block.underBullets
				or (shooter ~= nil and t == Vars.world:buildWorld(shooter.aimX, shooter.aimY))
			)
	end)
end

function MissileAI.retarget(self: any): boolean
	-- more frequent retarget due to high speed
	return self.timer:get(timerTarget, 4)
end

return MissileAI
