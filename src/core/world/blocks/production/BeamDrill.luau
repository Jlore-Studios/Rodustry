--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/BeamDrill.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but the bar's contents, the booster stat and the drawing.

-- A drill that mines walls ahead of it with beams, one per tile of its facing side, up to
-- range tiles away: its building gathers each facing wall's drop every getDrillTime ticks.
--
-- The translation: init first puts a dumped drillMultipliers and blockedItems back in their
-- classes (port-only, as Drill's init does). rand starts where Java's new Rand(0) does
-- (Rand's header); a content build's dump keeps the constructor's (the $rand marker).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: BeamDrillBuild is whole but for its drawing.
--     It runs on Building's behavior, which the world lane is porting: until that lands
--     an update errors, and tests/productionreplay.luau holds only the rest to Java.
--   - Rendering: the regions stay nil, and drawPlanRegion and drawPlace draw. icons hands
--     the regions back unset.
--   - Stats: setStats' booster line reads the bundle text, as Drill's does.
--     UI: setBars' drill-speed bar is stored under its name, its contents
--     error, as every bar's do. The sounds are nil, as every block's are.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local ConsumeLiquidBase = require("../../consumers/ConsumeLiquidBase")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Floor = require("../environment/Floor")
local Geometry = require("../../../arc/math/geom/Geometry")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local ObjectFloatMap = require("../../../arc/struct/ObjectFloatMap")
local Point2 = require("../../../arc/math/geom/Point2")
local Rand = require("../../../arc/math/Rand")
local Seq = require("../../../arc/struct/Seq")
local Stat = require("../../meta/Stat")
local StaticWall = require("../environment/StaticWall")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Vars = require("../../../Vars")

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

-- Whether a wall's drop is one the drill can take: upstream writes this out in canPlaceOn and in updateFacing.
local function canDrill(self: BeamDrill, drop: any): boolean
	return drop ~= nil
		and drop.hardness <= self.tier
		and (self.blockedItems == nil or not self.blockedItems:contains(drop))
end

function BeamDrill.setStats(self: BeamDrill)
	Block.setStats(self)

	self.stats:add(
		Stat.drillTier,
		StatValues.drillables(self.drillTime, 0, self.size, self.drillMultipliers, function(b: any): boolean
			return (Floor.instanceOf(b) and b.wallOre and canDrill(self, b.itemDrop))
				or (StaticWall.instanceOf(b) and canDrill(self, b.itemDrop))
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
	notPorted("rendering")
end

-- Upstream's Tmp.p1.
local tmpPoint = Point2.new()

function BeamDrill.canPlaceOn(self: BeamDrill, tile: any, _team: any, rotation: number): boolean
	for i = 0, self.size - 1 do
		self:nearbySide(tile.x, tile.y, rotation, i, tmpPoint)
		for j = 0, self.range - 1 do
			local other = (Vars.world :: any):tile(
				tmpPoint.x + Geometry.d4x(rotation) * j,
				tmpPoint.y + Geometry.d4y(rotation) * j
			)
			if other ~= nil and other:solid() then
				if canDrill(self, other:wallDrop()) then
					return true
				end
				break
			end
		end
	end

	return false
end

function BeamDrill.getDrillTime(self: BeamDrill, item: any): number
	return f32(self.drillTime / self.drillMultipliers:get(item, 1))
end

-- Java's BeamDrill.BeamDrillBuild. Its field warmup shares its name with a method, so it is warmupField. facing holds
-- a tile or nil per tile of the drill's side, from 1.
local BeamDrillBuild: any = setmetatable({}, Building)
BeamDrillBuild.__index = BeamDrillBuild
BeamDrill.BeamDrillBuild = BeamDrillBuild
BeamDrill.buildClass = BeamDrillBuild

function BeamDrillBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.facing = table.create(block.size)
	self.lasers = table.create(block.size)
	self.lastItem = nil

	self.time = 0
	self.warmupField = 0
	self.boostWarmup = 0
	self.lastDrillSpeed = 0
	self.facingAmount = 0
end

function BeamDrillBuild.drawSelect(self: any)
	self:drawItemSelection(self.lastItem)
end

function BeamDrillBuild.updateTile(self: any)
	local block = self.block
	Building.updateTile(self)

	if self.lasers[1] == nil then
		self:updateLasers()
	end

	self.warmupField = Mathf.approachDelta(self.warmupField, Mathf.num(self.efficiency > 0), f32(1 / 60))

	self:updateFacing()

	local multiplier = Mathf.lerp(1, block.optionalBoostIntensity, self.optionalEfficiency)
	local drillTime = block:getDrillTime(self.lastItem)
	self.boostWarmup = Mathf.lerpDelta(self.boostWarmup, self.optionalEfficiency, f32(0.1))
	self.lastDrillSpeed =
		f32(f32(f32(f32(self.facingAmount * multiplier) * self.timeScale) / drillTime) * self.efficiency)

	self.time = f32(self.time + f32(self:edelta() * multiplier))

	if self.time >= drillTime then
		for i = 1, block.size do
			local tile = self.facing[i]
			local drop = if tile == nil then nil else tile:wallDrop()
			if self.items:total() < block.itemCapacity and drop ~= nil then
				self.items:add(drop, 1)
				self:produced(drop)
			end
		end
		self.time = math.fmod(self.time, drillTime)
	end

	if self:timer(block.timerDump, f32(block.dumpTime / self.timeScale)) then
		self:dump()
	end
end

function BeamDrillBuild.shouldConsume(self: any): boolean
	return self.items:total() < self.block.itemCapacity and self.facingAmount > 0 and self.enabled
end

function BeamDrillBuild.draw(_self: any)
	notPorted("rendering")
end

function BeamDrillBuild.onProximityUpdate(self: any)
	--when rotated.
	self:updateLasers()
	self:updateFacing()
end

function BeamDrillBuild.updateLasers(self: any)
	for i = 1, self.block.size do
		if self.lasers[i] == nil then
			self.lasers[i] = Point2.new()
		end
		self.block:nearbySide(self:tileX(), self:tileY(), self.rotation, i - 1, self.lasers[i])
	end
end

function BeamDrillBuild.updateFacing(self: any)
	local block = self.block
	self.lastItem = nil
	local multiple = false
	local dx, dy = Geometry.d4x(self.rotation), Geometry.d4y(self.rotation)
	self.facingAmount = 0

	--update facing tiles
	for p = 1, block.size do
		local l = self.lasers[p]
		local dest = nil
		for i = 0, block.range - 1 do
			local rx, ry = l.x + dx * i, l.y + dy * i
			local other = (Vars.world :: any):tile(rx, ry)
			if other ~= nil then
				if other:solid() then
					local drop = other:wallDrop()
					if canDrill(block, drop) then
						self.facingAmount += 1
						if self.lastItem ~= drop and self.lastItem ~= nil then
							multiple = true
						end
						self.lastItem = drop
						dest = other
					end
					break
				end
			end
		end

		self.facing[p] = dest
	end

	--when multiple items are present, count that as no item
	if multiple then
		self.lastItem = nil
	end
end

function BeamDrillBuild.version(_self: any): number
	return 1
end

function BeamDrillBuild.write(self: any, write: any)
	Building.write(self, write)
	write:f(self.time)
	write:f(self.warmupField)
end

function BeamDrillBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	if revision >= 1 then
		self.time = read:f()
		self.warmupField = read:f()
	end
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
