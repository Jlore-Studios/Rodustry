--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/ContinuousBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data, init, calculateRange, continuousDamage and estimateDPS; no damage or entities.

-- Basic continuous (line) bullet type that does not draw itself. Essentially abstract.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (entities (M9))": init(bullet) and
-- update, which damage off the bullet entity and its timer, and applyDamage and currentLength, which read it.
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local BulletType = require("./BulletType")

local f32 = Num.f32

local ContinuousBulletType = setmetatable({}, BulletType)
ContinuousBulletType.__index = ContinuousBulletType

export type ContinuousBulletType = any

local function notPorted(what: string): never
	error(`ContinuousBulletType: not yet ported ({what})`, 3)
end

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

function ContinuousBulletType.init(self: ContinuousBulletType, b: any?)
	if b ~= nil then
		return notPorted("entities (M9)")
	end
	BulletType.init(self)

	self.drawSize = Num.max(self.drawSize, f32(self.length * 2))
end

function ContinuousBulletType.update(_self: ContinuousBulletType, _b: any)
	notPorted("entities (M9)")
end

function ContinuousBulletType.applyDamage(_self: ContinuousBulletType, _b: any)
	notPorted("entities (M9)")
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
