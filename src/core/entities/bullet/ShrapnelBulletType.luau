--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/ShrapnelBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the inits are one.

-- A shrapnel cone: a short piercing fan.
--
local Angles = require("../../arc/math/Angles")
local Color = require("../../arc/graphics/Color")
local Damage = require("../Damage")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local Fx = require("../../content/Fx")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local BulletType = require("./BulletType")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32

local ShrapnelBulletType = setmetatable({}, BulletType)
ShrapnelBulletType.__index = ShrapnelBulletType

export type ShrapnelBulletType = any

function ShrapnelBulletType.construct(self: ShrapnelBulletType)
	BulletType.construct(self, nil, nil)
	self.length = 100
	self.width = 20
	self.fromColor = Color.white
	self.toColor = Pal.lancerLaser
	self.hitLarge = false

	self.serrations = 7
	self.serrationLenScl = 10
	self.serrationWidth = 4
	self.serrationSpacing = 8
	self.serrationSpaceOffset = 80
	self.serrationFadeOffset = f32(0.5)

	-- The instance block.
	self.speed = 0
	self.hitEffect = Fx.hitLancer
	self.shootEffect = Fx.lightningShoot
	self.smokeEffect = Fx.lightningShoot
	self.lifetime = 10
	self.despawnEffect = Fx.none
	self.keepVelocity = false
	self.collides = false
	self.pierce = true
	self.hittable = false
	self.absorbable = false
	self.lightOpacity = f32(0.6)
end

function ShrapnelBulletType.new(): ShrapnelBulletType
	local self = setmetatable({}, ShrapnelBulletType)
	ShrapnelBulletType.construct(self)
	return self
end

function ShrapnelBulletType.init(self: ShrapnelBulletType, b: any?)
	BulletType.init(self, b)
	if b ~= nil then
		Damage.collideLaser(b, self.length, self.hitLarge, self.laserAbsorb, self.pierceCap)
		return
	end

	self.drawSize = Num.max(self.drawSize, f32(self.length * 2))
end

function ShrapnelBulletType.calculateRange(self: ShrapnelBulletType): number
	return Num.max(self.length, self.maxRange)
end

function ShrapnelBulletType.draw(self: ShrapnelBulletType, b: any)
	local realLength, rot = b.fdata, b:rotation()

	Draw.color(self.fromColor, self.toColor, b:fin())
	for i = 0, Num.toInt(f32(f32(self.serrations * realLength) / self.length)) - 1 do
		Tmp.v1:trns(rot, i * self.serrationSpacing)
		local sl = Mathf.clamp(b:fout() - self.serrationFadeOffset)
			* (self.serrationSpaceOffset - i * self.serrationLenScl)
		Drawf.tri(b.x + Tmp.v1.x, b.y + Tmp.v1.y, self.serrationWidth, sl, b:rotation() + 90)
		Drawf.tri(b.x + Tmp.v1.x, b.y + Tmp.v1.y, self.serrationWidth, sl, b:rotation() - 90)
	end
	Drawf.tri(b.x, b.y, self.width * b:fout(), realLength + 4, b:rotation())
	Drawf.tri(b.x, b.y, self.width * b:fout(), 10, b:rotation() + 180)
	Draw.reset()

	Drawf.light(
		b.x,
		b.y,
		b.x + Angles.trnsx(rot, realLength),
		b.y + Angles.trnsy(rot, realLength),
		self.width * 2.5 * b:fout(),
		self.toColor,
		self.lightOpacity
	)
end

function ShrapnelBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShrapnelBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShrapnelBulletType
