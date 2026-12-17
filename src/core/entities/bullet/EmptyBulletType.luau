--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/EmptyBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: data.

-- A bullet that does nothing: not hittable, not colliding, not moving.
local BulletType = require("./BulletType")

local EmptyBulletType = setmetatable({}, BulletType)
EmptyBulletType.__index = EmptyBulletType

export type EmptyBulletType = any

function EmptyBulletType.construct(self: EmptyBulletType)
	BulletType.construct(self, nil, nil)
	self.hittable = false
	self.collidesGround = false
	self.collidesAir = false
	self.collidesTiles = false
	self.speed = 0
	self.keepVelocity = false
end

function EmptyBulletType.new(): EmptyBulletType
	local self = setmetatable({}, EmptyBulletType)
	EmptyBulletType.construct(self)
	return self
end

function EmptyBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == EmptyBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return EmptyBulletType
