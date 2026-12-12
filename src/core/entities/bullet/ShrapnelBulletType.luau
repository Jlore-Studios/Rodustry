--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/ShrapnelBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data, init, calculateRange; no entities or drawing.

-- A shrapnel cone: a short piercing fan.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": init(bullet) and draw, which collide
-- and draw off the bullet entity (entities (M9), rendering).
local Color = require("../../arc/graphics/Color")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local BulletType = require("./BulletType")

local f32 = Num.f32

local ShrapnelBulletType = setmetatable({}, BulletType)
ShrapnelBulletType.__index = ShrapnelBulletType

export type ShrapnelBulletType = any

local function notPorted(what: string): never
	error(`ShrapnelBulletType: not yet ported ({what})`, 3)
end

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
	if b ~= nil then
		return notPorted("entities (M9)")
	end
	BulletType.init(self)

	self.drawSize = Num.max(self.drawSize, f32(self.length * 2))
end

function ShrapnelBulletType.calculateRange(self: ShrapnelBulletType): number
	return Num.max(self.length, self.maxRange)
end

function ShrapnelBulletType.draw(_self: ShrapnelBulletType, _b: any)
	notPorted("rendering")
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
