--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weapons/BuildWeapon.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the weapon data; no units or drawing.

-- Purely visual turret. Does not shoot anything.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": update and draw, which aim at a unit's
-- build plan (units, M9; Draw). Weapon's own update and draw error the same way, so the overrides aren't restated.
local BulletType = require("../../entities/bullet/BulletType")
local Weapon = require("../Weapon")

local BuildWeapon = setmetatable({}, Weapon)
BuildWeapon.__index = BuildWeapon

export type BuildWeapon = any

-- BuildWeapon() and BuildWeapon(name): upstream's instance initializer runs after Weapon's constructor.
function BuildWeapon.construct(self: BuildWeapon, name: string?)
	Weapon.construct(self, name)
	self.rotate = true
	self.noAttack = true
	self.predictTarget = false
	self.display = false
	self.bullet = BulletType.new()
	self.useAttackRange = false
end

function BuildWeapon.new(name: string?): BuildWeapon
	local self = setmetatable({}, BuildWeapon)
	BuildWeapon.construct(self, name)
	return self
end

function BuildWeapon.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BuildWeapon then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BuildWeapon
