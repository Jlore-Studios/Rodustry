--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weapons/PointDefenseWeapon.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the weapon data; no units, groups or stats.

-- Zaps enemy bullets out of the air with a beam. Requires a bullet with positive maxRange and damage, and
-- rotation.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": addStats (the bundle, Stats),
-- findTarget and checkTarget (the bullet group, units: M9) and shootUnit, upstream's shoot (a bullet target,
-- effects). Weapon's own versions error the same way, so the overrides aren't restated.
local Color = require("../../arc/graphics/Color")
local Fx = require("../../content/Fx")
local Weapon = require("../Weapon")

local PointDefenseWeapon = setmetatable({}, Weapon)
PointDefenseWeapon.__index = PointDefenseWeapon

export type PointDefenseWeapon = any

-- PointDefenseWeapon(name) and PointDefenseWeapon(): upstream's instance initializer runs after Weapon's
-- constructor.
function PointDefenseWeapon.construct(self: PointDefenseWeapon, name: string?)
	Weapon.construct(self, name)
	self.color = Color.white
	self.beamEffect = Fx.pointBeam

	self.predictTarget = false
	self.autoTarget = true
	self.controllable = false
	self.rotate = true
	self.useAttackRange = false
	self.targetInterval = 10
end

function PointDefenseWeapon.new(name: string?): PointDefenseWeapon
	local self = setmetatable({}, PointDefenseWeapon)
	PointDefenseWeapon.construct(self, name)
	return self
end

function PointDefenseWeapon.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PointDefenseWeapon then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PointDefenseWeapon
