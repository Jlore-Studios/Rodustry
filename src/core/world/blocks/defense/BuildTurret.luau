--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/BuildTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, setStats, init and its unit type; no building or drawing.

-- A turret that builds: its building holds a fake unit doing the building, and its init makes that unit's type.
--
-- The translation: heatColor's a(0.9) is Color's aFloat beside its a field.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: BuildTurretBuild, upstream's inner class, comes with the buildings.
--   - Rendering: icons, and the two regions (they stay nil, as every block's do).
local BaseTurret = require("./turrets/BaseTurret")
local BlockGroup = require("../../meta/BlockGroup")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Stat = require("../../meta/Stat")

local f32 = Num.f32

local BuildTurret = setmetatable({}, BaseTurret)
BuildTurret.__index = BuildTurret

export type BuildTurret = any

local function notPorted(what: string): never
	error(`BuildTurret: not yet ported ({what})`, 3)
end

function BuildTurret.construct(self: BuildTurret, name: string)
	BaseTurret.construct(self, name)
	self.timerTarget = self.timers
	self.timers += 1
	self.timerTarget2 = self.timers
	self.timers += 1
	self.targetInterval = 15

	-- TextureRegions load finds: rendering.
	self.baseRegion = nil
	self.glowRegion = nil
	self.buildSpeed = 1
	self.buildBeamOffset = 5
	-- created in init() - do not assign or edit this manually, edit buildSpeed and other fields instead
	self.unitType = nil
	self.elevation = -1
	self.heatColor = Pal.accent:cpy():aFloat(f32(0.9))

	self.group = BlockGroup.turrets
	self.sync = false
	self.rotateSpeed = 10
	self.suppressable = true
end

function BuildTurret.new(name: string): BuildTurret
	local self = setmetatable({}, BuildTurret)
	BuildTurret.construct(self, name)
	return self
end

function BuildTurret.init(self: BuildTurret)
	BaseTurret.init(self)

	if self.elevation < 0 then
		self.elevation = f32(self.size / 2)
	end

	-- this is super hacky, but since blocks are initialized before units it does not run into init/concurrent
	-- modification issues
	local UnitType = (require :: any)("../../../type/UnitType")
	local unitType = UnitType.new("turret-unit-" .. self.name)
	unitType.hidden = true
	unitType.internal = true
	unitType.speed = 0
	unitType.hitSize = 0
	unitType.health = 1
	unitType.itemCapacity = 0
	unitType.rotateSpeed = self.rotateSpeed
	unitType.buildBeamOffset = self.buildBeamOffset
	unitType.buildRange = self.range
	unitType.buildSpeed = self.buildSpeed
	unitType.constructor = UnitType.constructorOf(nil, "BlockUnitUnit")
	self.unitType = unitType
end

function BuildTurret.afterPatch(self: BuildTurret)
	BaseTurret.afterPatch(self)
	self.unitType.rotateSpeed = self.rotateSpeed
	self.unitType.buildBeamOffset = self.buildBeamOffset
	self.unitType.buildRange = self.range
	self.unitType.buildSpeed = self.buildSpeed
end

function BuildTurret.setStats(self: BuildTurret)
	BaseTurret.setStats(self)

	self.stats:addPercent(Stat.buildSpeed, self.buildSpeed)
end

function BuildTurret.icons(_self: BuildTurret): { any }
	return notPorted("rendering")
end

-- Whether x is a BuildTurret: its class, or a superclass of its class, is BuildTurret.
function BuildTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BuildTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BuildTurret
