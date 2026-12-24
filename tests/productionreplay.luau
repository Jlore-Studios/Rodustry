--!strict
-- Rodustry: original file (GPL-3.0).
-- Replays the scenarios of data/upstream/vectors/productionworld.json, which tools/extract/VectorsProduction.java ran in
-- small headless worlds: the same operations, in the same order, in the port. Every answer and every sample must match
-- to the bit. The first difference is an error that names the scenario, the operation, the building and the field.

local Attribute = require("../src/core/world/meta/Attribute")
local Attributes: any = require("../src/core/world/blocks/Attributes")
local AttributeCrafter = require("../src/core/world/blocks/production/AttributeCrafter")
local BeamDrill = require("../src/core/world/blocks/production/BeamDrill")
local Block = require("../src/core/world/Block")
local Building: any = require("../src/core/entities/Building")
local Blocks: any = require("../src/core/content/Blocks")
local BlockProducer: any = require("../src/core/world/blocks/payloads/BlockProducer")
local BurstDrill = require("../src/core/world/blocks/production/BurstDrill")
local ByteArrayInputStream = require("../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../src/core/java/ByteArrayOutputStream")
local ContentType = require("../src/core/ctype/ContentType")
local DataInputStream = require("../src/core/java/DataInputStream")
local DataOutputStream = require("../src/core/java/DataOutputStream")
local Drill = require("../src/core/world/blocks/production/Drill")
local Floor: any = require("../src/core/world/blocks/environment/Floor")
local GenericCrafter = require("../src/core/world/blocks/production/GenericCrafter")
local HeatBlock: any = require("../src/core/world/blocks/heat/HeatBlock")
local HeatConductor = require("../src/core/world/blocks/heat/HeatConductor")
local HeatConsumer: any = require("../src/core/world/blocks/heat/HeatConsumer")
local HeatCrafter = require("../src/core/world/blocks/production/HeatCrafter")
local Incinerator = require("../src/core/world/blocks/production/Incinerator")
local ItemIncinerator = require("../src/core/world/blocks/production/ItemIncinerator")
local ItemStack = require("../src/core/type/ItemStack")
local Items = require("../src/core/content/Items")
local LegacyUnitFactory = require("../src/core/world/blocks/legacy/LegacyUnitFactory")
local LiquidStack = require("../src/core/type/LiquidStack")
local Liquids = require("../src/core/content/Liquids")
local Mathf = require("../src/core/arc/math/Mathf")
local Num = require("../src/core/java/Num")
local Reads = require("../src/core/arc/util/io/Reads")
local Separator = require("../src/core/world/blocks/production/Separator")
local SingleBlockProducer = require("../src/core/world/blocks/production/SingleBlockProducer")
local SteamVent: any = require("../src/core/world/blocks/environment/SteamVent")
local OverlayFloor = require("../src/core/world/blocks/environment/OverlayFloor")
local Prop = require("../src/core/world/blocks/environment/Prop")
local Seaweed = require("../src/core/world/blocks/environment/Seaweed")
local StaticTree = require("../src/core/world/blocks/environment/StaticTree")
local StaticWall = require("../src/core/world/blocks/environment/StaticWall")
local TallBlock = require("../src/core/world/blocks/environment/TallBlock")
local Team = require("../src/core/game/Team")
local TiledFloor = require("../src/core/world/blocks/environment/TiledFloor")
local TiledWall = require("../src/core/world/blocks/environment/TiledWall")
local Time = require("../src/core/arc/util/Time")
local TreeBlock = require("../src/core/world/blocks/environment/TreeBlock")
local Vars: any = require("../src/core/Vars")
local WallCrafter = require("../src/core/world/blocks/production/WallCrafter")
local WobbleProp = require("../src/core/world/blocks/environment/WobbleProp")
local World = require("../src/core/core/World")
local Writes = require("../src/core/arc/util/io/Writes")
local json = require("../tools/json")
local latest = require("./latest")
local longhex = require("./longhex")
local Idle = require("../src/core/entities/Idle")
local fs = require("@lune/fs")

local f32 = Num.f32

local replay = {}

-- The log. A null in it is the string "null", as in what the port's side is shown as.
replay.scenarios = (
	json.decode(fs.readFile("data/upstream/vectors/productionworld.json"), { null = "null" } :: any) :: any
).scenarios :: { any }

export type Op = { [string]: any }
export type Scenario = { name: string, w: number, h: number, ops: { Op }, rand: { string } }

