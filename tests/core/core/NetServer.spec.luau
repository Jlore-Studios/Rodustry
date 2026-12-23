--!strict
-- Rodustry: original file (GPL-3.0).
-- NetServer and NetClient's chat against Java's: the script of tools/extract/VectorsNet.java, step by step, on servers
-- with other configs. Clients connect, join, talk, vote and leave, and what each is sent, the events and the log are
-- Java's. Then what Java's script leaves out: the snapshots, streams and custom packets.
local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local keep = require("../../keep")
local players = require("../../players")
local Administration = require("../../../src/core/net/Administration")
local BundleAsset = require("../../../src/core/mod/data/BundleAsset") :: any
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local Color = require("../../../src/core/arc/graphics/Color") :: any
local Colors = require("../../../src/core/arc/graphics/Colors") :: any
local Core = require("../../../src/core/arc/Core") :: any
local DataAssetCache = require("../../../src/core/mod/DataAssetCache") :: any
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local Fi = require("../../../src/core/arc/files/Fi") :: any
local GameState = require("../../../src/core/core/GameState")
local GlobalVars = require("../../../src/core/logic/GlobalVars") :: any
local Groups = require("../../../src/core/gen/Groups") :: any
local InflaterInputStream = require("../../../src/core/java/InflaterInputStream") :: any
local Log = require("../../../src/core/arc/util/Log") :: any
local Mathf = require("../../../src/core/arc/math/Mathf") :: any
local MockApplication = require("../../../src/core/arc/mock/MockApplication")
local Net = require("../../../src/core/net/Net")
local NetClient = require("../../../src/core/core/NetClient") :: any
local NetServer = require("../../../src/core/core/NetServer") :: any
local NetworkIO = require("../../../src/core/net/NetworkIO") :: any
local Num = require("../../../src/core/java/Num")
local Packets = require("../../../src/core/net/Packets")
local Remote = require("../../../src/core/gen/Remote") :: any
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local Team = require("../../../src/core/game/Team")
local Teams = require("../../../src/core/game/Teams")
local Throwable = require("../../../src/core/java/Throwable") :: any
local Time = require("../../../src/core/arc/util/Time") :: any
local Vars = require("../../../src/core/Vars") :: any
local Version = require("../../../src/core/core/Version") :: any

local vectors = json.decode(fs.readFile("data/upstream/vectors/net-server.json"))
local Config = Administration.Config
-- When the next test starts: each a while after the last, since NetServer's timers are its module's.
local now = 1766000000000

local happened: { string } = {}
local connections: { any } = {}

local provider: any = setmetatable({}, Net.NetProvider)

function provider.getConnections(): { any }
	return connections
end

function provider.hostServer() end

function provider.closeServer() end

local function text(value: any): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local parts = {}
	for i, item in value do
		parts[i] = text(item)
	end
	return "[" .. table.concat(parts, ", ") .. "]"
end

