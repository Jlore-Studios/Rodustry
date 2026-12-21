--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/Drill.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init, getDrillTime, canMine, countOre, setStats and the bar slot; no building or drawing.

-- A block that mines the ore under it: countOre picks the dominant mineable item under a
-- tile, and its building produces it every getDrillTime ticks, faster with a liquid boost.
--
-- The translation:
--   - init first puts each dumped map (oreCount, drillMultipliers) and a dumped blockedItems
--     list back in its class (port-only, as Block.init does its maps), since canMine and
--     getDrillTime read them as collections; upstream's are born instances. A Seq field
--     ContentData fills in place (itemArray) needs none.
--   - A Tile is read through its ported methods (drop, block, getLinkedTilesAs), so canMine
--     and countOre are whole over a tile that has them; the Tiles come with the world.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: DrillBuild, upstream's inner class, comes with the buildings.
--   - Rendering: the regions stay nil, and drawPlanConfig and drawPlace draw. icons hands
--     the regions back unset, as LiquidBlock's does.
--   - Stats: setStats' booster line reads StatUnit.timesSpeed's bundle text, and its
--     drillables filter runs only inside that value's display, so both error there (the
--     bundle and the UI tables). UI: setBars' drill-speed bar is stored under its name, its contents
--     error, as every bar's do. The sounds are nil, as every block's are.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local BlockGroup = require("../../meta/BlockGroup")
local Color = require("../../../arc/graphics/Color")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local Num = require("../../../java/Num")
local ObjectFloatMap = require("../../../arc/struct/ObjectFloatMap")
local ObjectIntMap = require("../../../arc/struct/ObjectIntMap")
local Seq = require("../../../arc/struct/Seq")
local ConsumeLiquidBase = require("../../consumers/ConsumeLiquidBase")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")

local f32 = Num.f32

local Drill = setmetatable({}, Block)
Drill.__index = Drill

export type Drill = any

local function notPorted(what: string): never
	error(`Drill: not yet ported ({what})`, 3)
end

-- A dumped map (a plain table of pairs) back in its class, and a dumped list back in a Seq.
local function adoptCollections(self: Drill)
	local oreCount = self.oreCount
	if type(oreCount) == "table" and getmetatable(oreCount) == nil and oreCount["$map"] ~= nil then
		local map = ObjectIntMap.new()
		for _, pair in oreCount["$map"] do
			map:put(pair[1], pair[2])
		end
		self.oreCount = map
	end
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

