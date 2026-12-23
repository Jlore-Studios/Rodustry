--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/ContinuousBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: init(bullet) is init with an argument.

-- Basic continuous (line) bullet type that does not draw itself. Essentially abstract.
local Damage = require("../Damage")
local Effect = require("../Effect")
local EntityProcess = require("../EntityProcess")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local BulletType = require("./BulletType")

local f32 = Num.f32

local ContinuousBulletType = setmetatable({}, BulletType)
ContinuousBulletType.__index = ContinuousBulletType

export type ContinuousBulletType = any

function ContinuousBulletType.construct(self: ContinuousBulletType)
	BulletType.construct(self, nil, nil)
	self.length = 220
	self.shake = 0
	self.damageInterval = 5
	self.largeHit = false
	self.continuous = true
	-- If a building fired this, whether to multiply damage by its timescale.
	self.timescaleDamage = false

	-- The instance block.
	self.removeAfterPierce = false
	self.pierceCap = -1
	self.speed = 0
	self.despawnEffect = Fx.none
	self.shootEffect = Fx.none
	self.lifetime = 16
	self.impact = true
	self.keepVelocity = false
	self.collides = false
	self.pierce = true
	self.hittable = false
	self.absorbable = false
end

function ContinuousBulletType.new(): ContinuousBulletType
	local self = setmetatable({}, ContinuousBulletType)
	ContinuousBulletType.construct(self)
	return self
end

function ContinuousBulletType.continuousDamage(self: ContinuousBulletType): number
	if not self.continuous then
		return -1
	end
	return Num.f32(Num.f32(self.damage / self.damageInterval) * 60)
end

function ContinuousBulletType.estimateDPS(self: ContinuousBulletType): number
	if not self.continuous then
		return BulletType.estimateDPS(self)
	end
	-- assume firing duration is about 100 by default, may not be accurate there's no way of knowing in this method
	-- assume it pierces 3 blocks/units
	return Num.f32(Num.f32(Num.f32(self.damage * 100) / self.damageInterval) * 3)
end

function ContinuousBulletType.calculateRange(self: ContinuousBulletType): number
	return Num.max(self.length, self.maxRange)
end

-- init(), the content init, and init(bullet), the entity init: one method told apart by arity.
function ContinuousBulletType.init(self: ContinuousBulletType, b: any?)
	if b ~= nil then
		BulletType.init(self, b)

		if not self.continuous then
			self:applyDamage(b)
		end
		return
	end

	BulletType.init(self)

	self.drawSize = Num.max(self.drawSize, f32(self.length * 2))
end

function ContinuousBulletType.update(self: ContinuousBulletType, b: any)
	if not self.continuous then
		return
	end

	--damage every 5 ticks
	if b:timer(1, self.damageInterval) then
		self:applyDamage(b)
	end

	if self.shake > 0 then
		Effect.shake(self.shake, self.shake, b)
	end

	self:updateBulletInterval(b)
end

function ContinuousBulletType.applyDamage(self: ContinuousBulletType, b: any)
	local damage = b.damage
	if self.timescaleDamage and EntityProcess.is(b.owner, "BuildingComp") then
		b.damage = f32(b.damage * b.owner.timeScale)
	end
	Damage.collideLine(
		b,
		b.team,
		b.x,
		b.y,
		b:rotation(),
		self:currentLength(b),
		self.largeHit,
		self.laserAbsorb,
		self.pierceCap
	)
	b.damage = damage
end

function ContinuousBulletType.currentLength(self: ContinuousBulletType, _b: any): number
	return self.length
end

function ContinuousBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ContinuousBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ContinuousBulletType