local scratch = buffer.create(4)

local function toFloat(bits: number): number
	buffer.writeu32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end

-- Java's floatToIntBits, which writes every NaN the same.
local function toBits(value: number): number
	if value ~= value then
		return 0x7fc00000
	end
	buffer.writef32(scratch, 0, value)
	return buffer.readu32(scratch, 0)
end

-- The fields VectorsProduction.java's WATCHED names, by class, with the port's name where a method takes the field's.
-- An int, a boolean or a list says so; the rest are floats.
local WATCHED: { { class: any, fields: { { string } } } } = {
	{
		class = Building,
		fields = {
			{ "efficiency" },
			{ "optionalEfficiency" },
			{ "potentialEfficiency" },
			{ "shouldConsumePower", "plain" },
			{ "timeScale" },
			{ "cdump", "plain" },
		},
	},
	{
		class = (GenericCrafter :: any).GenericCrafterBuild,
		fields = { { "totalProgressField" }, { "outputAccumulator", "floats" } },
	},
	{ class = (AttributeCrafter :: any).AttributeCrafterBuild, fields = { { "attrsum" } } },
	{ class = (HeatCrafter :: any).HeatCrafterBuild, fields = { { "sideHeatField", "floats" }, { "heat" } } },
	{ class = (HeatConductor :: any).HeatConductorBuild, fields = { { "sideHeatField", "floats" }, { "heatField" } } },
	{
		class = (Drill :: any).DrillBuild,
		fields = {
			{ "timeDrilled" },
			{ "lastDrillSpeed" },
			{ "dominantItems", "plain" },
			{ "dominantItem", "content" },
		},
	},
	{ class = (BurstDrill :: any).BurstDrillBuild, fields = { { "smoothProgress" }, { "invertTime" } } },
	{
		class = (BeamDrill :: any).BeamDrillBuild,
		fields = {
			{ "facing", "tiles" },
			{ "lasers", "points" },
			{ "lastItem", "content" },
			{ "boostWarmup" },
			{ "lastDrillSpeed" },
			{ "facingAmount", "plain" },
		},
	},
	{ class = (Incinerator :: any).IncineratorBuild, fields = { { "heat" } } },
	{ class = (Separator :: any).SeparatorBuild, fields = { { "totalProgressField" } } },
	{
		class = (WallCrafter :: any).WallCrafterBuild,
		fields = { { "time" }, { "warmupField" }, { "totalTime" }, { "lastEfficiency" } },
	},
	{ class = BlockProducer.BlockProducerBuild, fields = { { "progressField" }, { "time" }, { "heat" } } },
}

local function tilePos(tile: any): any
	return if tile == nil then "null" else tile:pos()
end

local function logged(b: any, field: { string }): any
	local value, kind = b[field[1]], field[2]
	if kind == nil then
		return toBits(value)
	elseif kind == "plain" then
		return value
	elseif kind == "content" then
		return if value == nil then "null" else value.name
	elseif value == nil then
		return "null"
	end
	local out = {}
	if kind == "floats" then
		for i, item in value do
			out[i] = toBits(item)
		end
	elseif kind == "points" then
		for i, point in value do
			out[i] = { point.x, point.y }
		end
	else
		-- a Java array with empty places: the block's size says how long it is
		for i = 1, b.block.size do
			out[i] = tilePos(value[i])
		end
	end
	return out
end

-- A value as text that says what it is, the same from the log and from the port.
local function show(value: any): string
	if type(value) == "table" then
		local parts = {}
		for _, item in value do
			table.insert(parts, show(item))
		end
		return `[{table.concat(parts, ", ")}]`
	elseif type(value) == "string" then
		return if value == "null" then "null" else `"{value}"`
	end
	return tostring(value)
end

local function same(what: string, actual: any, expected: any)
	local a, b = show(actual), show(expected)
	if a ~= b then
		error(`{what}: {a}, not {b}`, 0)
	end
end

