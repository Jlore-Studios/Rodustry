--!strict
-- Rodustry: original file (GPL-3.0).
-- Replays the power lane's worlds (tools/extract/VectorsPower.java, data/upstream/vectors/powerworld.json) in the port,
-- and holds every sample to Java's bit for bit: each building's save bytes and unsaved fields, each power graph's
-- members and numbers, and the random state. The harness's header says what the ops and samples are. Every method here
-- is the harness's, under its name.

local fs = require("@lune/fs")
local json = require("../tools/json")

local Attribute = require("../src/core/world/meta/Attribute")
local BeamNode = require("../src/core/world/blocks/power/BeamNode")
local Block = require("../src/core/world/Block")
local BlockIndexer = require("../src/core/ai/BlockIndexer")
local Blocks = require("../src/core/content/Blocks")
local Building: any = require("../src/core/entities/Building")
local ByteArrayInputStream = require("../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../src/core/java/ByteArrayOutputStream")
local ConsumeGenerator = require("../src/core/world/blocks/power/ConsumeGenerator")
local DataInputStream = require("../src/core/java/DataInputStream")
local DataOutputStream = require("../src/core/java/DataOutputStream")
local Events = require("../src/core/arc/Events")
local EventType = require("../src/core/game/EventType")
local Fires = require("../src/core/entities/Fires")
local GameState = require("../src/core/core/GameState")
local Groups = require("../src/core/gen/Groups")
local HeatBlock = require("../src/core/world/blocks/heat/HeatBlock")
local HeatConsumer = require("../src/core/world/blocks/heat/HeatConsumer")
local ImpactReactor = require("../src/core/world/blocks/power/ImpactReactor")
local Items = require("../src/core/content/Items")
local LAccess = require("../src/core/logic/LAccess")
local LightBlock = require("../src/core/world/blocks/power/LightBlock")
local Liquids = require("../src/core/content/Liquids")
local LongPowerNode = require("../src/core/world/blocks/power/LongPowerNode")
local Mathf = require("../src/core/arc/math/Mathf")
local NuclearReactor = require("../src/core/world/blocks/power/NuclearReactor")
local Num = require("../src/core/java/Num")
local Point2 = require("../src/core/arc/math/geom/Point2")
local PowerGenerator = require("../src/core/world/blocks/power/PowerGenerator")
local Lightning = require("../src/core/entities/Lightning")
local Pools = require("../src/core/arc/util/pooling/Pools")
local PowerNode = require("../src/core/world/blocks/power/PowerNode")
local Puddles = require("../src/core/entities/Puddles")
local Reads = require("../src/core/arc/util/io/Reads")
local Seq = require("../src/core/arc/struct/Seq")
local Team = require("../src/core/game/Team")
local ThermalGenerator = require("../src/core/world/blocks/power/ThermalGenerator")
local Time = require("../src/core/arc/util/Time")
local VariableReactor = require("../src/core/world/blocks/power/VariableReactor")
local Vars = require("../src/core/Vars")
local World = require("../src/core/core/World")
local listeners = require("../tools/listeners")
local Writes = require("../src/core/arc/util/io/Writes")

local f32 = Num.f32
local float = Num.intBitsToFloat

local powerreplay = {}

-- How often each event fired since the scenario began: impactPower, then thoriumReactorOverheat.
local fired = { 0, 0 }

-- What null decodes to, since a hole would shorten its array.
local NULL = table.freeze({})

function powerreplay.scenarios(): { any }
	return json.decode(fs.readFile("data/upstream/vectors/powerworld.json"), { null = NULL }).scenarios
end

-- The harness's TestHeater.
local TestHeater: any = setmetatable({}, Block)
TestHeater.__index = TestHeater
local TestHeaterBuild: any = setmetatable({}, Building)
TestHeaterBuild.__index = TestHeaterBuild
TestHeater.buildClass = TestHeaterBuild
TestHeaterBuild[HeatBlock] = true

