--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/ReloadTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: all of it.

-- A turret that takes time to reload between shots: the base of Turret and of the point
-- defense turret. Its building spends coolant to speed the reload up.
local BaseTurret = require("./BaseTurret")
local ConsumeLiquidFilter = require("../../../consumers/ConsumeLiquidFilter")
local Mathf = require("../../../../arc/math/Mathf")
local Num = require("../../../../java/Num")
local Stat = require("../../../meta/Stat")
local StatValues = require("../../../meta/StatValues")

local f32 = Num.f32
local tilesize = 8

local ReloadTurret = setmetatable({}, BaseTurret)
ReloadTurret.__index = ReloadTurret

export type ReloadTurret = any

function ReloadTurret.construct(self: ReloadTurret, name: string)
	BaseTurret.construct(self, name)
	self.reload = 10
end

function ReloadTurret.new(name: string): ReloadTurret
	local self = setmetatable({}, ReloadTurret)
	ReloadTurret.construct(self, name)
	return self
end

function ReloadTurret.setStats(self: ReloadTurret)
	BaseTurret.setStats(self)

	if self.coolant ~= nil then
		local coolant = self.coolant
		self.stats:replace(
			Stat.booster,
			StatValues.boosters(
				self.reload,
				coolant.amount,
				self.coolantMultiplier,
				true,
				function(liquid: any): boolean
					return coolant:consumes(liquid)
				end
			)
		)
	end
end

-- Upstream's inner class ReloadTurretBuild.
local BaseTurretBuild: any = BaseTurret.BaseTurretBuild
local ReloadTurretBuild: any = setmetatable({}, BaseTurretBuild)
ReloadTurretBuild.__index = ReloadTurretBuild
ReloadTurret.ReloadTurretBuild = ReloadTurretBuild
ReloadTurret.buildClass = ReloadTurretBuild

function ReloadTurretBuild.construct(self: any, block: any)
	BaseTurretBuild.construct(self, block)
	self.reloadCounter = 0
end

-- Returns whether it used any of its liquid.
function ReloadTurretBuild.updateCooling(self: any): boolean
	local block = self.block
	local coolant = block.coolant
	if not (self.efficiency > 0) then
		return false
	end
	-- asked once, where Java asks again below: nothing between changes it
	local cooling = if coolant ~= nil then coolant:efficiency(self) else 0
	if cooling > 0 then
		local capacity
		if ConsumeLiquidFilter.instanceOf(coolant) then
			capacity = coolant:getConsumed(self).heatCapacity
		else
			local current = self.liquids:current()
			capacity = if coolant:consumes(current) then current.heatCapacity else f32(0.4)
		end
		local amount = f32(coolant.amount * cooling)
		coolant:updateBuilding(self)
		local reloaded = f32(f32(f32(amount * self:edelta()) * capacity) * block.coolantMultiplier)
		self.reloadCounter = f32(self.reloadCounter + f32(reloaded * self:ammoReloadMultiplier()))

		if Mathf.chance(0.06 * amount) then
			local spread = f32(block.size * tilesize / 2)
			local ex = f32(self.x + Mathf.range(spread))
			block.coolEffect:at(ex, f32(self.y + Mathf.range(spread)))
		end
		return true
	end
	return false
end

function ReloadTurretBuild.ammoReloadMultiplier(_self: any): number
	return 1
end

function ReloadTurretBuild.baseReloadSpeed(self: any): number
	return self.efficiency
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
