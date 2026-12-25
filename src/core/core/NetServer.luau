--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/NetServer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: what a thread wrote to a stream is written at once; no Steam.

-- What a server does with its players: who may join and on what team, chat commands, votes to kick, admins' requests,
-- and the snapshots that keep clients in step.
--
-- The functional interfaces assigner, chatFormatter and invalidHandler are functions. sendTexture and removeTexture
-- without a connection are one method with those that take one. What Java writes to a stream on its other thread is
-- written here at once, and a connection gets a stream's bytes as a buffer. A collection that Java reuses once it is
-- sent, having written it out, is copied for the packet. A long in a packet is { hi, lo }. There is no Steam. Upstream's
-- init only lets the mods that are Java programs add chat commands, and there are none here.
local Administration = require("../net/Administration")
local BlockFlag = require("../world/meta/BlockFlag")
local ByteArrayOutputStream = require("../java/ByteArrayOutputStream")
local Bits = require("../arc/struct/Bits")
local Blocks: any = require("../content/Blocks")
local Call = require("../gen/Call")
local Character = require("../java/Character")
local Class = require("../java/Class")
local Color = require("../arc/graphics/Color")
local Colors = require("../arc/graphics/Colors")
local CommandHandler = require("../arc/util/CommandHandler")
local Core = require("../arc/Core") :: any
local DataOutputStream = require("../java/DataOutputStream")
local EntityProcess = require("../entities/EntityProcess")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local FastDeflaterOutputStream = require("../arc/util/io/FastDeflaterOutputStream")
local GameState = require("./GameState")
local GlobalVars = require("../logic/GlobalVars") :: any
local Groups = require("../gen/Groups") :: any
local Idle = require("../entities/Idle")
local IntSeq = require("../arc/struct/IntSeq")
local IntSet = require("../arc/struct/IntSet")
local JavaString = require("../java/JavaString")
local Log = require("../arc/util/Log")
local Mathf = require("../arc/math/Mathf")
local NetClient: any = require("./NetClient")
local NetworkIO = require("../net/NetworkIO")
local Num = require("../java/Num")
local ObjectIntMap = require("../arc/struct/ObjectIntMap")
local ObjectMap = require("../arc/struct/ObjectMap")
local Packets = require("../net/Packets")
local Pal = require("../graphics/Pal")
local ReusableByteOutStream = require("../arc/util/io/ReusableByteOutStream")
local Seq = require("../arc/struct/Seq")
local Strings = require("../arc/util/Strings")
local Team = require("../game/Team")
local Time = require("../arc/util/Time") :: any
local Throwable = require("../java/Throwable")
local Timekeeper = require("../arc/util/Timekeeper")
local Timer = require("../arc/util/Timer")
local TypeIO = require("../io/TypeIO") :: any
local Vars = require("../Vars") :: any
local Vec2 = require("../arc/math/geom/Vec2")
local Version = require("./Version")
local Writes = require("../arc/util/io/Writes")

local ActionType = Administration.ActionType
local AdminAction = Packets.AdminAction
local Config = Administration.Config
local KickReason = Packets.KickReason
local ResponseType = CommandHandler.ResponseType
local State = GameState.State
local f32 = Num.f32

local maxSnapshotSize = 800
local blockSyncTime = Timekeeper.ofSeconds(6)
local healthSyncTime = Timekeeper.ofSeconds(0.5)
local planPreviewSyncTime = Timekeeper.ofSeconds(0.5)

local vector = Vec2.new()
-- If a play goes away of their server-side coordinates by this distance, they get teleported back.
local correctDist = 8 * 14 -- tilesize * 14

-- What a unit reads what a client says of it from, as from a FloatBuffer.
local fbuffer: { [any]: any } = { read = 0 }
function fbuffer.get(self: any): number
	self.read += 1
	return self[self.read]
end

-- Player.deathDelay
local deathDelay = 60

local NetServer = {}
NetServer.__index = NetServer

export type NetServer = any

-- Duration of a kick in seconds.
NetServer.kickDuration = 60 * 60
-- Voting round duration in seconds.
NetServer.voteDuration = 0.5 * 60
-- Cooldown between votes in seconds.
NetServer.voteCooldown = 60 * 5
-- mindustry.gen.Player, found on first use. A spec gives its stand-in here.
NetServer.Player = nil :: any

local function assignTeam(player: any, players: any): any
	local rules = Vars.state.rules
	if rules.pvp then
		-- find team with minimum amount of players and auto-assign player to that.
		local re = Vars.state.teams:getActive():minFloatf(function(data)
			if
				(rules.waveTeam == data.team and rules.waves)
				or not data:hasCore()
				or rawequal(data.team, Team.derelict)
				or not data.team:rules().protectCores
			then
				return 2147483648 -- (float)Integer.MAX_VALUE
			end

			local count = 0
			for _, other in players do
				if other.team == data.team and not rawequal(other, player) then
					count += 1
				end
			end
			return Num.f32(count + Mathf.random(Num.f32(-0.1), Num.f32(0.1))) -- if several have the same playercount pick random
		end)
		return if re == nil then nil else re.team
	end

	return rules.defaultTeam
end

local function formatChat(player: any?, message: string): string
	return if player == nil then message else `[coral][[{player:coloredName()}[coral]]:[white] {message}`
end

local function invalidCommand(_player: any, response: any): string?
	if response.type == ResponseType.manyArguments then
		return `[scarlet]Too many arguments. Usage:[lightgray] {response.command.text}[gray] {response.command.paramText}`
	elseif response.type == ResponseType.fewArguments then
		return `[scarlet]Too few arguments. Usage:[lightgray] {response.command.text}[gray] {response.command.paramText}`
	end
	-- unknown command
	local minDst = 0
	local closest: any = nil

	for _, command in Vars.netServer.clientCommands:getCommandList() do
		local dst = Strings.levenshtein(command.text, response.runCommand)
		if dst < 3 and (closest == nil or dst < minDst) then
			minDst = dst
			closest = command
		end
	end

	if closest ~= nil then
		return `[scarlet]Unknown command. Did you mean "[lightgray]{closest.text}[]"?`
	else
		return "[scarlet]Unknown command. Check [lightgray]/help[scarlet]."
	end
end

-- The mods the server has and the player lacks; what is left in out is the other way around.
local function getIncompatibility(out: Seq.Seq): Seq.Seq
	return if Vars.mods == nil then Seq.new() else Vars.mods:getIncompatibility(out)
end

local function newPlayer(): any
	local Player = NetServer.Player
	if Player == nil then
		Player = Class.moduleOf("mindustry.gen.Player") or error("NetServer: not yet ported (gen/Player)", 0)
		NetServer.Player = Player
	end
	return Player.create()
end

