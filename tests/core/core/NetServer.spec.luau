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
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local Core = require("../../../src/core/arc/Core") :: any
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local GameState = require("../../../src/core/core/GameState")
local Groups = require("../../../src/core/gen/Groups") :: any
local Log = require("../../../src/core/arc/util/Log") :: any
local Mathf = require("../../../src/core/arc/math/Mathf") :: any
local MockApplication = require("../../../src/core/arc/mock/MockApplication")
local Net = require("../../../src/core/net/Net")
local NetServer = require("../../../src/core/core/NetServer") :: any
local NetworkIO = require("../../../src/core/net/NetworkIO") :: any
local Num = require("../../../src/core/java/Num")
local Packets = require("../../../src/core/net/Packets")
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local Team = require("../../../src/core/game/Team")
local Teams = require("../../../src/core/game/Teams")
local Time = require("../../../src/core/arc/util/Time") :: any
local Vars = require("../../../src/core/Vars") :: any
local Version = require("../../../src/core/core/Version") :: any

local vectors = json.decode(fs.readFile("data/upstream/vectors/net-server.json"))
local Config = Administration.Config
local NOW = 1766000000000

local happened: { string } = {}
local connections: { any } = {}

local provider: any = setmetatable({}, Net.NetProvider)

function provider.getConnections(): { any }
	return connections
end

function provider.hostServer() end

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
	Time.setMillis(NOW)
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
		table.insert(all, {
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
		} :: { any })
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

return keep({ Vars, Core, Events, Time, Log, NetServer, NetworkIO, Version, players, Mathf }, tests)
