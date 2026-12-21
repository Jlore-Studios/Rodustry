--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/LaserTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init and setStats; no building.

-- A power turret that holds its beam for a stretch, then cools down before the next:
-- liquid coolant is what pays the cooldown down, so init will take any liquid consumer
-- as its coolant when BaseTurret's coolant lookup found none.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: LaserTurretBuild, upstream's inner class, comes with the buildings,
--     and with it the firing and cooling cycle.
local ConsumeLiquidBase = require("../../../consumers/ConsumeLiquidBase")
local Num = require("../../../../java/Num")
local PowerTurret = require("./PowerTurret")
local Stat = require("../../../meta/Stat")
local StatValues = require("../../../meta/StatValues")
local Turret = require("./Turret")

local f32 = Num.f32

local LaserTurret = setmetatable({}, PowerTurret)
LaserTurret.__index = LaserTurret

export type LaserTurret = any

function LaserTurret.construct(self: LaserTurret, name: string)
	PowerTurret.construct(self, name)
	self.firingMoveFract = f32(0.25)
	self.shootDuration = 100

	self.coolantMultiplier = 1
end

function LaserTurret.new(name: string): LaserTurret
	local self = setmetatable({}, LaserTurret)
	LaserTurret.construct(self, name)
	return self
end

function LaserTurret.setStats(self: LaserTurret)
	PowerTurret.setStats(self)

	self.stats:remove(Stat.booster)
	if self.coolant ~= nil then
		self.stats:add(
			Stat.input,
			StatValues.boosters(
				self.reload,
				self.coolant.amount,
				self.coolantMultiplier,
				false,
				function(liquid: any): boolean
					return self:consumesLiquid(liquid)
				end
			)
		)
	end
end

function LaserTurret.init(self: LaserTurret)
	Turret.init(self)

	if self.coolant == nil then
		self.coolant = self:findConsumer(function(c: any): boolean
			return ConsumeLiquidBase.instanceOf(c)
		end)
	end
end

-- Whether x is a LaserTurret: its class, or a superclass of its class, is LaserTurret.
function LaserTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LaserTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LaserTurret