-- The blocks VectorsProduction.java's testBlocks makes, in its order.
local function testBlocks()
	local function liquids(...: any): { any }
		return LiquidStack.with(...) :: any
	end
	local function def(block: any, fields: { [string]: any }): any
		for name, value in fields do
			block[name] = value
		end
		return block
	end
	-- buildType = XBuild::new
	local function builds(block: any, class: any)
		block.buildType = function(): any
			local build = setmetatable({}, class) :: any
			class.construct(build, block)
			return build
		end
	end

	local TestSinkBuild: any = setmetatable({}, Building)
	TestSinkBuild.__index = TestSinkBuild
	function TestSinkBuild.acceptItem(self: any, _source: any, item: any): boolean
		return self.items:get(item) < self:getMaximumAccepted(item)
	end
	for _, entry in { { "test-sink", 5 }, { "test-chest", 1000 } } :: { { any } } do
		builds(def(Block.new(entry[1]), { update = true, hasItems = true, itemCapacity = entry[2] }), TestSinkBuild)
	end
	local TestTankBuild: any = setmetatable({}, Building)
	TestTankBuild.__index = TestTankBuild
	function TestTankBuild.acceptLiquid(_self: any, _source: any, _liquid: any): boolean
		return true
	end
	builds(def(Block.new("test-tank"), { update = true, hasLiquids = true, liquidCapacity = 9 }), TestTankBuild)
	def(GenericCrafter.new("test-strict"), {
		size = 2,
		hasLiquids = true,
		liquidCapacity = 6,
		craftTime = 7,
		dumpExtraLiquid = false,
		outputLiquids = liquids(Liquids.water, f32(0.3), Liquids.slag, f32(0.11)),
		liquidOutputDirections = { 0 },
	})
	def(GenericCrafter.new("test-extra"), {
		size = 2,
		hasLiquids = true,
		liquidCapacity = 6,
		craftTime = 7,
		outputLiquids = liquids(Liquids.water, f32(0.3), Liquids.slag, f32(0.11)),
		liquidOutputDirections = { 0, 2 },
	})
	def(GenericCrafter.new("test-spill"), {
		liquidCapacity = 2,
		itemCapacity = 8,
		craftTime = 5,
		ignoreLiquidFullness = true,
		outputLiquid = LiquidStack.new(Liquids.oil, f32(0.07)),
		outputItems = ItemStack.with(Items.copper, 2, Items.lead, 1),
		updateEffectChance = f32(0.3),
		updateEffectSpread = 3,
	})
	def(AttributeCrafter.new("test-yield"), {
		size = 2,
		craftTime = 11,
		hasLiquids = true,
		liquidCapacity = 20,
		attribute = Attribute.spores,
		baseEfficiency = f32(0.4),
		boostScale = f32(0.3),
		maxBoost = f32(1.7),
		outputScale = f32(0.45),
		minEfficiency = f32(0.9),
		scaleLiquidConsumption = true,
		outputItems = ItemStack.with(Items.sand, 1, Items.coal, 2),
	}):consumeLiquid(Liquids.water, f32(0.05))
	def(HeatCrafter.new("test-overheat"), {
		size = 2,
		craftTime = 13,
		heatRequirement = 3,
		overheatScale = f32(0.4),
		maxEfficiency = f32(1.9),
		outputItem = ItemStack.new(Items.silicon, 1),
	})
	def(HeatCrafter.new("test-coldheat"), {
		craftTime = 9,
		heatRequirement = 0,
		outputItem = ItemStack.new(Items.silicon, 1),
	})
	local drill = def(Drill.new("test-drill"), {
		size = 2,
		tier = 2,
		drillTime = 40,
		hardnessDrillMultiplier = 3,
		itemCapacity = 6,
		blockedItem = Items.sand,
		updateEffectChance = f32(0.4),
		drillEffectChance = f32(0.7),
	})
	drill.drillMultipliers:put(Items.lead, f32(1.7))
	drill:consumeLiquid(Liquids.water, f32(0.03)):boost()
	local burst = def(BurstDrill.new("test-burst"), {
		size = 2,
		tier = 3,
		drillTime = 35,
		itemCapacity = 9,
		shake = 0,
		drillEffectRnd = 2,
		liquidBoostIntensity = 1.75,
	})
	burst.drillMultipliers:put(Items.copper, f32(0.8))
	burst:consumeLiquid(Liquids.water, f32(0.03)):boost()
	local beam = def(BeamDrill.new("test-beam"), {
		size = 3,
		tier = 4,
		range = 4,
		drillTime = 23,
		itemCapacity = 7,
		blockedItem = Items.beryllium,
	})
	beam.drillMultipliers:put(Items.graphite, f32(1.3))
	beam:consumeLiquid(Liquids.water, f32(0.03)):boost()
	local grinder = def(WallCrafter.new("test-grinder"), {
		size = 2,
		drillTime = 17,
		itemCapacity = 6,
		updateEffectChance = 0.5,
		boostItemUseTime = 19,
	})
	grinder.itemConsumer = grinder:consumeItem(Items.graphite):boost()
	-- for EnvironmentReplay.spec: no content block is tiled
	TiledFloor.new("test-tiles", 2, 4).mapColor:set(f32(0.31), f32(0.52), f32(0.93))
	TiledFloor.new("test-tiles-small")
	TiledWall.new("test-tiled-wall", 0, 5)
	-- content's own factories are replaced by blocks that need units
	def(LegacyUnitFactory.new("test-legacy-factory"), { size = 2, replacement = Blocks.graphitePress })
	def(HeatCrafter.new("test-warm"), {
		craftTime = 9,
		heatRequirement = 1,
		overheatScale = 0.5,
		maxEfficiency = 3,
		outputItem = ItemStack.new(Items.silicon, 1),
	})
	local tiling = Floor.new("test-tiling")
	tiling.tilingVariants = 2
	local uneven = Floor.new("test-tiling-uneven", 0)
	uneven.tilingVariants = 2
	def(WobbleProp.new("test-wobble"), { variants = 2, wscl = 17, wmag = 0.7, wtscl = 1.3, wmag2 = 1.9 })
	def(TreeBlock.new("test-tree"), { variants = 3 })
	def(TallBlock.new("test-tall"), { variants = 1 })
	def(TallBlock.new("test-tall-plain"), { variants = 0 })
	def(StaticWall.new("test-wall-plain"), { variants = 0 })
	def(StaticWall.new("test-wall-one"), { variants = 1 })
	def(Prop.new("test-prop"), { variants = 0 })
	def(Prop.new("test-prop-one"), { variants = 1 })
	def(Seaweed.new("test-weed"), { variants = 0 })
	def(Seaweed.new("test-weed-one"), { variants = 1 })
	def(StaticTree.new("test-pine"), { variants = 1 })
	def(WobbleProp.new("test-wobble-plain"), { variants = 0 })
	def(WobbleProp.new("test-wobble-one"), { variants = 1 })
	def(OverlayFloor.new("test-overlay"), { variants = 1 })
	TiledWall.new("test-tiled-wall-two", 2, 3)
	def(SingleBlockProducer.new("test-single"), { buildSpeed = f32(0.7), hasPower = true })