function TestHeaterBuild.heat(self: any): number
	return f32(self.items:get(Items.copper) * 2.5)
end

function TestHeaterBuild.heatFrac(_self: any): number
	return 1
end

-- The harness's testBlocks, in its order.
local function testBlocks()
	local block: any = Block.new("test-consumer")
	block.update = true
	block:consumePower(f32(0.7))

	block = Block.new("test-picky")
	block.update = true
	block.size = 2
	block.hasItems = true
	block:consumePower(f32(1.3))
	block:consumeItem(Items.copper)

	block = Block.new("test-buffer")
	block.update = true
	block:consumePowerBuffered(90)

	block = Block.new("test-dynamic")
	block.update = true
	block.hasItems = true
	block.itemCapacity = 100
	block:consumePowerDynamic(function(b: any): number
		return f32(b.items:get(Items.copper) * f32(0.3))
	end)

	block = Block.new("test-conductor")
	block.update = true
	block.hasPower = true
	block.conductivePower = true

	block = Block.new("test-insulator")
	block.update = true
	block.insulated = true

	block = Block.new("test-drinker")
	block.update = true
	block.hasLiquids = true
	block.liquidCapacity = 7
	block:consumeLiquid(Liquids.water, f32(0.02))

	local generator: any = PowerGenerator.new("test-generator")
	generator.powerProduction = 3

	local heater: any = setmetatable({}, TestHeater)
	Block.construct(heater, "test-heater")
	heater.update = true
	heater.hasItems = true
	heater.itemCapacity = 100
end

-- The indexer every scenario uses, which fills the teams' building trees.
local indexer: any = nil
-- What the replay listens to, only while a scenario runs.
local listening: listeners.Listeners = {}
-- What the running scenario's world listens to.
local worldListening: listeners.Listeners = {}

-- Makes the content with the test blocks in it.
function powerreplay.launch()
	Vars.init()
	Vars.content:createBaseContent()
	testBlocks()
	Vars.content:init()
	local _, registered = listeners.capture(function()
		indexer = BlockIndexer.new()
		for i, name in { "impactPower", "thoriumReactorOverheat" } do
			Events.run((EventType :: any).Trigger[name], function()
				fired[i] += 1
			end)
		end
	end)
	listening = registered
end

-- The harness's WATCHED, each field under its name here.
local WATCHED: { { any } } = {
	{ Building, "efficiency", "optionalEfficiency", "potentialEfficiency", "shouldConsumePower", "timeScale" },
	{ PowerGenerator.GeneratorBuild, "generateTime" },
	{
		ConsumeGenerator.ConsumeGeneratorBuild,
		"warmupField",
		"totalTime",
		"efficiencyMultiplier",
		"itemDurationMultiplier",
	},
	{ ThermalGenerator.ThermalGeneratorBuild, "sum" },
	{ NuclearReactor.NuclearReactorBuild, "heatLastFrame", "heatProgress" },
	{ ImpactReactor.ImpactReactorBuild, "totalProgressField" },
	{ VariableReactor.VariableReactorBuild, "sideHeatField", "totalProgressField" },
	{ LightBlock.LightBuild, "smoothTime" },
	{ LongPowerNode.LongPowerNodeBuild, "warmupField" },
	{ BeamNode.BeamNodeBuild, "links", "dests" },
}

-- Arrays of positions, where the rest hold floats.
local POSITIONS: { [string]: boolean } = { links = true, dests = true }

local function describe(b: any): string
	return `{b.block.name} at {b:tileX()}, {b:tileY()}`
end

local function shown(value: any): string
	if type(value) == "table" then
		if value == NULL then
			return "null"
		end
		local parts = {}
		for _, v in value do
			table.insert(parts, shown(v))
		end
		return `[{table.concat(parts, ", ")}]`
	end
	return if type(value) == "string" then value else tostring(value)
end

