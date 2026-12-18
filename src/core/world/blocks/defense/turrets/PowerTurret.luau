--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/PowerTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and limitRange; no building or stats.

-- A turret whose only ammo is one fixed bullet type, paid for with power: it can always
-- turn, but without power it never fires.
--
-- The translation: limitRange(margin) keeps its name in this module and calls Turret's
-- limitRange(bullet, margin) on shootType, as Turret's header says.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: PowerTurretBuild, upstream's inner class, comes with the buildings.
--   - Stats: setStats.
local Turret = require("./Turret")

local PowerTurret = setmetatable({}, Turret)
PowerTurret.__index = PowerTurret

export type PowerTurret = any

local function notPorted(what: string): never
	error(`PowerTurret: not yet ported ({what})`, 3)
end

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

function PowerTurret.setStats(_self: PowerTurret)
	notPorted("Stats")
end

function PowerTurret.limitRange(self: PowerTurret, margin: number)
	Turret.limitRange(self, self.shootType, margin)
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
