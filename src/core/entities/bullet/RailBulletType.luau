--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/RailBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: init(bullet) is init with an argument.

-- A railgun slug: an instant piercing line.
local Angles = require("../../arc/math/Angles")
local Damage = require("../Damage")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local Tmp = require("../../arc/util/Tmp")
local Vec2 = require("../../arc/math/geom/Vec2")
local BulletType = require("./BulletType")

local f32 = Num.f32

local RailBulletType = setmetatable({}, BulletType)
RailBulletType.__index = RailBulletType

export type RailBulletType = any

function RailBulletType.construct(self: RailBulletType)
	BulletType.construct(self, nil, nil)
	self.pierceEffect = Fx.hitBulletSmall
	self.pointEffect = Fx.none
	self.lineEffect = Fx.none
	self.endEffect = Fx.none

	self.length = 100

	self.pointEffectSpace = 20

	-- The instance block.
	self.speed = 0
	self.pierceBuilding = true
	self.pierce = true
	self.reflectable = false
	self.hitEffect = Fx.none
	self.despawnEffect = Fx.none
	self.collides = false
	self.keepVelocity = false
	self.lifetime = 1
	self.delayFrags = true
end

function RailBulletType.new(): RailBulletType
	local self = setmetatable({}, RailBulletType)
	RailBulletType.construct(self)
	return self
end

function RailBulletType.calculateRange(self: RailBulletType): number
	return self.length
end

function RailBulletType.handlePierce(self: RailBulletType, b: any, initialHealth: number, x: number, y: number)
	local sub = Num.max(f32(initialHealth * self.pierceDamageFactor), 0)

	--units pass their center as the hit position; project it onto the rail line so effects/stop distance line up with the
	--beam
	local dist = Num.max(Angles.trnsx(-b:rotation(), f32(x - b.x), f32(y - b.y)), 0)
	x = f32(b.x + Angles.trnsx(b:rotation(), dist))
	y = f32(b.y + Angles.trnsy(b:rotation(), dist))

	if b.damage <= 0 then
		b.fdata = Num.min(b.fdata, b:dst(x, y))
		return
	end

	if b.damage > 0 then
		self.pierceEffect:at(x, y, b:rotation())
	end

	--subtract health from each consecutive pierce
	b.damage = f32(b.damage - Num.min(b.damage, sub))

	--bullet was stopped, decrease furthest distance
	if b.damage <= 0 then
		b.fdata = Num.min(b.fdata, b:dst(x, y))
	end
end

-- init() is the content init, BulletType's, and init(bullet) the entity init.
function RailBulletType.init(self: RailBulletType, b: any?)
	BulletType.init(self, b)
	if b == nil then
		return
	end

	b.fdata = self.length
	Damage.collideLine(b, b.team, b.x, b.y, b:rotation(), self.length, false, false, self.pierceCap)
	local resultLen = b.fdata

	local nor = Tmp.v1:trns(b:rotation(), 1):nor()
	if self.pointEffect ~= Fx.none then
		local i = 0
		while i <= resultLen do
			self.pointEffect:at(f32(b.x + f32(nor.x * i)), f32(b.y + f32(nor.y * i)), b:rotation(), self.trailColor)
			i = f32(i + self.pointEffectSpace)
		end
	end

	local any = b.collided.size > 0

	if not any and self.endEffect ~= Fx.none then
		self.endEffect:at(
			f32(b.x + f32(nor.x * resultLen)),
			f32(b.y + f32(nor.y * resultLen)),
			b:rotation(),
			self.hitColor
		)
	end

	if self.lineEffect ~= Fx.none then
		self.lineEffect:at(b.x, b.y, b:rotation(), self.hitColor, Vec2.new(b.x, b.y):mulAdd(nor, resultLen))
	end
end

function RailBulletType.testCollision(_self: RailBulletType, bullet: any, tile: any): boolean
	return bullet.team ~= tile.team
end

function RailBulletType.hitTile(
	self: RailBulletType,
	b: any,
	_build: any,
	x: number,
	y: number,
	initialHealth: number,
	_direct: boolean
)
	self:handlePierce(b, initialHealth, x, y)
end

function RailBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == RailBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return RailBulletType