-- A float against its bits: equal to the bit, and any NaN is Java's one NaN.
local function checkFloat(actual: any, bits: number, where: string)
	if type(actual) ~= "number" then
		error(`{where}: got {shown(actual)}, Java {float(bits)}`, 0)
	end
	local got = Num.floatToIntBits(actual) % 0x100000000
	if got ~= bits or (actual == actual and f32(actual) ~= actual) then
		error(`{where}: got {actual}, Java {float(bits)}`, 0)
	end
end

local function check(actual: any, expected: any, where: string)
	if actual ~= expected then
		error(`{where}: got {shown(actual)}, Java {shown(expected)}`, 0)
	end
end

local function checkList(actual: { any }, expected: { any }, where: string)
	check(#actual, #expected, `{where}, count (got {shown(actual)}, Java {shown(expected)})`)
	for i, v in actual do
		check(v, expected[i], `{where}, item {i}`)
	end
end

local doubles = buffer.create(8)

-- Long.toHexString of a double's bits.
local function doubleHex(value: number): string
	if value ~= value then
		return "7ff8000000000000"
	end
	buffer.writef64(doubles, 0, value)
	return powerreplay.longHex(buffer.readu32(doubles, 4), buffer.readu32(doubles, 0))
end

function powerreplay.longHex(hi: number, lo: number): string
	hi, lo = bit32.band(hi), bit32.band(lo)
	return if hi == 0 then string.format("%x", lo) else string.format("%x%08x", hi, lo)
end

local function fromDoubleHex(hex: string): number
	local padded = string.rep("0", 16 - #hex) .. hex
	buffer.writeu32(doubles, 4, tonumber(string.sub(padded, 1, 8), 16) :: number)
	buffer.writeu32(doubles, 0, tonumber(string.sub(padded, 9), 16) :: number)
	return buffer.readf64(doubles, 0)
end

local function rawBytes(b: any): buffer
	local stream = ByteArrayOutputStream.new()
	b:writeAll(Writes.new(DataOutputStream.new(stream)))
	return stream:toByteArray()
end

local function hex(buf: buffer): string
	local parts = table.create(buffer.len(buf))
	for i = 0, buffer.len(buf) - 1 do
		parts[i + 1] = string.format("%02x", buffer.readu8(buf, i))
	end
	return table.concat(parts)
end

local function block(name: string): any
	return assert(Vars.content:block(name), name)
end

local function buildAt(x: number, y: number): any
	local b = Vars.world:build(x, y)
	if b == nil then
		error(`no building at {x}, {y}`, 0)
	end
	return b
end

local function buildings(): { any }
	local all: { any } = {}
	Vars.world.tiles:eachTile(function(tile: any)
		if tile.build ~= nil and tile:isCenter() then
			table.insert(all, tile.build)
		end
	end)
	table.sort(all, function(a: any, b: any): boolean
		return a:pos() < b:pos()
	end)
	return all
end

local function posOf(b: any): number
	return b:pos()
end

local function sortSeq(seq: any)
	seq:sortFloatf(posOf)
end

local function sortAll()
	for _, b in buildings() do
		sortSeq(b.proximity)
		if b.power ~= nil then
			local graph = b.power.graph
			sortSeq(graph.all)
			sortSeq(graph.producers)
			sortSeq(graph.consumers)
			sortSeq(graph.batteries)
		end
	end
end

local function checkRand(expected: { string }, where: string)
	for i = 0, 1 do
		check(powerreplay.longHex(Mathf.rand:getState(i)), expected[i + 1], `{where}, random state {i}`)
	end
end

local function checkWatched(b: any, expected: { any }, where: string)
	local at = 0
	for _, entry in WATCHED do
		if not Building.instanceOf(b, entry[1]) then
			continue
		end
		for i = 2, #entry do
			at += 1
			local name, want = entry[i], expected[at]
			local value, label = b[name], `{where}, {entry[i]}`
			if POSITIONS[name] then
				for k = 1, 4 do
					local got = value[k]
					check(if got == nil then NULL else got:pos(), want[k], `{label} {k - 1}`)
				end
			elseif type(want) == "table" then
				for k = 1, #want do
					checkFloat(value[k], want[k], `{label} {k - 1}`)
				end
			elseif type(want) == "boolean" then
				check(value, want, label)
			else
				checkFloat(value, want, label)
			end
		end
	end
	check(at, #expected, `{where}, watched fields`)
end

local GRAPH_NUMBERS = {
	"getLastPowerProduced",
	"getLastPowerNeeded",
	"getLastPowerStored",
	"getLastScaledPowerIn",
	"getLastScaledPowerOut",
	"getLastCapacity",
	"getSatisfaction",
	"getBatteryStored",
	"getBatteryCapacity",
	"getTotalBatteryCapacity",
}

-- The bullets there are, if Java had any: fireballs, and the lightning of a battery that dies charged.
local function checkBullets(want: { { any } }?, where: string)
	local wanted = want or {}
	check(Groups.bullet:size(), #wanted, `{where}, bullets`)
	for i, one in wanted do
		local bullet = Groups.bullet:index(i - 1)
		local label = `{where}, bullet {i}`
		check(bullet.type.id, one[1], `{label}, type`)
		check(bullet.team.id, one[2], `{label}, team`)
		for k, value in
			{
				bullet.x,
				bullet.y,
				bullet.vel.x,
				bullet.vel.y,
				bullet:rotation(),
				bullet.damage,
				bullet.time,
				bullet.lifetime,
			}
		do
			checkFloat(value, one[k + 2], `{label}, {k}`)
		end
	end
end

local function checkSample(sample: any, balance: boolean, where: string)
	sortAll()
	local at = `{where}, tick {sample.tick}`
	local all = buildings()
	local graphs: { any }, seen: { [any]: boolean } = {}, {}
	check(#all, #sample.builds, `{at}, buildings`)
	-- the graphs first: a wrong graph explains a wrong building
	for _, b in all do
		if b.power ~= nil and not seen[b.power.graph] then
			seen[b.power.graph] = true
			table.insert(graphs, b.power.graph)
		end
	end
	table.sort(graphs, function(a: any, b: any): boolean
		return a.all:first():pos() < b.all:first():pos()
	end)
	check(#graphs, #sample.graphs, `{at}, graphs`)
	for i, graph in graphs do
		local want = sample.graphs[i]
		local label = `{at}, graph {i}`
		local members = {}
		for k = 0, graph.all.size - 1 do
			table.insert(members, graph.all:get(k):pos())
		end
		checkList(members, want[1], `{label}, members`)
		for k, method in GRAPH_NUMBERS do
			checkFloat(graph[method](graph), want[2][k], `{label}, {method}`)
		end
		if balance then
			checkFloat(graph:getPowerBalance(), want[2][#GRAPH_NUMBERS + 1], `{label}, getPowerBalance`)
			check(graph:hasPowerBalanceSamples(), want[2][#GRAPH_NUMBERS + 2], `{label}, hasPowerBalanceSamples`)
		end
	end
	for i, b in all do
		local want = sample.builds[i]
		local label = `{at}, {describe(b)}`
		check(b:pos(), want[1], `{label}, position`)
		checkWatched(b, want[3], label)
		check(hex(rawBytes(b)), want[2], `{label}, bytes`)
	end
	check(Groups.powerGraph:size(), sample.updaters, `{at}, graph updaters`)
	checkRand(sample.rand, at)
	checkBullets(sample.bullets, at)
end

local SENSES = {
	"heat",
	"color",
	"efficiency",
	"powerNetStored",
	"powerNetCapacity",
	"powerNetIn",
	"powerNetOut",
	"powerCapacity",
	"totalPower",
}

-- What a scenario set of the blocks' own fields: { block, field, value before }.
local restore: { { any } } = {}

local function reset(scenario: any)
	fired[1], fired[2] = 0, 0
	Groups.clear()
	-- A new fire or puddle asks for random numbers that one from its pool doesn't, so the pools start empty, as Java's do.
	Groups.updatePooling()
	Pools.clear()
	Time.clear()
	Time.setInternalTime(0)
	Time.time = 0
	Time.delta = 1
	PowerNode.maxRange = 0
	-- Java's static, which each lightning raises: its branches follow from it.
	Lightning.lastSeed = 0
	Vars.state = GameState.new()
	Mathf.rand:setSeed(20261223)
	Vars.world, worldListening = listeners.capture(World.new)
	listeners.add(worldListening)
	local world: any = Vars.world
	local tiles = world:resize(scenario.w, scenario.h)
	world:beginMapLoad()
	tiles:fill()
	tiles:eachTile(function(tile: any)
		tile:setFloor(Blocks.stone:asFloor())
	end)
	world:endMapLoad()
	Vars.state:set(GameState.State.playing)
end

local ops: { [string]: (o: any, scenario: any, where: string) -> () } = {}

function ops.floor(o)
	for y = o.y, o.y2 do
		for x = o.x, o.x2 do
			Vars.world:tile(x, y):setFloor(block(o.floor):asFloor())
		end
	end
end

function ops.rule(o)
	Vars.state.rules[o.name] = if type(o.value) == "table" then float(o.value.f) else o.value
end

function ops.ambient(o)
	Vars.state.rules.ambientLight.a = float(o.a)
end

function ops.envAttr(o)
	Vars.state.envAttrs:set(Attribute.get(o.name), float(o.value))
end

function ops.cheat(o)
	Vars.state.rules.teams:get(Team.get(o.team)).cheat = true
end

function ops.put(o)
	sortAll()
	Vars.world:tile(o.x, o.y):setBlock(block(o.block), Team.get(o.team), o.rot)
end

function ops.place(o)
	sortAll()
	Vars.world:tile(o.x, o.y):setBlock(block(o.block), Team.get(o.team), 0)
	sortAll()
	buildAt(o.x, o.y):placed()
end

function ops.remove(o)
	sortAll()
	Vars.world:tile(o.x, o.y):remove()
end

function ops.move(o)
	sortAll()
	local b = buildAt(o.x, o.y)
	b:pickedUp()
	b.tile:remove()
	b:afterPickedUp()
	Vars.world:tile(o.x2, o.y2):setBlock(b.block, b.team, b.rotation, function(): any
		return b
	end)
	b:dropped()
end

function ops.overwrote(o)
	sortAll()
	local previous = Seq.new()
	for _, p in o.over do
		previous:add(buildAt(p[1], p[2]))
	end
	buildAt(o.x, o.y):overwrote(previous)
end

function ops.link(o)
	sortAll()
	buildAt(o.x, o.y):configured(nil, Point2.pack(o.x2, o.y2))
end

function ops.links(o)
	sortAll()
	local points = {}
	for i, p in o.points do
		points[i] = Point2.new(p[1], p[2])
	end
	buildAt(o.x, o.y):configured(nil, points)
end

function ops.configInt(o)
	buildAt(o.x, o.y):configured(nil, o.value)
end

function ops.tap(o, _, where)
	sortAll()
	check(buildAt(o.x, o.y):onConfigureBuildTapped(buildAt(o.x2, o.y2)), o.out, where)
end

function ops.enabled(o)
	buildAt(o.x, o.y).enabled = o.value
end

function ops.status(o)
	buildAt(o.x, o.y).power.status = float(o.value)
end

function ops.set(o)
	local b = buildAt(o.x, o.y)
	-- a field that shares its name with a method takes the Field suffix
	b[if type(b[o.field]) == "number" then o.field else `{o.field}Field`] = float(o.value)
end

-- Sets a number or a boolean of a block's class until the scenario ends.
function ops.blockField(o)
	local of = block(o.block)
	table.insert(restore, { of, o.field, of[o.field] })
	of[o.field] = if type(of[o.field]) == "boolean" then float(o.value) ~= 0 else float(o.value)
end

function ops.props(o)
	for y = o.y, o.y2, o.every do
		for x = o.x, o.x2, o.every do
			local tile = Vars.world:tile(x, y)
			if tile.build == nil then
				tile:setBlock(block(o.block))
			end
		end
	end
end

-- A generator's own explosion, without its building being destroyed.
function ops.explode(o)
	sortAll()
	buildAt(o.x, o.y):onExplosion()
end

function ops.kill(o)
	sortAll()
	buildAt(o.x, o.y):kill()
end

-- What an explosion leaves: its fires, puddles, and the blocks with no building.
function ops.left(o, _, where)
	local fires, puddles, props = {}, {}, {}
	Vars.world.tiles:eachTile(function(tile: any)
		local fire, puddle = Fires.get(tile), Puddles.get(tile)
		if fire ~= nil then
			table.insert(fires, { tile:pos(), Num.floatToIntBits(fire.lifetime) % 0x100000000 } :: { any })
		end
		if puddle ~= nil then
			table.insert(
				puddles,
				{
					tile:pos(),
					puddle.liquid.name,
					Num.floatToIntBits(puddle.amount) % 0x100000000,
					Num.floatToIntBits(puddle.accepting) % 0x100000000,
				} :: { any }
			)
		end
		if tile.build == nil and tile:block() ~= Blocks.air then
			table.insert(props, { tile:pos(), tile:block().name } :: { any })
		end
	end)
	for name, both in { fires = { fires, o.fires }, puddles = { puddles, o.puddles }, props = { props, o.props } } do
		check(#both[1], #both[2], `{where}, {name}`)
		for i, one in both[1] do
			checkList(one, both[2][i], `{where}, {name} {i}`)
		end
	end
	checkRand(o.rand, where)
	checkBullets(o.bullets, where)
end

function ops.items(o)
	buildAt(o.x, o.y).items:add(Vars.content:item(o.item), o.amount)
end

function ops.liquid(o)
	buildAt(o.x, o.y).liquids:add(Vars.content:liquid(o.liquid), float(o.amount))
end

function ops.boost(o)
	buildAt(o.x, o.y):applyBoost(float(o.intensity), float(o.duration))
end

function ops.team(o)
	sortAll()
	buildAt(o.x, o.y):changeTeam(Team.get(o.team))
end

function ops.color(o)
	buildAt(o.x, o.y):control(LAccess.color, fromDoubleHex(o.value), 0, 0, 0)
end

function ops.linkValid(o, _, where)
	local a, b = buildAt(o.x, o.y), buildAt(o.x2, o.y2)
	local node = a.block
	checkList({
		node:linkValid(a, b),
		node:linkValid(a, b, false),
		node:overlaps(Vars.world:tile(o.x, o.y), Vars.world:tile(o.x2, o.y2)),
		PowerNode.insulated(a, b),
	}, o.out, where)
end

function ops.potential(o, _, where)
	sortAll()
	local found, tile, team = block(o.block), Vars.world:tile(o.x, o.y), Team.get(o.team)
	local own: { number }, nodes: { number }, beams: { number } = {}, {}, {}
	if PowerNode.instanceOf(found) then
		found:getPotentialLinks(tile, team, function(b: any)
			table.insert(own, b:pos())
		end)
	end
	PowerNode.getNodeLinks(tile, found, team, function(b: any)
		table.insert(nodes, b:pos())
	end)
	BeamNode.getNodeLinks(tile, found, team, function(b: any)
		table.insert(beams, b:pos())
	end)
	checkList(own, o.own, `{where}, own links`)
	checkList(nodes, o.nodes, `{where}, node links`)
	checkList(beams, o.beams, `{where}, beam links`)
end

function ops.reach(o, _, where)
	local node, src = block(o.block), Vars.world:tile(o.x, o.y)
	local x, y = f32(src:worldx() + node.offset), f32(src:worldy() + node.offset)
	local range = f32(node.laserRange * Vars.tilesize)
	local picky, large = block("test-picky"), block("battery-large")
	for i = 0, #o.out - 1 do
		local w = Vars.world:width()
		local other = Vars.world:tile(i % w, i // w)
		local got = (if node:overlaps(src, other) then 1 else 0)
			+ (if node:overlaps(x, y, other, picky, range) then 2 else 0)
			+ (if node:overlaps(x, y, other, large, range) then 4 else 0)
		check(got, tonumber(string.sub(o.out, i + 1, i + 1)), `{where}, tile {i % w}, {i // w}`)
	end
end

function ops.update(o)
	local delta = float(o.delta)
	Time.setDeltaProvider(function(): number
		return delta
	end)
	Time.update()
	for _ = 1, o.times do
		buildAt(o.x, o.y):update()
	end
end

function ops.canPlaceOn(o, _, where)
	check(block(o.block):canPlaceOn(Vars.world:tile(o.x, o.y), Team.sharded, 0), o.out, where)
end

function ops.step(o, scenario, where)
	local delta = float(o.delta)
	Time.setDeltaProvider(function(): number
		return delta
	end)
	local sampled = 0
	for i = 1, o.n do
		scenario.tick = (scenario.tick or 0) + 1
		Vars.state.tick += delta
		Vars.state.updateId += 1
		sortAll()
		Time.update()
		Groups.powerGraph:update()
		Groups.build:update()
		Groups.bullet:update()
		if i % o.every == 0 or i == o.n then
			sampled += 1
			check(scenario.tick, o.samples[sampled].tick, `{where}, tick`)
			checkSample(o.samples[sampled], scenario.balance, where)
		end
	end
	check(sampled, #o.samples, `{where}, samples`)
end

function ops.ask(o, _, where)
	local updating = {}
	for _, b in Groups.build do
		table.insert(updating, b:pos())
	end
	checkList(updating, o.updating, `{where}, Groups.build`)
	checkList(fired, o.fired, `{where}, events`)
	checkFloat(PowerNode.maxRange, o.maxRange, `{where}, PowerNode.maxRange`)
	local all = buildings()
	check(#all, #o.out, `{where}, buildings`)
	for i, b in all do
		local want = o.out[i][2]
		local label = `{where}, {describe(b)}`
		local at = 0
		local function nextFloat(value: any, name: string)
			at += 1
			checkFloat(value, want[at], `{label}, {name}`)
		end
		local function nextValue(value: any, name: string)
			at += 1
			check(value, want[at], `{label}, {name}`)
		end
		nextFloat(b:warmup(), "warmup")
		nextFloat(b:totalProgress(), "totalProgress")
		nextFloat(b:getPowerProduction(), "getPowerProduction")
		nextFloat(b:ambientVolume(), "ambientVolume")
		nextValue(b:status().name, "status")
		if PowerNode.instanceOf(b.block) then
			at += 1
			local points = b:config()
			check(#points, #want[at], `{label}, config's points`)
			for k, p in points do
				checkList({ p.x, p.y }, want[at][k], `{label}, config {k}`)
			end
		elseif LightBlock.instanceOf(b.block) then
			nextValue(b:config(), "config")
		end
		if b[HeatBlock] then
			nextFloat(b:heat(), "heat")
			nextFloat(b:heatFrac(), "heatFrac")
		end
		if b[HeatConsumer] then
			at += 1
			local side = b:sideHeat()
			for k = 1, 4 do
				checkFloat(side[k], want[at][k], `{label}, sideHeat {k - 1}`)
			end
			nextFloat(b:heatRequirement(), "heatRequirement")
		end
		if Building.instanceOf(b, PowerGenerator.GeneratorBuild) then
			nextValue(b:shouldExplode(), "shouldExplode")
			nextValue(b:consumeTriggerValid(), "consumeTriggerValid")
		end
		for _, name in SENSES do
			nextValue(doubleHex(b:sense((LAccess :: any)[name])), `sense {name}`)
		end
		check(at, #want, `{label}, answers`)
	end
end

-- What each building's bars show. A bar that waits for another lane's file is told of, and skipped.
function ops.bars(o, _, where)
	sortAll()
	local all = buildings()
	check(#all, #o.out, `{where}, buildings`)
	for i, b in all do
		local label = `{where}, {describe(b)}`
		check(b:pos(), o.out[i][1], `{label}, position`)
		local wants = o.out[i][2]
		local names = b.block.barMap:keys():toSeq()
		check(names.size, #wants, `{label}, bars`)
		for k, want in wants do
			local name = names:get(k - 1)
			check(name, want[1], `{label}, bar {k}`)
			local ok, bar = pcall(b.block.barMap:get(name), b)
			if not ok then
				powerreplay.barWaits(name, bar)
				continue
			end
			local value, last = bar.value, bar.lastValue
			bar:act(0)
			local at = `{label}, bar {name}`
			check(bar.nameText, want[2], `{at}, text`)
			check(bar.color:toString(), want[3], `{at}, color`)
			check(bar.blinkColor:toString(), want[4], `{at}, blink color`)
			checkFloat(value, want[5], `{at}, value`)
			checkFloat(last, want[6], `{at}, last value`)
			checkFloat(bar.fraction(), want[7], `{at}, fraction`)
			powerreplay.barsCompared += 1
		end
	end
end

function ops.reread(o, _, where)
	for i, b in buildings() do
		local other = b.block:newBuilding():create(b.block, b.team)
		other.tile = b.tile
		other:readAll(Reads.new(DataInputStream.new(ByteArrayInputStream.new(rawBytes(b)))), b:version())
		check(hex(rawBytes(other)), o.out[i], `{where}, {describe(b)}`)
	end
end

-- Runs one scenario, headless as the harness is. Errors at the first difference.
-- For tests/powerdraws.luau, whose worlds have these ops and more.
powerreplay.NULL = NULL
-- For ops.bars: how many were compared, and what to do with a bar's error.
powerreplay.barsCompared = 0
powerreplay.barWaits = function(_name: string, err: any)
	error(err, 0)
end
powerreplay.ops, powerreplay.block, powerreplay.buildAt, powerreplay.buildings, powerreplay.sortAll =
	ops, block, buildAt, buildings, sortAll

function powerreplay.run(scenario: any)
	local headless, world, wasIndexer = Vars.headless, Vars.world, Vars.indexer
	local maxRange, returnInt = PowerNode.maxRange, PowerNode.returnInt
	Vars.headless = true
	Vars.indexer = indexer
	listeners.add(listening)
	local ok, err = pcall(function()
		reset(scenario)
		for i, o in scenario.ops do
			local where = `{scenario.name}, op {i} ({o.op})`
			local op = ops[o.op] or error(`{where}: no such op`, 0)
			op(o, scenario, where)
		end
		checkRand(scenario.rand, `{scenario.name}, end`)
	end)
	Groups.clear()
	for i = #restore, 1, -1 do
		local of, field, before = table.unpack(restore[i])
		of[field] = before
	end
	table.clear(restore)
	listeners.remove(listening)
	listeners.remove(worldListening)
	Vars.headless, Vars.world, Vars.indexer = headless, world, wasIndexer
	PowerNode.maxRange, PowerNode.returnInt = maxRange, returnInt
	Time.setDeltaProvider(function(): number
		return 1
	end)
	if not ok then
		error(err, 0)
	end
end

return powerreplay
