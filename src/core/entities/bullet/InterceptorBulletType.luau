--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/InterceptorBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one.

-- This class can only be used with PointDefenseBulletWeapon. Attempting to spawn it in outside of that weapon will
-- lead to standard behavior.
--
-- The translation: the three constructors are new(speed?, damage?, sprite?).
local EntityCollisions = require("../EntityCollisions")
local EntityProcess = require("../EntityProcess")
local Num = require("../../java/Num")
local Tmp = require("../../arc/util/Tmp")
local BasicBulletType = require("./BasicBulletType")

local f32 = Num.f32

local InterceptorBulletType = setmetatable({}, BasicBulletType)
InterceptorBulletType.__index = InterceptorBulletType

export type InterceptorBulletType = any

-- InterceptorBulletType(speed, damage), InterceptorBulletType(), and
-- InterceptorBulletType(speed, damage, bulletSprite).
function InterceptorBulletType.construct(self: InterceptorBulletType, speed: number?, damage: number?, sprite: string?)
	BasicBulletType.construct(self, speed, damage, sprite)
end

function InterceptorBulletType.new(speed: number?, damage: number?, sprite: string?): InterceptorBulletType
	local self = setmetatable({}, InterceptorBulletType)
	InterceptorBulletType.construct(self, speed, damage, sprite)
	return self
end

function InterceptorBulletType.update(self: InterceptorBulletType, b: any)
	BasicBulletType.update(self, b)
	local other = b.data
	if EntityProcess.is(other, "BulletComp") then
		if other:isAdded() then
			--check for an overlap between the two bullet trajectories; it is the responsibility of the creator to make sure
			--the bullet is a valid target
			if
				EntityCollisions.collide(
					b.x,
					b.y,
					b.hitSize,
					b.hitSize,
					b.deltaX,
					b.deltaY,
					other.x,
					other.y,
					other.hitSize,
					other.hitSize,
					other.deltaX,
					other.deltaY,
					Tmp.v1
				)
			then
				b:set(Tmp.v1)
				self:hit(b, b.x, b.y)
				b:remove()

				if other.damage > self.damage then
					other.damage = f32(other.damage - b.damage)
				else
					other:remove()
				end
			end
		else
			b.data = nil
		end
	end
end

function InterceptorBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == InterceptorBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return InterceptorBulletType
