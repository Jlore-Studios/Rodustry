--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weapons/MineWeapon.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the weapon data; no units or drawing.

-- BuildWeapon's twin for mining: a purely visual turret that aims at a unit's mine tile.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": update and draw, which aim at a unit's
-- mine tile (units, M9; Draw). Weapon's own update and draw error the same way, so the overrides aren't restated.
local BulletType = require("../../entities/bullet/BulletType")
local Weapon = require("../Weapon")

local MineWeapon = setmetatable({}, Weapon)
MineWeapon.__index = MineWeapon

export type MineWeapon = any

-- MineWeapon() and MineWeapon(name): upstream's instance initializer runs after Weapon's constructor.
function MineWeapon.construct(self: MineWeapon, name: string?)
	Weapon.construct(self, name)
	self.rotate = true
	self.noAttack = true
	self.predictTarget = false
	self.display = false
	self.bullet = BulletType.new()
	self.useAttackRange = false
end

function MineWeapon.new(name: string?): MineWeapon
	local self = setmetatable({}, MineWeapon)
	MineWeapon.construct(self, name)
	return self
end

function MineWeapon.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == MineWeapon then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return MineWeapon
