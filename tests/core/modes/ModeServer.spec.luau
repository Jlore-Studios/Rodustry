--!strict
-- Rodustry: original file (GPL-3.0).
-- Rodustry's modes on upstream's server, with real Players (src/core/modes/ModeServer.luau): clients connect, are sent
-- the world, say what they build in their snapshots, fight, go on to the next round, and leave.
local assert = require("../../assert")
local modegames = require("../../modegames")
local players = require("../../players")
local Blocks = require("../../../src/core/content/Blocks") :: any
local BuildPlan = require("../../../src/core/entities/units/BuildPlan") :: any
local Core = require("../../../src/core/arc/Core") :: any
local Groups = require("../../../src/core/gen/Groups") :: any
local HexConfig = require("../../../src/core/modes/HexConfig")
local HexPvp = require("../../../src/core/modes/HexPvp")
local Log = require("../../../src/core/arc/util/Log") :: any
local MockApplication = require("../../../src/core/arc/mock/MockApplication")
local ModeEvents = require("../../../src/core/modes/ModeEvents")
local ModeServer = require("../../../src/core/modes/ModeServer")
local Net = require("../../../src/core/net/Net") :: any
local NetServer = require("../../../src/core/core/NetServer") :: any
local NetworkIO = require("../../../src/core/net/NetworkIO") :: any
local Packets = require("../../../src/core/net/Packets") :: any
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

-- A server of its own for each test, whose worlds nobody reads: there is no save format yet to send them in.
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
