--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/ReloadTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the reload time; no building or stats.

-- A turret that takes time to reload between shots: the base of Turret and of the point
-- defense turret. Its building spends coolant to speed the reload up.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ReloadTurretBuild, upstream's inner class, comes with the buildings,
--     and with it the cooling update.
--   - Stats: setStats (the coolant's booster line).
local BaseTurret = require("./BaseTurret")

local ReloadTurret = setmetatable({}, BaseTurret)
ReloadTurret.__index = ReloadTurret

export type ReloadTurret = any

local function notPorted(what: string): never
	error(`ReloadTurret: not yet ported ({what})`, 3)
end

function ReloadTurret.construct(self: ReloadTurret, name: string)
	BaseTurret.construct(self, name)
	self.reload = 10
end

function ReloadTurret.new(name: string): ReloadTurret
	local self = setmetatable({}, ReloadTurret)
	ReloadTurret.construct(self, name)
	return self
end

function ReloadTurret.setStats(_self: ReloadTurret)
	notPorted("Stats")
end

-- Whether x is a ReloadTurret: its class, or a superclass of its class, is ReloadTurret.
function ReloadTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ReloadTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ReloadTurret