function NetServer.new(): NetServer
	local self: any = setmetatable({
		admins = Administration.new(),
		clientCommands = CommandHandler.new("/"),
		-- Which team a player joins: (player, players) -> Team.
		assigner = assignTeam,
		-- Converts a message + NULLABLE player sender into a single string. Override for custom prefixes/suffixes.
		chatFormatter = formatChat,
		-- Handles an incorrect command response. Returns text that will be sent to player. Override for customisation.
		invalidHandler = invalidCommand,

		closing = false,
		pvpAutoPaused = true,
		buildHealthChanged = IntSet.new(),

		-- Current kick session.
		currentlyKicking = nil,

		writeBuffer = ReusableByteOutStream.new(127),
		-- Stream for writing player sync data to.
		syncStream = ReusableByteOutStream.new(),
		-- Packet handlers for custom types of messages.
		customPacketHandlers = ObjectMap.new(),
		-- Packet handlers for custom types of messages - binary version.
		customBinaryPacketHandlers = ObjectMap.new(),
		-- Packet handlers for logic client data
		logicClientDataHandlers = ObjectMap.new(),
		-- Reused Seq<Player> for writing entity snapshots per team.
		playersToSend = Seq.new(false),
		-- Used for entity snapshot timing.
		snapshotSyncTime = 0,
		-- Not upstream's: the connections of those who only watch this team (src/api/Watchers). Their players are never added, so
		-- the game has nothing of them, but they are sent what a player of the team is. Nil while nobody watches any.
		watchersOf = nil :: ((team: any) -> { any })?,
	}, NetServer)
	self.outputBuffer = Writes.new(DataOutputStream.new(self.writeBuffer))
	-- Data stream for writing player sync data to.
	self.dataStream = DataOutputStream.new(self.syncStream)
	self.dataStreamWrites = Writes.new(self.dataStream)

	Vars.net:handleServer(Packets.Connect, function(con, connect)
		Events.fire(EventType.ConnectionEvent.new(con))

		if self.admins:isIPBanned(connect.addressTCP) or self.admins:isSubnetBanned(connect.addressTCP) then
			con:kick(KickReason.banned)
		end
	end)

	Vars.net:handleServer(Packets.Disconnect, function(con, packet)
		if con.player ~= nil then
			NetServer.onDisconnect(con.player, packet.reason)
		end
	end)

	Vars.net:handleServer(Packets.ConnectPacket, function(con, packet)
		self:connect(con, packet)
	end)

	self:registerCommands()
	return self
end

-- The constructor's listener for a ConnectPacket: a client asks to join.
function NetServer.connect(self: NetServer, con: any, packet: Packets.ConnectPacket)
	if con.kicked then
		return
	end

	local admins = self.admins

	Events.fire(EventType.ConnectPacketEvent.new(con, packet))

	con.connectTime = Time.millis()

	local uuid = packet.uuid

	if admins:isIPBanned(con.address) or admins:isSubnetBanned(con.address) or con.kicked or not con:isConnected() then
		return
	end

	if admins:checkUuidChanges(con.address, packet.uuid) then
		Log.info(
			"Banning IP @ due to more than @ ID changes in @ hour(s).",
			{ con.address, Config.uuidChangeLimit:num(), Config.uuidChangeTimePeriod:num() }
		)
		con:kick(KickReason.banned)
		return
	end

	if con.hasBegunConnecting then
		con:kick(KickReason.idInUse)
		return
	end

	local info = admins:getInfo(uuid)

	con.hasBegunConnecting = true
	con.mobile = packet.mobile

	if (packet.uuid :: any) == nil or (packet.usid :: any) == nil then
		con:kick(KickReason.idInUse)
		return
	end

	-- there's no reason to tell users that their name is inappropriate, as they may try to bypass it
	if admins:isIDBanned(uuid) or admins:isNameBanned(packet.name) then
		con:kick(KickReason.banned)
		return
	end

	if Time.millis() < admins:getKickTime(uuid, con.address) then
		con:kick(KickReason.recentKick)
		return
	end

	if
		admins:getPlayerLimit() > 0
		and Groups.player:size() >= admins:getPlayerLimit()
		and not Vars.netServer.admins:isAdmin(uuid, packet.usid)
	then
		con:kick(KickReason.playerLimit)
		return
	end

	local extraMods = packet.mods:copy()
	local missingMods = getIncompatibility(extraMods)

	if not extraMods:isEmpty() or not missingMods:isEmpty() then
		-- can't easily be localized since kick reasons can't have formatted text with them
		local result = "[accent]Incompatible mods![]\n\n"
		if not missingMods:isEmpty() then
			result ..= "Missing:[lightgray]\n" .. "> " .. missingMods:toString("\n> ")
			result ..= "[]\n"
		end

		if not extraMods:isEmpty() then
			result ..= "Unnecessary mods:[lightgray]\n" .. "> " .. extraMods:toString("\n> ")
		end
		con:kick(result, 0)
		return
	end

	if not admins:isWhitelisted(packet.uuid, packet.usid) then
		info.adminUsid = packet.usid
		info.lastName = packet.name
		info.id = packet.uuid
		admins:save()
		Call.infoMessage(con, "You are not whitelisted here.")
		Log.info("&lcDo &lywhitelist add @&lc to whitelist the player &lb'@'", { packet.uuid, packet.name })
		con:kick(KickReason.whitelist)
		return
	end

	if
		packet.versionType == nil
		or (
			(packet.version == -1 or packet.versionType ~= Version.type)
			and Version.build ~= -1
			and not admins:allowsCustomClients()
		)
	then
		con:kick(if Version.type ~= packet.versionType then KickReason.typeMismatch else KickReason.customClient)
		return
	end

	local preventDuplicates = Vars.headless and Vars.netServer.admins:isStrict()

	if preventDuplicates then
		local plain = JavaString.trim(Strings.stripColors(packet.name))
		if
			Groups.player:contains(function(p)
				return JavaString.equalsIgnoreCase(JavaString.trim(Strings.stripColors(p.name)), plain)
			end)
		then
			con:kick(KickReason.nameInUse)
			return
		end

		if
			Groups.player:contains(function(player)
				return player:uuid() == packet.uuid or player:usid() == packet.usid
			end)
		then
			con.uuid = packet.uuid
			con:kick(KickReason.idInUse)
			return
		end

		for _, otherCon in Vars.net:getConnections() do
			if not rawequal(otherCon, con) and uuid == otherCon.uuid then
				con.uuid = packet.uuid
				con:kick(KickReason.idInUse)
				return
			end
		end
	end

	packet.name = self:fixName(packet.name)

	if #JavaString.trim(packet.name) <= 0 then
		con:kick(KickReason.nameEmpty)
		return
	end

	if packet.locale == nil then
		packet.locale = "en"
	end

	local ip = con.address

	admins:updatePlayerJoined(uuid, ip, packet.name)

	if packet.version ~= Version.build and Version.build ~= -1 and packet.version ~= -1 then
		con:kick(if packet.version > Version.build then KickReason.serverOutdated else KickReason.clientOutdated)
		return
	end

	if packet.version == -1 then
		con.modclient = true
	end

	local player = newPlayer()
	player.admin = admins:isAdmin(uuid, packet.usid)
	player.con = con
	player.con.usid = packet.usid
	player.con.uuid = uuid
	player.con.mobile = packet.mobile
	player.name = packet.name
	player.locale = packet.locale
	player.color:setInt(packet.color).a = 1

	-- save admin ID but don't overwrite it
	if not player.admin and not info.admin then
		info.adminUsid = packet.usid
	end

	local written, thrown = pcall(function()
		self.writeBuffer:reset()
		player:write(self.outputBuffer)
	end)
	if not written then
		con:kick(KickReason.nameEmpty)
		Log.errThrowable(Throwable.of(thrown))
		return
	end

	con.player = player

	-- playing in pvp mode automatically assigns players to teams
	player:setTeam(self:assignTeam(player))

	self:sendWorldAndAssets(player)

	if Vars.platform ~= nil then
		Vars.platform:updateRPC()
	end

	Events.fire(EventType.PlayerConnect.new(player))