-- What happened, with what several clients in a row were sent as one, as the vectors have it.
local function gathered(): { string }
	local all: { string } = {}
	local sent: string? = nil
	for _, one in happened do
		local at = string.find(one, " gets ", 1, true)
		local rest = if at == nil then nil else string.sub(one, at)
		if rest ~= nil and rest == sent then
			local before = table.remove(all) :: string
			table.insert(all, string.sub(before, 1, #before - #rest) .. " " .. one)
		else
			table.insert(all, one)
		end
		sent = rest
	end
	return all
end

-- A headless server with settings of its own and no players.
local function serve(): any
	table.clear(happened)
	table.clear(connections)
	Vars.headless = true
	Vars.state = GameState.new()
	Vars.net = Net.new(provider)
	Vars.net:host(1)
	Vars.player = nil
	Vars.logic = {
		skipWave = function()
			table.insert(happened, "skipWave")
		end,
	}
	Core.settings = Settings.new()
	Core.app = MockApplication.new()
	Core.files = {}
	Groups.init()
	now += 10000000
	Time.setMillis(now)
	Version.type, Version.build = "official", 160
	NetServer.Player = players.Player
	players.nextId = 0
	NetServer.voteCooldown = 300
	NetworkIO.writeWorld = function(_, out)
		out:close()
	end
	Log.level = Log.LogLevel.debug
	Log.useColors = false
	Log.logger = function(level, line)
		-- Not what sendWorldData adds, which Java's script has no world for.
		if string.sub(line, 1, 7) ~= "Packed " then
			table.insert(happened, `{level.name}: {line}`)
		end
	end
	Vars.netServer = NetServer.new()
	return Vars.netServer
end

local heard: { [string]: (any) -> string } = {
	ConnectionEvent = function(e)
		return e.connection.address
	end,
	ConnectPacketEvent = function(e)
		return e.packet.name
	end,
	PlayerChatEvent = function(e)
		return `{e.player.name} {e.message}`
	end,
	AdminRequestEvent = function(e)
		return `{e.player.name} {e.other.name} {e.action.name}`
	end,
	PlayerIpBanEvent = function(e)
		return e.ip
	end,
	PlayerBanEvent = function(e)
		return `{e.uuid} {if e.player == nil then "none" else e.player.name}`
	end,
	PlayerUnbanEvent = function(e)
		return `{e.uuid} {if e.player == nil then "none" else e.player.name}`
	end,
}
for _, name in { "PlayerConnect", "PlayerConnectionConfirmed", "PlayerJoin", "PlayerLeave" } do
	heard[name] = function(e)
		return e.player.name
	end
end

-- Runs fn with what the events say in `happened`.
local function listening(fn: () -> ())
	local drop = Events.collect(function()
		for name, say in heard do
			Events.on((EventType :: any)[name], function(e)
				table.insert(happened, `{name} {say(e)}`)
			end)
		end
	end)
	local ok, err = pcall(fn)
	drop()
	if not ok then
		error(err, 0)
	end
end

local function receive(con: any, packet: any)
	Vars.net:handleServerReceived(con, packet)
end

local function say(con: any, message: string)
	receive(con, { call = "sendChatMessage", message = message })
end

local function connect(clients: { any }, address: string): any
	local packet = Packets.Connect.new()
	packet.addressTCP = address
	local con = players.connection(address, happened)
	con.uuid = `client{#clients}`
	table.insert(clients, con)
	table.insert(connections, con)
	receive(con, packet)
	return con
end

local function disconnect(con: any, reason: string)
	local index = table.find(connections, con)
	if index ~= nil then
		table.remove(connections, index)
	end
	local packet = Packets.Disconnect.new()
	packet.reason = reason
	receive(con, packet)
end

local function join(con: any, args: { any })
	local packet = Packets.ConnectPacket.new()
	packet.version = args[2]
	packet.versionType = if args[3] == "" then nil else args[3]
	packet.name, packet.uuid, packet.usid = args[4], args[5], args[6]
	packet.color, packet.mobile = args[7], args[8]
	packet.mods = if args[9] == "" then Seq.new() else Seq.new(string.split(args[9], " "))
	packet.locale = if args[10] == "" then nil else args[10]
	receive(con, packet)
end

local steps: { [string]: (con: any, args: { any }, clients: { any }) -> () } = {
	join = join,
	confirm = function(con)
		receive(con, { call = "connectConfirm" })
	end,
	say = function(con, args)
		say(con, args[2])
	end,
	votekick = function(con, args, clients)
		local target = clients[args[2] + 1]
		local id = if target ~= nil and target.player ~= nil then target.player.id else 100000
		say(con, `/votekick #{id} a reason`)
	end,
	request = function(con, args, clients)
		local target = clients[args[2] + 1]
		receive(con, {
			call = "adminRequest",
			other = if target == nil then nil else target.player,
			action = (Packets.AdminAction :: any)[args[3]],
			params = if args[4] == 0 then nil else Team.get(args[4]),
		})
	end,
	disconnect = function(con, args)
		disconnect(con, args[2])
	end,
	admin = function(con, args)
		if con.player ~= nil then
			con.player.admin = args[2]
			if args[2] then
				Vars.netServer.admins:adminPlayer(con.uuid, con.usid)
			else
				Vars.netServer.admins:unAdminPlayer(con.uuid)
			end
		end
	end,
	team = function(con, args)
		if con.player ~= nil then
			con.player:setTeam(Team.get(args[2]))
		end
	end,
}
steps.vote = steps.say

local function step(op: string, args: { any }, clients: { any })
	local server = Vars.netServer
	if op == "connect" then
		connect(clients, args[1])
	elseif op == "wait" then
		Time.setMillis(Time.millis() + args[1])
		Time.time = Num.f32(Time.time + Num.f32(Num.f32(args[1] / 1000) * 60))
	elseif op == "ban" then
		if args[2] then
			server.admins:banPlayerID(args[1])
		else
			server.admins:unbanPlayerID(args[1])
		end
	elseif op == "endVote" then
		if server.currentlyKicking ~= nil then
			server.currentlyKicking.task:run()
		end
	else
		steps[op](clients[args[1] + 1], args, clients)
	end
	-- Then the net says that those the server closed are gone.
	for _, con in clients do
		if con.closed and table.find(connections, con) ~= nil then
			disconnect(con, "closed")
		end
	end
end

local function present(): { any }
	local all = {}
	for _, p in Groups.player do
		table.insert(
			all,
			{
				p.id,
				p.name,
				p:uuid(),
				p:usid(),
				p.admin,
				p.team.id,
				p.locale,
				p.color:toString(),
				p.con.mobile,
				p.con.modclient,
				p.con.hasConnected,
				p.con.hasDisconnected,
				p.con.kicked,
				p.lastText,
			} :: { any }
		)
	end
	local server = Vars.netServer
	return { all, if server.currentlyKicking == nil then "no vote" else "VoteSession", server:votesRequired() }
end

local tests: { [string]: () -> () } = {}

for i, run in vectors.runs do
	tests[`a server does with its clients what Java's does, run {i}`] = function()
		local server = serve()
		NetServer.voteCooldown = if i <= 4 then 0 else 300
		for _, setting in run[1] do
			if setting[1] == "playerLimit" then
				server.admins:setPlayerLimit(setting[2])
			else
				Config.all
					:find(function(c)
						return c.name == setting[1]
					end)
					:set(setting[2])
			end
		end
		local clients = {}
		listening(function()
			for k, one in run[2] do
				table.clear(happened)
				step(one[1], one[2], clients)
				local label = `step {k}, {one[1]} {text(one[2])}`
				assert.equal(gathered(), one[3], label)
				if one[4] ~= nil then
					assert.equal(text(present()), text(one[4]), `{label}: who is there`)
				end
			end
		end)
	end
end

tests["a player's name is fixed as Java fixes it"] = function()
	local server = serve()
	for _, one in vectors.names do
		assert.equal(server:fixName(one[1]), one[2], one[1])
	end
end

tests["the commands are upstream's"] = function()
	local all = {}
	for _, command in serve().clientCommands:getCommandList() do
		table.insert(all, { command.text, command.paramText, command.description })
	end
	assert.equal(all, vectors.commands)
end

tests["a new player's team, with pvp, is Java's"] = function()
	local server = serve()
	for _, one in vectors.assign do
		local seed, waveTeam, waves, teams, on, expected, waiting = table.unpack(one)
		Groups.init()
		local state = GameState.new()
		Vars.state = state
		state.rules.pvp = true
		state.teams = Teams.new()
		state.rules.waveTeam = Team.get(waveTeam)
		state.rules.waves = waves
		Mathf.rand:setSeed(seed)
		for _, team in teams do
			local data = Team.get(team[1]):data()
			Team.get(team[1]):rules().protectCores = team[3]
			if team[2] then
				data.cores:add({})
			end
			state.teams:getActive():add(data)
		end
		for _, id in on do
			local player = players.Player.create()
			player:setTeam(Team.get(id))
			player:add()
		end
		state:set(GameState.State.playing)
		local team = server:assignTeam(players.Player.create())
		assert.equal(if team == nil then -1 else team.id, expected, `seed {seed}`)
		assert.equal(server:isWaitingForPlayers(), waiting, `seed {seed}`)
	end
end

local function hex(raw: buffer): string
	return (string.gsub(buffer.tostring(raw), ".", function(ch)
		return string.format("%02x", string.byte(ch))
	end))
end

local function bytes(digits: string): buffer
	return buffer.fromstring((string.gsub(digits, "%x%x", function(byte)
		return string.char(tonumber(byte, 16) :: number)
	end)))
end

-- A client who has joined, and nothing of how in `happened`.
local function joined(clients: { any }, name: string): any
	local con = connect(clients, `10.0.0.{#clients}`)
	join(con, { 0, 160, "official", name, `uuid{name}`, `usid{name}`, 0xffffffff, false, "", "" } :: { any })
	receive(con, { call = "connectConfirm" })
	assert.truthy(con.hasConnected, name)
	table.clear(happened)
	return con
end

-- Lets that much time pass, and clears `happened`.
local function wait(ms: number)
	Time.setDeltaProvider(function()
		return ms * 60 / 1000
	end)
	Time.updateGlobal()
	table.clear(happened)
end

-- Keeps the application's listeners, of which Timer is one.
local function listenersOf(app: any): Seq.Seq
	local listeners = Seq.new()
	app.getListeners = function()
		return listeners
	end
	return listeners
end

tests["a vote ends on its own after thirty seconds"] = function()
	local server = serve()
	local listeners = listenersOf(Core.app)
	local clients = {}
	for _, name in { "Ann", "Bob", "Cleo" } do
		joined(clients, name)
	end
	wait(1000)
	say(clients[1], "/votekick Bob a reason")
	assert.truthy(server.currentlyKicking ~= nil)
	wait(29000)
	listeners:first():update()
	assert.truthy(server.currentlyKicking ~= nil, "too early")
	wait(1000)
	listeners:first():update()
	assert.truthy(server.currentlyKicking == nil, "still voting")
	assert.equal(gathered(), {
		"uuidAnn uuidBob uuidCleo gets SendMessage "
			.. "message=[lightgray]Vote failed. Not enough votes to kick[orange] Bob[lightgray].",
	})
end

tests["a joining client who isn't cached is asked for the map's assets first"] = function()
	local server = serve()
	Core.settings:put("playerlimit", 0)
	Vars.assetCacheDirectory = Fi.new("netserver-assets")
	Vars.assetCache = DataAssetCache.new()
	local assets = Seq.new()
	for _, content in vectors.io[1] do
		local asset = BundleAsset.new()
		asset:setHash(Vars.assetCache:add(bytes(content)))
		assets:add(asset)
	end
	Vars.state.data.orderedExternalAssets = assets
	local clients = {}
	local con = connect(clients, "10.0.0.1")
	join(con, { 0, 160, "official", "Ann", "uuidA", "usidA", 0, false, "", "" } :: { any })
	assert.equal(happened[#happened], "uuidA gets a AssetRequirementStream")
	assert.equal({ con.determiningAssets, con.receivingAssets }, { true, false })
	local inflated = InflaterInputStream.new(ByteArrayInputStream.new(con.streams[1]))
	local names = NetworkIO.readRequiredAssets(inflated)
	assert.equal(
		names:toArray(),
		assets
			:map(function(asset)
				return asset.stringHash
			end)
			:toArray()
	)

	table.clear(happened)
	receive(con, { call = "requestWorld" })
	assert.equal(happened, {}, "it hasn't said what it needs")
	-- An index twice, and two that no asset has.
	receive(con, { call = "requestAssets", ids = { 2, 0, 2, 3, -1 } })
	assert.equal({ con.determiningAssets, con.receivingAssets }, { false, true })
	assert.equal(happened[#happened], "uuidA gets a AssetStream")
	Vars.assetCacheDirectory = Fi.new("netserver-other")
	Vars.assetCache = DataAssetCache.new()
	NetworkIO.loadAssets(ByteArrayInputStream.new(con.streams[2]))
	for i, has in { true, false, true } do
		assert.equal(Vars.assetCache:has(assets:get(i - 1).stringHash), has, `asset {i}`)
	end
	table.clear(happened)
	receive(con, { call = "requestAssets", ids = { 1 } })
	assert.equal(happened, {}, "it has asked")
	receive(con, { call = "requestWorld" })
	receive(con, { call = "requestWorld" })
	assert.equal(happened, { "uuidA gets a WorldStream" })

	-- One that has them all.
	server:sendWorldAndAssets(con.player)
	table.clear(happened)
	receive(con, { call = "requestAssets", ids = {} })
	assert.equal(happened, { "uuidA gets a WorldStream" })
	assert.equal({ con.determiningAssets, con.receivingAssets }, { false, false })
end

tests["what NetworkIO writes is Java's"] = function()
	serve()
	Vars.assetCacheDirectory = Fi.new("netserver-io")
	Vars.assetCache = DataAssetCache.new()
	local assets = Seq.new()
	for _, content in vectors.io[1] do
		local asset = BundleAsset.new()
		asset:setHash(Vars.assetCache:add(bytes(content)))
		assets:add(asset)
	end
	local out = ByteArrayOutputStream.new()
	NetworkIO.writeRequiredAssets(out, assets)
	assert.equal(hex(out:toByteArray()), vectors.io[2])
	out:reset()
	NetworkIO.writeAssets(out, assets)
	assert.equal(hex(out:toByteArray()), vectors.io[3])
	out:reset()
	NetworkIO.packTexture(out, "a é texture", bytes("0102fd"))
	assert.equal(hex(out:toByteArray()), vectors.io[4])
	local plain = BundleAsset.new()
	plain.path = "bundles/a"
	assert.errors(function()
		NetworkIO.writeRequiredAssets(out, Seq.with(plain))
	end, "Invalid asset (missing hash): bundles/a")
end

tests["textures go to one client or to all, and an empty one removes it"] = function()
	local server = serve()
	local clients = {}
	local a, b = joined(clients, "Ann"), joined(clients, "Bob")
	a.streams, b.streams = {}, {}
	server:sendTexture(a, "a é texture", bytes("0102fd"))
	server:sendTexture("a é texture", bytes("0102fd"))
	server:removeTexture(b, "t")
	server:removeTexture("t")
	assert.equal(happened, {
		"uuidAnn gets a TextureStream",
		"uuidAnn gets a TextureStream",
		"uuidBob gets a TextureStream",
		"uuidBob gets a TextureStream",
		"uuidAnn gets a TextureStream",
		"uuidBob gets a TextureStream",
	})
	local shown = {}
	for i, con in { a, b } do
		shown[i] = {}
		for k, stream in con.streams do
			shown[i][k] = hex(stream)
		end
	end
	local gone = "00017400000000"
	assert.equal(shown, { { vectors.io[4], vectors.io[4], gone }, { vectors.io[4], gone, gone } })
end

tests["custom packets reach their type's handlers"] = function()
	local server = serve()
	local con = joined({}, "Ann")
	local got = {}
	for i = 1, 2 do
		server:addPacketHandler("a", function(player, contents)
			table.insert(got, `{i} {player.name} {contents}`)
		end)
		server:addBinaryPacketHandler("a", function(player, contents)
			table.insert(got, `{i} {player.name} {hex(contents)}`)
		end)
		server:addLogicDataHandler("a", function(player, value)
			table.insert(got, `{i} {player.name} value {value}`)
		end)
	end
	for _, reliability in { "Reliable", "Unreliable" } do
		for _, kind in { "a", "b" } do
			receive(con, { call = `serverPacket{reliability}`, type = kind, contents = "text" })
			receive(con, { call = `serverBinaryPacket{reliability}`, type = kind, contents = bytes("01ff") })
			receive(con, { call = `clientLogicData{reliability}`, channel = kind, value = 5 })
		end
	end
	local once = { "1 Ann text", "2 Ann text", "1 Ann 01ff", "2 Ann 01ff", "1 Ann value 5", "2 Ann value 5" }
	assert.equal(got, table.move(once, 1, 6, 7, table.clone(once)))
	assert.equal(server:getPacketHandlers("a").size, 2)
	assert.equal(server:getBinaryPacketHandlers("b").size, 0)
end

tests["a client's debug status is what the server knows of it"] = function()
	serve()
	local con = joined({}, "Ann")
	con.lastReceivedClientSnapshot = 12
	receive(con, { call = "requestDebugStatus" })
	con.hasDisconnected = true
	con.player:remove()
	receive(con, { call = "requestDebugStatus" })
	assert.equal(happened, {
		"uuidAnn gets DebugStatusClient value=14 lastClientSnapshot=12",
		"uuidAnn may get DebugStatusClientUnreliable value=14 lastClientSnapshot=12",
		"uuidAnn gets DebugStatusClient value=11 lastClientSnapshot=12",
		"uuidAnn may get DebugStatusClientUnreliable value=11 lastClientSnapshot=12",
	})
	table.clear(happened)
	NetServer.debugStatusClient(5, 3)
	NetServer.debugStatusClientUnreliable(10, 4)
	local status = "Debug status received. disconnected ="
	assert.equal(happened, {
		`info: [RELIABLE] {status} true, connected = false, added = true, begunConnecting = false lastClientSnapshot = 3`,
		`info: [UNRELIABLE] {status} false, connected = true, added = false, begunConnecting = true lastClientSnapshot = 4`,
	})
end

tests["the core's unit goes with its player, and a local player just goes"] = function()
	serve()
	local clients = {}
	local despawned = {}
	Remote.runs.unitDespawn = function(unit)
		table.insert(despawned, unit.name)
	end
	for _, unit in
		{
			{ name = "alpha", spawnedByCore = true, dead = false },
			{ name = "dagger", spawnedByCore = false, dead = false },
			{ name = "beta", spawnedByCore = true, dead = true },
		}
	do
		local con = joined(clients, unit.name)
		con.player.unit = unit
		disconnect(con, "left")
	end
	assert.equal(despawned, { "alpha" })
	local player = players.Player.create()
	player:add()
	table.clear(happened)
	NetServer.onDisconnect(player, "left")
	assert.equal({ player:isAdded(), #happened } :: { any }, { false, 0 } :: { any })
end

tests["a player who joins starts by spawning, unless a listener kicked them"] = function()
	serve()
	local clients = {}
	local con = joined(clients, "Ann")
	assert.equal({ con.player.deathTimer, con.player.updated }, { 60, 1 })
	local drop = Events.collect(function()
		Events.on(EventType.PlayerJoin, function(e)
			e.player:kick("no", 0)
		end)
	end)
	local other = joined(clients, "Bob")
	drop()
	assert.equal({ other.player.deathTimer, other.player.updated } :: { any }, { 0, nil } :: { any })
end

-- Something whose sync data is `size` bytes, with 5 more before it.
local function entity(id: number, size: number, hiddenTo: any?): any
	return {
		id = id,
		written = 0,
		classId = function()
			return 200
		end,
		beforeWrite = function(self)
			self.written += 1
		end,
		writeSync = function(self, write)
			assert.equal(self.written, 1, "beforeWrite comes first")
			for _ = 1, size do
				write:b(id)
			end
		end,
		remove = function() end,
		isSyncHidden = function(_, team)
			return team == hiddenTo
		end,
	}
end

-- What Vars.net is given to send: [name, to whom, a snapshot's amount and size, or its first bytes, ...].
local function sent(): { any }
	local all = {}
	local net = Vars.net
	net.send = function(_, packet: any, to: any, _reliable: boolean?)
		local names = nil
		if type(to) == "table" then
			names = {}
			for i, con in to do
				names[i] = con.uuid
			end
		end
		table.insert(all, { packet = packet, to = names })
	end
	return all
end

tests["entities are sent as snapshots a little over 800 bytes"] = function()
	local server = serve()
	local clients = {}
	joined(clients, "Ann")
	table.clear(happened)
	for i, size in { 395, 395, 0, 900, 796, 10 } do
		Groups.sync:add(entity(i, size))
	end
	local datas = {}
	clients[1].send = function(_, packet, reliable)
		assert.equal(packet.call, "entitySnapshot")
		assert.equal(reliable, false)
		table.insert(datas, { packet.amount, buffer.len(packet.data), buffer.readu8(packet.data, 3) })
		assert.equal(buffer.readu8(packet.data, 4), 200)
	end
	server:writeEntitySnapshotsAll()
	-- 400 and 400 are 800, which isn't over it.
	assert.equal(datas, { { 3, 805, 1 }, { 1, 905, 4 }, { 1, 801, 5 }, { 1, 15, 6 } })

	table.clear(datas)
	server:writeCustomEntitySnapshot(clients[1].player, { entity(7, 1), entity(8, 900), entity(9, 1) })
	assert.equal(datas, { { 2, 911, 7 }, { 1, 6, 9 } })
end

tests["with fog, a team isn't sent what is hidden from it, but told"] = function()
	local server = serve()
	local clients = {}
	local a, b = joined(clients, "Ann"), joined(clients, "Bob")
	local blue = Team.blue
	Groups.sync:add(entity(1, 5, Team.sharded))
	Groups.sync:add(entity(2, 5, blue))
	Groups.sync:add(entity(3, 900, blue))
	local all: any = sent()
	server:writeEntitySnapshotsTeam(blue, Seq.with(a.player, b.player))
	assert.equal(#all, 2)
	assert.equal(
		{ all[1].packet.call, all[1].packet.amount, all[1].to },
		{ "entitySnapshot", 1, { "uuidAnn", "uuidBob" } } :: { any }
	)
	assert.equal(buffer.len(all[1].packet.data), 10)
	assert.equal(all[2].packet.call, "hiddenSnapshot")
	assert.equal(all[2].packet.ids:toArray(), { 2, 3 })
	assert.equal(all[2].to, { "uuidAnn", "uuidBob" })
end

-- A building at that packed position, whose sync data is `size` bytes.
local function building(position: number, team: any, size: number): any
	return {
		team = team,
		health = position + 0.5,
		block = { id = 7 },
		pos = function()
			return position
		end,
		writeSync = function(_, write)
			for _ = 1, size do
				write:b(position)
			end
		end,
	}
end

-- A server with Ann on the yellow team and Bob on the blue one, whose snapshots are in `all` as [call, to, fields, ...].
local function playing(): (any, { any }, { any })
	local server = serve()
	local clients = {}
	joined(clients, "Ann")
	joined(clients, "Bob")
	clients[2].player:setTeam(Team.blue)
	for _, con in clients do
		con.player.team:data().players:add(con.player)
	end
	Vars.universe = {
		seconds = function()
			return 77
		end,
	}
	Vars.state:set(GameState.State.playing)
	Core.graphics = {
		getFramesPerSecond = function()
			return 60
		end,
	}
	Core.settings:put("blocksync", true)
	-- Past every interval, whenever its Timekeeper last ran.
	wait(100000)
	local all = {}
	for _, con in clients do
		con.send = function(self, packet, reliable)
			assert.equal(reliable, string.find(packet.call, "Snapshot") == nil, packet.call)
			table.insert(all, { packet.call, self.uuid, packet } :: { any })
		end
	end
	return server, clients, all
end

local function calls(all: { any }): { string }
	local names = {}
	for i, one in all do
		names[i] = `{one[1]} {one[2]}`
	end
	table.clear(all)
	return names
end

tests["the state is sent with every team's items"] = function()
	local server, _, all = playing()
	local state = Vars.state
	state.wavetime, state.wave, state.enemies, state.gameOver = 12.5, 4, 9, true
	local function core(id: number)
		return {
			items = {
				write = function(_, write)
					write:s(id)
				end,
			},
		}
	end
	for id, cores in { [1] = 2, [2] = 1, [3] = 0 } do
		local data = Team.get(id):data()
		for k = 1, cores do
			data.cores:add(core(id * 10 + k))
		end
	end
	for id = 1, 3 do
		if not state.teams.present:contains(Team.get(id):data()) then
			state.teams.present:add(Team.get(id):data())
		end
	end
	local rand = GlobalVars.rand
	rand.seed0hi, rand.seed0lo, rand.seed1hi, rand.seed1lo = 1, 2, 3, 4
	server:writeStateSnapshot()
	local packet = all[1][3]
	assert.equal(hex(packet.coreData), "02" .. "01000b" .. "020015")
	packet.coreData = nil
	assert.equal(packet, {
		call = "stateSnapshot",
		waveTime = 12.5,
		wave = 4,
		enemies = 9,
		paused = false,
		gameOver = true,
		timeData = 77,
		tps = 60,
		rand0 = { 1, 2 },
		rand1 = { 3, 4 },
	})
	assert.equal(calls(all), { "stateSnapshot uuidAnn", "stateSnapshot uuidBob" })
	for fps, tps in { [127] = 127, [128] = -128, [255] = -1, [1000] = -1 } do
		Core.graphics.getFramesPerSecond = function()
			return fps
		end
		server:writeStateSnapshot()
		assert.equal(all[1][3].tps, tps)
		table.clear(all)
	end
end

tests["buildings are sent as snapshots a little over 800 bytes, or one when it is asked for"] = function()
	local server, clients, all = playing()
	local flagged = {
		[Team.sharded] = { building(1, Team.sharded, 394), building(2, Team.sharded, 394) },
		[Team.blue] = { building(3, Team.blue, 0), building(4, Team.blue, 5) },
	}
	Vars.indexer = {
		getFlagged = function(_, team, flag)
			assert.equal(flag.name, "synced")
			return flagged[team]
		end,
	}
	local teams = Vars.state.teams
	teams.present:clear()
	teams.present:add(Team.sharded:data())
	teams.present:add(Team.blue:data())
	server:writeBlockSnapshots()
	assert.equal({ all[1][3].amount, buffer.len(all[1][3].data) }, { 3, 806 })
	assert.equal({ all[3][3].amount, hex(all[3][3].data) } :: { any }, { 1, "0000000400070404040404" } :: { any })
	local both = { "blockSnapshot uuidAnn", "blockSnapshot uuidBob" }
	assert.equal(calls(all), { both[1], both[2], both[1], both[2] })

	NetServer.syncBuilding(nil)
	NetServer.syncBuilding(flagged[Team.blue][2])
	assert.equal({ all[1][3].amount, hex(all[1][3].data) } :: { any }, { 1, "0000000400070404040404" } :: { any })
	assert.equal(calls(all), both)

	Vars.world = {
		build = function(_, position)
			return flagged[if position < 3 then Team.sharded else Team.blue][(position - 1) % 2 + 1]
		end,
	}
	receive(clients[1], { call = "requestBlockSnapshot", pos = 4 })
	assert.equal(calls(all), {}, "another team's")
	receive(clients[2], { call = "requestBlockSnapshot", pos = 4 })
	assert.equal(hex(all[1][3].data), "0000000400070404040404")
	assert.equal(calls(all), { "blockSnapshot uuidBob" })
end

tests["a server's updates send each snapshot at its interval"] = function()
	local server, clients, all = playing()
	Groups.sync:add(entity(1, 1))
	clients[2].localEntities:add(entity(2, 1))
	local flagged = { building(1, Team.sharded, 1) }
	Vars.indexer = {
		getFlagged = function()
			return flagged
		end,
	}
	Vars.world = {
		build = function(_, position)
			return if position == 9 then nil else building(position, Team.sharded, 0)
		end,
	}
	Vars.state.teams.present:clear()
	Vars.state.teams.present:add(Team.sharded:data())
	server:buildHealthUpdate(building(5, Team.sharded, 0))
	server:buildHealthUpdate(building(5, Team.sharded, 0))
	server:buildHealthUpdate(building(9, Team.sharded, 0))
	server:update()
	assert.equal(all[8][3].buildings:toArray(), { 5, Num.floatToRawIntBits(5.5) })
	assert.equal(calls(all), {
		"stateSnapshot uuidAnn",
		"stateSnapshot uuidBob",
		"entitySnapshot uuidAnn",
		"entitySnapshot uuidBob",
		"entitySnapshot uuidBob",
		"blockSnapshot uuidAnn",
		"blockSnapshot uuidBob",
		"buildHealthUpdate uuidAnn",
		"buildHealthUpdate uuidBob",
	})
	Groups.sync:clear()
	clients[2].localEntities:clear()
	server:buildHealthUpdate(building(5, Team.sharded, 0))
	server:update()
	assert.equal(calls(all), {}, "at once")
	wait(Config.snapshotInterval:num() - 1)
	server:update()
	assert.equal(calls(all), {}, "too early")
	wait(1)
	server:update()
	assert.equal(calls(all), { "stateSnapshot uuidAnn", "stateSnapshot uuidBob" })
	wait(500)
	server:update()
	assert.equal(calls(all), {
		"stateSnapshot uuidAnn",
		"stateSnapshot uuidBob",
		"buildHealthUpdate uuidAnn",
		"buildHealthUpdate uuidBob",
	})
	Core.settings:put("blocksync", false)
	wait(7000)
	server:update()
	assert.equal(calls(all), { "stateSnapshot uuidAnn", "stateSnapshot uuidBob" }, "the health was sent")
	Core.settings:put("blocksync", true)
	server:update()
	assert.equal(calls(all), { "blockSnapshot uuidAnn", "blockSnapshot uuidBob" })

	Vars.state:set(GameState.State.menu)
	wait(10000)
	server:update()
	assert.equal(calls(all), {}, "in the menu")
end

tests["many buildings' health goes out a hundred at a time"] = function()
	local server, _, all = playing()
	Vars.world = {
		build = function(_, position)
			return building(position, Team.sharded, 0)
		end,
	}
	Vars.state.teams.present:clear()
	for i = 1, 230 do
		server:buildHealthUpdate(building(i, Team.sharded, 0))
	end
	server:update()
	local sizes, seen = {}, {}
	for _, one in all do
		if one[1] == "buildHealthUpdate" and one[2] == "uuidAnn" then
			local items = one[3].buildings:toArray()
			table.insert(sizes, #items)
			for i = 1, #items, 2 do
				seen[items[i]] = true
				assert.equal(items[i + 1], Num.floatToRawIntBits(items[i] + 0.5))
			end
		end
	end
	assert.equal(sizes, { 200, 200, 60 })
	assert.equal(#seen, 230)
end

tests["with fog, an update sends each team what it sees"] = function()
	local server, clients, all = playing()
	Vars.state.rules.fog = true
	Vars.state.teams.present:clear()
	Groups.sync:add(entity(1, 1, Team.blue))
	server:update()
	assert.equal(calls(all), {
		"stateSnapshot uuidAnn",
		"stateSnapshot uuidBob",
		"entitySnapshot uuidAnn",
		"hiddenSnapshot uuidBob",
	})
	clients[1].hasConnected = false
	wait(400)
	server:update()
	assert.equal(calls(all), { "stateSnapshot uuidAnn", "stateSnapshot uuidBob", "hiddenSnapshot uuidBob" })
end

tests["a client whose connection is gone leaves the game"] = function()
	local server, clients = playing()
	Vars.state.teams.present:clear()
	clients[1].isConnected = function()
		return false
	end
	server:update()
	assert.equal({ clients[1].player:isAdded(), clients[2].player:isAdded() }, { false, true })
	assert.equal(happened, { "info: Ann has disconnected. [uuidAnn] (disappeared)" })
end

tests["a player's plans go to their team, seventy-five at a time"] = function()
	local server, clients, all = playing()
	Vars.state.teams.present:clear()
	Core.settings:put("blocksync", false)
	local cleo = joined(clients, "Cleo")
	cleo.player.team:data().players:add(cleo.player)
	cleo.send = clients[1].send
	table.clear(all)
	local function plans(count: number): Seq.Seq
		local made = Seq.new()
		for i = 1, count do
			made:add({ index = i })
		end
		return made
	end
	local function snapshots(): { any }
		local found = {}
		for _, one in all do
			if one[1] == "clientPlanSnapshotReceived" then
				local packet = one[3]
				local sentPlans: any = if packet.plans == nil then "none" else packet.plans.size
				local first = if packet.plans == nil then 0 else packet.plans:first().index
				table.insert(found, { one[2], packet.player.name, packet.groupId, sentPlans, first })
			end
		end
		table.clear(all)
		return found
	end
	clients[1].player.previewPlans = plans(160)
	cleo.player.previewPlans = plans(74)
	clients[2].player.previewPlans = plans(3)
	server:update()
	assert.equal(
		snapshots(),
		{
			{ "uuidCleo", "Ann", 0, 75, 1 },
			{ "uuidCleo", "Ann", 0, 75, 76 },
			{ "uuidCleo", "Ann", 0, 10, 151 },
			{ "uuidAnn", "Cleo", 0, 74, 1 },
		} :: { any }
	)
	clients[1].player.previewPlans = plans(75)
	cleo.player.previewPlans = plans(0)
	wait(500)
	server:update()
	assert.equal(snapshots(), {})
	wait(1)
	server:update()
	assert.equal(snapshots(), { { "uuidCleo", "Ann", 1, 75, 1 }, { "uuidAnn", "Cleo", 1, "none", 0 } } :: { any })
end

tests["the plans a client sends are its player's"] = function()
	local _, clients = playing()
	local got: { any } = {}
	clients[1].player.handlePreviewPlans = function(self, id, plans)
		table.insert(got, { self.name, id, plans })
	end
	receive(clients[1], { call = "clientPlanSnapshot", groupId = 4, plans = "plans" })
	NetServer.clientPlanSnapshotReceived(nil, 4, nil)
	assert.equal(got, { { "Ann", 4, "plans" } } :: { any })
end

tests["with pvp, the game waits for a second team"] = function()
	local server, clients = playing()
	local state = Vars.state
	state.rules.pvp = true
	local yellow, blue = Team.sharded:data(), Team.blue:data()
	state.teams:getActive():clear()
	yellow.cores:add({})
	blue.cores:add({})
	state.teams:getActive():add(yellow)
	state.teams:getActive():add(blue)
	state.teams.present:clear()
	server:update()
	assert.equal(state:getState(), GameState.State.playing)
	clients[2].player:setTeam(Team.sharded)
	server:update()
	assert.equal(state:getState(), GameState.State.paused)
	server:update()
	assert.equal(state:getState(), GameState.State.paused)
	clients[2].player:setTeam(Team.blue)
	server:update()
	assert.equal(state:getState(), GameState.State.playing)
	clients[2].player:setTeam(Team.sharded)
	server:update()
	assert.equal(state:getState(), GameState.State.paused, "again")
	clients[2].player:setTeam(Team.blue)
	server:update()
	assert.equal(state:getState(), GameState.State.playing, "again")
	-- A pause that isn't the server's own stays.
	state:set(GameState.State.paused)
	server:update()
	assert.equal(state:getState(), GameState.State.paused)
	state:set(GameState.State.playing)
	clients[2].player:setTeam(Team.sharded)
	state.rules.pvpAutoPause = false
	server:update()
	assert.equal(state:getState(), GameState.State.playing)
	assert.equal(server:isWaitingForPlayers(), true)
	state.gameOver = true
	assert.equal(server:isWaitingForPlayers(), false)
	state.gameOver, state.rules.pvp = false, false
	assert.equal(server:isWaitingForPlayers(), false)

	state.rules.pvp = true
	state:set(GameState.State.menu)
	clients[2].player:setTeam(Team.sharded)
	assert.equal(server:isWaitingForPlayers(), false, "in the menu")

	-- A new server takes a pause for its own.
	state.rules.pvp, state.rules.pvpAutoPause = true, true
	clients[2].player:setTeam(Team.blue)
	state:set(GameState.State.paused)
	server.pvpAutoPaused = NetServer.new().pvpAutoPaused
	server:update()
	assert.equal(state:getState(), GameState.State.playing)
end

tests["a host who goes to the menu closes the server"] = function()
	local server, listeners = serve(), listenersOf(Core.app)
	local shown = {}
	Vars.headless = false
	Vars.ui = {
		loadfrag = {
			show = function(_, message)
				table.insert(shown, message)
			end,
			hide = function()
				table.insert(shown, "hidden")
			end,
		},
	}
	Vars.state:set(GameState.State.menu)
	server:update()
	server:update()
	assert.equal(shown, { "@server.closing" })
	assert.truthy(Vars.net:server())
	wait(100)
	listeners:first():update()
	assert.equal(shown, { "@server.closing", "hidden" })
	assert.truthy(not Vars.net:server())
	Vars.net:host(1)
	server:update()
	assert.equal(#shown, 3, "it closes again")
end

tests["a server opens on its port, or says why not"] = function()
	local server = serve()
	Config.port:set(1234)
	local thrown: any = nil
	Vars.net.host = function(_, port)
		assert.equal(port, 1234)
		if thrown ~= nil then
			error(thrown, 0)
		end
	end
	Vars.state:set(GameState.State.playing)
	server:openServer()
	assert.equal(happened, { "info: Opened a server on port 1234." })
	assert.equal(Vars.state:getState(), GameState.State.playing)
	for _, class in { "java.net.BindException", "java.io.IOException", "java.net.SocketException" } do
		table.clear(happened)
		thrown = Throwable.new(class, "no")
		Vars.state:set(GameState.State.playing)
		server:openServer()
		assert.equal(Vars.state:getState(), GameState.State.menu)
		assert.equal(#happened, 1)
		local expected = if class == "java.net.BindException"
			then "err: Unable to host: Port 1234 already"
			else `err: {class}`
		assert.equal(string.sub(happened[1], 1, #expected), expected)
	end
	thrown = Throwable.new("java.lang.IllegalStateException", "no")
	assert.errors(function()
		server:openServer()
	end)
end

tests["everyone can be kicked"] = function()
	local server = serve()
	local clients = {}
	joined(clients, "Ann")
	connect(clients, "10.0.0.9")
	table.clear(happened)
	server:kickAll(Packets.KickReason.serverRestarting)
	assert.equal({ clients[1].kicked, clients[2].kicked }, { true, true })
	assert.equal(happened[2], "uuidAnn gets Kick reason=serverRestarting")
end

tests["a host plays on its own server: it chats, and neither votes nor syncs"] = function()
	local server = serve()
	local clients = {}
	for _, name in { "Ann", "Bob", "Cleo" } do
		joined(clients, name)
	end
	local shown = {}
	Vars.headless = false
	Vars.ui = {
		chatfrag = {
			addMessage = function(_, message)
				table.insert(shown, message)
			end,
		},
	}
	local host = players.Player.create()
	host.name = "Host"
	host.sendMessage = function(_, message)
		table.insert(shown, message)
	end
	host:add()
	Vars.player = host
	local function hostSays(message: string)
		table.clear(shown)
		table.clear(happened)
		NetClient.sendChatMessage(host, message)
	end
	wait(1000)

	hostSays("hello")
	assert.equal(shown, { "[coral][[[#00000000]Host[coral]]:[white] hello" })
	assert.equal(host.lastText, "hello")
	assert.equal(host.textFadeTime, 1)
	assert.equal(
		happened[#happened],
		"uuidCleo gets SendMessage message=[coral][[[#00000000]Host[coral]]:[white] hello unformatted=hello playersender=Host"
	)
	hostSays("/votekick Ann why")
	assert.equal(shown, { "[scarlet]Just kick them yourself if you're the host." })
	hostSays("/sync")
	assert.equal(shown, { "[scarlet]Re-synchronizing as the host is pointless." })
	say(clients[1], "/votekick Host why")
	assert.equal(happened[#happened], "uuidAnn gets SendMessage message=[scarlet]Local players cannot be kicked.")
	say(clients[1], "/votekick Bob why")
	assert.truthy(server.currentlyKicking ~= nil)
	hostSays("/vote y")
	assert.equal(shown, { "[scarlet]Local players can't vote. Kick the player yourself instead." })
	host.admin = true
	hostSays("/vote c")
	assert.truthy(server.currentlyKicking == nil)

	listening(function()
		hostSays("twice")
		assert.equal({ happened[1], happened[2] }, { "PlayerChatEvent Host twice", "PlayerChatEvent Host twice" })
		table.clear(happened)
		NetClient.sendChatMessage(host, nil)
		NetClient.sendMessage(nil)
		NetClient.sendMessage("a", nil, host)
		NetClient.sendMessage("a", "b", nil)
		assert.equal({ happened, host.lastText } :: { any }, { {}, "twice" } :: { any })
	end)

	-- a host's own dialog shows what a trace found
	host.con = nil
	local traced: { any } = {}
	Vars.ui.traces = {
		show = function(_: any, player: any, info: any)
			table.insert(traced, { player.name, info.uuid, info.timesJoined } :: { any })
		end,
	}
	NetServer.adminRequest(host, clients[1].player, Packets.AdminAction.trace, nil)
	assert.equal(traced, { { "Ann", "uuidAnn", 1 } :: { any } })
end

-- Joins as Ann, uuidA, but for what `args` says, whose keys are ConnectPacket's in the vectors' order.
local function ann(con: any, args: { [number]: any }?)
	local all: { any } = { 0, 160, "official", "Ann", "uuidA", "usidA", 0, false, "", "" }
	for i, arg in args or {} do
		all[i] = arg
	end
	join(con, all)
end

tests["what a server keeps of a client who joins"] = function()
	local server = serve()
	local clients = {}
	local admins = server.admins
	Config.allowCustomClients:set(true)
	ann(connect(clients, "10.0.0.1"), { [2] = -1, [8] = true })
	assert.equal({ clients[1].modclient, clients[1].mobile, clients[1].usid }, { true, true, "usidA" } :: { any })
	assert.equal(admins:getInfo("uuidA").adminUsid, "usidA")
	disconnect(clients[1], "left")

	-- An admin's usid stays, whether they come with it or not.
	admins:adminPlayer("uuidA", "usidA")
	ann(connect(clients, "10.0.0.1"), { [6] = "other" })
	assert.equal({ clients[2].player.admin, clients[2].modclient }, { false, false })
	assert.equal(admins:getInfo("uuidA").adminUsid, "usidA")
	disconnect(clients[2], "left")
	ann(connect(clients, "10.0.0.1"))
	assert.equal(clients[3].player.admin, true)

	-- What it keeps of one who isn't on the whitelist, whom an admin adds by it.
	Config.whitelist:set(true)
	ann(connect(clients, "10.0.0.2"), { [4] = "Bob", [5] = "uuidB", [6] = "usidB", [8] = true })
	assert.truthy(clients[4].kicked and clients[4].mobile)
	local info = admins:getInfo("uuidB")
	assert.equal({ info.id, info.lastName, info.adminUsid }, { "uuidB", "Bob", "usidB" })
end

tests["one client can't join twice, unless the server isn't strict"] = function()
	serve()
	local clients = {}
	ann(connect(clients, "10.0.0.1"))
	receive(clients[1], { call = "connectConfirm" })
	for i, ids in { { "uuidA", "usidB" }, { "uuidB", "usidA" }, { "uuidB", "usidB" } } do
		ann(connect(clients, "10.0.0.2"), { [4] = `Name{i}`, [5] = ids[1], [6] = ids[2] })
		local con = clients[#clients]
		assert.equal({ con.kicked, con.uuid }, { i < 3, ids[1] } :: { any })
		if con.kicked then
			disconnect(con, "closed")
		end
		Vars.netServer.admins.kickedIPs:clear()
		Vars.netServer.admins:getInfo("uuidB").lastKicked = 0
		Vars.netServer.admins:getInfo("uuidA").lastKicked = 0
	end
	-- uuidB has joined, but isn't in the game yet.
	ann(connect(clients, "10.0.0.3"), { [4] = "Cleo", [5] = "uuidB", [6] = "usidC" })
	assert.equal({ clients[5].kicked, clients[5].uuid } :: { any }, { true, "uuidB" } :: { any })
	Vars.netServer.admins:getInfo("uuidB").lastKicked = 0
	-- A graphical server lets them.
	Vars.headless = false
	ann(connect(clients, "10.0.0.4"))
	assert.truthy(clients[6].player ~= nil)
end

tests["a client that a listener kicks, or that is gone, doesn't join"] = function()
	serve()
	local clients = {}
	local drop = Events.collect(function()
		Events.on(EventType.ConnectPacketEvent, function(e)
			e.connection.kicked = true
		end)
	end)
	ann(connect(clients, "10.0.0.1"))
	drop()
	local con = connect(clients, "10.0.0.2")
	con.isConnected = function()
		return false
	end
	ann(con)
	assert.equal({ clients[1].hasBegunConnecting, con.hasBegunConnecting }, { false, false })
end

tests["when a time is up, to the millisecond"] = function()
	local server = serve()
	local clients = {}
	local a = joined(clients, "Ann")
	wait(499)
	say(a, "/sync")
	assert.equal(happened, {})
	wait(1)
	say(a, "/sync")
	assert.equal(happened[#happened], "uuidAnn gets a WorldStream")
	wait(4999)
	say(a, "/sync")
	assert.equal(happened[#happened], "uuidAnn gets SendMessage message=[scarlet]You may only /sync every 5 seconds.")
	wait(1)
	say(a, "/sync")
	assert.equal(happened[#happened], "uuidAnn gets a WorldStream")

	server.admins:getInfo("uuidA").lastKicked = Time.millis() + 30
	wait(29)
	ann(connect(clients, "10.0.0.8"), { [4] = "Cleo" })
	assert.truthy(clients[2].kicked)
	server.admins.kickedIPs:clear()
	server.admins:getInfo("uuidA").lastKicked = Time.millis() + 1
	wait(1)
	ann(connect(clients, "10.0.0.9"), { [4] = "Cleo" })
	assert.truthy(not clients[3].kicked)
end

tests["a vote is a player's and their address's, and passes late if fewer are needed"] = function()
	local server = serve()
	local listeners = listenersOf(Core.app)
	local clients = {}
	for _, name in { "Ann", "Bob", "Cleo", "Dora", "12" } do
		joined(clients, name)
	end
	wait(1000)
	-- A name of digits isn't an id.
	say(clients[1], "/votekick 12 a reason")
	local session = server.currentlyKicking
	assert.equal(session.target.name, "12")
	assert.equal(session.votes, 1)

	server.admins:getInfo("uuidBob").lastIP = "10.0.0.0"
	say(clients[2], "/vote y")
	assert.equal(happened[#happened], "uuidBob gets SendMessage message=[scarlet]You've already voted y. Sit down.")
	server.admins:getInfo("uuidAnn").lastIP = "10.0.0.77"
	table.clear(happened)
	say(clients[1], "/vote y")
	assert.equal(happened[#happened], "uuidAnn gets SendMessage message=[scarlet]You've already voted y. Sit down.")
	say(clients[3], "/vote y")
	assert.equal({ session.votes, server:votesRequired() }, { 2, 3 })
	disconnect(clients[4], "left")
	assert.equal(server:votesRequired(), 2)
	wait(30000)
	listeners:first():update()
	assert.truthy(clients[5].kicked)
	assert.truthy(server.currentlyKicking == nil)
	for _, line in happened do
		assert.truthy(string.find(line, "Vote failed", 1, true) == nil, line)
	end
end

tests["the world and its assets are only sent to a client at the step for them"] = function()
	local server = serve()
	local con = joined({}, "Ann")
	server.sendWorldData = function()
		table.insert(happened, "world")
	end
	for bits = 0, 15 do
		local function state()
			con.hasBegunConnecting = bit32.btest(bits, 1)
			con.determiningAssets = bit32.btest(bits, 2)
			con.receivingAssets = bit32.btest(bits, 4)
			con.hasConnected = bit32.btest(bits, 8)
			table.clear(happened)
		end
		state()
		NetServer.requestWorld(con.player)
		assert.equal(#happened, if bits == 1 + 4 then 1 else 0, `requestWorld, {bits}`)
		state()
		NetServer.requestAssets(con.player, {})
		assert.equal(#happened, if bits == 1 + 2 then 1 else 0, `requestAssets, {bits}`)
	end
end

tests["with nobody there, the buildings' news waits"] = function()
	local server = serve()
	Core.settings:put("blocksync", true)
	Vars.world = {
		build = function(_, position)
			return if position == 9 then nil else building(position, Team.sharded, 0)
		end,
	}
	Vars.indexer = nil
	server.writeStateSnapshot = function() end
	Vars.state:set(GameState.State.playing)
	Vars.state.teams.present:clear()
	server:buildHealthUpdate(building(5, Team.sharded, 0))
	wait(10000)
	server:update()
	local clients = {}
	local con = joined(clients, "Ann")
	server:update()
	assert.equal(#happened, 1)
	assert.truthy(string.find(happened[1], "uuidAnn gets BuildHealthUpdate", 1, true) ~= nil, happened[1])
	wait(10000)
	server:update()
	server:buildHealthUpdate(building(5, Team.sharded, 0))
	server:update()
	assert.equal(#happened, 1, "an update without news doesn't start the interval")
	-- A building that is gone has no health to tell.
	server:buildHealthUpdate(building(9, Team.sharded, 0))
	wait(10000)
	server:update()
	assert.equal(happened, {})

	-- A client who hasn't confirmed, and a host, have no entities of their own to be sent.
	con.localEntities:add(entity(1, 1))
	con.hasConnected = false
	local host = players.Player.create()
	host:add()
	Vars.player = host
	wait(1000)
	server:update()
	assert.equal(happened, {})
end

tests["a color with only one of its names in capitals counts"] = function()
	local server = serve()
	Colors.put("NETSERVERSPEC", Color.new(1, 0, 0, 0.5))
	assert.equal(server:fixName("[netserverspec]a"), "a")
	Colors.getColors():remove("NETSERVERSPEC")
	assert.equal(server:fixName("[netserverspec]a"), "[netserverspec]a")
end

tests["a server left to itself makes who joins a Player"] = function()
	serve()
	NetServer.Player = nil
	local clients = {}
	ann(connect(clients, "10.0.0.1"))
	assert.truthy(rawequal(NetServer.Player, require("../../../src/core/entities/Player")))
	local player = clients[1].player
	assert.truthy(player.components.PlayerComp ~= nil)
	assert.equal({ player.name, player:uuid(), player:usid() }, { "Ann", "uuidA", "usidA" })
end

tests["what a client's join or assets fail with is logged as Java logs a Throwable"] = function()
	local server = serve()
	local write = players.Player.write
	players.Player.write = function()
		error("IllegalStateException: no name", 0)
	end
	local ok, err = pcall(function()
		local con = connect({}, "10.0.0.1")
		join(con, { 0, 160, "official", "Ann", "uuidA", "usidA", 0, false, "", "" } :: { any })
		assert.equal(con.kicked, true)
	end)
	players.Player.write = write
	assert.equal(ok, true, tostring(err))
	local logged = {}
	for _, line in happened do
		if string.sub(line, 1, 5) == "err: " then
			table.insert(logged, (string.match(line, "^[^\n]*")))
		end
	end
	assert.equal(logged, { "err: java.lang.IllegalStateException: no name" })

	local con = joined({}, "Bob")
	con.hasBegunConnecting, con.determiningAssets = true, true
	con.receivingAssets, con.hasConnected = false, false
	Vars.state.data.orderedExternalAssets = Seq.with({})
	con.sendStreamAsync = function()
		error("IllegalStateException: closed", 0)
	end
	local writeAssets = NetworkIO.writeAssets
	NetworkIO.writeAssets = function() end
	table.clear(happened)
	ok, err = pcall(server.requestAssets, con.player, { 0 })
	NetworkIO.writeAssets = writeAssets
	assert.equal(ok, true, tostring(err))
	assert.equal(string.match(happened[#happened], "^[^\n]*"), "err: java.lang.IllegalStateException: closed")
end

return keep(
	{ Vars, Core, Events, Time, Log, NetServer, NetworkIO, Version, players, Mathf, GlobalVars.rand, Remote.runs },
	tests
)
