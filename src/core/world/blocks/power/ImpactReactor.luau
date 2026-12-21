--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/ImpactReactor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, statWarmup, setStats, the power bar slot and the drawer; no building.

-- A reactor that takes power to start and then makes far more: warmup climbs toward 1 only
-- at full efficiency and power, and production goes as its fifth power.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ImpactReactorBuild, upstream's inner class, comes with the buildings.
--   - The drawer its constructor installs (a DrawMulti with a DrawPlasma). setBars writes
--     stats.timePeriod as upstream's does when a stats table is there (a content build's
--     dumped one); a hand-made reactor has none until Stats land. UI: the power bar is
--     stored, its contents error. The sounds are nil, as every block's are.
local BlockFlag = require("../../meta/BlockFlag")
local DrawDefault = require("../../draw/DrawDefault")
local DrawMulti = require("../../draw/DrawMulti")
local DrawPlasma = require("../../draw/DrawPlasma")
local DrawRegion = require("../../draw/DrawRegion")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local PowerGenerator = require("./PowerGenerator")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")

local f32 = Num.f32

local ImpactReactor = setmetatable({}, PowerGenerator)
ImpactReactor.__index = ImpactReactor

export type ImpactReactor = any

local function notPorted(what: string): never
	error(`ImpactReactor: not yet ported ({what})`, 3)
end

function ImpactReactor.construct(self: ImpactReactor, name: string)
	PowerGenerator.construct(self, name)
	self.timerUse = self.timers
	self.timers += 1
	self.warmupSpeed = f32(0.001)
	self.itemDuration = 60

	self.hasPower = true
	self.hasLiquids = true
	self.liquidCapacity = 30
	self.hasItems = true
	self.outputsPower = true
	self.consumesPower = true
	self.flags = EnumSet.of(BlockFlag.reactor, BlockFlag.generator)
	self.lightRadius = 115
	self.emitLight = true
	self.envEnabled = Env.any

	self.drawer = DrawMulti.new({ DrawRegion.new("-bottom"), DrawPlasma.new(), DrawDefault.new() })

	self.explosionShake = 6
	self.explosionShakeDuration = 16
	self.explosionDamage = 1900 * 4
	self.explosionMinWarmup = f32(0.3)
	self.explodeEffect = Fx.impactReactorExplosion
	self.explodeSound = nil -- Sounds.explosionReactor2 (sounds aren't ported)
end

function ImpactReactor.new(name: string): ImpactReactor
	local self = setmetatable({}, ImpactReactor)
	ImpactReactor.construct(self, name)
	return self
end

function ImpactReactor.setBars(self: ImpactReactor)
	if self.stats ~= nil then
		self.stats.timePeriod = self.itemDuration
	end
	PowerGenerator.setBars(self)

	self:addBar("power", function(_entity: any): any
		return notPorted("UI")
	end)
end

function ImpactReactor.setStats(self: ImpactReactor)
	self.stats.timePeriod = self.itemDuration
	PowerGenerator.setStats(self)

	if self.hasItems then
		self.stats:add(Stat.productionTime, f32(self.itemDuration / 60), StatUnit.seconds)
	end

	if self.consPower ~= nil then
		--exponential decay formula
		local max = self:statWarmup(f32(0.001))
		local t90 = self:statWarmup(f32(0.1))
		local t99 = self:statWarmup(f32(0.01))
		local equal = self:statWarmup(f32(1 - Mathf.pow(f32(self.consPower.usage / self.powerProduction), f32(1 / 5))))

		-- The value is a StatValue (a function) over those figures; displaying it needs the
		-- UI tables, as every StatValue's does. It captures them, as upstream's does.
		self.stats:add(Stat.warmupTime, function(_table: any)
			local _max, _t90, _t99, _equal = max, t90, t99, equal
			local _consPower = self.consPower
			notPorted("UI")
		end)
	end
end

--progress remaining
function ImpactReactor.statWarmup(self: ImpactReactor, progress: number): number
	return f32(f32(f32(-f32(math.log(progress))) / self.warmupSpeed) / 60)
end

-- Whether x is an ImpactReactor: its class, or a superclass of its class, is ImpactReactor.
function ImpactReactor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ImpactReactor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ImpactReactor
