--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/ContinuousTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: all of it.

-- A turret that keeps one beam bullet alive for as long as it fires: no reload and no
-- coolant, the bullet ending only when the firing does.
--
-- shootType starts as Bullets.placeholder, the internal bullet the content build sets on
-- the Bullets holder, so a turret made before a content build holds nil.
local Angles = require("../../../../arc/math/Angles")
local Bullets = require("../../../../content/Bullets")
local ConsumeLiquid = require("../../../consumers/ConsumeLiquid")
local ConsumeLiquidBase = require("../../../consumers/ConsumeLiquidBase")
local ContinuousBulletType = require("../../../../entities/bullet/ContinuousBulletType")
local Env = require("../../../meta/Env")
local Mathf = require("../../../../arc/math/Mathf")
local Num = require("../../../../java/Num")
local ObjectMap = require("../../../../arc/struct/ObjectMap")
local Seq = require("../../../../arc/struct/Seq")
local Stat = require("../../../meta/Stat")
local StatValues = require("../../../meta/StatValues")
local Tmp = require("../../../../arc/util/Tmp")
local Turret = require("./Turret")

local f32 = Num.f32

local ContinuousTurret = setmetatable({}, Turret)
ContinuousTurret.__index = ContinuousTurret

export type ContinuousTurret = any

function ContinuousTurret.construct(self: ContinuousTurret, name: string)
	Turret.construct(self, name)
	self.shootType = Bullets.placeholder
	-- How fast the beam's aim distance can change, for point laser bullets.
	self.aimChangeSpeed = math.huge
	self.scaleDamageEfficiency = false

	self.coolantMultiplier = 1
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.displayAmmoMultiplier = false
end

function ContinuousTurret.new(name: string): ContinuousTurret
	local self = setmetatable({}, ContinuousTurret)
	ContinuousTurret.construct(self, name)
	return self
end

function ContinuousTurret.setStats(self: ContinuousTurret)
	Turret.setStats(self)

	self.stats:add(Stat.ammo, StatValues.ammo(ObjectMap.of(self, self.shootType)))
	self.stats:remove(Stat.reload)
	self.stats:remove(Stat.inaccuracy)
end

-- Upstream's inner class ContinuousTurretBuild.
local TurretBuild: any = Turret.TurretBuild
local BulletEntry: any = Turret.BulletEntry
local ContinuousTurretBuild: any = setmetatable({}, TurretBuild)
ContinuousTurretBuild.__index = ContinuousTurretBuild
ContinuousTurret.ContinuousTurretBuild = ContinuousTurretBuild
ContinuousTurret.buildClass = ContinuousTurretBuild

function ContinuousTurretBuild.construct(self: any, block: any)
	TurretBuild.construct(self, block)
	self.bullets = Seq.new()
	self.lastLength = block.size * 4
end

-- How long its beam lasts goes by it.
function ContinuousTurretBuild.coolOnly(_self: any): boolean
	return false
end

function ContinuousTurretBuild.estimateDps(self: any): number
	if not self:hasAmmo() then
		return 0
	end
	local shootType = self.block.shootType
	return f32(
		f32(shootType.damage * 60)
			/ (if ContinuousBulletType.instanceOf(shootType) then shootType.damageInterval else 5)
	)
end

function ContinuousTurretBuild.updateCooling(_self: any)
	--TODO how does coolant work here, if at all?
end

function ContinuousTurretBuild.useAmmo(self: any): any
	--nothing used directly
	return self.block.shootType
end

function ContinuousTurretBuild.hasAmmo(self: any): boolean
	return self:canConsume()
end

function ContinuousTurretBuild.shouldConsume(self: any): boolean
	return self.isShootingField
end

function ContinuousTurretBuild.peekAmmo(self: any): any
	return self.block.shootType
end

function ContinuousTurretBuild.getAmmoFraction(self: any): number
	--TODO unclean way of calculating ammo fraction to display
	local ammoFract = self.efficiency
	local cons = self.block:findConsumer(function(f: any): boolean
		return ConsumeLiquidBase.instanceOf(f)
	end)
	if ConsumeLiquid.instanceOf(cons) then
		ammoFract = Num.min(ammoFract, f32(self.liquids:get(cons.liquid) / self.block.liquidCapacity))
	end

	return ammoFract