end

-- What the blocks' effects and sounds did since the last sample, and the recorders that note it.
local made: { any } = {}

local function record(block: any)
	if
		not (
			GenericCrafter.instanceOf(block)
			or Drill.instanceOf(block)
			or WallCrafter.instanceOf(block)
			or Incinerator.instanceOf(block)
			or ItemIncinerator.instanceOf(block)
			or getmetatable(block) == SteamVent
		)
	then
		return
	end
	for _, name in { "craftEffect", "updateEffect", "drillEffect", "effect" } do
		if block[name] == nil then
			continue
		end
		-- Effect.at's overloads: (pos), (pos, rotation), (x, y), (x, y, rotation), (x, y, color) and so on.
		block[name] = {
			at = function(_self: any, a: any, b: any, c: any, d: any)
				local x, y, rotation, color
				if type(a) == "number" then
					x, y, rotation, color = a, b, c, d
				else
					x, y, rotation, color = a:getX(), a:getY(), b, c
				end
				if type(rotation) == "table" then
					rotation, color = 0, rotation
				end
				table.insert(made, {
					block.name,
					name,
					toBits(x),
					toBits(y),
					toBits(rotation or 0),
					if color ~= nil then color:rgba() % 4294967296 else 4294967295,
				})
			end,
		}
	end
	if BurstDrill.instanceOf(block) then
		block.drillSound = {
			at = function(_self: any, x: number, y: number, pitch: number, volume: number)
				table.insert(
					made,
					{ block.name, "drillSound", toBits(x), toBits(y), toBits(pitch), toBits(volume) } :: { any }
				)
			end,
		}
	end
end

-- What was made since the last call.
function replay.takeMade(): { any }
	local out = table.clone(made)
	table.clear(made)
	return out
end

local content: any = nil

-- The content, with the test blocks: made once, and again if another spec has made its own since.
function replay.launch()
	if Vars.content ~= content or not latest(content) then
		Vars.init()
		Vars.content:createBaseContent()
		testBlocks()
		Vars.content:init()
		for _, block in Vars.content:blocks() do
			record(block)
		end
		content = Vars.content
	end
