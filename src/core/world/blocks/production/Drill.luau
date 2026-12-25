--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/Drill.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the building's field warmup is warmupField.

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
local Bar = require("../../../ui/Bar")
local Blending = require("../../../arc/graphics/Blending")
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local ConsumeLiquidBase = require("../../consumers/ConsumeLiquidBase")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Floor = require("../environment/Floor")
local Fx = require("../../../content/Fx")
local LAccess = require("../../../logic/LAccess")
local Layer = require("../../../graphics/Layer")
local Idle = require("../../../entities/Idle")
local Mathf = require("../../../arc/math/Mathf")
local Neighbors = require("../../../entities/Neighbors")
local Num = require("../../../java/Num")
local ObjectFloatMap = require("../../../arc/struct/ObjectFloatMap")
local ObjectIntMap = require("../../../arc/struct/ObjectIntMap")
local Pal = require("../../../graphics/Pal")
local Seq = require("../../../arc/struct/Seq")
local Sounds = require("../../../gen/Sounds")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Strings = require("../../../arc/util/Strings")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")
local WorkFlow = require("./WorkFlow")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local Drill = setmetatable({}, Block)
Drill.__index = Drill

export type Drill = any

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
	self.ambientSound = Sounds.loopDrill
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

function Drill.drawPlanConfig(self: Drill, plan: any, _list: any)
	if not plan.worldContext then
		return
	end
	local tile = plan:tile()
	if tile == nil then
		return
	end

	self:countOre(tile)
	if self.returnItem == nil or not self.drawMineItem then
		return
	end

	Draw.tint(self.returnItem.color)
	Draw.rect(self.itemRegion, plan:drawx(), plan:drawy())
	Draw.color()
end

