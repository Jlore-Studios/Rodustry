--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/LaserTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: all of it.

-- A power turret that holds its beam for a stretch, then cools down before the next:
-- liquid coolant is what pays the cooldown down, so init will take any liquid consumer
-- as its coolant when BaseTurret's coolant lookup found none.
local Angles = require("../../../../arc/math/Angles")
local ConsumeLiquidBase = require("../../../consumers/ConsumeLiquidBase")
local Mathf = require("../../../../arc/math/Mathf")
local Num = require("../../../../java/Num")
local PowerTurret = require("./PowerTurret")
local Seq = require("../../../../arc/struct/Seq")
local Stat = require("../../../meta/Stat")
local StatValues = require("../../../meta/StatValues")
local Time = require("../../../../arc/util/Time")
local Turret = require("./Turret")
local Vars = require("../../../../Vars")

local f32 = Num.f32

local LaserTurret = setmetatable({}, PowerTurret)
LaserTurret.__index = LaserTurret

export type LaserTurret = any

function LaserTurret.construct(self: LaserTurret, name: string)
	PowerTurret.construct(self, name)
	self.firingMoveFract = f32(0.25)
	self.shootDuration = 100

	self.coolantMultiplier = 1
end

function LaserTurret.new(name: string): LaserTurret
	local self = setmetatable({}, LaserTurret)
	LaserTurret.construct(self, name)
	return self
end

function LaserTurret.setStats(self: LaserTurret)
	PowerTurret.setStats(self)

	self.stats:remove(Stat.booster)
	if self.coolant ~= nil then
		self.stats:add(
			Stat.input,
			StatValues.boosters(
				self.reload,
				self.coolant.amount,
				self.coolantMultiplier,
				false,
				function(liquid: any): boolean
					return self:consumesLiquid(liquid)
				end
			)
		)
	end
end

function LaserTurret.init(self: LaserTurret)
	Turret.init(self)

	if self.coolant == nil then
		self.coolant = self:findConsumer(function(c: any): boolean
			return ConsumeLiquidBase.instanceOf(c)
		end)
	end
end

-- Upstream's inner class LaserTurretBuild.
local PowerTurretBuild: any = PowerTurret.PowerTurretBuild
local BulletEntry: any = Turret.BulletEntry
local LaserTurretBuild: any = setmetatable({}, PowerTurretBuild)
LaserTurretBuild.__index = LaserTurretBuild
LaserTurret.LaserTurretBuild = LaserTurretBuild
LaserTurret.buildClass = LaserTurretBuild

function LaserTurretBuild.construct(self: any, block: any)
	PowerTurretBuild.construct(self, block)
	self.bullets = Seq.new()
end

function LaserTurretBuild.updateCooling(_self: any)
	--do nothing, cooling is irrelevant here
end

function LaserTurretBuild.shouldConsume(self: any): boolean
	--still consumes power when bullet is around
	if self.bullets:any() or self:isActive() then
		return true
	end
	return self.isShootingField
end

function LaserTurretBuild.placed(self: any)
	PowerTurretBuild.placed(self)

	self.reloadCounter = self.block.reload
end

function LaserTurretBuild.updateTile(self: any)
	PowerTurretBuild.updateTile(self)

	local block, bullets = self.block, self.bullets
	bullets:removeAll(function(b: any): boolean
		return not b.bullet:isAdded() or b.bullet.type == nil or b.life <= 0 or b.bullet.owner ~= self
	end)

	if bullets:any() then
		for _, entry in bullets do
			local bullet = entry.bullet
			local turned = f32(self.rotationField - 90)
			local sideX, sideY = f32(block.shootX + entry.x), f32(block.shootY + entry.y)
			local bulletX = f32(self.x + Angles.trnsx(turned, sideX, sideY))
			local bulletY = f32(self.y + Angles.trnsy(turned, sideX, sideY))
			local angle = f32(self.rotationField + entry.rotation)

			bullet:rotation(angle)
			bullet:set(bulletX, bulletY)
			bullet.time = f32(bullet.type.lifetime * bullet.type.optimalLifeFract)
			bullet.keepAlive = true
			entry.life =
				f32(entry.life - f32(f32(Time.delta * self.timeScale) / Num.max(self.efficiency, f32(0.00001))))
		end

		self.wasShooting = true
		self.heat = 1
		self.curRecoil = 1
	elseif self.reloadCounter > 0 then
		local coolant = block.coolant
		if coolant ~= nil then
			--TODO does not handle multi liquid req?
			local liquid = self.liquids:current()
			local maxUsed = coolant.amount
			local used =
				f32((if self:cheating() then maxUsed else Num.min(self.liquids:get(liquid), maxUsed)) * self:delta())
			self.reloadCounter =
				f32(self.reloadCounter - f32(f32(used * liquid.heatCapacity) * block.coolantMultiplier))
			self.liquids:remove(liquid, used)

			if Mathf.chance(0.06 * used) then
				local spread = f32(block.size * Vars.tilesize / 2)
				local ex = f32(self.x + Mathf.range(spread))
				block.coolEffect:at(ex, f32(self.y + Mathf.range(spread)))
			end
		else
			self.reloadCounter = f32(self.reloadCounter - self:edelta())
		end
	end
end

function LaserTurretBuild.progress(self: any): number
	return f32(1 - Mathf.clamp(f32(self.reloadCounter / self.block.reload)))
end

function LaserTurretBuild.reloadRests(self: any): boolean
	return self.reloadCounter <= 0 and not self.bullets:any()
end

function LaserTurretBuild.updateReload(_self: any)
	--updated in updateTile() depending on coolant
end

function LaserTurretBuild.updateShooting(self: any)
	if self.bullets:any() then
		return
	end

	if
		self.reloadCounter <= 0
		and self.efficiency > 0
		and not self:charging()
		and self.shootWarmup >= self.block.minWarmup
	then
		local bulletType = self:peekAmmo()

		self:shoot(bulletType)

		self.reloadCounter = self.block.reload
	end
end

function LaserTurretBuild.turnToTarget(self: any, targetRot: number)
	local block = self.block
	local speed = f32(f32(self.efficiency * block.rotateSpeed) * self:delta())
	self.rotationField = Angles.moveToward(
		self.rotationField,
		targetRot,
		f32(speed * (if self.bullets:any() then block.firingMoveFract else 1))
	)
end

function LaserTurretBuild.handleBullet(self: any, bullet: any, offsetX: number, offsetY: number, angleOffset: number)
	if bullet ~= nil then
		self.bullets:add(BulletEntry.new(bullet, offsetX, offsetY, angleOffset, self.block.shootDuration))
	end
end

function LaserTurretBuild.activeSoundVolume(_self: any): number
	return 1
end

function LaserTurretBuild.shouldActiveSound(self: any): boolean
	return self.bullets:any()
end

-- Whether x is a LaserTurret: its class, or a superclass of its class, is LaserTurret.
function LaserTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LaserTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LaserTurret