end

function NetServer.sendWorldAndAssets(self: NetServer, player: any)
	if Vars.state.data:hasExternalAssets() then
		player.con.determiningAssets = true
		player.con.receivingAssets = false
		player.con.hasConnected = false
		self:sendAssetRequirements(player)
	else
		self:sendWorldData(player)
	end
end

function NetServer.registerCommands(self: NetServer)
	local clientCommands = self.clientCommands

	clientCommands:register("help", "[page]", "Lists all commands.", function(args, player)
		if #args > 0 and not Strings.canParseInt(args[1]) then
			player:sendMessage("[scarlet]'page' must be a number.")
			return
		end
		local commandsPerPage = 6
		local page = if #args > 0 then Strings.parseInt(args[1]) else 1
		local list = clientCommands:getCommandList()
		local pages = Mathf.ceil(Num.f32(list.size / commandsPerPage))

		page = Num.int32(page - 1)

		if page >= pages or page < 0 then
			player:sendMessage(`[scarlet]'page' must be a number between[orange] 1[] and[orange] {pages}[scarlet].`)
			return
		end

		local result = Strings.format(
			"[orange]-- Commands Page[lightgray] @[gray]/[lightgray]@[orange] --\n\n",
			{ page + 1, pages }
		)

		for i = commandsPerPage * page, math.min(commandsPerPage * (page + 1), list.size) - 1 do
			local command = list:get(i)
			result ..= `[orange] /{command.text}[white] {command.paramText}[lightgray] - {command.description}\n`
		end
		player:sendMessage(result)
	end)

	clientCommands:register("t", "<message...>", "Send a message only to your teammates.", function(args, player)
		local message = self.admins:filterMessage(player, args[1])
		if message ~= nil then
			local raw = `[#{player.team.color:toString()}]<T> {self.chatFormatter(player, message)}`
			Groups.player:each(function(p)
				return p.team == player.team
			end, function(o)
				o:sendMessage(raw, player, message)
			end)
			if self.watchersOf ~= nil then
				for _, con in self.watchersOf(player.team) do
					con.player:sendMessage(raw, player, message)
				end
			end
		end
	end)

	clientCommands:register("a", "<message...>", "Send a message only to admins.", function(args, player)
		if not player.admin then
			player:sendMessage("[scarlet]You must be an admin to use this command.")
			return
		end

		local raw = `[#{Pal.adminChat:toString()}]<A> {self.chatFormatter(player, args[1])}`
		Groups.player:each(function(p)
			return p.admin
		end, function(a)
			a:sendMessage(raw, player, args[1])
		end)
	end)

	-- cooldowns per player
	local cooldowns = ObjectMap.new()

	clientCommands:register(
		"votekick",
		"[player] [reason...]",
		"Vote to kick a player with a valid reason.",
		function(args, player)
			if not Config.enableVotekick:bool() then
				player:sendMessage("[scarlet]Vote-kick is disabled on this server.")
				return
			end

			if Groups.player:size() < 3 then
				player:sendMessage("[scarlet]At least 3 players are needed to start a votekick.")
				return
			end

			if player:isLocal() then
				player:sendMessage("[scarlet]Just kick them yourself if you're the host.")
				return
			end

			if self.currentlyKicking ~= nil then
				player:sendMessage("[scarlet]A vote is already in progress.")
				return
			end

			if #args == 0 then
				local builder = "[orange]Players to kick: \n"

				Groups.player:each(function(p)
					return not p.admin and p.con ~= nil and not rawequal(p, player)
				end, function(p)
					builder ..= `[lightgray] {p.name}[accent] (#{p.id})\n`
				end)
				player:sendMessage(builder)
			elseif #args == 1 then
				player:sendMessage(
					"[orange]You need a valid reason to kick the player. Add a reason after the player name."
				)
			else
				local name = args[1]
				local found
				if #name > 1 and string.sub(name, 1, 1) == "#" and Strings.canParseInt(string.sub(name, 2)) then
					local id = Strings.parseInt(string.sub(name, 2))
					found = Groups.player:find(function(p)
						return p.id == id
					end)
				else
					found = Groups.player:find(function(p)
						return JavaString.equalsIgnoreCase(p.name, name)
					end)
				end

				if found ~= nil then
					if rawequal(found, player) then
						player:sendMessage("[scarlet]You can't vote to kick yourself.")
					elseif found.admin then
						player:sendMessage("[scarlet]Did you really expect to be able to kick an admin?")
					elseif found:isLocal() then
						player:sendMessage("[scarlet]Local players cannot be kicked.")
					elseif found.team ~= player.team then
						player:sendMessage("[scarlet]Only players on your team can be kicked.")
					else
						local vtime = cooldowns:getProv(player:uuid(), function()
							return Timekeeper.ofSeconds(NetServer.voteCooldown)
						end)

						if not vtime:get() then
							player:sendMessage(
								`[scarlet]You must wait {Num.idiv(NetServer.voteCooldown, 60)} minutes between votekicks.`
							)
							return
						end

						local session = NetServer.VoteSession.new(self, found)
						session:vote(player, 1)
						Call.sendMessage(Strings.format("[lightgray]Reason:[orange] @[lightgray].", { args[2] }))
						vtime:reset()
						self.currentlyKicking = session
					end
				else
					player:sendMessage(`[scarlet]No player [orange]'{name}'[scarlet] found.`)
				end
			end
		end
	)

	clientCommands:register(
		"vote",
		"<y/n/c>",
		"Vote to kick the current player. Admins can cancel the voting with 'c'.",
		function(arg, player)
			local currentlyKicking = self.currentlyKicking
			if currentlyKicking == nil then
				player:sendMessage("[scarlet]Nobody is being voted on.")
				return
			end

			if player.admin and JavaString.equalsIgnoreCase(arg[1], "c") then
				Call.sendMessage(
					Strings.format("[lightgray]Vote canceled by admin[orange] @[lightgray].", { player.name })
				)
				currentlyKicking.task:cancel()
				self.currentlyKicking = nil
				return
			end

			if player:isLocal() then
				player:sendMessage("[scarlet]Local players can't vote. Kick the player yourself instead.")
				return
			end

			local lower = JavaString.toLowerCase(arg[1])
			local sign = if lower == "y" or lower == "yes" then 1 elseif lower == "n" or lower == "no" then -1 else 0

			-- hosts can vote all they want
			if
				currentlyKicking.voted:get(player:uuid(), 2) == sign
				or currentlyKicking.voted:get(self.admins:getInfo(player:uuid()).lastIP, 2) == sign
			then
				player:sendMessage(Strings.format("[scarlet]You've already voted @. Sit down.", { lower }))
				return
			end

			if rawequal(currentlyKicking.target, player) then
				player:sendMessage("[scarlet]You can't vote on your own trial.")
				return
			end

			if currentlyKicking.target.team ~= player.team then
				player:sendMessage("[scarlet]You can't vote for other teams.")
				return
			end

			if sign == 0 then
				player:sendMessage("[scarlet]Vote either 'y' (yes) or 'n' (no).")
				return
			end

			currentlyKicking:vote(player, sign)
		end
	)

	clientCommands:register("sync", "Re-synchronize world state.", function(_args, player)
		if player:isLocal() then
			player:sendMessage("[scarlet]Re-synchronizing as the host is pointless.")
		else
			if Time.timeSinceMillis(player:getInfo().lastSyncTime) < 1000 * 5 then
				player:sendMessage("[scarlet]You may only /sync every 5 seconds.")
				return
			end

			player:getInfo().lastSyncTime = Time.millis()
			Call.worldDataBegin(player.con)
			Vars.netServer:sendWorldData(player)
		end
	end)