function Drill.setBars(self: Drill)
	Block.setBars(self)

	self:addBar("drillspeed", function(e: any): any
		return Bar.new(function(): string
			Idle.settled(e)
			return Core.bundle:format(
				"bar.drillspeed",
				{ Strings.fixed(f32(f32(e.lastDrillSpeed * 60) * e.timeScale), 2) }
			)
		end, function(): any
			return Pal.ammo
		end, function(): number
			return e.warmupField
		end)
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

function Drill.drawPlace(self: Drill, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	local tile = (Vars.world :: any):tile(x, y)
	if tile == nil then
		return
	end

	self:countOre(tile)

	local returnItem = self.returnItem
	if returnItem ~= nil then
		local tilesize = Vars.tilesize
		local width = self:drawPlaceText(
			Core.bundle:formatFloat(
				"bar.drillspeed",
				f32(f32(60 / self:getDrillTime(returnItem)) * self.returnCount),
				2
			),
			x,
			y,
			valid
		)
		local dx = x * tilesize + self.offset - width / 2 - 4
		local dy = y * tilesize + self.offset + self.size * tilesize / 2 + 5
		local s = Vars.iconSmall / 4
		Draw.mixcol(Color.darkGray, 1)
		Draw.rect(returnItem.fullIcon, dx, dy - 1, s, s)
		Draw.reset()
		Draw.rect(returnItem.fullIcon, dx, dy, s, s)

		if self.drawMineItem then
			Draw.color(returnItem.color)
			Draw.rect(self.itemRegion, tile:worldx() + self.offset, tile:worldy() + self.offset)
			Draw.color()
		end
	else
		local to = tile:getLinkedTilesAs(self, Block.tempTiles):find(function(t: any): boolean
			return t:drop() ~= nil
				and (
					t:drop().hardness > self.tier
					or (self.blockedItems ~= nil and self.blockedItems:contains(t:drop()))
				)
		end)
		local item = if to == nil then nil else to:drop()
		if item ~= nil then
			self:drawPlaceText(Core.bundle:get("bar.drilltierreq"), x, y, valid)
		end
	end
end

function Drill.getDrillTime(self: Drill, item: any): number
	local base = f32(self.drillTime + f32(self.hardnessDrillMultiplier * item.hardness))
	-- most drills have none
	local multipliers = self.drillMultipliers
	return if multipliers.size == 0 then base else f32(base / multipliers:get(item, 1))
end

function Drill.setStats(self: Drill)
	Block.setStats(self)

	self.stats:add(
		Stat.drillTier,
		StatValues.drillables(
			self.drillTime,
			self.hardnessDrillMultiplier,
			self.size * self.size,
			self.drillMultipliers,
			function(b: any): boolean
				return Floor.instanceOf(b)
					and not b.wallOre
					and b.itemDrop ~= nil
					and b.itemDrop.hardness <= self.tier
					and (self.blockedItems == nil or not self.blockedItems:contains(b.itemDrop))
					and ((Vars.indexer :: any):isBlockPresent(b) or Vars.state:isMenu())
			end
		)
	)

	self.stats:add(Stat.drillSpeed, f32(f32(f32(60 / self.drillTime) * self.size) * self.size), StatUnit.itemsSecond)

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

-- Java's Drill.DrillBuild. Its fields progress and warmup share their names with methods, so they are progressField
-- and warmupField.
local DrillBuild: any = setmetatable({}, Building)
DrillBuild.__index = DrillBuild
Drill.DrillBuild = DrillBuild
Drill.buildClass = DrillBuild

function DrillBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.progressField = 0
	self.warmupField = 0
	self.timeDrilled = 0
	self.lastDrillSpeed = 0

	self.dominantItems = 0
	self.dominantItem = nil
end

function DrillBuild.shouldConsume(self: any): boolean
	return self.items:total() < self.block.itemCapacity and self.enabled and self.dominantItem ~= nil
end

function DrillBuild.shouldAmbientSound(self: any): boolean
	return self.efficiency > f32(0.01) and self.items:total() < self.block.itemCapacity
end

function DrillBuild.ambientVolume(self: any): number
	return f32(f32(self.efficiency * (self.block.size * self.block.size)) / 4)
end

function DrillBuild.drawSelect(self: any)
	self:drawItemSelection(self.dominantItem)
end

function DrillBuild.pickedUp(self: any)
	self.dominantItem = nil
end

function DrillBuild.onProximityUpdate(self: any)
	Building.onProximityUpdate(self)

	local block = self.block
	block:countOre(self.tile)
	self.dominantItem = block.returnItem
	self.dominantItems = block.returnCount
end
Neighbors.own(DrillBuild.onProximityUpdate)

function DrillBuild.senseObject(self: any, sensor: any): any
	if sensor == LAccess.firstItem then
		return self.dominantItem
	end
	return Building.senseObject(self, sensor)
end

local function drillSpeed(self: any): number
	return f32(Mathf.lerp(1, self.block.liquidBoostIntensity, self.optionalEfficiency) * self.efficiency)
end

-- The id of the drill that nobody took anything of, in the last update of one.
local refused = -1

function DrillBuild.updateTile(self: any)
	local block = self.block
	refused = -1
	if self:timer(block.timerDump, f32(block.dumpTime / self.timeScale)) then
		local dumped =
			self:dump(if self.dominantItem ~= nil and self.items:has(self.dominantItem) then self.dominantItem else nil)
		refused = if dumped then -1 else self.id
	end

	if self.dominantItem == nil then
		return
	end

	self.timeDrilled = f32(self.timeDrilled + f32(self.warmupField * self:delta()))

	-- Java's local is named delay, which the purity scan bans.
	local delayTicks = block:getDrillTime(self.dominantItem)

	if self.items:total() < block.itemCapacity and self.dominantItems > 0 and self.efficiency > 0 then
		local speed = drillSpeed(self)

		self.lastDrillSpeed = f32(f32(f32(speed * self.dominantItems) * self.warmupField) / delayTicks)
		self.warmupField = Mathf.approachDelta(self.warmupField, speed, block.warmupSpeed)
		self.progressField =
			f32(self.progressField + f32(f32(f32(self:delta() * self.dominantItems) * speed) * self.warmupField))

		if Mathf.chanceDelta(f32(block.updateEffectChance * self.warmupField)) then
			local ex = f32(self.x + Mathf.range(f32(block.size * 2)))
			block.updateEffect:at(ex, f32(self.y + Mathf.range(f32(block.size * 2))))
		end
	else
		self.lastDrillSpeed = 0
		self.warmupField = Mathf.approachDelta(self.warmupField, 0, block.warmupSpeed)
		return
	end

	if self.dominantItems > 0 and self.progressField >= delayTicks and self.items:total() < block.itemCapacity then
		local amount = Num.toInt(f32(self.progressField / delayTicks))
		for _ = 1, amount do
			self:offload(self.dominantItem)
		end

		self.progressField = math.fmod(self.progressField, delayTicks)

		if self.wasVisible and Mathf.chanceDelta(f32(block.drillEffectChance * self.warmupField)) then
			local ex = f32(self.x + Mathf.range(block.drillEffectRnd))
			block.drillEffect:at(ex, f32(self.y + Mathf.range(block.drillEffectRnd)), self.dominantItem.color)
		end
	end
end

-- Until it has drilled the next item, or for as long as it is full or has nothing to drill with. Each update that drills asks
-- whether it smokes.
function DrillBuild.idleFor(self: any, updated: boolean?): (number, number?, boolean?)
	local block, item = self.block, self.dominantItem
	-- one that is turned off has no efficiency, and may still have something to give away
	if getmetatable(self).updateTile ~= DrillBuild.updateTile or (not self.enabled and self.efficiency ~= 0) then
		return 0
	end
	-- its neighbors are asked last, since that takes longest
	local items = self.items
	local works = item ~= nil and items:total() < block.itemCapacity and self.dominantItems > 0 and self.efficiency > 0
	local left, chance, sure = math.huge, nil :: number?, false
	if works then
		local speed = drillSpeed(self)
		if self.warmupField ~= speed then
			-- what it asks changes with it
			return 0
		end
		local rate = self.timeScale * self.dominantItems * speed * speed
		left = (block:getDrillTime(item) - self.progressField) / rate - 0.5
		chance = f32(block.updateEffectChance * speed)
		if left <= 0 then
			return 0
		end
		-- Its efficiency is still the same if it had room before as well, or it would have had none. But the speed that it shows is of the
		-- warmup before its last update.
		sure = self.lastDrillSpeed == f32(f32(f32(speed * self.dominantItems) * speed) / block:getDrillTime(item))
	elseif item ~= nil and self.lastDrillSpeed ~= 0 then
		return 0
	end
	if not (if updated and refused == self.id then self:waitsForTakers() else self:dumpBlocked()) then
		return 0
	end
	return math.min(Idle.steady(self), left), chance, sure
end

-- One that is sped up by a liquid, or has something to give away, or is that fast, has its updates done from a list (WorkFlow.luau).
function DrillBuild.flowFor(self: any): { any }?
	local class, block, item = getmetatable(self), self.block, self.dominantItem
	if
		item == nil
		or class.updateTile ~= DrillBuild.updateTile
		or class.shouldConsume ~= DrillBuild.shouldConsume
		or not self.enabled
	then
		return nil
	end
	local delayed = block:getDrillTime(item)
	if
		self.optionalEfficiency == 0
		and (delayed - self.progressField) / (self.timeScale * self.dominantItems) > WorkFlow.RESTS
		and (if refused == self.id then self:waitsForTakers() else self:dumpBlocked())
	then
		return nil
	end
	return WorkFlow.ofDrill(self, delayed)
end

function DrillBuild.catchUp(self: any, idle: any, from: number, to: number)
	local block, scale, item = self.block, self.timeScale, self.dominantItem
	Idle.timer(idle, self, block.timerDump, f32(block.dumpTime / scale), from, to)
	if item == nil then
		return
	end
	local drills = self.items:total() < block.itemCapacity and self.dominantItems > 0 and self.efficiency > 0
	local speed = if drills then drillSpeed(self) else 0
	local ores, step = self.dominantItems, block.warmupSpeed
	local warmup, drilled, progress = self.warmupField, self.timeDrilled, self.progressField
	local deltas, kept = idle.deltas, Idle.KEPT
	for pass = from + 1, to do
		local delta = deltas[pass % kept + 1]
		local scaled = f32(delta * scale)
		if warmup ~= 0 then
			drilled = f32(drilled + f32(warmup * scaled))
		end
		if drills then
			progress = f32(progress + f32(f32(f32(scaled * ores) * speed) * warmup))
		elseif warmup ~= 0 then
			warmup = Mathf.approach(warmup, 0, f32(delta * step))
		end
	end
	self.warmupField, self.timeDrilled, self.progressField = warmup, drilled, progress
end

function DrillBuild.progress(self: any): number
	Idle.settled(self)
	return if self.dominantItem == nil
		then 0
		else Mathf.clamp(f32(self.progressField / self.block:getDrillTime(self.dominantItem)))
end

function DrillBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.progress and self.dominantItem ~= nil then
		Idle.settled(self)
		return self.progressField
	end
	return Building.sense(self, sensor)
end

function DrillBuild.drawCracks(_self: any) end

function DrillBuild.drawDefaultCracks(self: any)
	Building.drawCracks(self)
end

function DrillBuild.draw(self: any)
	Idle.settled(self)
	local block = self.block
	local s = f32(0.3)
	local ts = f32(0.6)

	Draw.rect(block.region, self.x, self.y)
	Draw.z(Layer.blockCracks)
	self:drawDefaultCracks()

	Draw.z(Layer.blockAfterCracks)
	if block.drawRim then
		Draw.color(block.heatColor)
		Draw.alpha(f32(f32(self.warmupField * ts) * f32(f32(1 - s) + Mathf.absin(Time.time, 3, s))))
		Draw.blend(Blending.additive)
		Draw.rect(block.rimRegion, self.x, self.y)
		Draw.blend()
		Draw.color()
	end

	if block.drawSpinSprite then
		Drawf.spinSprite(block.rotatorRegion, self.x, self.y, f32(self.timeDrilled * block.rotateSpeed))
	else
		Draw.rect(block.rotatorRegion, self.x, self.y, f32(self.timeDrilled * block.rotateSpeed))
	end

	Draw.rect(block.topRegion, self.x, self.y)

	if self.dominantItem ~= nil and block.drawMineItem then
		Draw.color(self.dominantItem.color)
		Draw.rect(block.itemRegion, self.x, self.y)
		Draw.color()
	end
end

function DrillBuild.version(_self: any): number
	return 1
end

function DrillBuild.write(self: any, write: any)
	Building.write(self, write)
	write:f(self.progressField)
	write:f(self.warmupField)
end

function DrillBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	if revision >= 1 then
		self.progressField = read:f()
		self.warmupField = read:f()
	end
end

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
