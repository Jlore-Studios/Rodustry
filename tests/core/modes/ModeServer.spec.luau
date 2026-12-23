--!strict
-- Rodustry: original file (GPL-3.0).
-- Rodustry's modes on upstream's server, with real Players (src/core/modes/ModeServer.luau): clients connect, are sent
-- the world, say what they build in their snapshots, fight, go on to the next round, and leave.
local assert = require("../../assert")
local modegames = require("../../modegames")
local players = require("../../players")
local Blocks = require("../../../src/core/content/Blocks") :: any
local Build = require("../../../src/core/world/Build") :: any
local BuildPlan = require("../../../src/core/entities/units/BuildPlan") :: any
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local Core = require("../../../src/core/arc/Core") :: any
local Fi = require("../../../src/core/arc/files/Fi")
local Groups = require("../../../src/core/gen/Groups") :: any
local HexConfig = require("../../../src/core/modes/HexConfig")
local HexPvp = require("../../../src/core/modes/HexPvp")
local Items = require("../../../src/core/content/Items") :: any
local JsonIO = require("../../../src/core/io/JsonIO") :: any
local Log = require("../../../src/core/arc/util/Log") :: any
local MockApplication = require("../../../src/core/arc/mock/MockApplication")
local ModeEvents = require("../../../src/core/modes/ModeEvents")
local ModeServer = require("../../../src/core/modes/ModeServer")
local Net = require("../../../src/core/net/Net") :: any
local NetClient = require("../../../src/core/core/NetClient") :: any
local NetServer = require("../../../src/core/core/NetServer") :: any
local NetworkIO = require("../../../src/core/net/NetworkIO") :: any
local Packets = require("../../../src/core/net/Packets") :: any
local Player = require("../../../src/core/entities/Player") :: any
local Queue = require("../../../src/core/arc/struct/Queue") :: any
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local Team = require("../../../src/core/game/Team") :: any
local TowerConfig = require("../../../src/core/modes/TowerConfig")
local TowerDefense = require("../../../src/core/modes/TowerDefense")
local TowerMaps = require("../../../src/core/modes/TowerMaps")
local Vars = require("../../../src/core/Vars") :: any
local Version = require("../../../src/core/core/Version") :: any

local heard = modegames.heard

local field: TowerMaps.TowerMap = {
	name = "Field",
	width = 40,
	height = 30,
	floor = "stone",
	path = { { 5, 5 }, { 20, 5 } },
	patches = {},
}

local connections: { any } = {}
local happened: { string } = {}
local snapshots = 0

local provider: any = setmetatable({}, Net.NetProvider)
function provider.getConnections(): { any }
	return connections
end
function provider.hostServer() end
function provider.closeServer() end

-- A server of its own for each test, whose worlds nobody reads, but for the tests that send one with writeWorld.
local writeWorld = NetworkIO.writeWorld

local function served(test: (logic: any) -> ()): (logic: any) -> ()
	return function(logic: any)
		table.clear(connections)
		table.clear(happened)
		snapshots = 0
		Vars.net = Net.new(provider)
		Vars.net:host(1)
		Vars.logic = logic
		Vars.player = nil
		Core.settings = Settings.new()
		Core.app = MockApplication.new()
		Core.files = {}
		local kept = { NetServer.Player, NetworkIO.writeWorld, Log.level, Version.type, Version.build }
		Version.type, Version.build = "official", 160
		NetServer.Player = nil
		NetworkIO.writeWorld = function(_, out: any)
			out:close()
		end
		Log.level = Log.LogLevel.none
		Vars.netServer = NetServer.new()
		local ok, err = pcall(test, logic)
		NetServer.Player, NetworkIO.writeWorld, Log.level = kept[1], kept[2], kept[3]
		Version.type, Version.build = kept[4], kept[5]
		if not ok then
			error(err, 0)
		end
	end
end

local function receive(con: any, packet: any)
	Vars.net:handleServerReceived(con, packet)
end

local function confirm(con: any)
	receive(con, { call = "connectConfirm" })
end

-- A client that asks to join, which gets the world but hasn't confirmed it.
local function asks(name: string): any
	local con = players.connection(`10.0.0.{#connections}`, happened)
	table.insert(connections, con)
	local connect = Packets.Connect.new()
	connect.addressTCP = con.address
	receive(con, connect)
	local packet = Packets.ConnectPacket.new()
	packet.version, packet.versionType = Version.build, Version.type
	packet.name, packet.uuid, packet.usid = name, `uuid{name}`, `usid{name}`
	packet.color, packet.mobile, packet.mods = 0xffffffff, false, Seq.new()
	receive(con, packet)
	assert.truthy(con.player ~= nil, `{name} was refused: {table.concat(happened, "; ")}`)
	return con