end

function NetServer.votesRequired(_self: NetServer): number
	return 2 + (if Groups.player:size() > 4 then 1 else 0)
end

function NetServer.assignTeam(self: NetServer, current: any, players: any?): any
	return self.assigner(current, players or Groups.player)
end

function NetServer.sendAssetRequirements(_self: NetServer, player: any)
	local stream = ByteArrayOutputStream.new()
	NetworkIO.writeRequiredAssets(FastDeflaterOutputStream.new(stream), Vars.state.data:getAllExternalAssets())
	player.con:sendStreamAsync(Packets.AssetRequirementStream, stream:toByteArray())
end

function NetServer.sendWorldData(_self: NetServer, player: any)
	local stream = ByteArrayOutputStream.new()
	NetworkIO.writeWorld(player, FastDeflaterOutputStream.new(stream))
	player.con:sendStream(Packets.WorldStream, stream:toByteArray())

	Log.debug(
		"Packed @ of world data to @ (@ / @)",
		{ Strings.formatByteCount(0, stream:size()), player.name, player.con.address, player:uuid() }
	)
end

-- sendTexture(con, name, pngData) streams a texture to a single connected client, sendTexture(name, pngData) to every one.
-- Make sure to call removeTexture when the image is no longer needed to prevent resource leaks.
function NetServer.sendTexture(_self: NetServer, a: any, b: any, c: buffer?)
	local stream = ByteArrayOutputStream.new()
	if c ~= nil then
		NetworkIO.packTexture(stream, b, c)
		a:sendStreamAsync(Packets.TextureStream, stream:toByteArray())
	else
		NetworkIO.packTexture(stream, a, b)
		for _, con in Vars.net:getConnections() do
			con:sendStreamAsync(Packets.TextureStream, stream:toByteArray())
		end
	end
end

-- removeTexture(con, name) removes a texture previously sent from a single client, removeTexture(name) from every one. If
-- called while the texture is in use, it will be replaced with a black rectangle. Do not do this.
function NetServer.removeTexture(self: NetServer, a: any, b: string?)
	if b ~= nil then
		self:sendTexture(a, b, buffer.create(0))
	else
		self:sendTexture(a, buffer.create(0))
	end
end

function NetServer.addPacketHandler(self: NetServer, type_: string, handler: (any, string) -> ())
	self:getPacketHandlers(type_):add(handler)
end

function NetServer.getPacketHandlers(self: NetServer, type_: string): Seq.Seq
	return self.customPacketHandlers:getProv(type_, Seq.new)
end

function NetServer.addBinaryPacketHandler(self: NetServer, type_: string, handler: (any, buffer) -> ())
	self:getBinaryPacketHandlers(type_):add(handler)
end

function NetServer.getBinaryPacketHandlers(self: NetServer, type_: string): Seq.Seq
	return self.customBinaryPacketHandlers:getProv(type_, Seq.new)
end

function NetServer.addLogicDataHandler(self: NetServer, type_: string, handler: (any, any) -> ())
	self.logicClientDataHandlers:getProv(type_, Seq.new):add(handler)
end

function NetServer.onDisconnect(player: any, reason: string)
	-- singleplayer multiplayer weirdness
	if player.con == nil then
		player:remove()
		return
	end

	if not player.con.hasDisconnected then
		if player.con.hasConnected then
			Events.fire(EventType.PlayerLeave.new(player))
			if Config.showConnectMessages:bool() then
				Call.sendMessage(`[accent]{player.name}[accent] has disconnected.`)
			end
			Call.playerDisconnect(player.id)
		end

		local message = Strings.format(
			"&lb@&fi&lk has disconnected. [&lb@&fi&lk] (@)",
			{ player:plainName(), player:uuid(), reason }
		)
		if Config.showConnectMessages:bool() then
			Log.info(message)
		end
	end

	-- force despawn the player unit upon disconnection in case the game is paused
	local u = player.unit
	if u ~= nil and u.spawnedByCore and not u.dead then
		Call.unitDespawn(u)
	end

	player:remove()
	player.con.hasDisconnected = true
end

-- these functions are for debugging only, and will be removed!

function NetServer.requestDebugStatus(player: any)
	local flags = bit32.bor(
		if player.con.hasDisconnected then 1 else 0,
		if player.con.hasConnected then 2 else 0,
		if player:isAdded() then 4 else 0,
		if player.con.hasBegunConnecting then 8 else 0
	)

	Call.debugStatusClient(player.con, flags, player.con.lastReceivedClientSnapshot)
	Call.debugStatusClientUnreliable(player.con, flags, player.con.lastReceivedClientSnapshot)
end

local function logClientStatus(reliable: boolean, value: number, lastClientSnapshot: number)
	Log.info(
		"@ Debug status received. disconnected = @, connected = @, added = @, begunConnecting = @ lastClientSnapshot = @",
		{
			if reliable then "[RELIABLE]" else "[UNRELIABLE]",
			bit32.btest(value, 1),
			bit32.btest(value, 2),
			bit32.btest(value, 4),
			bit32.btest(value, 8),
			lastClientSnapshot,
		} :: { any }
	)
end

function NetServer.debugStatusClient(value: number, lastClientSnapshot: number)
	logClientStatus(true, value, lastClientSnapshot)
end

function NetServer.debugStatusClientUnreliable(value: number, lastClientSnapshot: number)
	logClientStatus(false, value, lastClientSnapshot)
end

local function handle(handlers: ObjectMap.ObjectMap, player: any, type_: string, contents: any)
	local all = handlers:get(type_)
	if all ~= nil then
		for _, handler in all do
			handler(player, contents)
		end
	end
end

function NetServer.serverPacketReliable(player: any, type_: string, contents: string)
	handle(Vars.netServer.customPacketHandlers, player, type_, contents)
end

NetServer.serverPacketUnreliable = NetServer.serverPacketReliable

function NetServer.serverBinaryPacketReliable(player: any, type_: string, contents: buffer)
	handle(Vars.netServer.customBinaryPacketHandlers, player, type_, contents)
