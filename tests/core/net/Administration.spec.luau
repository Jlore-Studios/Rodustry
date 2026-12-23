--!strict
-- Rodustry: original file (GPL-3.0).
-- Administration and NetConnection.kick against Java's: the script of tools/extract/VectorsNet.java, step by step, on
-- servers with other configs. Each step gives Java's result and has Java's packets, closed connections and events, and
-- the players' infos, the bans and the rest are Java's every so often. A restart saves them and reads them back.
local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local keep = require("../../keep")
local players = require("../../players")
local Administration = require("../../../src/core/net/Administration")
local Core = require("../../../src/core/arc/Core") :: any
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local Groups = require("../../../src/core/gen/Groups") :: any
local JavaEnum = require("../../../src/core/java/JavaEnum")
local JavaString = require("../../../src/core/java/JavaString")
local Log = require("../../../src/core/arc/util/Log") :: any
local Net = require("../../../src/core/net/Net")
local Num = require("../../../src/core/java/Num")
local Packets = require("../../../src/core/net/Packets")
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local Time = require("../../../src/core/arc/util/Time") :: any
local Vars = require("../../../src/core/Vars") :: any

local vectors = json.decode(fs.readFile("data/upstream/vectors/net-admin.json"))
local Config = Administration.Config
local NOW = 1766000000000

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

-- Tenths of a second from now, 0 for never.
local function relative(time: number): number
	return if time == 0 then 0 else math.floor((time - Time.millis()) / 100 + 0.5)
end

local function list(iterable: any, map: ((any) -> any)?): { any }
	local out = {}
	for _, item in iterable do
		table.insert(out, if map ~= nil then map(item) else item)
	end
	return out
end

local function ids(infos: any): { string }
	return list(infos, function(info)
		return info.id
	end)
end

local function state(a: any): { any }
	local infos = list(a.playerInfo:values(), function(i): any
		return {
			i.id,
			i.lastName,
			i:plainLastName(),
			i.lastIP,
			list(i.ips),
			list(i.names),
			i.adminUsid or "null",
			i.timesKicked,
			i.timesJoined,
			i.banned,
			i.admin,
			relative(i.lastKicked),
			relative(i.lastMessageTime),
			i.lastSentMessage or "null",
			i.messageInfractions,
			i.rate.occurences,
			relative(i.rate.lastTime),
		}
	end)
	local kicked = {}
	a.kickedIPs:each(function(ip, time)
		table.insert(kicked, { ip, relative(time) } :: { any })
	end)
	return {
		infos,
		kicked,
		list(a.bannedIPs),
		list(a.whitelistField),
		list(a.subnetBans),
		list(a.bannedNames, function(p)
			return p:pattern()
		end),
	}
end

-- A headless server with settings of its own and no players.
local function server()
	Vars.headless = true
	Vars.net = Net.new();
	(Vars.net :: any).serverField, (Vars.net :: any).activeField = true, true
	Core.settings = Settings.new()
	Log.logger = function() end
	Groups.init()
	Time.setMillis(NOW)
	Vars.netServer = { admins = Administration.new() }
end

-- The operations that aren't a method called with the step's arguments whose result is the step's.
local special: { [string]: (admins: any, args: { any }, all: { any }) -> any } = {
	join = function(admins, args)
		admins:updatePlayerJoined(args[1], args[2], args[3])
	end,
	addNameBan = function(admins, args)
		local ok, thrown: any = pcall(admins.addNameBan, admins, args[1])
		return if ok then nil elseif type(thrown) == "table" then thrown:getMessage() else thrown
	end,
	findByIP = function(admins, args)
		local info = admins:findByIP(args[1])
		return if info == nil then "none" else info.id
	end,
	getInfoOptional = function(admins, args)
		return admins:getInfoOptional(args[1]) ~= nil
	end,
	getKickTime = function(admins, args)
		return relative(admins:getKickTime(args[1], args[2]))
	end,
	chat = function(admins, args, all)
		return admins:filterMessage(all[args[1] + 1], args[2]) or "nothing"
	end,
	action = function(admins, args, all)
		local allowed = {}
		for i = 1, args[3] do
			local seen
			allowed[i] = admins:allowAction(
				all[args[1] + 1],
				(Administration.ActionType :: any)[args[2]],
				function(action)
					action.itemAmount += 1
					seen = action.itemAmount
				end
			)
			assert.equal(seen, 1, "a pooled action is blank")
		end
		return allowed
	end,
	kick = function(_, args, all)
		local con = all[args[1] + 1].con
		local reason = args[2]
		if reason == "" then
			con:kick()
		else
			con:kick((Packets.KickReason :: any)[reason] or reason, if args[3] < 0 then nil else args[3])
		end
		return con.kicked
	end,
	back = function(_, args, all)
		all[args[1] + 1].con.kicked = false
	end,
	wait = function(_, args)
		Time.setMillis(Time.millis() + args[1])
		Time.time = Num.f32(Time.time + Num.f32(Num.f32(args[1] / 1000) * 60))
	end,
	restart = function(admins)
		admins:forceSave()
		Vars.netServer.admins = Administration.new()
	end,
}
-- Sets, whose order in Java is that of identity hashes, which the vectors sort.
for _, name in { "findByName", "searchNames" } do
	special[name] = function(admins, args)
		local found = ids(admins[name](admins, args[1]))
		table.sort(found)
		return found
	end
