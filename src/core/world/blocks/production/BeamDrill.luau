--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/BeamDrill.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init, getDrillTime, setStats and the bar slot; no building or drawing.

-- A drill that mines walls ahead of it with beams, one per tile of its facing side, up to
-- range tiles away: its building gathers each facing wall's drop every getDrillTime ticks.
--
-- The translation: init first puts a dumped drillMultipliers and blockedItems back in their
-- classes (port-only, as Drill's init does). rand starts where Java's new Rand(0) does
-- (Rand's header); a content build's dump keeps the constructor's (the $rand marker).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: BeamDrillBuild, upstream's inner class, comes with the buildings.
--   - Rendering: the regions stay nil, and drawPlanRegion and drawPlace draw. icons hands
--     the regions back unset. The world: canPlaceOn and drawPlace read Vars.world's tiles.
--   - Stats: setStats' booster line reads the bundle text, and its drillables filter
--     runs only inside that value's display, as Drill's do. UI: setBars' drill-speed bar is stored under its name, its contents
--     error, as every bar's do. The sounds are nil, as every block's are.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local Color = require("../../../arc/graphics/Color")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Num = require("../../../java/Num")
local ObjectFloatMap = require("../../../arc/struct/ObjectFloatMap")
local Rand = require("../../../arc/math/Rand")
local Seq = require("../../../arc/struct/Seq")
local Vars = require("../../../Vars")
local ConsumeLiquidBase = require("../../consumers/ConsumeLiquidBase")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")

local f32 = Num.f32

local BeamDrill = setmetatable({}, Block)
BeamDrill.__index = BeamDrill

export type BeamDrill = any

local function notPorted(what: string): never
	error(`BeamDrill: not yet ported ({what})`, 3)
end

-- A dumped drillMultipliers (a plain table of pairs) back in its map, and a dumped
-- blockedItems list back in a Seq.
local function adoptCollections(self: BeamDrill)
	local multipliers = self.drillMultipliers
	if type(multipliers) == "table" and getmetatable(multipliers) == nil and multipliers["$map"] ~= nil then
		local map = ObjectFloatMap.new()
		for _, pair in multipliers["$map"] do
			map:put(pair[1], pair[2])
		end
		self.drillMultipliers = map
	end
	local blocked = self.blockedItems
	if type(blocked) == "table" and getmetatable(blocked) == nil and blocked["$class"] == nil then
		self.blockedItems = Seq.with(table.unpack(blocked))
	end
end

function BeamDrill.construct(self: BeamDrill, name: string)
	Block.construct(self, name)
	self.rand = Rand.new()

	self.laser = nil
	self.laserEnd = nil
	self.laserCenter = nil

	self.laserBoost = nil
	self.laserEndBoost = nil
	self.laserCenterBoost = nil

	self.topRegion = nil
	self.glowRegion = nil

	self.drillTime = f32(200)
	self.range = 5
	self.tier = 1
	self.laserWidth = f32(0.65)
	-- How many times faster the drill will progress when boosted by an optional consumer.
	self.optionalBoostIntensity = f32(2.5)

	-- Multipliers of drill speed for each item. Defaults to 1.
	self.drillMultipliers = ObjectFloatMap.new()
	-- Special exemption item that this drill can't mine.
	self.blockedItem = nil
	-- Special exemption items that this drill can't mine.
	self.blockedItems = nil

	self.sparkColor = Color.valueOf("fd9e81")
	self.glowColor = Color.white
	self.glowIntensity = f32(0.2)
	self.pulseIntensity = f32(0.07)
	self.glowScl = f32(3)
	self.sparks = 7
	self.sparkRange = f32(10)
	self.sparkLife = f32(27)
	self.sparkRecurrence = f32(4)
	self.sparkSpread = f32(45)
	self.sparkSize = f32(3.5)

	self.boostHeatColor = Color.sky:cpy():mul(f32(0.87))
	self.heatColor = Color.new(1, f32(0.35), f32(0.35), f32(0.9))
	self.heatPulse = f32(0.3)
	self.heatPulseScl = f32(7)

	self.hasItems = true
	self.rotate = true
	self.update = true
	self.solid = true
	self.drawArrow = false
	self.regionRotated1 = 1
	self.ignoreLineRotation = true
	self.ambientSoundVolume = f32(0.05)
	self.ambientSound = nil -- Sounds.loopMineBeam (sounds aren't ported)

	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.flags = EnumSet.of(BlockFlag.drill)
end

function BeamDrill.new(name: string): BeamDrill
	local self = setmetatable({}, BeamDrill)
	BeamDrill.construct(self, name)
	return self
end

function BeamDrill.init(self: BeamDrill)
	adoptCollections(self)
	self:updateClipRadius((self.range + 2) * Vars.tilesize)
	Block.init(self)
	if self.blockedItems == nil and self.blockedItem ~= nil then
		self.blockedItems = Seq.with(self.blockedItem)
	end
end

function BeamDrill.setBars(self: BeamDrill)
	Block.setBars(self)

	self:addBar("drillspeed", function(_entity: any): any
		return notPorted("UI")
	end)
end

function BeamDrill.outputsItems(_self: BeamDrill): boolean
	return true
end

function BeamDrill.rotatedOutput(_self: BeamDrill, _x: number, _y: number, _destination: any?): boolean
	return false
end

function BeamDrill.icons(self: BeamDrill): { any }
	return { self.region, self.topRegion }
end

function BeamDrill.drawPlanRegion(_self: BeamDrill, _plan: any, _list: any)
	notPorted("rendering")
end

function BeamDrill.setStats(self: BeamDrill)
	Block.setStats(self)

	-- The filter runs only inside the drillables display, as Drill's does.
	self.stats:add(
		Stat.drillTier,
		StatValues.drillables(self.drillTime, 0, self.size, self.drillMultipliers, function(_b: any): boolean
			return notPorted("UI")
		end)
	)

	self.stats:add(Stat.drillSpeed, f32(60 / self.drillTime * self.size), StatUnit.itemsSecond)

	if self.optionalBoostIntensity ~= 1 then
		local consBase = self:findConsumer(function(f: any): boolean
			return ConsumeLiquidBase.instanceOf(f) and f.booster
		end)
		if consBase ~= nil then
			self.stats:replace(
				Stat.booster,
				StatValues.speedBoosters(
					"{0}" .. StatUnit.timesSpeed:localized(),
					consBase.amount,
					self.optionalBoostIntensity,
					false,
					function(liquid: any): boolean
						return consBase:consumes(liquid)
					end
				)
			)
		end
	end
end

function BeamDrill.drawPlace(_self: BeamDrill, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("World")
end

function BeamDrill.canPlaceOn(_self: BeamDrill, _tile: any, _team: any, _rotation: number): boolean
	return notPorted("World")
end

function BeamDrill.getDrillTime(self: BeamDrill, item: any): number
	return f32(self.drillTime / self.drillMultipliers:get(item, 1))
end

-- Whether x is a BeamDrill: its class, or a superclass of its class, is BeamDrill.
function BeamDrill.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BeamDrill then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BeamDrill
