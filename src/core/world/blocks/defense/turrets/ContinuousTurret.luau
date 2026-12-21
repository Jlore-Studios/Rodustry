--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/ContinuousTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and setStats; no building.

-- A turret that keeps one beam bullet alive for as long as it fires: no reload and no
-- coolant, the bullet ending only when the firing does.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ContinuousTurretBuild, upstream's inner class, comes with the
--     buildings, and with it the beam keeping.
-- shootType starts as Bullets.placeholder, the internal bullet the content build sets on
-- the Bullets holder, so a turret made before a content build holds nil.
local Bullets = require("../../../../content/Bullets")
local Env = require("../../../meta/Env")
local Num = require("../../../../java/Num")
local ObjectMap = require("../../../../arc/struct/ObjectMap")
local Stat = require("../../../meta/Stat")
local StatValues = require("../../../meta/StatValues")
local Turret = require("./Turret")

local ContinuousTurret = setmetatable({}, Turret)
ContinuousTurret.__index = ContinuousTurret

export type ContinuousTurret = any

function ContinuousTurret.construct(self: ContinuousTurret, name: string)
	Turret.construct(self, name)
	self.shootType = Bullets.placeholder
	-- How fast the beam's aim distance can change, for point laser bullets.
	self.aimChangeSpeed = math.huge
	self.scaleDamageEfficiency = false

	self.coolantMultiplier = 1
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.displayAmmoMultiplier = false
end

function ContinuousTurret.new(name: string): ContinuousTurret
	local self = setmetatable({}, ContinuousTurret)
	ContinuousTurret.construct(self, name)
	return self
end

function ContinuousTurret.setStats(self: ContinuousTurret)
	Turret.setStats(self)

	self.stats:add(Stat.ammo, StatValues.ammo(ObjectMap.of(self, self.shootType)))
	self.stats:remove(Stat.reload)
	self.stats:remove(Stat.inaccuracy)
end

-- Whether x is a ContinuousTurret: its class, or a superclass of its class, is
-- ContinuousTurret.
function ContinuousTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ContinuousTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ContinuousTurret