end
for _, name in { "findByIPs", "getAdmins", "getBanned", "getWhitelisted" } do
	special[name] = function(admins, args)
		return ids(admins[name](admins, args[1]))
	end
end

-- Listens to the events of bans, for as long as fn runs.
local function listening(happened: { string }, fn: () -> ())
	local drop = Events.collect(function()
		for _, name in { "PlayerIpBanEvent", "PlayerIpUnbanEvent" } do
			Events.on(EventType[name], function(e)
				table.insert(happened, `{name} {e.ip}`)
			end)
		end
		for _, name in { "PlayerBanEvent", "PlayerUnbanEvent" } do
			Events.on(EventType[name], function(e)
				table.insert(happened, `{name} {e.uuid} {if e.player == nil then "none" else e.player.name}`)
			end)
		end
	end)
	local ok, err = pcall(fn)
	drop()
	if not ok then
		error(err, 0)
	end
end

local function run(configs: { any }, steps: { any })
	server()
	local happened: { string } = {}
	local all = {}
	for i, one in vectors.players do
		local con = nil
		if i < #vectors.players then
			con = players.connection(one[3], happened)
			con.uuid, con.usid = one[1], one[2]
		end
		local player = players.real(i, one[4], con)
		player.admin = one[5]
		all[i] = player
		if con ~= nil then
			Groups.player:add(player)
		else
			Vars.player = player
		end
	end
	for _, config in configs do
		Config.all
			:find(function(c)
				return c.name == config[1]
			end)
			:set(config[2])
	end
	listening(happened, function()
		for i, step in steps do
			local op, args = step[1], step[2]
			local admins = Vars.netServer.admins
			table.clear(happened)
			local result
			if special[op] ~= nil then
				result = special[op](admins, args, all)
			else
				result = admins[op](admins, table.unpack(args))
			end
			if result == nil then
				result = true
			end
			local label = `step {i}, {op} {text(args)}`
			assert.equal(text(result), text(step[3]), label)
			assert.equal(text(happened), text(step[4]), `{label}: what happened`)
			if step[5] ~= nil then
				assert.equal(text(state(Vars.netServer.admins)), text(step[5]), `{label}: the state`)
			end
		end
	end)
end

local tests: { [string]: () -> () } = {}

for i, one in vectors.runs do
	tests[`a server does what Java's does, run {i}`] = function()
		run(one[1], one[2])
	end
end

tests["the config is upstream's, with a headless server's defaults"] = function()
	server()
	local all = list(Config.all, function(c): any
		return { c.name, c.key, c.description, c.defaultValue, c:isNum(), c:isBool(), c:isString() }
	end)
	assert.equal(text(all), text(vectors.configs))
	Vars.headless = false
	Administration.new()
	assert.equal({ Config.antiSpam:bool(), Config.allowCustomClients:bool() }, { false, true })
end

tests["a config is read from the settings, and says when it changes"] = function()
	server()
	assert.equal(Config.motd:string(), "off")
	assert.truthy(Config.motd:isDefault())
	Config.motd:set("Welcome")
	assert.equal(Config.motd:get(), "Welcome")
	assert.truthy(not Config.motd:isDefault())
	Config.serverName:set("Mine")
	assert.equal(Core.settings:getString("servername", ""), "Mine")

	local changes = 0
	local drop = Events.collect(function()
		Events.run(EventType.Trigger.socketConfigChanged, function()
			changes += 1
		end)
	end)
	Config.socketInput:set(true)
	Config.socketInputPort:set(7000)
	Config.socketInputAddress:set("0.0.0.0")
	drop()
	assert.equal(changes, 3)

	Config.debug:set(true)
	assert.equal(Log.level, Log.LogLevel.debug)
	Config.debug:set(false)
	assert.equal(Log.level, Log.LogLevel.info)
end

