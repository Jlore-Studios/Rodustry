--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/FireBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one.

-- A burning fragment.
--
-- The translation: FireBulletType(speed, damage) and FireBulletType() are new(speed?, damage?).
--
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local Fill = require("../../arc/graphics/g2d/Fill")
local Fires = require("../Fires")
local Fx = require("../../content/Fx")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local BulletType = require("./BulletType")

local f32 = Num.f32

local FireBulletType = setmetatable({}, BulletType)
FireBulletType.__index = FireBulletType

export type FireBulletType = any

-- FireBulletType(speed, damage), and FireBulletType().
function FireBulletType.construct(self: FireBulletType, speed: number?, damage: number?)
	BulletType.construct(self, speed, damage)
	self.colorFrom = Pal.lightFlame
	self.colorMid = Pal.darkFlame
	self.colorTo = Color.gray
	self.radius = 3
	self.velMin = f32(0.6)
	self.velMax = f32(2.6)
	self.fireTrailChance = f32(0.04)
	self.trailEffect2 = Fx.ballfire
	self.fireEffectChance = f32(0.1)
	self.fireEffectChance2 = f32(0.1)

	-- The instance block: it runs before the constructor's body, which sets nothing.
	self.pierce = true
	self.collidesTiles = false
	self.collides = false
	self.drag = f32(0.03)
	self.hitEffect = Fx.none
	self.despawnEffect = Fx.none
	self.trailEffect = Fx.fireballsmoke
end

function FireBulletType.new(speed: number?, damage: number?): FireBulletType
	local self = setmetatable({}, FireBulletType)
	FireBulletType.construct(self, speed, damage)
	return self
end

-- init() is the content init, BulletType's, and init(bullet) the entity init.
function FireBulletType.init(self: FireBulletType, b: any?)
	BulletType.init(self, b)
	if b ~= nil then
		b.vel:setLength(Mathf.random(self.velMin, self.velMax))
	end
end

function FireBulletType.draw(self: FireBulletType, b: any)
	Draw.color(self.colorFrom, self.colorMid, self.colorTo, b:fin())
	Fill.circle(b.x, b.y, self.radius * b:fout())
	Draw.reset()
end

function FireBulletType.update(self: FireBulletType, b: any)
	BulletType.update(self, b)

	if Mathf.chanceDelta(self.fireTrailChance) then
		Fires.create(b:tileOn())
	end

	if Mathf.chanceDelta(self.fireEffectChance) then
		self.trailEffect:at(b.x, b.y)
	end

	if Mathf.chanceDelta(self.fireEffectChance2) then
		self.trailEffect2:at(b.x, b.y)
	end
end

function FireBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == FireBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return FireBulletType