end

NetServer.serverBinaryPacketUnreliable = NetServer.serverBinaryPacketReliable

function NetServer.clientLogicDataReliable(player: any, channel: string, value: any)
	handle(Vars.netServer.logicClientDataHandlers, player, channel, value)
end

NetServer.clientLogicDataUnreliable = NetServer.clientLogicDataReliable

-- A block snapshot of one building.
local function writeBuilding(build: any): buffer
	local netServer = Vars.netServer
	netServer.syncStream:reset()
	netServer.dataStreamWrites:i(build:pos())
	netServer.dataStreamWrites:s(build.block.id)
	build:writeSync(netServer.dataStreamWrites)
	local bytes = netServer.syncStream:toByteArray()
	netServer.syncStream:reset()
	return bytes
end

function NetServer.syncBuilding(build: any?)
	if build ~= nil then
		Call.blockSnapshot(1, writeBuilding(build))
	end
end

function NetServer.requestBlockSnapshot(player: any, pos: number)
	local build = Vars.world:build(pos)
	if build ~= nil and build.team == player.team then
		Call.blockSnapshot(player.con, 1, writeBuilding(build))
	end
end

-- sent from the client to the server in batches with the same incrementing groupId
function NetServer.clientPlanSnapshot(player: any?, groupId: number, plans: any?)
	if player ~= nil then
		player:handlePreviewPlans(groupId, plans)
	end
end

-- sent from the server to the client in batches with the same incrementing groupId
NetServer.clientPlanSnapshotReceived = NetServer.clientPlanSnapshot

-- Whether a client's plan needs doing and may be: one the server rejects is dropped from the client's queue.
local function allowsPlan(player: any, con: any, plan: any): boolean
	local tile = Vars.world:tile(plan.x, plan.y)
	if tile == nil or (not plan.breaking and plan.block == nil) then
		return false
	end
	if tile.build ~= nil then
		Idle.settled(tile.build)
	end
	-- auto-skip done requests
	if plan.breaking and tile:block() == Blocks.air then
		return false
	elseif
		not plan.breaking
		and tile:block() == plan.block
		and tile:team() ~= Team.derelict
		and (not plan.block.rotate or (tile.build ~= nil and tile.build.rotation == plan.rotation))
	then
		return false
	elseif
		-- check if request was recently rejected, and skip it if so
		con.rejectedRequests:containsBoolf(function(r: any): boolean
			return r.breaking == plan.breaking and r.x == plan.x and r.y == plan.y
		end)
	then
		return false
	elseif
		-- make sure request is allowed by the server
		not Vars.netServer.admins:allowAction(
			player,
			if plan.breaking then ActionType.breakBlock else ActionType.placeBlock,
			tile,
			function(action: any)
				action.block = plan.block
				action.rotation = plan.rotation
				action.config = plan.config
			end
		)
	then
		-- Ours: what only has to wait stays in the player's queue, and is asked about again with the next snapshot.
		local waits = Vars.netServer.admins.planWaits
		if waits ~= nil and waits(player, tile, plan) then
			return false
		end
		-- force the player to remove this request if that's not the case
		Call.removeQueueBlock(player.con, plan.x, plan.y, plan.breaking)
		con.rejectedRequests:add(plan)
		return false
	end
	return true
end

-- A float a client sent, or 0 if it is none.
local function valid(value: number): number
	return if value ~= value or value == math.huge or value == -math.huge then 0 else value
end

function NetServer.clientSnapshot(
	player: any,
	snapshotID: number,
	unitID: number,
	dead: boolean,
	x: number,
	y: number,
	pointerX: number,
	pointerY: number,
	rotation: number,
	baseRotation: number,
	xVelocity: number,
	yVelocity: number,
	mining: any?,
	boosting: boolean,
	shooting: boolean,
	chatting: boolean,
	building: boolean,
	selectedBlock: any?,
	selectedRotation: number,
	plans: any?,
	viewX: number,
	viewY: number,
	viewWidth: number,
	viewHeight: number
)
	local con = player.con
	if con == nil or snapshotID < con.lastReceivedClientSnapshot then
		return
	end

	-- validate coordinates just in case
	x, y = valid(x), valid(y)
	xVelocity, yVelocity = valid(xVelocity), valid(yVelocity)
	pointerX, pointerY = valid(pointerX), valid(pointerY)
	rotation, baseRotation = valid(rotation), valid(baseRotation)

	local verifyPosition = Vars.netServer.admins:isStrict() and Vars.headless

	if con.lastReceivedClientTime == 0 then
		con.lastReceivedClientTime = Time.millis() - 16
	end

	con.viewX = viewX
	con.viewY = viewY
	con.viewWidth = viewWidth
	con.viewHeight = viewHeight

	local unit = player.unit
	local isMech = unit ~= nil and EntityProcess.is(unit, "MechComp")

	-- disable shooting when a mech flies
	if not player:dead() and unit:isFlying() and isMech then
		shooting = false
	end

	if not player:dead() and (unit.type.flying or not unit.type.canBoost) then
		boosting = false
	end

	player.mouseX = pointerX
	player.mouseY = pointerY
	player.typing = chatting
	player.shooting = shooting
	player.boosting = boosting
	player.selectedBlock = selectedBlock
	player.selectedRotation = selectedRotation

	if player:isBuilder() then
		unit:clearBuilding()
		unit.updateBuilding = building

		if plans ~= nil then
			for _, plan in plans do
				if plan ~= nil and allowsPlan(player, con, plan) then
					player.unit.plans:addLast(plan)
				end
			end
		end
	end

	con.rejectedRequests:clear()

	if not player:dead() then
		unit:controlWeapons(shooting, shooting)
		unit:aim(pointerX, pointerY, true)
		unit.mineTile = mining

		local elapsed = math.min(Time.timeSinceMillis(con.lastReceivedClientTime), 1500)
		if con.spareTime ~= nil then
			elapsed = math.min(elapsed + con.spareTime, 1500)
			con.spareTime = elapsed
		end
		local maxSpeed = unit:speed()

		local maxMove = f32(f32(f32(f32(elapsed / 1000) * 60) * maxSpeed) * f32(1.1))

		-- ignore the position if the player thinks they're dead, or the unit is wrong
		local ignorePosition = dead or unit.id ~= unitID
		local newx, newy = unit.x, unit.y

		if not ignorePosition then
			unit.vel:set(xVelocity, yVelocity):limit(maxSpeed)

			vector:set(x, y):sub(unit)
			vector:limit(maxMove)

			local prevx, prevy = unit.x, unit.y
			if not unit:isFlying() then
				unit:move(vector.x, vector.y)
			else
				unit:trns(vector.x, vector.y)
			end

			newx = unit.x
			newy = unit.y

			if con.spareTime ~= nil and maxMove > 0 then
				con.spareTime = elapsed * (1 - math.min(vector:len() / maxMove, 1))
			end

			if not verifyPosition then
				unit:set(prevx, prevy)
				newx = x
				newy = y
			elseif not Mathf.within(x, y, newx, newy, correctDist) then
				Call.setPosition(player.con, newx, newy) -- teleport and correct position when necessary
			end
		end

		-- write sync data to the buffer: the position and rotations, in the order the unit's class reads them
		fbuffer.read = 0
		if isMech then
			fbuffer[1], fbuffer[2], fbuffer[3], fbuffer[4] = baseRotation, rotation, newx, newy
		else
			fbuffer[1], fbuffer[2], fbuffer[3] = rotation, newx, newy
		end

		-- read sync data so it can be used for interpolation for the server
		unit:readSyncManual(fbuffer)
	else
		player.x = x
		player.y = y
	end

	con.lastReceivedClientSnapshot = snapshotID
	con.lastReceivedClientTime = Time.millis()