function Drill.construct(self: Drill, name: string)
	Block.construct(self, name)
	self.hardnessDrillMultiplier = f32(50)

	self.oreCount = ObjectIntMap.new()
	self.itemArray = Seq.new()

	-- Maximum tier of blocks this drill can mine.
	self.tier = 0
	-- Base time to drill one ore, in frames.
	self.drillTime = 300
	-- How many times faster the drill will progress when boosted by liquid.
	self.liquidBoostIntensity = f32(1.6)
	-- Speed at which the drill speeds up.
	self.warmupSpeed = f32(0.015)
	-- Special exemption item that this drill can't mine.
	self.blockedItem = nil
	-- Special exemption items that this drill can't mine.
	self.blockedItems = nil

	--return variables for countOre
	self.returnItem = nil
	self.returnCount = 0

	-- Whether to draw the item this drill is mining.
	self.drawMineItem = true
	-- Effect played when an item is produced. This is colored.
	self.drillEffect = Fx.mine
	-- Drill effect randomness. Block size by default.
	self.drillEffectRnd = f32(-1)
	-- Chance of displaying the effect. Useful for extremely fast drills.
	self.drillEffectChance = f32(0.02)
	-- Speed the drill bit rotates at.
	self.rotateSpeed = f32(2)
	-- Effect randomly played while drilling.
	self.updateEffect = Fx.pulverizeSmall
	-- Chance the update effect will appear.
	self.updateEffectChance = f32(0.02)

	-- Multipliers of drill speed for each item. Defaults to 1.
	self.drillMultipliers = ObjectFloatMap.new()

	self.drawRim = false
	self.drawSpinSprite = true
	self.heatColor = Color.valueOf("ff5512")
	self.rimRegion = nil
	self.rotatorRegion = nil
	self.topRegion = nil
	self.itemRegion = nil

	self.update = true
	self.solid = true
	self.group = BlockGroup.drills
	self.hasLiquids = true
	self.hasItems = true
	self.ambientSound = nil -- Sounds.loopDrill (sounds aren't ported)
	self.ambientSoundVolume = f32(0.019)
	--drills work in space I guess
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.flags = EnumSet.of(BlockFlag.drill)
end

function Drill.new(name: string): Drill
	local self = setmetatable({}, Drill)
	Drill.construct(self, name)
	return self
end

function Drill.init(self: Drill)
	adoptCollections(self)
	Block.init(self)
	if self.blockedItems == nil and self.blockedItem ~= nil then
		self.blockedItems = Seq.with(self.blockedItem)
	end
	if self.drillEffectRnd < 0 then
		self.drillEffectRnd = self.size
	end
end

function Drill.drawPlanConfig(_self: Drill, _plan: any, _list: any)
	notPorted("rendering")
end

function Drill.setBars(self: Drill)
	Block.setBars(self)

	self:addBar("drillspeed", function(_entity: any): any
		return notPorted("UI")
	end)
end

function Drill.getDrop(_self: Drill, tile: any): any
	return tile:drop()
end

function Drill.canPlaceOn(self: Drill, tile: any, _team: any, _rotation: number): boolean
	if self:isMultiblock() then
		for _, other in tile:getLinkedTilesAs(self, Block.tempTiles) do
			if self:canMine(other) then
				return true
			end
		end
		return false
	else
		return self:canMine(tile)
	end
end

function Drill.drawPlace(_self: Drill, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

function Drill.getDrillTime(self: Drill, item: any): number
	return f32(
		f32(self.drillTime + f32(self.hardnessDrillMultiplier * item.hardness)) / self.drillMultipliers:get(item, 1)
	)
end

function Drill.setStats(self: Drill)
	Block.setStats(self)

	-- The filter runs only inside the drillables display, as Junction's value does.
	self.stats:add(
		Stat.drillTier,
		StatValues.drillables(
			self.drillTime,
			self.hardnessDrillMultiplier,
			self.size * self.size,
			self.drillMultipliers,
			function(_b: any): boolean
				return notPorted("UI")
			end
		)
	)

	self.stats:add(Stat.drillSpeed, f32(60 / self.drillTime * self.size * self.size), StatUnit.itemsSecond)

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
					f32(self.liquidBoostIntensity * self.liquidBoostIntensity),
					false,
					function(liquid: any): boolean
						return consBase:consumes(liquid)
					end
				)
			)
		end
	end
end

function Drill.icons(self: Drill): { any }
	return { self.region, self.rotatorRegion, self.topRegion }
end

-- Java's Boolean.compare and Integer.compare, for countOre's sort.
local function compareBool(a: boolean, b: boolean): number
	if a == b then
		return 0
	end
	return if a then 1 else -1
end

local function compareInt(a: number, b: number): number
	if a == b then
		return 0
	end
	return if a < b then -1 else 1
end

function Drill.countOre(self: Drill, tile: any)
	self.returnItem = nil
	self.returnCount = 0

	self.oreCount:clear()
	self.itemArray:clear()

	for _, other in tile:getLinkedTilesAs(self, Block.tempTiles) do
		if self:canMine(other) then
			self.oreCount:increment(self:getDrop(other), 0, 1)
		end
	end

	for _, item in self.oreCount:keys() do
		self.itemArray:add(item)
	end

	self.itemArray:sort(function(item1: any, item2: any): number
		local kind = compareBool(not item1.lowPriority, not item2.lowPriority)
		if kind ~= 0 then
			return kind
		end
		local amounts = compareInt(self.oreCount:get(item1, 0), self.oreCount:get(item2, 0))
		if amounts ~= 0 then
			return amounts
		end
		return compareInt(item1.id, item2.id)
	end)

	if self.itemArray.size == 0 then
		return
	end

	self.returnItem = self.itemArray:peek()
	self.returnCount = self.oreCount:get(self.itemArray:peek(), 0)
end

function Drill.canMine(self: Drill, tile: any): boolean
	if tile == nil or tile:block():isStatic() then
		return false
	end
	local drops = tile:drop()
	return drops ~= nil
		and drops.hardness <= self.tier
		and (self.blockedItems == nil or not self.blockedItems:contains(drops))
end

-- A dumped Drill's collections back in their classes, for a subclass's init (port-only).
Drill.adoptCollections = adoptCollections

-- Whether x is a Drill: its class, or a superclass of its class, is Drill.
function Drill.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Drill then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Drill