end

function ContinuousTurretBuild.updateTile(self: any)
	TurretBuild.updateTile(self)

	self.bullets:removeAll(function(b: any): boolean
		return not b.bullet:isAdded() or b.bullet.type == nil or b.bullet.owner ~= self
	end)

	if self.bullets:any() then
		for _, entry in self.bullets do
			self:updateBullet(entry)
		end

		self.wasShooting = true
		self.heat = 1
		self.curRecoil = self.block.recoil
	end
end

function ContinuousTurretBuild.updateBullet(self: any, entry: any)
	local block, bullet = self.block, entry.bullet
	local turned = f32(self.rotationField - 90)
	local sideX, sideY = f32(block.shootX + entry.x), f32(block.shootY + entry.y)
	local bulletX = f32(self.x + Angles.trnsx(turned, sideX, sideY))
	local bulletY = f32(self.y + Angles.trnsy(turned, sideX, sideY))
	local angle = f32(self.rotationField + entry.rotation)

	bullet:rotation(angle)
	bullet:set(bulletX, bulletY)

	--target length of laser
	local shootLength = Num.min(self:dst(self.targetPos), block.range)
	--current length of laser
	local curLength = self:dst(bullet.aimX, bullet.aimY)
	--resulting length of the bullet (smoothed)
	local resultLength = Mathf.approachDelta(curLength, shootLength, block.aimChangeSpeed)
	--actual aim end point based on length
	self.lastLength = resultLength
	Tmp.v1:trns(self.rotationField, resultLength):add(self.x, self.y)

	bullet.aimX = Tmp.v1.x
	bullet.aimY = Tmp.v1.y
	if block.scaleDamageEfficiency then
		bullet.damage =
			f32(f32(f32(bullet.type.damage * Num.min(self.efficiency, 1)) * self.timeScale) * bullet:damageMultiplier())
	end

	if self.isShootingField and self:hasAmmo() then
		bullet.time =
			f32(f32(bullet.lifetime * bullet.type.optimalLifeFract) * Num.min(self.shootWarmup, self.efficiency))
		bullet.keepAlive = true
	end
end

function ContinuousTurretBuild.reloadRests(self: any): boolean
	return not self.bullets:any()
end

function ContinuousTurretBuild.updateReload(_self: any)
	--continuous turrets don't have a concept of reload, they are always firing when possible
end

function ContinuousTurretBuild.updateShooting(self: any)
	if self.bullets:any() then
		return
	end

	if self:canConsume() and not self:charging() and self.shootWarmup >= self.block.minWarmup then
		self:shoot(self:peekAmmo())
	end
end

function ContinuousTurretBuild.turnToTarget(self: any, targetRot: number)
	self.rotationField = Angles.moveToward(
		self.rotationField,
		targetRot,
		f32(f32(self.efficiency * self.block.rotateSpeed) * self:delta())
	)
end

function ContinuousTurretBuild.handleBullet(
	self: any,
	bullet: any,
	offsetX: number,
	offsetY: number,
	angleOffset: number
)
	if bullet ~= nil then
		self.bullets:add(BulletEntry.new(bullet, offsetX, offsetY, angleOffset, 0))

		--make sure the length updates to the last set value
		Tmp.v1:trns(self.rotationField, f32(self.block.shootY + self.lastLength)):add(self.x, self.y)
		bullet.aimX = Tmp.v1.x
		bullet.aimY = Tmp.v1.y
	end
end

function ContinuousTurretBuild.shouldActiveSound(self: any): boolean
	return self.bullets:any()
end

function ContinuousTurretBuild.activeSoundVolume(_self: any): number
	return 1
end

function ContinuousTurretBuild.version(_self: any): number
	return 3
end

function ContinuousTurretBuild.write(self: any, write: any)
	TurretBuild.write(self, write)

	write:f(self.lastLength)
end

function ContinuousTurretBuild.read(self: any, read: any, revision: number)
	TurretBuild.read(self, read, revision)

	if revision >= 3 then
		self.lastLength = read:f()
	end
end

-- Whether x is a ContinuousTurret: its class, or a superclass of its class, is
-- ContinuousTurret.
function ContinuousTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ContinuousTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ContinuousTurret