end

function NetServer.adminRequest(player: any, other: any?, action: any, params: any)
	if not player.admin and not player:isLocal() then
		Log.warn(
			"ACCESS DENIED: Player @ / @ attempted to perform admin action '@' on '@' without proper security access.",
			{
				player:plainName(),
				if player.con == nil then "null" else player.con.address,
				action.name,
				if other == nil then "null" else other:plainName(),
			}
		)
		return
	end

	if other == nil or ((other.admin and not player:isLocal()) and not rawequal(other, player)) then
		Log.warn(
			"@ &fi&lk[&lb@&fi&lk]&fb attempted to perform admin action on nonexistant or admin player.",
			{ player:plainName(), player:uuid() }
		)
		return
	end

	Events.fire(EventType.AdminRequestEvent.new(player, other, action))

	if action == AdminAction.wave then
		-- no verification is done, so admins can hypothetically spam waves
		-- not a real issue, because server owners may want to do just that
		Vars.logic:skipWave()
		Log.info("&lc@ &fi&lk[&lb@&fi&lk]&fb has skipped the wave.", { player:plainName(), player:uuid() })
	elseif action == AdminAction.ban then
		Vars.netServer.admins:banPlayerID(other.con.uuid)
		Vars.netServer.admins:banPlayerIP(other.con.address)
		other:kick(KickReason.banned)
		Log.info(
			"&lc@ &fi&lk[&lb@&fi&lk]&fb has banned @ &fi&lk[&lb@&fi&lk]&fb.",
			{ player:plainName(), player:uuid(), other:plainName(), other:uuid() }
		)
	elseif action == AdminAction.kick then
		other:kick(KickReason.kick)
		Log.info(
			"&lc@ &fi&lk[&lb@&fi&lk]&fb has kicked @ &fi&lk[&lb@&fi&lk]&fb.",
			{ player:plainName(), player:uuid(), other:plainName(), other:uuid() }
		)
	elseif action == AdminAction.trace then
		local stats = Vars.netServer.admins:getInfo(other:uuid())
		local info = Administration.TraceInfo.new(
			other.con.address,
			other:uuid(),
			other.locale,
			other.con.modclient,
			other.con.mobile,
			stats.timesJoined,
			stats.timesKicked,
			stats.ips:toArray(),
			stats.names:toArray()
		)
		if player.con ~= nil then
			Call.traceInfo(player.con, other, info)
		else
			NetClient.traceInfo(other, info)
		end
	elseif action == AdminAction.switchTeam then
		if type(params) == "table" and getmetatable(params) == (Team :: any) then
			other:setTeam(params)
		end
	end
end

function NetServer.requestWorld(player: any)
	local con = player.con
	if not con.hasBegunConnecting or con.determiningAssets or not con.receivingAssets or con.hasConnected then
		return
	end

	con.receivingAssets = false
	Vars.netServer:sendWorldData(player)
end

function NetServer.requestAssets(player: any, ids: { number })
	local con = player.con
	if not con.hasBegunConnecting or not con.determiningAssets or con.receivingAssets or con.hasConnected then
		return
	end

	con.determiningAssets = false
	con.receivingAssets = true

	if #ids == 0 then -- no assets required, all cached
		con.receivingAssets = false
		Vars.netServer:sendWorldData(player)
	else
		local res = Seq.new()
		local allAssets = Vars.state.data:getAllExternalAssets()
		local requestedIds = Bits.new(allAssets.size)
		for _, id in ids do
			if id >= allAssets.size or id < 0 or requestedIds:get(id) then
				continue
			end
			requestedIds:set(id)
			res:add(allAssets:get(id))
		end

		local ok, thrown = pcall(function()
			local stream = ByteArrayOutputStream.new()
			NetworkIO.writeAssets(stream, res)

			Log.debug(
				"Packed @ of asset data to @ (@ / @)",
				{ Strings.formatByteCount(0, stream:size()), player.name, con.address, player:uuid() }
			)

			con:sendStreamAsync(Packets.AssetStream, stream:toByteArray())
		end)
		if not ok then
			Log.errThrowable(Throwable.of(thrown))
		end
	end
end

function NetServer.connectConfirm(player: any)
	if player.con.kicked then
		return
	end

	player:add()

	Events.fire(EventType.PlayerConnectionConfirmed.new(player))

	if player.con == nil or player.con.hasConnected then
		return
	end

	player.con.hasConnected = true

	if Config.showConnectMessages:bool() then
		Call.sendMessage(`[accent]{player.name}[accent] has connected.`)
		local message =
			Strings.format("&lb@&fi&lk has connected. &fi&lk[&lb@&fi&lk]", { player:plainName(), player:uuid() })
		Log.info(message)
	end

	if not JavaString.equalsIgnoreCase(Config.motd:string(), "off") then
		player:sendMessage(Config.motd:string())
	end

	Events.fire(EventType.PlayerJoin.new(player))

	-- plugins may have kicked the player immediately in PlayerJoinEvent, so don't respawn if that happens
	if not player.con.kicked then
		-- instantly respawn the player upon connection, even if the game is paused
		player.deathTimer = deathDelay
		player:update()
	end
end

function NetServer.isWaitingForPlayers(_self: NetServer): boolean
	local state = Vars.state
	if state:is(State.menu) then
		return false
	end
	if state.rules.pvp and not state.gameOver then
		local used = 0
		for _, t in state.teams:getActive() do
			if Groups.player:count(function(p)
				return p.team == t.team
			end) > 0 then
				used += 1
			end
		end
		return used < 2
	end
	return false
end

function NetServer.update(self: NetServer)
	local state = Vars.state
	if not Vars.headless and not self.closing and Vars.net:server() and state:isMenu() then
		self.closing = true
		Vars.ui.loadfrag:show("@server.closing")
		Time.runTask(5, function()
			Vars.net:closeServer()
			Vars.ui.loadfrag:hide()
			self.closing = false
		end)
	end

	if state:isGame() and Vars.net:server() then
		if state.rules.pvp and state.rules.pvpAutoPause then
			local waiting, paused = self:isWaitingForPlayers(), state:isPaused()
			if waiting ~= paused then
				if waiting then
					-- is now waiting, enable pausing, flag it correctly
					self.pvpAutoPaused = true
					state:set(State.paused)
				elseif self.pvpAutoPaused then
					-- no longer waiting, stop pausing
					state:set(State.playing)
					self.pvpAutoPaused = false
				end
			end
		end

		self:sync()
	end
end

