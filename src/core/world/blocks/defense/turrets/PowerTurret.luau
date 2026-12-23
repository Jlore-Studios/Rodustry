--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/PowerTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: all of it.

-- A turret whose only ammo is one fixed bullet type, paid for with power: it can always
-- turn, but without power it never fires.
--
-- The translation: limitRange(margin) keeps its name in this module and calls Turret's
-- limitRange(bullet, margin) on shootType, as Turret's header says.
local LAccess = require("../../../../logic/LAccess")
local ObjectMap = require("../../../../arc/struct/ObjectMap")
local Stat = require("../../../meta/Stat")
local StatValues = require("../../../meta/StatValues")
local Turret = require("./Turret")

local PowerTurret = setmetatable({}, Turret)
PowerTurret.__index = PowerTurret

export type PowerTurret = any

function PowerTurret.construct(self: PowerTurret, name: string)
	Turret.construct(self, name)
	self.shootType = nil
	self.hasPower = true
end

function PowerTurret.new(name: string): PowerTurret
	local self = setmetatable({}, PowerTurret)
	PowerTurret.construct(self, name)
	return self
end

function PowerTurret.setStats(self: PowerTurret)
	Turret.setStats(self)
	self.stats:add(Stat.ammo, StatValues.ammo(ObjectMap.of(self, self.shootType)))
end

function PowerTurret.limitRange(self: PowerTurret, margin: number)
	Turret.limitRange(self, self.shootType, margin)
end

-- Upstream's inner class PowerTurretBuild.
local TurretBuild: any = Turret.TurretBuild
local PowerTurretBuild: any = setmetatable({}, TurretBuild)
PowerTurretBuild.__index = PowerTurretBuild
PowerTurret.PowerTurretBuild = PowerTurretBuild
PowerTurret.buildClass = PowerTurretBuild

function PowerTurretBuild.getAmmoFraction(self: any): number
	return if self.power == nil then 0 else self.power.status
end

function PowerTurretBuild.sense(self: any, sensor: any): number
	if sensor == LAccess.ammo then
		return if self.power == nil then 0 else self.power.status
	elseif sensor == LAccess.ammoCapacity then
		return 1
	elseif sensor == LAccess.heat then
		return if self.block.heatRequirement > 0 then self.heatReq else 0 / 0
	end
	return TurretBuild.sense(self, sensor)
end

function PowerTurretBuild.useAmmo(self: any): any
	--nothing used directly
	return self.block.shootType
end

function PowerTurretBuild.hasAmmo(_self: any): boolean
	--you can always rotate, but never shoot if there's no power
	return true
end

function PowerTurretBuild.peekAmmo(self: any): any
	return self.block.shootType
end

-- Whether x is a PowerTurret: its class, or a superclass of its class, is PowerTurret.
function PowerTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PowerTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PowerTurret
