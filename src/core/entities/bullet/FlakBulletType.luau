--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/FlakBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one.

-- Flak: a proximity-fused shell.
--
-- The translation: FlakBulletType(speed, damage) and FlakBulletType() (1, 1) are new(speed?, damage?).
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Units = require("../Units")
local BasicBulletType = require("./BasicBulletType")

local f32 = Num.f32

local FlakBulletType = setmetatable({}, BasicBulletType)
FlakBulletType.__index = FlakBulletType

export type FlakBulletType = any

-- FlakBulletType(speed, damage), and FlakBulletType().
function FlakBulletType.construct(self: FlakBulletType, speed: number?, damage: number?)
	BasicBulletType.construct(self, speed, damage, "shell")
	self.explodeRange = 30
	self.explodeDelay = 5
	self.flakDelay = 0
	self.flakInterval = 6

	-- The constructor's body.
	self.splashDamage = 15
	self.splashDamageRadius = 34
	self.hitEffect = Fx.flakExplosionBig
	self.width = 8
	self.height = 10
	self.collidesGround = false
end

function FlakBulletType.new(speed: number?, damage: number?): FlakBulletType
	-- FlakBulletType(speed, damage) and FlakBulletType() (1, 1).
	local wantSpeed = if speed ~= nil then speed else 1
	local wantDamage = if damage ~= nil then damage else 1
	local self = setmetatable({}, FlakBulletType)
	FlakBulletType.construct(self, wantSpeed, wantDamage)
	return self
end

function FlakBulletType.update(self: FlakBulletType, b: any)
	BasicBulletType.update(self, b)

	--don't check for targets if primed to explode
	if b.time >= self.flakDelay and b.fdata >= 0 and b:timer(2, self.flakInterval) then
		local area = Tmp.r1:setSize(f32(self.explodeRange * 2)):setCenter(b.x, b.y)
		Units.nearbyEnemies(b.team, area, function(unit: any)
			--fdata < 0 means it's primed to explode
			if
				b.fdata < 0
				or not unit:checkTarget(self.collidesAir, self.collidesGround)
				or not unit:targetable(b.team)
			then
				return
			end

			if unit:within(b, f32(self.explodeRange + f32(unit.hitSize / 2))) then
				--mark as primed
				b.fdata = -1
				Time.run(self.explodeDelay, function()
					--explode
					if b.fdata < 0 then
						b.time = b.lifetime
					end
				end)
			end
		end)
	end
end

function FlakBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == FlakBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return FlakBulletType