-- Queues a building health update. This will be sent in a Call.buildHealthUpdate packet later.
function NetServer.buildHealthUpdate(self: NetServer, build: any)
	self.buildHealthChanged:add(build:pos())
end

-- Should only be used on the headless backend.
function NetServer.openServer(_self: NetServer)
	local port = Config.port:num()
	local ok, thrown: any = pcall(function()
		Vars.net:host(port)
		Log.info("Opened a server on port @.", { port })
	end)
	if ok then
		return
	end
	local class = if type(thrown) == "table" then thrown.className else nil
	if class == "java.net.BindException" then
		Log.err(
			`Unable to host: Port {port} already in use! Make sure no other servers are running on the same port in your network.`
		)
	elseif Throwable.isIOException(thrown) then
		Log.errThrowable(thrown)
	else
		error(thrown, 0)
	end
	Vars.state:set(State.menu)
end

function NetServer.kickAll(_self: NetServer, reason: Packets.KickReason)
	for _, con in Vars.net:getConnections() do
		con:kick(reason)
	end
end

-- Sends a block snapshot to all players.
function NetServer.writeBlockSnapshots(self: NetServer)
	local syncStream, dataStream = self.syncStream, self.dataStream
	syncStream:reset()

	local sent = 0
	for _, team in Vars.state.teams.present do
		for _, build in Vars.indexer:getFlagged(team.team, BlockFlag.synced) do
			sent += 1

			dataStream:writeInt(build:pos())
			dataStream:writeShort(build.block.id)
			build:writeSync(self.dataStreamWrites)

			if syncStream:size() > maxSnapshotSize then
				Call.blockSnapshot(sent, syncStream:toByteArray())
				sent = 0
				syncStream:reset()
			end
		end
	end

	if sent > 0 then
		Call.blockSnapshot(sent, syncStream:toByteArray())
	end
end

function NetServer.writeStateSnapshot(self: NetServer)
	local state, dataStream = Vars.state, self.dataStream
	-- (byte)
	local tps = (math.min(Core.graphics:getFramesPerSecond(), 255) + 128) % 256 - 128
	self.syncStream:reset()
	local activeTeams = state.teams.present:count(function(t)
		return t.cores.size > 0
	end)

	dataStream:writeByte(activeTeams)

	-- block data isn't important, just send the items for each team, they're synced across cores
	for _, data in state.teams.present do
		if data.cores.size > 0 then
			dataStream:writeByte(data.team.id)
			data.cores:first().items:write(self.dataStreamWrites)
		end
	end

	local rand = GlobalVars.rand
	Call.stateSnapshot(
		state.wavetime,
		state.wave,
		state.enemies,
		state:isPaused(),
		state.gameOver,
		Vars.universe:seconds(),
		tps,
		{ rand.seed0hi, rand.seed0lo },
		{ rand.seed1hi, rand.seed1lo },
		self.syncStream:toByteArray()
	)
end

-- Writes the entities as snapshots of about maxSnapshotSize, each given to send as (amount, data).
local function writeEntities(self: NetServer, entities: any, send: (number, buffer) -> (), hidden: ((any) -> boolean)?)
	local syncStream = self.syncStream
	syncStream:reset()

	local sent = 0

	for _, entity in entities do
		if hidden ~= nil and hidden(entity) then
			continue
		end

		self:writeEntity(entity, self.dataStream)

		sent += 1

		if syncStream:size() > maxSnapshotSize then
			send(sent, syncStream:toByteArray())
			sent = 0
			syncStream:reset()
		end
	end

	if sent > 0 then
		send(sent, syncStream:toByteArray())
	end
end

-- Does not check isSyncHidden. Call this if no entities are hidden.
function NetServer.writeEntitySnapshotsAll(self: NetServer)
	writeEntities(self, Groups.sync, function(amount, data)
		Call.entitySnapshot(amount, data)
	end)
end

-- Checks isSyncHidden for only one player per team. Called if FoW is enabled.
function NetServer.writeEntitySnapshotsTeam(self: NetServer, team: any, players: Seq.Seq)
	local hiddenIds = IntSeq.new()
	local connections = {}

	for i = 0, players.size - 1 do
		-- player.con must not be null here (the players seq must ONLY contain non-local connected clients)
		connections[i + 1] = players:get(i).con
	end

	writeEntities(self, Groups.sync, function(amount, data)
		self:sendEntitySnapshots(connections, amount, data)
	end, function(entity)
		if entity:isSyncHidden(team) then
			hiddenIds:add(entity.id)
			return true
		end
		return false
	end)

	if hiddenIds.size > 0 then
		Vars.net:send({ call = "hiddenSnapshot", ids = hiddenIds }, connections, false)
	end
end

function NetServer.sendEntitySnapshots(_self: NetServer, connections: { any }, amount: number, data: buffer)
	Vars.net:send({ call = "entitySnapshot", amount = amount, data = data }, connections, false)
end

-- Writes a custom snapshot containing player-local entities; this is for entities other players don't see.
function NetServer.writeCustomEntitySnapshot(self: NetServer, player: any, entities: any)
	writeEntities(self, entities, function(amount, data)
		Call.entitySnapshot(player.con, amount, data)
	end)
end

function NetServer.writeEntity(self: NetServer, entity: any, dataStream: any)
	dataStream:writeInt(entity.id)
	dataStream:writeByte(bit32.band(entity:classId(), 0xFF))
	entity:beforeWrite()
	entity:writeSync(self.dataStreamWrites)
end

function NetServer.fixName(self: NetServer, name: string): string
	name = string.gsub(string.gsub(JavaString.trim(name), "\n", ""), "\t", "")
	if name == "[" or name == "]" then
		return ""
	end

	-- Every char this looks for is one byte, so a byte's index does for a char's.
	local i = 1
	while i <= #name do
		if
			string.sub(name, i, i) == "["
			and i ~= #name
			and string.sub(name, i + 1, i + 1) ~= "["
			and (i == 1 or string.sub(name, i - 1, i - 1) ~= "[")
		then
			name = string.sub(name, 1, i - 1) .. self:checkColor(string.sub(name, i))
		end
		i += 1
	end

	-- As many chars as fit: the last one may pass the limit.
	local chars, length = JavaString.toChars(name)
	local size, count = 0, 0
	while count < length and size < Vars.maxNameLength do
		local char = buffer.readu16(chars, 2 * count)
		count += 1
		if char >= 0xdc00 and char <= 0xdfff then
			-- The half before it was one byte, a "?".
			local high = if count > 1 then buffer.readu16(chars, 2 * (count - 2)) else 0
			size += if high >= 0xd800 and high <= 0xdbff then 3 else 1
		elseif char < 0x80 or (char >= 0xd800 and char <= 0xdbff) then
			size += 1
		else
			size += if char < 0x800 then 2 else 3
		end
	end
	return JavaString.fromChars(chars, 0, count)
end

