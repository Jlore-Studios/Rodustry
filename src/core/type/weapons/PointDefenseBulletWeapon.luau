--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weapons/PointDefenseBulletWeapon.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the weapon data; no units or groups.

-- Fires a bullet to intercept enemy bullets. The fired bullet MUST be of type InterceptorBulletType.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": findTarget and checkTarget (the
-- bullet group, units: M9) and handleBullet, which hands the interceptor its target bullet. Weapon's own
-- versions error the same way, so the overrides aren't restated.
local Weapon = require("../Weapon")

local PointDefenseBulletWeapon = setmetatable({}, Weapon)
PointDefenseBulletWeapon.__index = PointDefenseBulletWeapon

export type PointDefenseBulletWeapon = any

-- PointDefenseBulletWeapon(name) and PointDefenseBulletWeapon(): upstream's instance initializer runs after
-- Weapon's constructor.
function PointDefenseBulletWeapon.construct(self: PointDefenseBulletWeapon, name: string?)
	Weapon.construct(self, name)
	self.damageTargetWeight = 10

	self.autoTarget = true
	self.controllable = false
	self.rotate = true
	self.useAttackRange = false
	self.targetInterval = 5
	self.targetSwitchInterval = 5
end

function PointDefenseBulletWeapon.new(name: string?): PointDefenseBulletWeapon
	local self = setmetatable({}, PointDefenseBulletWeapon)
	PointDefenseBulletWeapon.construct(self, name)
	return self
end

function PointDefenseBulletWeapon.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PointDefenseBulletWeapon then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PointDefenseBulletWeapon