local function bytes(hex: string): buffer
	return buffer.fromstring((string.gsub(hex, "%x%x", function(byte)
		return string.char(tonumber(byte, 16) :: number)
	end)))
end

local function hex(raw: buffer): string
	return (string.gsub(buffer.tostring(raw), ".", function(ch)
		return string.format("%02x", string.byte(ch))
	end))
end

tests["what Java saved is read, and saved as Java does"] = function()
	server()
	for _, saved in vectors.saved[1] do
		Core.settings:put(saved[1], bytes(saved[2]))
	end
	local admins: any = Administration.new()
	Time.setMillis(0)
	assert.equal(text(state(admins)), text(vectors.saved[2]))
	admins:save()
	admins:forceSave()
	for _, saved in vectors.saved[1] do
		assert.equal(hex(Core.settings:getBytes(saved[1])), saved[2], saved[1])
	end
	assert.equal(text(state(Administration.new())), text(vectors.saved[2]), "read again")
end

tests["forceSave writes only what changed"] = function()
	server()
	local admins = Vars.netServer.admins
	admins:forceSave()
	assert.truthy(not Core.settings:has("player-data"))
	admins:getInfo("uuid")
	admins:forceSave()
	assert.truthy(Core.settings:has("player-data"))
end

tests["each change to the players is written by the next forceSave"] = function()
	server()
	local admins = Vars.netServer.admins
	local changes: { { any } } = {
		{ "updatePlayerJoined", "new", "1.1.1.1", "Bob" },
		{ "addSubnetBan", "10.0" },
		{ "removeSubnetBan", "10.0" },
		{ "banPlayerIP", "1.1.1.1" },
		{ "unbanPlayerIP", "1.1.1.1" },
		{ "banPlayerID", "a" },
		{ "unbanPlayerID", "a" },
		{ "adminPlayer", "a", "usid" },
		{ "unAdminPlayer", "a" },
		{ "whitelist", "a" },
		{ "unwhitelist", "a" },
		{ "addNameBan", "b+" },
	}
	admins:getInfo("a")
	for _, change in changes do
		admins:forceSave()
		for _, key in { "player-data", "ip-kicks", "ip-bans", "whitelist-ids", "banned-subnets" } do
			Core.settings:remove(key)
		end
		admins[change[1]](admins, table.unpack(change, 2))
		admins:forceSave()
		assert.truthy(Core.settings:has("player-data"), change[1])
		Core.settings:remove("player-data")
		admins:forceSave()
		assert.truthy(not Core.settings:has("player-data"), "nothing changed since")
	end
end

tests["a saved name ban that is no regex is left out, and one Pattern can't take yet errors"] = function()
	server()
	Core.settings:putJson("banned-names", "java.lang.String", Seq.with("(", "b+"))
	local admins: any = Administration.new()
	assert.equal(admins.bannedNames.size, 1)
	assert.truthy(admins:isNameBanned("Bob"))
	Core.settings:putJson("banned-names", "java.lang.String", Seq.with("\\p{L}"))
	assert.errors(function()
		Administration.new()
	end, "not yet ported")
end

tests["a limit ends on its millisecond"] = function()
	server()
	Config.messageRateLimit:set(3)
	local admins = Vars.netServer.admins
	local happened: { string } = {}
	local player = players.real(1, "Bob", players.connection("1.1.1.1", happened))
	assert.equal(admins:filterMessage(player, "a"), "a")
	Time.setMillis(NOW + 2999)
	assert.equal(admins:filterMessage(player, "b"), nil)
	assert.equal(player:getInfo().messageInfractions, 1)
	Time.setMillis(NOW + 3000)
	assert.equal(admins:filterMessage(player, "b"), "b")
	Time.setMillis(NOW + 3000 + 9999)
	assert.equal(admins:filterMessage(player, "b"), nil)
	Time.setMillis(NOW + 3000 + 10000)
	assert.equal(admins:filterMessage(player, "b"), "b")
	-- With no limit, a clock that went back doesn't hold a message.
	Config.messageRateLimit:set(0)
	Time.setMillis(NOW)
	assert.equal(admins:filterMessage(player, "c"), "c")

	Time.setMillis(NOW)
	Config.uuidChangeLimit:set(2)
	assert.truthy(not admins:checkUuidChanges("1.1.1.1", "a"))
	assert.truthy(not admins:checkUuidChanges("1.1.1.1", "b"))
	Time.setMillis(NOW + 1000 * 60 * 60 * Config.uuidChangeTimePeriod:num())
	assert.truthy(admins:checkUuidChanges("1.1.1.1", "c"), "the period's last")
	Time.setMillis(Time.millis() + 1)
	assert.truthy(not admins:checkUuidChanges("1.1.1.1", "d"), "a new period")
