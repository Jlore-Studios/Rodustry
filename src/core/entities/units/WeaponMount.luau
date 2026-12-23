--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/units/WeaponMount.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- A weapon on a unit: its reload, aim, target and the rest of its state.
--
-- recoils is Java's float[], from 1 here, and nil until the weapon's first update makes it. sound is a SoundLoop, which
-- only a client with sounds makes (LICENSES.md), so it stays nil.
local WeaponMount = {}
WeaponMount.__index = WeaponMount

export type WeaponMount = any

function WeaponMount.construct(self: WeaponMount, weapon: any)
	-- reload in frames; 0 means ready to fire
	self.reload = 0
	-- weapon recoil
	self.recoil = 0
	-- weapon barrel recoil
	self.recoils = nil
	-- destination rotation; do not modify!
	self.targetRotation = 0
	-- current heat, 0 to 1
	self.heat = 0
	-- lerps to 1 when shooting, 0 when not
	self.warmup = 0
	-- is the weapon actively charging
	self.charging = false
	-- counts up to 1 when charging, 0 when not
	self.charge = 0
	-- lerps to reload time
	self.smoothReload = 0
	-- aiming position in world coordinates
	self.aimX = 0
	self.aimY = 0
	-- whether to shoot right now
	self.shoot = false
	-- whether to allow any shooting effects
	self.allowShootEffects = true
	-- whether to rotate to face the target right now
	self.rotate = false
	-- extra state for alternating weapons
	self.side = false
	-- total bullets fired from this mount
	self.totalShots = 0
	-- counter for which barrel bullets have been fired from; used for alternating patterns
	self.barrelCounter = 0
	-- Last aim length of weapon. Only used for point lasers.
	self.lastLength = 0
	-- current bullet for continuous weapons
	self.bullet = nil
	-- sound loop for continuous weapons
	self.sound = nil
	-- current target; used for autonomous weapons and AI
	self.target = nil
	-- retarget counter
	self.retarget = 0

	-- weapon associated with this mount
	self.weapon = weapon
	-- rotation relative to the unit this mount is on
	self.rotation = weapon.baseRotation
end

function WeaponMount.new(weapon: any): WeaponMount
	local self = setmetatable({}, WeaponMount)
	WeaponMount.construct(self, weapon)
	return self
end

return WeaponMount
