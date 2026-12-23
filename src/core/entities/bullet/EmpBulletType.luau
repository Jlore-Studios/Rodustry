--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/EmpBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but the block indexer.

-- An EMP bullet: boosts allies, slows the enemy's power.
--
-- Partial (port/status.json): hit errors "not yet ported (the block indexer)" until Vars has one.
local Damage = require("../Damage")
local Fx = require("../../content/Fx")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Units = require("../Units")
local Vars = require("../../Vars")
local BasicBulletType = require("./BasicBulletType")

local f32 = Num.f32

local EmpBulletType = setmetatable({}, BasicBulletType)
EmpBulletType.__index = EmpBulletType

export type EmpBulletType = any

local function notPorted(what: string): never
	error(`EmpBulletType: not yet ported ({what})`, 3)
end

function EmpBulletType.construct(self: EmpBulletType)
	BasicBulletType.construct(self, nil, nil, nil)
	self.radius = 100
	self.timeIncrease = f32(2.5)
	self.timeDuration = 600
	self.powerDamageScl = 2
	self.powerSclDecrease = f32(0.2)
	self.hitPowerEffect = Fx.hitEmpSpark
	self.chainEffect = Fx.chainEmp
	self.applyEffect = Fx.heal
	self.hitUnits = true
	self.unitDamageScl = f32(0.7)
end

function EmpBulletType.new(): EmpBulletType
	local self = setmetatable({}, EmpBulletType)
	EmpBulletType.construct(self)
	return self
end

function EmpBulletType.hit(self: EmpBulletType, b: any, hitx: number?, hity: number?, createFrags: boolean?)
	local x: number, y: number = if hitx == nil then b.x else hitx, if hity == nil then b.y else hity
	BasicBulletType.hit(self, b, x, y, createFrags)

	if not b.absorbed then
		local indexer = Vars.indexer or notPorted("the block indexer")
		indexer:allBuildings(x, y, self.radius, function(other: any)
			if other.team == b.team then
				if other.block.hasPower and other.block.canOverdrive and other.timeScale < self.timeIncrease then
					other:applyBoost(self.timeIncrease, self.timeDuration)
					self.chainEffect:at(x, y, 0, self.hitColor, other)
					self.applyEffect:at(other, f32(other.block.size * 7))
				end

				if other.block.hasPower and other:damaged() then
					other:heal(f32(f32(f32(self.healPercent / 100) * other.maxHealth) + self.healAmount))
					Fx.healBlockFull:at(other.x, other.y, other.block.size, self.hitColor, other.block)
					self.applyEffect:at(other, f32(other.block.size * 7))
				end
			elseif other.power ~= nil then
				local absorber = Damage.findAbsorber(b.team, x, y, other.x, other.y)
				if absorber ~= nil then
					other = absorber
				end

				if other.power ~= nil and other.power.graph:getLastPowerProduced() > 0 then
					other:applySlowdown(self.powerSclDecrease, self.timeDuration)
					other:damage(f32(self.damage * self.powerDamageScl))
					self.hitPowerEffect:at(other.x, other.y, b:angleTo(other), self.hitColor)
					self.chainEffect:at(x, y, 0, self.hitColor, other)
				end
			end
		end)

		if self.hitUnits then
			Units.nearbyEnemies(b.team, x, y, self.radius, function(other: any)
				if other.team ~= b.team and other:hittable() then
					local absorber = Damage.findAbsorber(b.team, x, y, other.x, other.y)
					if absorber ~= nil then
						return
					end

					self.hitPowerEffect:at(other.x, other.y, b:angleTo(other), self.hitColor)
					self.chainEffect:at(x, y, 0, self.hitColor, other)
					other:damage(f32(self.damage * self.unitDamageScl))
					if Mathf.chance(self.statusChance) then
						other:apply(self.status, self.statusDuration)
					end
				end
			end)
		end
	end
end

function EmpBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == EmpBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return EmpBulletType
