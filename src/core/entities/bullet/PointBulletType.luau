--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/PointBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: init(bullet) is init with an argument.

-- An instant hitscan point: it travels its full range the tick it spawns.
local Geometry = require("../../arc/math/geom/Geometry")
local Num = require("../../java/Num")
local Tmp = require("../../arc/util/Tmp")
local Units = require("../Units")
local Vars = require("../../Vars")
local BulletType = require("./BulletType")

local f32 = Num.f32

local PointBulletType = setmetatable({}, BulletType)
PointBulletType.__index = PointBulletType

export type PointBulletType = any

local cdist = 0
local result: any = nil

function PointBulletType.construct(self: PointBulletType)
	BulletType.construct(self, nil, nil)
	self.trailSpacing = 10

	self.scaleLife = true
	self.lifetime = 100
	self.collides = false
	self.reflectable = false
	self.keepVelocity = false
end

function PointBulletType.new(): PointBulletType
	local self = setmetatable({}, PointBulletType)
	PointBulletType.construct(self)
	return self
end

-- init() is the content init, BulletType's, and init(bullet) the entity init.
function PointBulletType.init(self: PointBulletType, b: any?)
	BulletType.init(self, b)
	if b == nil then
		return
	end

	local px, py = f32(b.x + f32(b.lifetime * b.vel.x)), f32(b.y + f32(b.lifetime * b.vel.y))
	local rot = b:rotation()

	Geometry.iterateLine(0, b.x, b.y, px, py, self.trailSpacing, function(x: number, y: number)
		self.trailEffect:at(x, y, rot)
	end)

	b.time = b.lifetime
	b:set(px, py)

	--calculate hit entity

	cdist = 0
	result = nil
	local range = 1

	Units.nearbyEnemies(b.team, f32(px - range), f32(py - range), range * 2, range * 2, function(e: any)
		if e.dead or not e:checkTarget(self.collidesAir, self.collidesGround) or not e:hittable() then
			return
		end

		e:hitbox(Tmp.r1)
		if not Tmp.r1:contains(px, py) then
			return
		end

		local dst = f32(e:dst(px, py) - e.hitSize)
		if result == nil or dst < cdist then
			result = e
			cdist = dst
		end
	end)

	if result ~= nil then
		b:collision(result, px, py)
	elseif self.collidesTiles then
		local build = Vars.world:buildWorld(px, py)
		if build ~= nil and build.team ~= b.team then
			build:collision(b)
			self:hit(b, px, py)
			b.hit = true
		end
	end

	b:remove()

	b.vel:setZero()
end

function PointBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PointBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PointBulletType
