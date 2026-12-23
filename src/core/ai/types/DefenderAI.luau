--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/DefenderAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: whole, but for calls to Units, not yet ported.

-- Stays by the strongest friendly unit nearby, or by a core, and shoots from there.
local AIController = require("../../entities/units/AIController")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pending = require("../Pending")
local Vars = require("../../Vars")

local Units = Pending.module("Units")

local f32 = Num.f32

local DefenderAI = setmetatable({}, AIController)
DefenderAI.__index = DefenderAI

function DefenderAI.new(): any
	local self = setmetatable({}, DefenderAI)
	AIController.construct(self)
	return self
end

function DefenderAI.instanceOf(x: any): boolean
	return AIController.isA(x, DefenderAI)
end

function DefenderAI.updateMovement(self: any)
	self:unloadPayloads()

	local unit, target = self.unit, self.targetField
	if target ~= nil then
		local size = f32(AIController.sizeOf(target) / 2 * f32(1.1))
		self:moveTo(target, f32(f32(size + unit.hitSize / 2) + 15), 50)
		unit:lookAt(target)
	end
end

function DefenderAI.updateTargeting(self: any)
	local unit = self.unit
	if self:retarget() then
		self.targetField = self:findTarget(unit.x, unit.y, unit:range(), true, true)
	end
end

function DefenderAI.findTarget(self: any, x: number, y: number, range: number, _air: boolean, _ground: boolean): any?
	local unit = self.unit
	-- Sort by max health and closer target.
	local result = Units.closest(unit.team, x, y, Num.max(range, 400), function(u: any): boolean
		return not u.dead and u.type ~= unit.type and u:targetable(unit.team) and u:playerControllable()
	end, function(u: any, tx: number, ty: number): number
		return f32(-u.maxHealth + f32(Mathf.dst2(u.x, u.y, tx, ty) / 6400))
	end)
	if result ~= nil then
		return result
	end

	-- return core if found
	local core = unit:closestCore()
	if core ~= nil then
		return core
	end

	-- for enemies, target the enemy core.
	local rules = Vars.state.rules
	if rules.waves and unit.team == rules.waveTeam then
		return unit:closestEnemyCore()
	end

	return nil
end

return DefenderAI
