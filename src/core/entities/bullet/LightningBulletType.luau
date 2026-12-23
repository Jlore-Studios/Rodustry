--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/LightningBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: init(bullet) is init with an argument.

-- A lightning strike in a bullet's clothing.
local Fx = require("../../content/Fx")
local Lightning = require("../Lightning")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local StatusEffects = require("../../content/StatusEffects")
local BulletType = require("./BulletType")

local LightningBulletType = setmetatable({}, BulletType)
LightningBulletType.__index = LightningBulletType

export type LightningBulletType = any

function LightningBulletType.construct(self: LightningBulletType)
	BulletType.construct(self, nil, nil)
	self.damage = 1
	self.speed = 0
	self.lifetime = 1
	self.despawnEffect = Fx.none
	self.hitEffect = Fx.hitLancer
	self.keepVelocity = false
	self.hittable = false
	-- for stats
	self.status = StatusEffects.shocked
	self.lightningLength = 25
	self.lightningLengthRand = 0
	self.lightningColor = Pal.lancerLaser
end

function LightningBulletType.new(): LightningBulletType
	local self = setmetatable({}, LightningBulletType)
	LightningBulletType.construct(self)
	return self
end

function LightningBulletType.calculateRange(self: LightningBulletType): number
	return Num.f32(Num.f32(self.lightningLength + Num.f32(self.lightningLengthRand / 2)) * 6)
end

function LightningBulletType.estimateDPS(self: LightningBulletType): number
	return Num.f32(BulletType.estimateDPS(self) * Num.max(Num.f32(self.lightningLength / 10), 1))
end

-- init() is BulletType's; init(bullet) needs the entity and errors.
function LightningBulletType.init(self: LightningBulletType, b: any?)
	BulletType.init(self, b)
	if b ~= nil then
		Lightning.create(
			b,
			self.lightningColor,
			self.damage,
			b.x,
			b.y,
			b:rotation(),
			self.lightningLength + Mathf.randomInt(self.lightningLengthRand)
		)
	end
end

function LightningBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LightningBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LightningBulletType
