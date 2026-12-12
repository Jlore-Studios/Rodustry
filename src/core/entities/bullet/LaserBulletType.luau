--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/LaserBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data, init, calculateRange and estimateDPS; no entities, drawing or loading.

-- A laser blast: instant, piercing, and wide.
--
-- The translation: LaserBulletType(damage) and LaserBulletType() (1) are new(damage?).
--
-- Partial (port/status.json), each missing path erroring "not yet ported": load (regions: the atlas); init(bullet)
-- and draw (the bullet entity and rendering); drawLight (rendering).
local Color = require("../../arc/graphics/Color")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local BulletType = require("./BulletType")

local f32 = Num.f32

local LaserBulletType = setmetatable({}, BulletType)
LaserBulletType.__index = LaserBulletType

export type LaserBulletType = any

local function notPorted(what: string): never
	error(`LaserBulletType: not yet ported ({what})`, 3)
end

-- LaserBulletType(damage), and LaserBulletType().
function LaserBulletType.construct(self: LaserBulletType, damage: number?)
	BulletType.construct(self, nil, nil)
	self.colors = { Pal.lancerLaser:cpy():mul(1, 1, 1, f32(0.4)), Pal.lancerLaser, Color.white }
	self.laserEffect = Fx.lancerLaserShootSmoke
	self.length = 160
	self.width = 15
	self.lengthFalloff = f32(0.5)
	self.sideLength = 29
	self.sideWidth = f32(0.7)
	self.sideAngle = 90
	self.lightningSpacing = -1
	self.lightningDelay = f32(0.1)
	self.lightningAngleRand = 0
	self.largeHit = false

	-- The constructor's body.
	self.damage = if damage ~= nil then damage else 1
	self.speed = 0

	-- The instance block.
	self.hitEffect = Fx.hitLaserBlast
	self.hitColor = self.colors[3]
	self.despawnEffect = Fx.none
	self.shootEffect = Fx.hitLancer
	self.smokeEffect = Fx.none
	self.hitSize = 4
	self.lifetime = 16
	self.impact = true
	self.keepVelocity = false
	self.collides = false
	self.pierce = true
	self.hittable = false
	self.absorbable = false
	self.removeAfterPierce = false
	self.delayFrags = true
end

function LaserBulletType.new(damage: number?): LaserBulletType
	local self = setmetatable({}, LaserBulletType)
	LaserBulletType.construct(self, damage)
	return self
end

-- assume it pierces at least 3 blocks
function LaserBulletType.estimateDPS(self: LaserBulletType): number
	return Num.f32(BulletType.estimateDPS(self) * 3)
end

-- init(), the content init, and init(bullet), the entity init: one method told apart by arity.
function LaserBulletType.init(self: LaserBulletType, b: any?)
	if b ~= nil then
		return notPorted("entities (M9)")
	end
	BulletType.init(self)

	self.drawSize = Num.max(self.drawSize, f32(self.length * 2))
end

function LaserBulletType.calculateRange(self: LaserBulletType): number
	return Num.max(self.length, self.maxRange)
end

function LaserBulletType.draw(_self: LaserBulletType, _b: any)
	notPorted("rendering")
end

function LaserBulletType.drawLight(_self: LaserBulletType, _b: any)
	notPorted("rendering")
end

function LaserBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LaserBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LaserBulletType