end

local function joins(name: string): any
	local con = asks(name)
	confirm(con)
	return con
end

local function leaves(con: any)
	table.remove(connections, table.find(connections, con))
	local packet = Packets.Disconnect.new()
	packet.reason = "bye"
	receive(con, packet)
end

-- What a client says of itself: where its unit is, and what it wants built. { x, y, block } or { x, y } to break.
local function says(con: any, plans: { { any } })
	local queue = Queue.new()
	for _, plan in plans do
		local it = BuildPlan.new(plan[1], plan[2], 0, plan[3])
		it.breaking = plan[3] == nil
		queue:addLast(it)
	end
	local unit = con.player.unit
	snapshots += 1
	NetServer.clientSnapshot(
		con.player,
		snapshots,
		unit.id,
		false,
		unit.x,
		unit.y,
		unit.x,
		unit.y,
		unit.rotation,
		0,
		0,
		0,
		nil,
		false,
		false,
		false,
		true,
		nil,
		0,
		queue,
		unit.x,
		unit.y,
		100,
		100
	)
end

local function frames(logic: any, count: number)
	for _ = 1, count do
		logic:update()
	end
end

local function hexes(logic: any): (HexPvp.HexPvp, ModeServer.ModeServer)
	local mode = HexPvp.new(logic, HexConfig.with({ rings = 1 }))
	return mode, ModeServer.new(mode)
end

local function towers(logic: any, changes: { [string]: any }?): (TowerDefense.TowerDefense, ModeServer.ModeServer)
	local all: { [string]: any } = { firstWave = 1000000, core = "core-shard" }
	for name, value in changes or {} :: { [string]: any } do
		all[name] = value
	end
	local mode = TowerDefense.new(logic, TowerConfig.with(all), { field })
	return mode, ModeServer.new(mode)
end

-- What a client's game decides by itself, and draws: every tile, who has cores, and where each team may put a wall or
-- a turret. Units aren't in the way of it, since a client knows of them only as they are sent.
local function known(teams: { any }): { any }
	local tiles, cores, free = {}, {}, {}
	for y = 0, Vars.world:height() - 1 do
		for x = 0, Vars.world:width() - 1 do
			local tile = Vars.world:tile(x, y)
			local build = tile.build
			local of = if build == nil then "" else `{build.team.id} {build.rotation} {build.health} {build.tile:pos()}`
			table.insert(tiles, `{x},{y} {tile:floor().name} {tile:overlay().name} {tile:block().name} {of}`)
			for _, team in teams do
				for _, block in { Blocks.copperWall, Blocks.duo, Blocks.siliconSmelter } do
					if Build.validPlaceIgnoreUnits(block, team, x, y, 0, true, true) then
						table.insert(free, `{x},{y} {team.id} {block.name}`)
					end
				end
			end
		end
	end
	for _, team in teams do
		for _, core in team:cores() do
			table.insert(cores, `{team.id} {core.tile:pos()} {core.block.name} {core.items:get(Items.copper)}`)
		end
		table.sort(cores)
	end
	return { tiles, cores, free }
end

