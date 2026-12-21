--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/BurstDrill.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, getDrillTime and setStats; no building or drawing.

-- A drill that charges along speedCurve and bursts its whole dominant count at once, with
-- a shake and a flash: no hardness scaling, so getDrillTime is drillTime over the item's
-- multiplier alone.
--
-- The translation: speedCurve is an Interp, a function here (Interp's header); a content
-- build's dumped PowIn replaces it with the dump's table, which the content check reads.
-- glowColor copies arrowColor as its initializer runs, after Drill's constructor.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: BurstDrillBuild, upstream's inner class, comes with the buildings,
--     and with it the burst, its sound and its shake.
--   - Rendering: the regions stay nil; icons hands them back unset, as Drill's does.
--   - Stats: setStats' booster line reads the bundle text, as Drill's does. The sounds
--     are nil, as every block's are.
local Color = require("../../../arc/graphics/Color")
local Drill = require("./Drill")
local Fx = require("../../../content/Fx")
local Interp = require("../../../arc/math/Interp")
local Num = require("../../../java/Num")
local ConsumeLiquidBase = require("../../consumers/ConsumeLiquidBase")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")

local f32 = Num.f32

local BurstDrill = setmetatable({}, Drill)
BurstDrill.__index = BurstDrill

export type BurstDrill = any

function BurstDrill.construct(self: BurstDrill, name: string)
	Drill.construct(self, name)
	self.shake = f32(2)
	self.speedCurve = Interp.pow2In

	self.topInvertRegion = nil
	self.glowRegion = nil
	self.arrowRegion = nil
	self.arrowBlurRegion = nil

	self.invertedTime = f32(200)
	self.arrowSpacing = f32(4)
	self.arrowOffset = f32(0)
	self.arrows = 3
	self.arrowColor = Color.valueOf("feb380")
	self.baseArrowColor = Color.valueOf("6e7080")
	self.glowColor = self.arrowColor:cpy()

	self.drillSound = nil -- Sounds.drillImpact (sounds aren't ported)
	self.drillSoundVolume = f32(0.6)
	self.drillSoundPitchRand = f32(0.1)

	--does not drill in the traditional sense, so this is not even used
	self.hardnessDrillMultiplier = 0
	--generally at center
	self.drillEffectRnd = 0
	self.drillEffect = Fx.shockwave
	self.ambientSoundVolume = f32(0.18)
	self.ambientSound = nil -- Sounds.drillCharge (sounds aren't ported)
end

function BurstDrill.new(name: string): BurstDrill
	local self = setmetatable({}, BurstDrill)
	BurstDrill.construct(self, name)
	return self
end

function BurstDrill.icons(self: BurstDrill): { any }
	return { self.region, self.topRegion }
end

function BurstDrill.getDrillTime(self: BurstDrill, item: any): number
	return f32(self.drillTime / self.drillMultipliers:get(item, 1))
end

function BurstDrill.setStats(self: BurstDrill)
	Drill.setStats(self)

	if self.liquidBoostIntensity ~= 1 then
		local consBase = self:findConsumer(function(f: any): boolean
			return ConsumeLiquidBase.instanceOf(f) and f.booster
		end)
		if consBase ~= nil then
			self.stats:remove(Stat.booster)
			self.stats:add(
				Stat.booster,
				StatValues.speedBoosters(
					"{0}" .. StatUnit.timesSpeed:localized(),
					consBase.amount,
					self.liquidBoostIntensity,
					false,
					function(liquid: any): boolean
						return consBase:consumes(liquid)
					end
				)
			)
		end
	end
end

-- Whether x is a BurstDrill: its class, or a superclass of its class, is BurstDrill.
function BurstDrill.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BurstDrill then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BurstDrill