local function toUpperCase(s: string): string
	local chars, length = JavaString.toChars(s, buffer.create(2 * #s))
	for i = 0, length - 1 do
		buffer.writeu16(chars, 2 * i, Character.toUpperCase(buffer.readu16(chars, 2 * i)))
	end
	return JavaString.fromChars(chars, 0, length)
end

-- The text without the color tag it starts with, if that color isn't opaque.
function NetServer.checkColor(_self: NetServer, str: string): string
	for i = 2, #str do
		if string.sub(str, i, i) == "]" then
			local color = string.sub(str, 2, i - 1)

			local named = Colors.get(JavaString.toLowerCase(color)) or Colors.get(toUpperCase(color))
			if named == nil then
				local ok, parsed = pcall(Color.valueOf, color)
				if not ok then
					return str
				end
				named = parsed :: any
			end
			if (named :: Color.Color).a < 1 then
				return string.sub(str, i + 1)
			end
		end
	end
	return str
end

local function clientPlanSnapshotSend(player: any, groupId: number, plans: any?)
	-- only send to others of the same team
	for _, other in player.team:data().players do
		if not rawequal(other, player) and not other:isLocal() and other.con ~= nil and other.con:isConnected() then
			Call.clientPlanSnapshotReceived(other.con, player, groupId, plans)
		end
	end
	local watchersOf = Vars.netServer.watchersOf
	if watchersOf ~= nil then
		for _, con in watchersOf(player.team) do
			Call.clientPlanSnapshotReceived(con, player, groupId, plans)
		end
	end
end

-- The plans from this index on, that many, as a packet's.
local function plansOut(plans: Seq.Seq, from: number, len: number): any
	local out = TypeIO.ClientBuildPlans.new()
	out:addAll(plans, from, len)
	return out
end

function NetServer.sync(self: NetServer)
	local interval = Config.snapshotInterval:num()
	Groups.player:each(function(p)
		return not p:isLocal()
	end, function(player)
		if player.con == nil or not player.con:isConnected() then
			NetServer.onDisconnect(player, "disappeared")
		end
	end)

	if Time.timeSinceMillis(self.snapshotSyncTime) >= interval then
		self.snapshotSyncTime = Time.millis()

		self:writeStateSnapshot()

		if Vars.state.rules.fog then
			-- Serialize by teams
			for id = 0, 255 do -- Not Teams.active, because players can be on inactive teams
				local team = Team.get(id)
				self.playersToSend:selectFrom(team:data().players, function(p)
					return not p:isLocal() and p.con.hasConnected
				end)
				if not self.playersToSend:isEmpty() then
					self:writeEntitySnapshotsTeam(team, self.playersToSend)
				end
			end
		else
			-- Serialize once for all players
			self:writeEntitySnapshotsAll()
		end

		-- write custom player-specific entities (usually labels)
		for _, player in Groups.player do
			if player.con ~= nil and player.con.hasConnected and player.con.localEntities.size > 0 then
				self:writeCustomEntitySnapshot(player, player.con.localEntities)
			end
		end
	end

	local anyone = Groups.player:size() > 0 or self.watchersOf ~= nil
	if anyone and Core.settings:getBool("blocksync") and blockSyncTime:poll() then
		self:writeBlockSnapshots()
	end

	if anyone and self.buildHealthChanged.size > 0 and healthSyncTime:poll() then
		local healthSeq = IntSeq.new()

		local iter = self.buildHealthChanged:iterator()
		while iter.hasNext do
			local next_ = iter:next()
			local build = Vars.world:build(next_)

			-- pack pos + health into update list
			if build ~= nil then
				healthSeq:add(next_, Num.floatToRawIntBits(build.health))
			end

			-- if size exceeds snapshot limit, send it out and begin building it up again
			if healthSeq.size * 4 >= maxSnapshotSize then
				Call.buildHealthUpdate(healthSeq)
				healthSeq = IntSeq.new()
			end
		end

		-- send any residual health updates
		if healthSeq.size > 0 then
			Call.buildHealthUpdate(healthSeq)
		end

		self.buildHealthChanged:clear()
	end

	if Groups.player:size() > 0 and planPreviewSyncTime:poll() then
		if not Vars.headless then -- update local player's plans so that clients see it
			local player = Vars.player
			player.previewPlansCurrent:clear()
			Vars.control.input:getSyncedPlans(player.previewPlansCurrent)
			player.previewPlansCurrent:truncate(Vars.maxPlayerPreviewPlans)
		end

		Groups.player:each(function(player: any)
			player.lastPreviewPlanGroupServer += 1
			local id = player.lastPreviewPlanGroupServer

			local plans = player:getPreviewPlans()

			if plans:isEmpty() then
				clientPlanSnapshotSend(player, id, nil)
			else
				local size = plans.size
				-- max snapshot size = 800
				-- max reasonable plan size = 12
				-- divide the two to get the size of plan batches
				local chunkSize = 900 // 12

				if size < chunkSize then
					clientPlanSnapshotSend(player, id, plansOut(plans, 0, size))
				else
					for i = 0, size - 1, chunkSize do
						clientPlanSnapshotSend(player, id, plansOut(plans, i, math.min(i + chunkSize, size) - i))
					end
				end
			end
		end)
	end
end

-- A vote to kick a player.
local VoteSession = {}
VoteSession.__index = VoteSession
NetServer.VoteSession = VoteSession

export type VoteSession = any

function VoteSession.new(server: NetServer, target: any): VoteSession
	local self: any =
		setmetatable({ server = server, target = target, voted = ObjectIntMap.new(), votes = 0 }, VoteSession)
	self.task = Timer.schedule(function()
		if not self:checkPass() then
			Call.sendMessage(
				Strings.format(
					"[lightgray]Vote failed. Not enough votes to kick[orange] @[lightgray].",
					{ target.name }
				)
			)
			server.currentlyKicking = nil
			self.task:cancel()
		end
	end, NetServer.voteDuration)
	return self
end

function VoteSession.vote(self: VoteSession, player: any, d: number)
	local admins = self.server.admins
	local lastVote =
		Num.int32(bit32.bor(self.voted:get(player:uuid(), 0), self.voted:get(admins:getInfo(player:uuid()).lastIP, 0)))
	self.votes -= lastVote

	self.votes += d
	self.voted:put(player:uuid(), d)
	self.voted:put(admins:getInfo(player:uuid()).lastIP, d)

	Call.sendMessage(
		Strings.format(
			"[lightgray]@[lightgray] has voted on kicking[orange] @[lightgray].[accent] (@/@)\n[lightgray]Type[orange] /vote <y/n>[] to agree.",
			{ player.name, self.target.name, self.votes, self.server:votesRequired() }
		)
	)

	self:checkPass()
end

function VoteSession.checkPass(self: VoteSession): boolean
	if self.votes >= self.server:votesRequired() then
		local kickDuration = NetServer.kickDuration
		Call.sendMessage(
			Strings.format(
				"[orange]Vote passed.[scarlet] @[orange] will be banned from the server for @ minutes.",
				{ self.target.name, Num.idiv(kickDuration, 60) }
			)
		)
		Groups.player:each(function(p)
			return p:uuid() == self.target:uuid()
		end, function(p)
			p:kick(KickReason.vote, kickDuration * 1000)
		end)
		self.server.currentlyKicking = nil
		self.task:cancel()
		return true
	end
	return false
end

return NetServer
