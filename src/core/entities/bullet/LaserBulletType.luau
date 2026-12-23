--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/LaserBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one, and so are the inits.

-- A laser blast: instant, piercing, and wide.
--
-- The translation: LaserBulletType(damage) and LaserBulletType() (1) are new(damage?).
--
local Angles = require("../../arc/math/Angles")
local Color = require("../../arc/graphics/Color")
local Damage = require("../Damage")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local Fill = require("../../arc/graphics/g2d/Fill")
local Fx = require("../../content/Fx")
local Lightning = require("../Lightning")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Time = require("../../arc/util/Time")
local BulletType = require("./BulletType")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32

local LaserBulletType = setmetatable({}, BulletType)
LaserBulletType.__index = LaserBulletType

export type LaserBulletType = any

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
	if b == nil then
		BulletType.init(self)

		self.drawSize = Num.max(self.drawSize, f32(self.length * 2))
		return
	end

	-- As upstream, without BulletType's init(bullet).
	local resultLength = Damage.collideLaser(b, self.length, self.largeHit, self.laserAbsorb, self.pierceCap)
	local rot = b:rotation()

	self.laserEffect:at(b.x, b.y, rot, f32(resultLength * 0.75))

	if self.lightningSpacing > 0 then
		local idx = 0
		local i = 0
		while i <= resultLength do
			local cx = f32(b.x + Angles.trnsx(rot, i))
			local cy = f32(b.y + Angles.trnsy(rot, i))

			local f = idx
			idx += 1

			for _, s in Mathf.signs do
				Time.run(f32(f * self.lightningDelay), function()
					if b:isAdded() and b.type == self then
						local angle = f32(f32(rot + 90 * s) + Mathf.range(self.lightningAngleRand))
						Lightning.create(
							b,
							self.lightningColor,
							if self.lightningDamage < 0 then self.damage else self.lightningDamage,
							cx,
							cy,
							angle,
							self.lightningLength + Mathf.randomInt(self.lightningLengthRand)
						)
					end
				end)
			end
			i = f32(i + self.lightningSpacing)
		end
	end
end

function LaserBulletType.calculateRange(self: LaserBulletType): number
	return Num.max(self.length, self.maxRange)
end

function LaserBulletType.draw(self: LaserBulletType, b: any)
	local realLength = b.fdata

	local f = Mathf.curve(b:fin(), 0, f32(0.2))
	local baseLen = realLength * f
	local cwidth = self.width
	local compound = 1

	Lines.lineAngle(b.x, b.y, b:rotation(), baseLen)
	for _, color in self.colors do
		Draw.color(color)
		cwidth *= self.lengthFalloff
		Lines.stroke(cwidth * b:fout())
		Lines.lineAngle(b.x, b.y, b:rotation(), baseLen, false)
		Tmp.v1:trns(b:rotation(), baseLen)
		Drawf.tri(b.x + Tmp.v1.x, b.y + Tmp.v1.y, Lines.getStroke(), cwidth * 2 + self.width / 2, b:rotation())

		Fill.circle(b.x, b.y, 1 * cwidth * b:fout())
		for _, i in Mathf.signs do
			Drawf.tri(
				b.x,
				b.y,
				self.sideWidth * b:fout() * cwidth,
				self.sideLength * compound,
				b:rotation() + self.sideAngle * i
			)
		end

		compound *= self.lengthFalloff
	end
	Draw.reset()

	Tmp.v1:trns(b:rotation(), baseLen * 1.1)
	Drawf.light(b.x, b.y, b.x + Tmp.v1.x, b.y + Tmp.v1.y, self.width * 1.4 * b:fout(), self.colors[1], f32(0.6))
end

function LaserBulletType.drawLight(_self: LaserBulletType, _b: any)
	--no light drawn here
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