-- Sends con's player the world, and reads it as their client, on which there is no mode. What the client knows then is
-- what the server knew. Returns the server's rules and the client's, and where may be built.
local function reads(con: any, server: ModeServer.ModeServer, teams: { any }): (any, any, { string })
	local before = known(teams)
	local rules = Vars.state.rules
	local id, name = con.player.id, con.player.name
	local bytes: any = ByteArrayOutputStream.new()
	writeWorld(con.player, bytes)
	server:stop()

	Vars.logic:reset()
	Vars.customMapDirectory = Fi.new("maps")
	Vars.net = Net.new(provider)
	Vars.net:setClientConnected()
	Vars.netClient = NetClient.new()
	Vars.player = Player.create()
	NetworkIO.loadWorld(ByteArrayInputStream.new(bytes:toByteArray()))
	assert.equal({ Vars.player.id, Vars.player.name }, { id, name } :: { any })
	local after = known(teams)
	for i, what in { "tiles", "cores", "where to build" } do
		assert.truthy(#before[i] > 0, `there are {what}`)
		assert.equal(after[i], before[i], what)
	end
	return rules, Vars.state.rules, after[3]
end

-- As they are sent. A group of enemies that is read has the effect "none" where it had no effect, in Java too.
local function sameRules(has: any, had: any)
	assert.equal((string.gsub(JsonIO.write(has), ",effect:none", "")), JsonIO.write(had), "the rules")
end

local tests: { [string]: (logic: any) -> () } = {
	["in Hex PvP a player joins as their client confirms, with a unit at their own core"] = function(logic)
		local mode, server = hexes(logic)
		server:start(7)
		local ann = asks("Ann")
		assert.equal({ ann.player.team, #mode.entries }, { Team.derelict, 0 } :: { any }, "no place yet")
		confirm(ann)
		local team = ann.player.team
		assert.equal({ team == mode.entries[1].team, #mode.entries }, { true, 1 } :: { any })
		frames(logic, 5)
		assert.truthy(not ann.player:dead())
		assert.equal({ ann.player.unit.type.name, ann.player.unit.team }, { "alpha", team })
		assert.truthy(ann.player.unit:within(team:core(), 40))

		-- One who goes before confirming leaves nothing behind.
		leaves(asks("Bob"))
		assert.equal(#mode.players, 1)
	end,

	["a player builds in their hexes and not in another's"] = function(logic)
		local mode, server = hexes(logic)
		server:start(7)
		local ann, bob = joins("Ann"), joins("Bob")
		frames(logic, 5)
		local own, other = ann.player.team:core().tile, bob.player.team:core().tile
		ann.player.unit:set(other)
		for _ = 1, 60 do
			says(ann, { { other.x + 4, other.y, Blocks.copperWall } })
			frames(logic, 5)
		end
		assert.equal(Vars.world:build(other.x + 4, other.y), nil)
		ann.player.unit:set(own)
		for _ = 1, 60 do
			says(ann, { { own.x + 4, own.y, Blocks.copperWall } })
			frames(logic, 5)
		end
		local wall = Vars.world:build(own.x + 4, own.y)
		assert.equal({ wall.block, wall.team }, { Blocks.copperWall, ann.player.team })
		assert.equal(#mode.entries, 2)
	end,

	["who loses their last hex spectates, and the next round has everyone back"] = function(logic)
		local mode, server = hexes(logic)
		local ends = heard(ModeEvents.RoundEndEvent)
		server:start(7)
		local ann, bob = joins("Ann"), joins("Bob")
		frames(logic, 5)
		local unit = bob.player.unit
		local core = bob.player.team:core()
		core.iframes = 0
		core:damageTeam(ann.player.team, core.health + 1)
		frames(logic, 90)
		assert.equal({ bob.player.team, bob.player:dead(), unit:isAdded() }, { Team.derelict, true, false } :: { any })
		assert.equal({ #ends, ends[1].placements[1].name, ends[1].placements[1].hexes }, { 1, "Ann", 2 } :: { any })

		table.clear(happened)
		server:start(8)
		assert.equal(Groups.player:size(), 0, "until they confirm the new world")
		for _, name in { "Ann", "Bob" } do
			assert.truthy(table.find(happened, `uuid{name} gets WorldDataBegin`), name)
			assert.truthy(table.find(happened, `uuid{name} gets a WorldStream`), name)
		end
		confirm(ann)
		confirm(bob)
		assert.equal({ #mode.players, #mode.entries, Groups.player:size() }, { 2, 2, 2 })
		for i, con in { ann, bob } do
			assert.equal(con.player.team == mode.entries[i].team, true, "the mode's team, not one the server picks")
			assert.equal(mode:hexes(con.player.team), 1)
		end
		frames(logic, 90)
		for _, con in { ann, bob } do
			assert.equal({ con.player:dead(), con.player.unit.team }, { false, con.player.team } :: { any })
		end
	end,

	["who disconnects frees their hexes, also before confirming the next round"] = function(logic)
		local mode, server = hexes(logic)
		server:start(7)
		local ann, bob, cat = joins("Ann"), joins("Bob"), joins("Cat")
		frames(logic, 5)
		local unit, team = cat.player.unit, cat.player.team
		leaves(cat)
		frames(logic, 5)
		assert.equal({ #mode.players, mode:hexes(team), unit:isAdded() }, { 2, 0, false } :: { any })

		server:start(8)
		confirm(ann)
		leaves(bob)
		assert.equal({ #mode.players, mode:playing(ann.player.team) }, { 1, true } :: { any })
		assert.equal(mode.running, false, "Ann is the last")
	end,

	["in Tower Defense everyone builds, and only a block's builder takes it down"] = function(logic)
		local mode, server = towers(logic)
		server:start()
		local ann, bob = joins("Ann"), joins("Bob")
		frames(logic, 5)
		assert.equal({ ann.player.team, bob.player.team }, { Team.sharded, Team.sharded })
		assert.equal(Vars.netServer.admins.actionFilters:contains(server.filter), true)

		-- On the path, and beside it.
		for _ = 1, 80 do
			says(ann, { { 15, 6, Blocks.copperWall }, { 15, 9, Blocks.copperWall } })
			frames(logic, 5)
		end
		assert.equal(Vars.world:build(15, 6), nil)
		assert.equal(Vars.world:build(15, 9).block, Blocks.copperWall)

		table.clear(happened)
		for _ = 1, 40 do
			says(bob, { { 15, 9 } })
			frames(logic, 5)
		end
		assert.equal(Vars.world:build(15, 9).block, Blocks.copperWall)
		assert.truthy(table.find(happened, "uuidBob gets RemoveQueueBlock x=15 y=9 breaking=true"), "Bob is told")

		mode.guard:callVote("uuidBob", 15, 9)
		mode.guard:castVote("uuidAnn", true)
		for _ = 1, 40 do
			says(bob, { { 15, 9 } })
			frames(logic, 5)
		end
		assert.equal(Vars.world:build(15, 9), nil, "once Ann agrees")
	end,

	["a player who sends everything at once still begins only so much"] = function(logic)
		local _, server = towers(logic, { placeRate = { count = 3, ticks = 100000 } })
		server:start()
		local ann = joins("Ann")
		frames(logic, 5)
		local plans = {}
		for x = 12, 21 do
			table.insert(plans, { x, 9, Blocks.copperWall } :: { any })
		end
		for _ = 1, 100 do
			says(ann, plans)
			frames(logic, 5)
		end
		local built = 0
		for x = 12, 21 do
			if Vars.world:build(x, 9) ~= nil then
				built += 1
			end
		end
		assert.equal(built, 3)
	end,

	["the core falls, and the next round has everyone back at a new one"] = function(logic)
		local mode, server = towers(logic, { firstWave = 10, coreDamage = 100000 })
		local ends = heard(ModeEvents.RoundEndEvent)
		server:start()
		local ann = joins("Ann")
		for _ = 1, 3000 do
			logic:update()
			if #ends > 0 then
				break
			end
		end
		assert.equal({ #ends, ends[1].placements[1].uuid }, { 1, "uuidAnn" } :: { any })
		server:start()
		confirm(ann)
		frames(logic, 70) -- a second, as after any death
		assert.equal({ #mode.players, ann.player.team, ann.player:dead() }, { 1, Team.sharded, false } :: { any })
	end,

	["a client that reads a round of Hex PvP knows whose each hex is"] = function(logic)
		local mode, server = hexes(logic)
		server:start(7)
		local ann, bob = joins("Ann"), joins("Bob")
		frames(logic, 5)
		local a, b = ann.player.team, bob.player.team
		local core = a:core()
		for _ = 1, 60 do
			says(ann, { { core.tile.x + 6, core.tile.y, Blocks.copperWall } })
			frames(logic, 5)
		end
		assert.equal(Vars.world:build(core.tile.x + 6, core.tile.y).block, Blocks.copperWall)
		assert.equal(mode.running, true)

		local x, y = core.tile.x, core.tile.y
		local had, has, free = reads(bob, server, { a, b })
		sameRules(has, had)
		assert.equal({ has.modeName, has.polygonCoreProtection }, { "Hex PvP", true } :: { any })
		assert.equal(Vars.player.team, b)
		assert.truthy(table.find(free, `{x + 6},{y + 3} {a.id} copper-wall`), "Ann may build in their hex")
		assert.equal(table.find(free, `{x + 6},{y + 3} {b.id} copper-wall`), nil, "Bob may not")
	end,

	["a client that reads a game of Tower Defense knows that the path is closed"] = function(logic)
		local _, server = towers(logic, { firstWave = 60 })
		server:start()
		local ann = joins("Ann")
		for _ = 1, 40 do
			says(ann, { { 15, 9, Blocks.copperWall } })
			frames(logic, 5)
		end
		assert.truthy(Vars.state.wave > 1, "a wave is out")

		local wave = Vars.state.wave
		local had, has, free = reads(ann, server, { Team.sharded })
		sameRules(has, had)
		assert.equal(Vars.state.wave, wave)
		assert.equal(Vars.world:build(15, 9).block, Blocks.copperWall)
		assert.truthy(table.find(free, `15,12 {Team.sharded.id} copper-wall`), "beside the path")
		assert.equal(table.find(free, `15,5 {Team.sharded.id} copper-wall`), nil, "on it")
	end,

	["taken off, the server is as it was"] = function(logic)
		local assigner, filters = Vars.netServer.assigner, Vars.netServer.admins.actionFilters.size
		local mode, server = towers(logic)
		server:start()
		assert.equal(Vars.netServer.admins.actionFilters.size, filters + 1)
		assert.truthy(Vars.netServer.assigner ~= assigner)
		server:stop()
		assert.equal(Vars.netServer.assigner, assigner)
		assert.equal(Vars.netServer.admins.actionFilters.size, filters)
		joins("Ann")
		assert.equal({ #mode.players, mode.running }, { 0, false } :: { any })
	end,
}

for name, test in tests do
	tests[name] = served(test)
end
return modegames.games(tests)
