--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/FlyingFollowAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: whole, but for calls to Units, not yet ported.

-- A support flyer of the wave team: it keeps by the strongest friendly unit near it. AI/wave team only!
local AIController = require("../../entities/units/AIController")
local FlyingAI = require("./FlyingAI")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pending = require("../Pending")
local Vars = require("../../Vars")

local Units = Pending.module("Units")

local f32 = Num.f32

local FlyingFollowAI = setmetatable({}, FlyingAI)
FlyingFollowAI.__index = FlyingFollowAI

function FlyingFollowAI.construct(self: any)
	AIController.construct(self)
	self.following = nil
end

function FlyingFollowAI.new(): any
	local self = setmetatable({}, FlyingFollowAI)
	FlyingFollowAI.construct(self)
	return self
end

function FlyingFollowAI.instanceOf(x: any): boolean
	return AIController.isA(x, FlyingFollowAI)
end

function FlyingFollowAI.updateMovement(self: any)
	self:unloadPayloads()

	local unit, target = self.unit, self.targetField
	local following = self.following
	if following ~= nil then
		local size = f32(AIController.sizeOf(following) / 2 * f32(1.1))
		self:moveTo(following, f32(f32(size + unit.hitSize / 2) + 15), 50)
	elseif target ~= nil and unit:hasWeapons() then
		self:moveTo(target, 80)
	end

	if self:shouldFaceTarget() then
		unit:lookAt(target)
	elseif following ~= nil then
		unit:lookAt(following)
	end

	if self.timer:get(AIController.timerTarget3, 30) then
		self.following = Units.closest(
			unit.team,
			unit.x,
			unit.y,
			Num.max(unit.type.range, 400),
			function(u: any): boolean
				return not u.dead and not FlyingFollowAI.instanceOf(u:controller()) and u.type ~= unit.type
			end,
			function(u: any, tx: number, ty: number): number
				return f32(-u.maxHealth + f32(Mathf.dst2(u.x, u.y, tx, ty) / 6400))
			end
		)
	end
end

function FlyingFollowAI.shouldFaceTarget(self: any): boolean
	local target = self.targetField
	return target ~= nil and (self.following == nil or self.unit:within(target, self.unit:range()))
end

function FlyingFollowAI.updateVisuals(self: any)
	local unit = self.unit
	if unit:isFlying() then
		if unit.type.wobble then
			unit:wobble()
		end

		if not self:shouldFaceTarget() then
			unit:lookAt(unit:prefRotation())
		end
	end
end

function FlyingFollowAI.fallback(_self: any): any?
	return FlyingAI.new()
end

function FlyingFollowAI.useFallback(self: any): boolean
	-- only AI teams use this controller
	local rules = Vars.state.rules
	return rules.pvp or rules.waveTeam ~= self.unit.team
end

return FlyingFollowAI