end

local function block(name: string): any
	local found = Vars.content:block(name)
	if found == nil or found.name ~= name then
		error(`no block {name}`, 0)
	end
	return found
end

local function named(kind: any, name: string): any
	return assert(Vars.content:getByName(kind, name), `no {kind.name} {name}`)
end

local function buildAt(x: number, y: number): any
	return assert(Vars.world:build(x, y), `no building at {x}, {y}`)
end

-- Every building, by position.
local function buildings(): { any }
	local all: { any } = {}
	for _, tile in Vars.world.tiles do
		if tile.build ~= nil and tile:isCenter() then
			table.insert(all, tile.build)
		end
	end
	table.sort(all, function(a: any, b: any): boolean
		return a:pos() < b:pos()
	end)
	return all
end

local function hexOf(build: any): string
	local stream = ByteArrayOutputStream.new()
	build:writeAll(Writes.new(DataOutputStream.new(stream)))
	return longhex.bytesToHex(stream:toByteArray())
end

local function randState(): { string }
	local out = {}
	for half = 0, 1 do
		local hi, lo = Mathf.rand:getState(half)
		out[half + 1] = if hi == 0 then string.format("%x", lo) else string.format("%x%08x", hi, lo)
	end
	return out
end

local function sample(tick: number, expected: any)
	same("tick", tick, expected.tick)
	local all = buildings()
	same(`tick {tick}: buildings`, #all, #expected.builds)
	for i, b in all do
		local java = expected.builds[i]
		local at = `tick {tick}, {b.block.name} at {b.tile.x}, {b.tile.y}`
		same(`{at}: position`, b:pos(), java[1])
		local index = 0
		for _, entry in WATCHED do
			if Building.instanceOf(b, entry.class) then
				for _, field in entry.fields do
					index += 1
					same(`{at}: {field[1]}`, logged(b, field), java[3][index])
				end
			end
		end
		same(`{at}: watched fields`, index, #java[3])
		same(`{at}: bytes`, hexOf(b), java[2])
	end
	same(`tick {tick}: effects and sounds`, made, expected.made)
	table.clear(made)
	same(`tick {tick}: random state`, randState(), expected.rand)
end

-- What every building answers, in VectorsProduction.java's order (Scenario.ask).
local function answers(b: any): { any }
	local LAccess: any = require("../src/core/logic/LAccess")
	local Senseable: any = require("../src/core/logic/Senseable")
	local out: { any } = {}
	local function put(value: any)
		table.insert(out, value)
	end
	for _, value in
		{
			b:warmup(),
			b:totalProgress(),
			b:progress(),
			b:ambientVolume(),
			b:efficiencyScale(),
			b:getProgressIncrease(60),
			b:getProgressIncrease(1),
		}
	do
		put(toBits(value))
	end
	put(b:status().name)
	put(b:shouldConsume())
	put(b:shouldAmbientSound())
	put(b:getMaximumAccepted(Items.copper))
	put(b:version())
	for _, sensor in { LAccess.progress, LAccess.totalLiquids, LAccess.heat, LAccess.efficiency } do
		put(toBits(b:sense(sensor)))
	end
	local item = b:senseObject(LAccess.firstItem)
	put(if item == nil then "null" elseif item == Senseable.noSensed then "none" else item.name)
	if b.items ~= nil then
		for _, i in { Items.copper, Items.coal, Items.scrap } :: { any } do
			put(b:acceptItem(b, i))
			put(b:canDump(b, i))
		end
	end
	if b[HeatBlock] == true then
		put(toBits(b:heat()))
		put(toBits(b:heatFrac()))
	end
	if b[HeatConsumer] == true then
		local sides = {}
		for i, value in b:sideHeat() do
			sides[i] = toBits(value)
		end
		put(sides)
		put(toBits(b:heatRequirement()))
	end
	if Building.instanceOf(b, (GenericCrafter :: any).GenericCrafterBuild) then
		put(toBits(b:warmupTarget()))
		put(toBits(b:scaleOutput(3)))
	end
	if Building.instanceOf(b, (AttributeCrafter :: any).AttributeCrafterBuild) then
		put(toBits(b:outputMultiplier()))
		put(toBits(b:efficiencyMultiplier()))
	end
	return out
end

local ops: { [string]: (op: Op, clock: { tick: number }) -> () } = {}

function ops.tiles(op: Op)
	for y = op.y, op.y2 do
		for x = op.x, op.x2 do
			local tile = Vars.world:tile(x, y)
			if op.layer == "floor" then
				tile:setFloor(block(op.block))
			elseif op.layer == "overlay" then
				tile:setOverlay(block(op.block))
			else
				tile:setBlock(block(op.block))
			end
		end
	end
end

function ops.envAttr(op: Op)
	Vars.state.envAttrs:set(Attribute.get(op.name), toFloat(op.value))
end

function ops.cheat(op: Op)
	Vars.state.rules.teams:get(Team.get(op.team)).cheat = true
end

function ops.put(op: Op)
	Vars.world:tile(op.x, op.y):setBlock(block(op.block), Team.get(op.team), op.rot)
end

function ops.remove(op: Op)
	Vars.world:tile(op.x, op.y):remove()
end

function ops.enabled(op: Op)
	Idle.changed(buildAt(op.x, op.y))
	buildAt(op.x, op.y).enabled = op.value
end

function ops.visible(op: Op)
	buildAt(op.x, op.y).wasVisible = true
end

function ops.power(op: Op)
	buildAt(op.x, op.y).power.status = toFloat(op.value)
end

function ops.items(op: Op)
	buildAt(op.x, op.y).items:add(named(ContentType.item, op.item), op.amount)
end

function ops.liquid(op: Op)
	buildAt(op.x, op.y).liquids:add(named(ContentType.liquid, op.liquid), toFloat(op.amount))
end

function ops.boost(op: Op)
	buildAt(op.x, op.y):applyBoost(toFloat(op.intensity), toFloat(op.duration))
end

function ops.pickedUp(op: Op)
	buildAt(op.x, op.y):pickedUp()
end

function ops.offer(op: Op)
	local b, item, taken = buildAt(op.x, op.y), named(ContentType.item, op.item), 0
	for _ = 1, op.times do
		if b:acceptItem(b, item) then
			b:handleItem(b, item)
			taken += 1
		end
	end
	same(`{op.item} taken`, taken, op.out)
end

function ops.offerLiquid(op: Op)
	local b, liquid, taken = buildAt(op.x, op.y), named(ContentType.liquid, op.liquid), 0
	for _ = 1, op.times do
		if b:acceptLiquid(b, liquid) then
			b:handleLiquid(b, liquid, toFloat(op.amount))
			taken += 1
		end
	end
	same(`{op.liquid} taken`, taken, op.out)
end

function ops.read(op: Op)
	local stream = ByteArrayInputStream.new(longhex.hexToBytes(op.data))
	buildAt(op.x, op.y):read(Reads.new(DataInputStream.new(stream)), op.revision)
	same("bytes left", stream:available(), op.left)
end

function ops.save(op: Op)
	local b = buildAt(op.x, op.y)
	local input = ByteArrayInputStream.new(longhex.hexToBytes(op.data))
	b:read(Reads.new(DataInputStream.new(input)), op.revision)
	local output = ByteArrayOutputStream.new()
	b:write(Writes.new(DataOutputStream.new(output)))
	same(`{b.block.name}: bytes left`, input:available(), op.left)
	same(`{b.block.name}: version`, b:version(), op.version)
	same(`{b.block.name}: bytes`, longhex.bytesToHex(output:toByteArray()), op.wrote)
end

function ops.canPlace(op: Op)
	local found, out = block(op.block), {}
	for rotation = 0, 3 do
		for y = 1, Vars.world:height() - 3 do
			for x = 1, Vars.world:width() - 3 do
				local can = found:canPlaceOn(Vars.world:tile(x, y), Team.sharded, rotation)
				table.insert(out, if can then "1" else "0")
			end
		end
	end
	same(op.block, table.concat(out), op.out)
end

function ops.wallEfficiency(op: Op)
	local out = {}
	for rotation = 0, 3 do
		local walked: { any } = {}
		local result = block(op.block):getEfficiency(op.x, op.y, rotation, function(tile: any)
			table.insert(walked, { tile.x, tile.y })
		end, function(x: number, y: number)
			table.insert(walked, { x, y, 0 })
		end)
		out[rotation + 1] = { toBits(result), walked } :: { any }
	end
	same(op.block, out, op.out)
end

function ops.rotatedOutput(op: Op)
	local crafter, out = buildAt(op.x, op.y).block, {}
	for _, tile in Vars.world.tiles do
		table.insert(out, if crafter:rotatedOutput(op.x, op.y, tile) then 1 else 0)
	end
	same(crafter.name, out, op.out)
	same(`{crafter.name} without a destination`, crafter:rotatedOutput(op.x, op.y), op.plain)
end

-- Every tile that isn't bare stone.
local function tiles(): { any }
	local out: { any } = {}
	for _, tile in Vars.world.tiles do
		if tile:block() ~= Blocks.air or tile:overlay() ~= Blocks.air or tile:floor() ~= Blocks.stone then
			table.insert(
				out,
				{
					tile.x,
					tile.y,
					tile:floor().name,
					tile:overlay().name,
					tile:block().name,
					tile:getTeamID(),
					if tile.build == nil then -1 else tile.build.rotation,
				} :: { any }
			)
		end
	end
	return out
end

function ops.removeSelf(op: Op)
	local tile = Vars.world:tile(op.x, op.y)
	tile:block():removeSelf(tile)
	same("tiles", tiles(), op.out)
end

function ops.placeEnded(op: Op)
	local found, tile = block(op.block), Vars.world:tile(op.x, op.y)
	same(`{op.block} can be placed`, found:canPlaceOn(tile, Team.sharded, 0), op.can)
	found:placeEnded(tile, nil, 0, nil)
	same("tiles", tiles(), op.out)
end

function ops.step(op: Op, clock: { tick: number })
	local delta = toFloat(op.delta)
	Time.setDeltaProvider(function(): number
		return delta
	end)
	local nextSample = 1
	for i = 1, op.n do
		clock.tick += 1
		Vars.state.tick += delta
		Vars.state.updateId += 1
		Time.update()
		local all = buildings()
		for _, b in all do
			b.proximity:sort(function(x: any, y: any): number
				return x:pos() - y:pos()
			end)
		end
		for _, b in all do
			b:update()
		end
		if i % op.every == 0 or i == op.n then
			sample(clock.tick, op.samples[nextSample])
			nextSample += 1
		end
	end
end

function ops.ask(op: Op)
	for i, b in buildings() do
		same(`{b.block.name} at {b.tile.x}, {b.tile.y}: position`, b:pos(), op.out[i][1])
		same(`{b.block.name} at {b.tile.x}, {b.tile.y} answers`, answers(b), op.out[i][2])
	end
end

function ops.reread(op: Op)
	for i, b in buildings() do
		local other = b.block:newBuilding():create(b.block, b.team)
		other.tile = b.tile
		local input = DataInputStream.new(ByteArrayInputStream.new(longhex.hexToBytes(hexOf(b))))
		other:readAll(Reads.new(input), b:version())
		same(`{b.block.name} at {b.tile.x}, {b.tile.y} read again`, hexOf(other), op.out[i])
	end
end

-- Runs a scenario from the log, and errors at the first thing that differs from Java's.
function replay.run(scenario: Scenario)
	replay.launch()
	-- The first payload makes the empty tile that all buildings in payloads stand on.
	local headless, emptyTile = Vars.headless, Vars.emptyTile
	Vars.headless = true
	Vars.state.rules.teams:get(Team.sharded).cheat = false
	Vars.state.envAttrs = Attributes.new()
	Vars.state.tick = 0
	Vars.state.updateId = 0
	Time.clear()
	-- as VectorsProduction.java does: update() sets the clock back to 0 when it isn't finite
	Time.delta = math.huge
	Time.update()
	Time.delta = 1
	Mathf.rand:setSeed(20261223)
	table.clear(made)
	local world = World.new()
	Vars.world = world
	world:resize(scenario.w, scenario.h)
	world.tiles:fill()
	for _, tile in world.tiles do
		tile.floorField = block("stone")
	end

	local clock = { tick = 0 }
	local ok, err = pcall(function()
		for i, op in scenario.ops do
			local handler = ops[op.op] or error(`unknown operation {op.op}`, 0)
			local good, message = pcall(handler, op, clock)
			if not good then
				error(`{scenario.name}, operation {i} ({op.op}): {message}`, 0)
			end
		end
		same(`{scenario.name}: the random state at the end`, randState(), scenario.rand)
	end)
	Vars.world = nil
	Vars.headless, Vars.emptyTile = headless, emptyTile
	if not ok then
		error(err, 0)
	end
end

return replay