end

tests["an action given back to its pool keeps only what upstream's reset leaves"] = function()
	local action: any = Administration.PlayerAction.new()
	local type_ = Administration.ActionType.command
	assert.truthy(rawequal(action:setUnit("player", type_, "unit"), action))
	assert.equal(
		{ action.player, action.type == type_, action.unit, action.tile },
		{ "player", true, "unit" } :: { any }
	)
	assert.truthy(rawequal(action:set("other", type_, "tile"), action))
	assert.equal({ action.player, action.type == type_, action.tile }, { "other", true, "tile" } :: { any })
	for _, key in { "item", "itemAmount", "config", "block", "plans", "payload", "unitIDs", "pingText" } do
		action[key] = 1
	end
	action:reset()
	local left = {}
	for key, value in action do
		if value ~= 0 then
			table.insert(left, key)
		end
	end
	table.sort(left)
	assert.equal(left, { "payload", "pingText", "unitIDs" })
end

tests["a new connection has said nothing yet"] = function()
	server()
	local con = players.connection("1.1.1.1", {})
	assert.equal({ con.address, con.uuid, con.usid }, { "1.1.1.1", "AAAAAAAA", "AAAAAAAA" })
	for _, key in { "mobile", "modclient", "kicked", "hasConnected", "hasBegunConnecting", "determiningAssets" } do
		assert.equal(con[key], false, key)
	end
	assert.equal({ con.receivingAssets, con.hasDisconnected }, { false, false })
	assert.equal({ con.connectTime, con.lastReceivedClientSnapshot, con.lastReceivedClientTime }, { NOW, -1, 0 })
	assert.equal({ con.viewWidth, con.viewHeight, con.viewX, con.viewY }, { 0, 0, 0, 0 })
	assert.equal(
		{ con.rejectedRequests.size, con.localEntities.size, con.localEntities.ordered },
		{ 0, 0, false } :: { any }
	)
	assert.truthy(con.chatRate:allow(1000, 1) and not con.chatRate:allow(1000, 1))
	assert.truthy(con.packetRate:allow(1000, 1) and con:isConnected())
end

tests["text goes to lower case and is trimmed as Java does"] = function()
	for _, case in vectors.lower do
		assert.equal(JavaString.toLowerCase(case[1]), case[2], case[1])
		assert.equal(JavaString.trim(case[1]), case[3], case[1])
	end
end

tests["the server's own actions are always allowed"] = function()
	server()
	local admins = Vars.netServer.admins
	admins:addActionFilter(function()
		return false
	end)
	assert.truthy(admins:allowAction(nil, Administration.ActionType.configure, function()
		error("the setter of an action without a player")
	end))
	local tile = {}
	local player = players.real(1, "Bob", players.connection("1.1.1.1", {}))
	local seen: any
	assert.truthy(not admins:allowAction(player, Administration.ActionType.configure, tile, function(action)
		seen = { action.player == player, action.type.name, action.tile == tile }
	end))
	assert.equal(seen, { true, "configure", true } :: { any })
end

tests["a blacklisted connection's address is remembered"] = function()
	server()
	players.connection("1.1.1.1", {}):blacklist()
	assert.truthy(Vars.netServer.admins:isDosBlacklisted("1.1.1.1"))
end

tests["an admin is one by both ids, and never without the second"] = function()
	server()
	local admins = Vars.netServer.admins
	admins:adminPlayer("ann", "usid")
	assert.truthy(admins:isAdmin("ann", "usid"))
	assert.truthy(not admins:isAdmin("ann", "other"))
	assert.truthy(not admins:isAdmin("bob", "usid"))
	-- An admin of a save from before the second id: a player who sends none isn't that admin. (Java throws.)
	local info = admins:getInfo("ann")
	info.adminUsid = nil
	assert.truthy(not admins:isAdmin("ann", nil))
end

tests["the enums are upstream's"] = function()
	local actions = list(JavaEnum.values(Administration.ActionType), function(value)
		return value.name
	end)
	assert.equal(
		table.concat(actions, " "),
		"breakBlock placeBlock rotate configure withdrawItem depositItem control buildSelect command removePlanned "
			.. "commandUnits commandBuilding respawn pickupBlock dropPayload pingLocation"
	)
	for i, reason in Packets.KickReason.all do
		assert.equal(reason.ordinal, i - 1)
		assert.equal(reason.quiet, reason.name == "gameover")
	end
end

return keep({ Vars, Core, Time, Log, Groups }, tests)
