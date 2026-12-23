--!strict
-- Rodustry: derived from Mindustry tests/src/test/java/ApplicationTests.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: everything but testSectorValidity.

-- Upstream's main test class. Each test keeps its Java name and has a game of its own, with its files in memory: the maps
-- and saves are read from upstream/. testSectorValidity's dynamic tests, one for each sector, are one test that names the
-- sector it fails at.
--
-- Partial (port/status.json): testSectorValidity is whole, but not yet ported is FileMapGenerator.load, which it needs.
--
-- launchApplication() is tests/savefiles.luau's game, with what this class adds: a world without darkness at its borders,
-- a net with no provider, a server and Serpulo's first map.
--
-- writeStringTest's packets have no bytes here, as a remote sends a table's values: what is left of them is that Net hands
-- a packet over with its string.
local assert = require("../../assert")
local fs = require("@lune/fs")
local keep = require("../../keep")
local savefiles = require("../../savefiles")
local Block = require("../../../src/core/world/Block")
local Blocks = require("../../../src/core/content/Blocks") :: any
local BuildPayload = require("../../../src/core/world/blocks/payloads/BuildPayload")
local BuildPlan = require("../../../src/core/entities/units/BuildPlan")
local Building = require("../../../src/core/entities/Building") :: any
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local ByteBuffer = require("../../../src/core/java/ByteBuffer")
local ContentType = require("../../../src/core/ctype/ContentType") :: any
local Core = require("../../../src/core/arc/Core") :: any
local CoreBlock = require("../../../src/core/world/blocks/storage/CoreBlock") :: any
local DataInputStream = require("../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local Edges = require("../../../src/core/world/Edges")
local Fi = require("../../../src/core/arc/files/Fi")
local FileTree = require("../../../src/core/core/FileTree")
local GameState = require("../../../src/core/core/GameState")
local Groups = require("../../../src/core/gen/Groups") :: any
local Items = require("../../../src/core/content/Items") :: any
local JsonIO = require("../../../src/core/io/JsonIO")
local Liquids = require("../../../src/core/content/Liquids") :: any
local Log = require("../../../src/core/arc/util/Log")
local MapObjectives = require("../../../src/core/game/MapObjectives") :: any
local MockSettings = require("../../../src/core/arc/mock/MockSettings")
local Net = require("../../../src/core/net/Net")
local NetServer = require("../../../src/core/core/NetServer")
local Num = require("../../../src/core/java/Num")
local ObjectSet = require("../../../src/core/arc/struct/ObjectSet")
local Packets = require("../../../src/core/net/Packets")
local Planets = require("../../../src/core/content/Planets") :: any
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Reads = require("../../../src/core/arc/util/io/Reads")
local Rules = require("../../../src/core/game/Rules") :: any
local SaveIO = require("../../../src/core/io/SaveIO")
local Seq = require("../../../src/core/arc/struct/Seq")
local StatusEffects = require("../../../src/core/content/StatusEffects") :: any
local StorageBlock = require("../../../src/core/world/blocks/storage/StorageBlock") :: any
local Team = require("../../../src/core/game/Team") :: any
local Tile = require("../../../src/core/world/Tile")
local Time = require("../../../src/core/arc/util/Time")
local TypeIO = require("../../../src/core/io/TypeIO")
local UnitTypes = require("../../../src/core/content/UnitTypes") :: any
local Vars = require("../../../src/core/Vars") :: any
local WorldParams = require("../../../src/core/world/WorldParams")
local Writes = require("../../../src/core/arc/util/io/Writes")

local f32 = Num.f32
local State = GameState.State

local testMap: any

local function delta(ticks: number)
	Time.setDeltaProvider(function()
		return ticks
	end)
end

local function assertSame(a: any, b: any, message: string?)
	assert.truthy(rawequal(a, b), message or "not the same")
end

local function assertNotSame(a: any, b: any)
	assert.truthy(not rawequal(a, b), "the same")
end

-- @BeforeEach
local function resetWorld()
	delta(1)
	Vars.logic:reset()
	Vars.state:set(State.menu)
end

local function launchApplication()
	Log.useColors = false
	Vars.net = Net.new(nil)
	Core.files = savefiles.assets()
	Vars.tree = FileTree.new()
	function Vars.world.getDarkness(_self: any, _x: number, _y: number): number
		-- for world borders
		return 0
	end
	Vars.netServer = NetServer.new()
	testMap = Vars.maps:loadInternalMap("serpulo/groundZero")

	local block = Vars.content:getByName(ContentType.block, "build2")
	assert.equal(if block == nil then nil else block.name, "build2", "2x2 construct block doesn't exist?")
end

-- A save of an old version, from upstream's tests.
local function resource(name: string): any
	local file = Fi.new(name)
	file:writeBytes(buffer.fromstring(fs.readFile("upstream/mindustry/tests/src/test/resources/" .. name)), false)
	return Core.files:internal(name)
end

local function reads(bytes: buffer): any
	return Reads.new(DataInputStream.new(ByteArrayInputStream.new(bytes)))
end

-- What a Writes was given.
local function written(cons: (any) -> ()): buffer
	local out = ByteArrayOutputStream.new()
	cons(Writes.new(DataOutputStream.new(out)))
	return out:toByteArray()
end

local function playMap()
	Vars.world:loadMap(testMap)
end

-- The start of the tests on the map that are of blocks alone.
local function playUnlimited()
	playMap()
	Vars.state:set(State.playing)
	Vars.state.rules.limitMapArea = false
end

local function createMap()
	local tiles = Vars.world:resize(8, 8)

	Vars.world:beginMapLoad()
	tiles:fill()
	Vars.world:endMapLoad()
end

local function multiblock()
	local world = Vars.world
	createMap()
	local bx = 4
	local by = 4
	world:tile(bx, by):setBlock(Blocks.coreShard, Team.sharded, 0)
	assertSame(world:tile(bx, by):team(), Team.sharded)
	for x = bx - 1, bx + 1 do
		for y = by - 1, by + 1 do
			assertSame(world:tile(x, y):block(), Blocks.coreShard)
			assertSame(world:tile(x, y).build, world:tile(bx, by).build)
		end
	end
end

local function updateBlocks(times: number)
	local world = Vars.world
	for _, tile in world.tiles do
		if tile.build ~= nil and tile:isCenter() then
			tile.build:updateProximity()
		end
	end

	for _ = 1, times do
		Time.update()
		for _, tile in world.tiles do
			if tile.build ~= nil and tile:isCenter() then
				tile.build:update()
			end
		end
	end
end

local function initBuilding()
	createMap()

	local core = Vars.world:tile(5, 5)
	core:setBlock(Blocks.coreShard, Team.sharded, 0)
	for _, item in Vars.content:items() do
		core.build.items:set(item, 3000)
	end

	assertSame(core.build, Team.sharded:data():core())
end

local function depositTest(block: any, item: any)
	local unit = UnitTypes.mono:create(Team.sharded)
	local tile: any = Tile.new(0, 0, Blocks.air, Blocks.air, block)
	tile:setTeam(Team.sharded)
	local capacity = tile:block().itemCapacity

	assert.truthy(tile.build ~= nil, "Tile should have an entity, but does not: " .. tile:toString())

	local deposited = tile.build:acceptStack(item, capacity - 1, unit)
	assert.equal(deposited, capacity - 1)

	tile.build:handleStack(item, capacity - 1, unit)
	assert.equal(tile.build.items:get(item), capacity - 1)

	local overflow = tile.build:acceptStack(item, 10, unit)
	assert.equal(overflow, 1)

	tile.build:handleStack(item, 1, unit)
	assert.equal(tile.build.items:get(item), capacity)
end

local function checkBuild(tile: any, what: () -> string)
	local ok, thrown = pcall(tile.build.update, tile.build)
	if not ok then
		error(`{what()}: {thrown}`, 0)
	end
	assertSame(tile:block(), tile.build.block)
	assert.equal(tile.build.health, tile:block().health, tile:block().name)
end

local function checkPayloads()
	local world = Vars.world
	for x = 0, world.tiles.width - 1 do
		for y = 0, world.tiles.height - 1 do
			local tile = world:rawTile(x, y)
			if tile.build ~= nil and tile:isCenter() and not CoreBlock.instanceOf(tile:block()) then
				checkBuild(tile, function()
					return `Failed to update block in payload: '{tile.build:getPayload():block():toString()}'`
				end)
			end
		end
	end
end

local function stoneTiles(width: number, height: number): any
	local tiles = Vars.world:resize(width, height)
	Vars.world:beginMapLoad()
	for x = 0, tiles.width - 1 do
		for y = 0, tiles.height - 1 do
			tiles:set(x, y, Tile.new(x, y, Blocks.stone, Blocks.air, Blocks.air))
		end
	end
	return tiles
end

-- region core item networks (#12776): items must never be duplicated or lost when storage or cores join or leave a
-- network

local function createCoreMap()
	local world = Vars.world
	world:resize(40, 40)
	world:beginMapLoad()
	world.tiles:fill()
	world:endMapLoad()
	Vars.state:set(State.playing)
end

local function placeCore(x: number, y: number, team: any): any
	Vars.world:tile(x, y):setBlock(Blocks.coreShard, team)
	return Vars.world:tile(x, y).build
end

local function placeVault(x: number, y: number, team: any): any
	Vars.world:tile(x, y):setBlock(Blocks.vault, team)
	return Vars.world:tile(x, y).build
end

-- The amount of an item across all distinct item modules of a team's cores and storage.
local function itemTotal(team: any, item: any): number
	local seen = Seq.new()
	local total = 0
	for _, tile in Vars.world.tiles do
		local build = tile.build
		if
			build ~= nil
			and tile:isCenter()
			and build.team == team
			and build.items ~= nil
			and StorageBlock.instanceOf(build.block)
			and not seen:contains(build.items, true)
		then
			seen:add(build.items)
			total += build.items:get(item)
		end
	end
	return total
end

local tests: { [string]: () -> () } = {}

function tests.writeStringTest()
	local strings = {
		false,
		"a",
		"asd asd asd asd asdagagasasjakbgeah;jwrej 23424234",
		"这个服务器可以用自己的语言说话",
		"\u{1F6A3}",
	} :: { any }
	for _, one in strings do
		local string_: string? = if one == false then nil else one
		local bytes = ByteBuffer.allocate(500)
		TypeIO.writeStringByteBuffer(bytes, string_)
		assert.equal(TypeIO.readStringByteBuffer(ByteBuffer.wrap(bytes:array())), string_)

		local ba = written(function(write)
			TypeIO.writeString(write, string_)
		end)
		assert.equal(TypeIO.readString(reads(ba)), string_)

		-- A client's packets, as a server's net hands them over.
		local net = Vars.net
		local got: { any } = {}
		net:handleServer(Packets.ConnectPacket, function(_con, packet)
			table.insert(got, packet)
		end)
		local con = Packets.ConnectPacket.new() :: any
		con.name = string_
		con.uuid = "AAAAAAAA"
		con.usid = "AAAAAAAA"
		con.mods = Seq.new()
		net:handleServerReceived({ hasConnected = false }, con)
		assert.equal(#got, 1)
		assert.equal(got[1].name, string_)
	end
end

function tests.writeRules()
	local rules = Rules.new()
	rules.attackMode = true
	rules.buildSpeedMultiplier = 99

	local res = TypeIO.readRules(reads(written(function(write)
		TypeIO.writeRules(write, rules)
	end)))

	assert.equal(res.buildSpeedMultiplier, rules.buildSpeedMultiplier)
	assert.equal(res.attackMode, rules.attackMode)
end

function tests.writeRules2()
	local rules = Rules.new()
	rules.attackMode = true
	rules.tags:put("blah", "bleh")
	rules.buildSpeedMultiplier = f32(99.1)

	local str = JsonIO.write(rules)
	local res = JsonIO.read(Rules, str)

	assert.equal(res.buildSpeedMultiplier, rules.buildSpeedMultiplier)
	assert.equal(res.attackMode, rules.attackMode)
	assert.equal(res.tags:get("blah"), rules.tags:get("blah"))

	local attack = Rules.new()
	attack.attackMode = true
	JsonIO.write(attack)
end

function tests.initialization()
	assert.truthy(Vars.logic ~= nil)
	assert.truthy(Vars.world ~= nil)
	assert.truthy(#Vars.content:getContentMap() > 0)
end

tests.playMap = playMap

function tests.spawnWaves()
	playMap()
	assert.truthy(Vars.spawner:countSpawns() > 0, "No spawns present.")
	Vars.logic:runWave()
	-- force trigger delayed spawns
	delta(1000)
	Time.update()
	Time.update()
	Groups.unit:update()
	assert.truthy(not Groups.unit:isEmpty(), "No enemies spawned.")
end

tests.createMap = createMap

tests.multiblock = multiblock

function tests.blockInventories()
	multiblock()
	local tile = Vars.world:tile(4, 4)
	tile.build.items:add(Items.coal, 5)
	tile.build.items:add(Items.titanium, 50)
	assert.equal(tile.build.items:total(), 55)
	tile.build.items:remove(Items.phaseFabric, 10)
	tile.build.items:remove(Items.titanium, 10)
	assert.equal(tile.build.items:total(), 45)
end

function tests.timers()
	local ran = false
	Time.run(1.9999, function()
		ran = true
	end)

	Time.update()
	assert.equal(ran, false)
	Time.update()
	assert.equal(ran, true)
end

function tests.manyTimers()
	local runs = 100000
	local total = 0
	for _ = 1, runs do
		Time.run(0.999, function()
			total += 1
		end)
	end
	assert.equal(total, 0)
	Time.update()
	assert.equal(total, runs)
end

function tests.longTimers()
	delta(3.4028234663852886e38) -- Float.MAX_VALUE
	Time.update()
	local steps = 100
	local delay = 100000
	delta(f32(f32(delay / steps) + f32(0.01)))
	local runs = 100000
	local total = 0
	for _ = 1, runs do
		Time.run(delay, function()
			total += 1
		end)
	end
	assert.equal(total, 0)
	for _ = 1, steps do
		Time.update()
	end
	assert.equal(total, runs)
end

function tests.save()
	playMap()
	assert.truthy(Vars.state.teams:playerCores().size > 0)
	SaveIO.save(Vars.saveDirectory:child("0.msav"))
end

function tests.saveLoad()
	playMap()
	local map = Vars.state.map

	local hp = 30

	local unit = UnitTypes.dagger:spawn(Team.sharded, 20, 30)
	unit.health = hp

	SaveIO.save(Vars.saveDirectory:child("0.msav"))
	resetWorld()
	SaveIO.load(Vars.saveDirectory:child("0.msav"))

	local spawned = Groups.unit:find(function(u)
		return u.type == UnitTypes.dagger
	end)
	assert.truthy(spawned ~= nil, "Saved daggers must persist")
	assert.equal(spawned.health, hp, "Spawned dagger health must save.")

	assert.equal(map.width, Vars.world:width())
	assert.equal(map.height, Vars.world:height())
	assert.truthy(Vars.state.teams:playerCores().size > 0)
end

function tests.liquidOutput()
	local world = Vars.world
	playUnlimited()

	world:tile(0, 0):setBlock(Blocks.liquidSource, Team.sharded)
	world:tile(0, 0).build:configureAny(Liquids.water)

	world:tile(2, 1):setBlock(Blocks.liquidTank, Team.sharded)

	updateBlocks(10)

	assert.truthy(world:tile(2, 1).build.liquids:currentAmount() >= 1)
	assertSame(world:tile(2, 1).build.liquids:current(), Liquids.water)
end

function tests.liquidJunctionOutput()
	local world = Vars.world
	playUnlimited()

	local source, tank = world:rawTile(0, 0), world:rawTile(1, 4)
	local junction, conduit = world:rawTile(0, 1), world:rawTile(0, 2)

	source:setBlock(Blocks.liquidSource, Team.sharded)
	source.build:configureAny(Liquids.water)

	junction:setBlock(Blocks.liquidJunction, Team.sharded)

	conduit:setBlock(Blocks.conduit, Team.sharded, 1)

	tank:setBlock(Blocks.liquidTank, Team.sharded)

	updateBlocks(10)

	assert.truthy(tank.build.liquids:currentAmount() >= 1, "Liquid not moved through junction")
	assertSame(tank.build.liquids:current(), Liquids.water, "Tank has no water")
end

function tests.liquidRouterOutputAll()
	local world = Vars.world
	playUnlimited()
	local source, router, conduitUp1 = world:rawTile(4, 0), world:rawTile(4, 2), world:rawTile(4, 1)
	local conduitLeft, conduitUp2, conduitRight = world:rawTile(3, 2), world:rawTile(4, 3), world:rawTile(5, 2)
	local leftTank, topTank, rightTank = world:rawTile(1, 2), world:rawTile(4, 5), world:rawTile(7, 2)

	source:setBlock(Blocks.liquidSource, Team.sharded)
	source.build:configureAny(Liquids.water)
	conduitUp1:setBlock(Blocks.conduit, Team.sharded, 1)
	router:setBlock(Blocks.liquidRouter, Team.sharded)
	conduitLeft:setBlock(Blocks.conduit, Team.sharded, 2)
	conduitUp2:setBlock(Blocks.conduit, Team.sharded, 1)
	conduitRight:setBlock(Blocks.conduit, Team.sharded, 0)
	leftTank:setBlock(Blocks.liquidTank, Team.sharded)
	topTank:setBlock(Blocks.liquidTank, Team.sharded)
	rightTank:setBlock(Blocks.liquidTank, Team.sharded)

	updateBlocks(200)
	assert.truthy(rightTank.build.liquids:currentAmount() > 0, "Liquid router did not distribute to rightTank")
	assert.truthy(topTank.build.liquids:currentAmount() > 0, "Liquid router did not distribute to topTank")
	assert.truthy(leftTank.build.liquids:currentAmount() > 0, "Liquid router did not distribute to rightTank")
end

function tests.sorterOutputCorrect()
	local world = Vars.world
	playUnlimited()
	local source1, source2, s1conveyor = world:rawTile(4, 0), world:rawTile(6, 0), world:rawTile(4, 1)
	local s2conveyor, s1s2conveyor, sorter = world:rawTile(6, 1), world:rawTile(5, 1), world:rawTile(5, 2)
	local leftconveyor, rightconveyor = world:rawTile(4, 2), world:rawTile(6, 2)
	local sortedconveyor = world:rawTile(5, 3)
	local leftVault, rightVault, topVault = world:rawTile(2, 2), world:rawTile(8, 2), world:rawTile(5, 5)

	source1:setBlock(Blocks.itemSource, Team.sharded)
	source1.build:configureAny(Items.coal)
	source2:setBlock(Blocks.itemSource, Team.sharded)
	source2.build:configureAny(Items.copper)
	s1conveyor:setBlock(Blocks.conveyor, Team.sharded, 0)
	s2conveyor:setBlock(Blocks.conveyor, Team.sharded, 2)
	s1s2conveyor:setBlock(Blocks.conveyor, Team.sharded, 1)
	sorter:setBlock(Blocks.sorter, Team.sharded)
	sorter.build:configureAny(Items.copper)
	leftconveyor:setBlock(Blocks.conveyor, Team.sharded, 2)
	rightconveyor:setBlock(Blocks.conveyor, Team.sharded, 0)
	sortedconveyor:setBlock(Blocks.conveyor, Team.sharded, 1)
	leftVault:setBlock(Blocks.vault, Team.sharded)
	rightVault:setBlock(Blocks.vault, Team.sharded)
	topVault:setBlock(Blocks.vault, Team.sharded)

	updateBlocks(200)
	assertSame(rightVault.build.items:first(), Items.coal)
	assertSame(topVault.build.items:first(), Items.copper)
	assertSame(leftVault.build.items:first(), Items.coal)
end

function tests.routerOutputAll()
	local world = Vars.world
	playUnlimited()
	local source1, conveyor, router = world:rawTile(5, 0), world:rawTile(5, 1), world:rawTile(5, 2)
	local leftconveyor, rightconveyor = world:rawTile(4, 2), world:rawTile(6, 2)
	local middleconveyor = world:rawTile(5, 3)
	local leftVault, rightVault, topVault = world:rawTile(2, 2), world:rawTile(8, 2), world:rawTile(5, 5)

	source1:setBlock(Blocks.itemSource, Team.sharded)
	source1.build:configureAny(Items.coal)
	conveyor:setBlock(Blocks.conveyor, Team.sharded, 1)
	router:setBlock(Blocks.router, Team.sharded)
	router.build:configureAny(Items.coal)
	leftconveyor:setBlock(Blocks.conveyor, Team.sharded, 2)
	rightconveyor:setBlock(Blocks.conveyor, Team.sharded, 0)
	middleconveyor:setBlock(Blocks.conveyor, Team.sharded, 1)
	leftVault:setBlock(Blocks.vault, Team.sharded)
	rightVault:setBlock(Blocks.vault, Team.sharded)
	topVault:setBlock(Blocks.vault, Team.sharded)

	updateBlocks(200)
	assertSame(rightVault.build.items:first(), Items.coal)
	assertSame(topVault.build.items:first(), Items.coal)
	assertSame(leftVault.build.items:first(), Items.coal)
end

function tests.junctionOutputCorrect()
	local world = Vars.world
	playUnlimited()
	local source1, source2, conveyor1 = world:rawTile(5, 0), world:rawTile(7, 2), world:rawTile(5, 1)
	local conveyor2, junction, conveyor3 = world:rawTile(6, 2), world:rawTile(5, 2), world:rawTile(5, 3)
	local conveyor4, vault2, vault1 = world:rawTile(4, 2), world:rawTile(3, 1), world:rawTile(5, 5)
	source1:setBlock(Blocks.itemSource, Team.sharded)
	source1.build:configureAny(Items.coal)
	source2:setBlock(Blocks.itemSource, Team.sharded)
	source2.build:configureAny(Items.copper)
	conveyor1:setBlock(Blocks.conveyor, Team.sharded, 1)
	conveyor2:setBlock(Blocks.conveyor, Team.sharded, 2)
	conveyor3:setBlock(Blocks.conveyor, Team.sharded, 1)
	conveyor4:setBlock(Blocks.conveyor, Team.sharded, 2)
	junction:setBlock(Blocks.junction, Team.sharded)

	vault1:setBlock(Blocks.vault, Team.sharded)
	vault2:setBlock(Blocks.vault, Team.sharded)

	updateBlocks(200)
	assertSame(vault1.build.items:first(), Items.coal)
	assertSame(vault2.build.items:first(), Items.copper)
end

function tests.blockOverlapRemoved()
	local world = Vars.world
	playMap()
	Vars.state:set(State.playing)

	-- edge block
	world:tile(1, 1):setBlock(Blocks.coreShard)
	assertSame(world:tile(0, 0):block(), Blocks.coreShard)

	-- this should overwrite the block
	world:tile(2, 2):setBlock(Blocks.coreShard)
	assertSame(world:tile(0, 0):block(), Blocks.air)
end

function tests.conveyorCrash()
	local world = Vars.world
	playMap()
	Vars.state:set(State.playing)

	world:tile(0, 0):setBlock(Blocks.conveyor)
	world:tile(0, 0).build:acceptStack(Items.copper, 1000, nil)
end

function tests.conveyorBench()
	local world = Vars.world
	local itemsa = 0

	playUnlimited()
	local length = 128
	world:tile(0, 0):setBlock(Blocks.itemSource, Team.sharded)
	world:tile(0, 0).build:configureAny(Items.copper)

	local entities = Seq.with(world:tile(0, 0).build)

	for i = 0, length - 1 do
		world:tile(i + 1, 0):setBlock(Blocks.conveyor, Team.sharded, 0)
		entities:add(world:tile(i + 1, 0).build)
	end

	local block = Block.new("___") :: any
	block.hasItems = true
	block.destructible = true
	block.buildType = function(): any
		local build = Building.new()
		function build.handleItem(_self: any, _source: any, _item: any)
			itemsa += 1
		end

		function build.acceptItem(_self: any, _source: any, _item: any): boolean
			return true
		end
		return build
	end
	world:tile(length + 1, 0):setBlock(block, Team.sharded)

	entities:each(function(build)
		build:updateProximity()
	end)

	local iterations = 100000

	local function update(build: any)
		build:update()
	end

	-- warmup
	for _ = 1, iterations do
		entities:each(update)
	end

	Time.mark()
	for _ = 1, iterations * 2 do
		entities:each(update)
	end
	assert.truthy(itemsa ~= 0)
end

-- just tests if the map was loaded properly and didn't crash, no validity checks currently
local function loadSave(name: string, width: number, height: number)
	resetWorld()
	SaveIO.load(resource(name))
	assert.equal(Vars.world:width(), width)
	assert.equal(Vars.world:height(), height)
end

function tests.load77Save()
	loadSave("77.msav", 276, 10)
end

function tests.load85Save()
	loadSave("85.msav", 250, 300)
end

function tests.load108Save()
	loadSave("108.msav", 256, 256)
end

function tests.load114Save()
	loadSave("114.msav", 500, 500)
end

function tests.load152BESave()
	loadSave("152_be.msav", 414, 414)
end

function tests.load152Save()
	loadSave("152.msav", 2000, 195)
	assert.truthy(Groups.unit:contains(function(u)
		return u.type == UnitTypes.scepter
	end))
end

function tests.arrayIterators()
	local arr = Seq.with("a", "b", "c", "d", "e", "f")
	local results = Seq.new()

	for _ in arr do
	end
	for _ in results do
	end

	Seq.iteratorsAllocated = 0

	-- simulate non-enhanced for loops, which should be correct

	for i = 0, arr.size - 1 do
		for j = 0, arr.size - 1 do
			results:add(arr:get(i) .. arr:get(j))
		end
	end

	local index = 0

	-- test nested for loops
	for _, s in arr do
		for _, s2 in arr do
			assert.equal(s .. s2, results:get(index))
			index += 1
		end
	end

	assert.equal(index, results.size)
	assert.equal(Seq.iteratorsAllocated, 0, "No new iterators must have been allocated.")
end

function tests.inventoryDeposit()
	depositTest(Blocks.surgeSmelter, Items.copper)
	depositTest(Blocks.vault, Items.copper)
	depositTest(Blocks.thoriumReactor, Items.thorium)
end

function tests.edges()
	local edges = Edges.getEdges(1)
	assert.truthy(edges[1]:equals(Point2.new(1, 0)))
	assert.truthy(edges[2]:equals(Point2.new(0, 1)))
	assert.truthy(edges[3]:equals(Point2.new(-1, 0)))
	assert.truthy(edges[4]:equals(Point2.new(0, -1)))

	local edges2 = Edges.getEdges(2)
	assert.equal(#edges2, 8)
end

function tests.buildingOverlap()
	local world, rules = Vars.world, nil :: any
	initBuilding()

	local d1 = UnitTypes.poly:create(Team.sharded)
	local d2 = UnitTypes.poly:create(Team.sharded)

	-- infinite build range
	rules = Vars.state.rules
	rules.editor = true
	rules.infiniteResources = true
	rules.buildSpeedMultiplier = 999999

	d1:set(0, 0)
	d2:set(20, 20)

	d1:addBuild(BuildPlan.new(0, 0, 0, Blocks.copperWallLarge))
	d2:addBuild(BuildPlan.new(1, 1, 0, Blocks.copperWallLarge))

	d1:update()
	d2:update()

	assertSame(world:tile(0, 0):block(), Blocks.copperWallLarge)
	assertSame(world:tile(2, 2):block(), Blocks.air)
	assertSame(world:tile(1, 1):block(), Blocks.copperWallLarge)
	assertSame(world:tile(1, 1).build, world:tile(0, 0).build)
end

function tests.buildingDestruction()
	local world = Vars.world
	initBuilding()

	local d1 = UnitTypes.poly:create(Team.sharded)
	local d2 = UnitTypes.poly:create(Team.sharded)

	d1:set(10, 20)
	d2:set(10, 20)

	d1:addBuild(BuildPlan.new(0, 0, 0, Blocks.copperWallLarge))
	d2:addBuild(BuildPlan.new(1, 1))

	delta(3)
	d1:update()
	delta(1)
	d2:update()

	assertSame(world:tile(0, 0):block(), Vars.content:getByName(ContentType.block, "build2"))

	delta(9999)

	-- prevents range issues
	Vars.state.rules.infiniteResources = true

	d1:update()

	assertSame(world:tile(0, 0):block(), Blocks.copperWallLarge)
	assertSame(world:tile(1, 1):block(), Blocks.copperWallLarge)

	d2:clearBuilding()
	d2:addBuild(BuildPlan.new(1, 1))

	for _ = 1, 3 do
		d2:update()
	end

	assertSame(world:tile(0, 0):block(), Blocks.air)
	assertSame(world:tile(2, 2):block(), Blocks.air)
	assertSame(world:tile(1, 1):block(), Blocks.air)
end

function tests.allBlockTest()
	local world, content = Vars.world, Vars.content
	local tiles = stoneTiles(80, 80)
	local maxHeight = 0
	Vars.state.rules.canGameOver = false
	Vars.state.rules.borderDarkness = false

	local x, y = 0, 0
	for i = 0, content:blocks().size - 1 do
		local block = content:block(i)
		if block:canBeBuilt() then
			local offset = math.max(if block.size % 2 == 0 then block.size // 2 - 1 else block.size // 2, 0)

			if x + block.size + 1 >= world:width() then
				y += maxHeight
				maxHeight = 0
				x = 0
			end

			tiles:get(x + offset, y + offset):setBlock(block)
			x += block.size
			maxHeight = math.max(maxHeight, block.size)
		end
	end
	world:endMapLoad()

	for tx = 0, tiles.width - 1 do
		for ty = 0, tiles.height - 1 do
			local tile = world:rawTile(tx, ty)
			if tile.build ~= nil then
				checkBuild(tile, function()
					return `Failed to update block '{tile:block():toString()}'.`
				end)
			end
		end
	end
end

function tests.allPayloadBlockTest()
	local ts = 20
	local tiles = stoneTiles(ts * 3, ts * 3)

	tiles:getn(tiles.width - 2, tiles.height - 2):setBlock(Blocks.coreShard, Team.sharded)

	local blocks = Vars.content:blocks():select(function(b)
		return b:canBeBuilt()
	end)
	for i = 0, blocks.size - 1 do
		local x = (i % ts) * 3 + 1
		local y = (i // ts) * 3 + 1
		local tile = tiles:get(x, y)
		tile:setBlock(Blocks.payloadConveyor, Team.sharded)
		local build = tile.build
		build:handlePayload(build, BuildPayload.new(blocks:get(i), Team.sharded))
	end
	Vars.world:endMapLoad()

	checkPayloads()

	SaveIO.write(Vars.saveDirectory:child("payloads.msav"))
	Vars.logic:reset()
	SaveIO.load(Vars.saveDirectory:child("payloads.msav"))

	checkPayloads()
end

local function sectorValidity(sector: any)
	local world = Vars.world
	delta(1)

	Vars.logic:reset()
	Vars.state.rules.sector = sector.sector
	world:loadGenerator(sector.generator.map.width, sector.generator.map.height, function(tiles)
		sector.generator:generate(tiles, WorldParams.new())
	end)
	-- The game that was loaded has a state of its own.
	local state = Vars.state
	sector.rules(state.rules)
	local rules = state.rules
	local resources = ObjectSet.new()
	local hasSpawnPoint = false

	assert.truthy(
		not (rules.infiniteResources or Team.sharded:rules().infiniteResources),
		"must not have infinite resources."
	)
	assert.truthy(not rules.allowEditRules, "must not have rule editing enabled.")
	assert.truthy(not rules.allowEditWorldProcessors, "must not have world processor editing enabled.")
	assertSame(rules.defaultTeam, Team.sharded, "must have the Sharded player team.")
	assertSame(
		rules.waveTeam,
		if state:getPlanet() == Planets.serpulo then Team.crux else Team.malis,
		"must have the correct enemy team."
	)

	local timers = rules.objectives.all:select(function(m)
		return getmetatable(m) == MapObjectives.TimerObjective
			and not m.hidden
			and m.text ~= nil
			and m.text ~= ""
			and string.find(m.text, "@", 1, true) == nil
	end)

	if not timers:isEmpty() then
		error("has unlocalized objectives: " .. timers
			:map(function(t)
				return `'{t.text}'`
			end)
			:toString(", "))
	end

	-- TODO: some Erekir sectors (origin, caldera) modify the cap, why?
	-- assertEquals(0, state.rules.unitCap, "Sector " + sector.name + " must not modify the unit cap.");

	for _, tile in world.tiles do
		if tile:drop() ~= nil then
			resources:add(tile:drop())
		end
		if CoreBlock.instanceOf(tile:block()) and tile:team() == rules.defaultTeam then
			hasSpawnPoint = true
		end
	end

	if rules.waves then
		local spawns = rules.spawns

		local bossWave = 0
		if rules.winWave > 0 then
			bossWave = rules.winWave
		else
			for i = 1, 1000 do
				for _, spawn in spawns do
					if spawn.effect == StatusEffects.boss and spawn:getSpawned(i) > 0 then
						bossWave = i
						break
					end
				end
				if bossWave ~= 0 then
					break
				end
			end
		end

		if rules.attackMode then
			bossWave = 100
		else
			assert.truthy(bossWave ~= 0, "doesn't have a boss/end wave.")
		end

		if rules.winWave > 0 then
			bossWave = rules.winWave - 1
		end

		for i = 1, bossWave do
			local total = 0
			for _, spawn in spawns do
				total += spawn:getSpawned(i - 1)
			end

			assert.truthy(total ~= 0, "has no spawned enemies at wave " .. i)
		end
	end

	local indexer = Vars.indexer
	assert.truthy(not indexer:isBlockPresent(Blocks.powerSource), "must not have power sources.")
	assert.truthy(not indexer:isBlockPresent(Blocks.powerVoid), "must not have power voids.")
	assert.truthy(not indexer:isBlockPresent(Blocks.itemSource), "must not have item sources.")
	assert.truthy(not indexer:isBlockPresent(Blocks.liquidSource), "must not have liquid sources.")

	assert.equal(Team.sharded:cores().size, 1, "must have one core")

	assert.truthy(hasSpawnPoint, "has no spawn points.")
	assert.truthy(
		Vars.spawner:countSpawns() > 0 or (rules.attackMode and rules.waveTeam:data():hasCore()),
		"has no enemy spawn points: " .. Vars.spawner:countSpawns()
	)
end

local function testSectorValidity()
	local sectors = Vars.content:sectors()
	assert.truthy(sectors.size > 0)
	for _, sector in sectors do
		local ok, thrown = pcall(sectorValidity, sector)
		if not ok then
			error(`Sector {sector.name}: {thrown}`, 0)
		end
	end
end

-- Until FileMapGenerator.load is there. Then this is tests.testSectorValidity = testSectorValidity.
tests["testSectorValidity waits for the sectors' maps"] = function()
	assert.errors(testSectorValidity, "FileMapGenerator: not yet ported (SaveIO)")
end

function tests.coreRemovedSingleSplitsIntoStorage()
	createCoreMap()
	local core = placeCore(10, 10, Team.sharded)
	local left, right = placeVault(7, 10, Team.sharded), placeVault(13, 10, Team.sharded)
	core.items:add(Items.copper, 1000)

	Vars.world:tile(10, 10):remove()

	assert.equal(left.linkedCore, nil)
	assertNotSame(left.items, right.items)
	assert.equal(left.items:get(Items.copper), 500)
	assert.equal(right.items:get(Items.copper), 500)
end

function tests.coreRemovedWithOtherCoreNoDupe()
	createCoreMap()
	local core, other = placeCore(10, 10, Team.sharded), placeCore(30, 30, Team.sharded)
	local left, right = placeVault(7, 10, Team.sharded), placeVault(13, 10, Team.sharded)
	core.items:add(Items.copper, 1000)
	assertSame(core.items, other.items)

	Vars.world:tile(10, 10):remove()

	assertNotSame(other.items, left.items)
	assertNotSame(other.items, right.items)
	assert.truthy(left.items:get(Items.copper) > 0)
	assert.equal(itemTotal(Team.sharded, Items.copper), 1000)
end

function tests.coreRemovedStorageRelinkedToOtherCore()
	createCoreMap()
	local a, b = placeCore(10, 10, Team.sharded), placeCore(16, 10, Team.sharded)
	local vault = placeVault(13, 10, Team.sharded)
	a.items:add(Items.copper, 1000)

	local linked = vault.linkedCore
	assert.truthy(linked ~= nil)
	local remaining = if linked == a then b else a

	linked.tile:remove()

	assertSame(vault.linkedCore, remaining)
	assertSame(vault.items, remaining.items)
	assert.equal(itemTotal(Team.sharded, Items.copper), 1000)
end

function tests.coreRebuiltNextToDetachedStorage()
	createCoreMap()
	placeCore(10, 10, Team.sharded).items:add(Items.copper, 1000)
	local vault = placeVault(13, 10, Team.sharded)

	Vars.world:tile(10, 10):remove()
	assert.equal(vault.items:get(Items.copper), 1000)

	local rebuilt = placeCore(10, 10, Team.sharded)
	assertSame(vault.items, rebuilt.items)
	assert.equal(itemTotal(Team.sharded, Items.copper), 1000)
end

function tests.coreRebuiltNextToDetachedStorageWithOtherCore()
	createCoreMap()
	local core = placeCore(10, 10, Team.sharded)
	placeCore(30, 30, Team.sharded)
	placeVault(13, 10, Team.sharded)
	core.items:add(Items.copper, 3000)

	Vars.world:tile(10, 10):remove()
	assert.equal(itemTotal(Team.sharded, Items.copper), 3000)

	placeCore(10, 10, Team.sharded)
	assert.equal(itemTotal(Team.sharded, Items.copper), 3000)
end

function tests.storageWithItemsJoiningNetwork()
	createCoreMap()
	local vault = placeVault(13, 10, Team.sharded)
	vault.items:add(Items.copper, 300)
	local core = placeCore(10, 10, Team.sharded)
	core.items:add(Items.lead, 100)

	-- placing storage does not change items already in the network
	placeVault(7, 10, Team.sharded)

	assertSame(vault.items, core.items)
	assert.equal(itemTotal(Team.sharded, Items.copper), 300)
	assert.equal(itemTotal(Team.sharded, Items.lead), 100)
end

function tests.coreChangeTeamSingleNoDupe()
	createCoreMap()
	local core = placeCore(10, 10, Team.sharded)
	local vault = placeVault(13, 10, Team.sharded)
	core.items:add(Items.copper, 1000)

	core:changeTeam(Team.crux)

	assert.equal(vault.linkedCore, nil)
	assertNotSame(core.items, vault.items)
	assert.equal(itemTotal(Team.sharded, Items.copper) + itemTotal(Team.crux, Items.copper), 1000)
end

function tests.coreChangeTeamSharedDetachesItems()
	createCoreMap()
	local core, other = placeCore(10, 10, Team.sharded), placeCore(30, 30, Team.sharded)
	placeVault(13, 10, Team.sharded)
	core.items:add(Items.copper, 2000)

	core:changeTeam(Team.crux)

	assertNotSame(core.items, other.items)
	assert.equal(itemTotal(Team.sharded, Items.copper) + itemTotal(Team.crux, Items.copper), 2000)

	-- the captured core must not be able to use the old team's items
	local before = other.items:get(Items.copper)
	core.items:remove(Items.copper, core.items:get(Items.copper))
	assert.equal(other.items:get(Items.copper), before)
end

function tests.coreChangeTeamJoinsExistingNetwork()
	createCoreMap()
	local core, enemy = placeCore(10, 10, Team.sharded), placeCore(30, 30, Team.crux)
	core.items:add(Items.copper, 1000)
	enemy.items:add(Items.copper, 500)

	core:changeTeam(Team.crux)

	assertSame(core.items, enemy.items)
	assert.equal(itemTotal(Team.sharded, Items.copper), 0)
	assert.equal(itemTotal(Team.crux, Items.copper), 1500)
end

function tests.coreSetTeamsNoDupe()
	createCoreMap()
	local core, other = placeCore(10, 10, Team.sharded), placeCore(30, 30, Team.sharded)
	placeVault(13, 10, Team.sharded)
	core.items:add(Items.copper, 2000)

	Tile.setTeams({ core.tile:pos() }, Team.crux)

	assertSame(core.team, Team.crux)
	assertNotSame(core.items, other.items)
	assert.equal(itemTotal(Team.sharded, Items.copper) + itemTotal(Team.crux, Items.copper), 2000)
end

function tests.coreUpgradeWithStorage()
	createCoreMap()
	Vars.state.rules.infiniteResources = true
	local core = placeCore(10, 10, Team.sharded)
	local vault = placeVault(7, 10, Team.sharded)
	core.items:add(Items.copper, 1000)

	local tile = Vars.world:tile(10, 10)
	Blocks.coreFoundation:beforePlaceBegan(tile, Blocks.coreShard)
	Blocks.coreFoundation:placeBegan(tile, Blocks.coreShard, nil)

	assertSame(tile:block(), Blocks.coreFoundation)
	assertSame(tile.build.items, vault.items)
	assert.equal(itemTotal(Team.sharded, Items.copper), 1000)
end

function tests.coreStorageSaveLoadNoDupe()
	playMap()
	Vars.state:set(State.playing)
	local core = Vars.state.teams:playerCores():first()
	core.items:clear()
	core.items:add(Items.copper, 1000)
	placeVault(core.tile.x + 3, core.tile.y, core.team)
	placeVault(core.tile.x - 3, core.tile.y, core.team)
	assert.equal(itemTotal(core.team, Items.copper), 1000)

	SaveIO.save(Vars.saveDirectory:child("cores.msav"))
	resetWorld()
	SaveIO.load(Vars.saveDirectory:child("cores.msav"))

	local loaded = Vars.state.teams:playerCores():first()
	assertSame(Vars.world:build(loaded.tile.x + 3, loaded.tile.y).items, loaded.items)
	assert.equal(itemTotal(loaded.team, Items.copper), 1000)
end

-- endregion

local launched: { [string]: () -> () } = {}
for name, test in tests do
	launched[name] = function()
		launchApplication()
		resetWorld()
		test()
	end
end

-- The settings are there before the game is.
local games: { [string]: () -> () } = {}
for name, test in savefiles.inGame(launched) do
	games[name] = function()
		Core.settings = MockSettings.new()
		test()
	end
end
return keep({ Core, Log }, games)
