--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/NetClient.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an asset stream comes whole, with no thread to read it; a block snapshot wakes only what it changes; a new connection forgets the last server's time (Universe).

-- A client's side of a game on a server: it joins, takes the world and what the server says of it, and tells the server
-- what its player does. A host makes one on a client, once Vars.net and Vars.player are there, puts it in Vars.netClient
-- and calls update() each frame. A server runs two of its methods as well: sendMessage, for a chat that its own player
-- sees, and sendChatMessage, for what a player says.
--
-- What it shows is its host's: Vars.ui has loadfrag (show, hide, setButton, setText, showProgressBar, setProgress and
-- snapProgress), chatfrag (addMessage, clearMessages and shown), join (connect, reconnect and hide), traces (show),
-- showErrorMessage, showSmall, showText and showException, each as upstream's. Vars.platform has getUUID, which says who
-- the player is, and updateRPC, and Vars.control has input (isBuilding and getSyncedPlans) and sound (playMusic).
--
-- The translation:
-- - The @Remote methods are static, and gen/Remote runs them. The rest are the instance's.
-- - The field ping shares its name with a method, so it is pingField.
-- - sendMessage(message) and sendMessage(message, unformatted, playersender) are one method, as are kick's and effect's
--   overloads.
-- - A stream comes whole (Packets.Streamable). Java reads assets on a thread as they come in; here once they all have.
-- - A long that is a random state is { hi, lo }. A time is a number.
-- - getUsid's bytes are the host's (NetClient.randomBytes): the core has no unseeded random source.
local Align = require("../arc/util/Align")
local Base64Coder = require("../arc/util/serialization/Base64Coder")
local Call: any = require("../gen/Call")
local CommandHandler = require("../arc/util/CommandHandler")
local Core = require("../arc/Core")
local DataInputStream = require("../java/DataInputStream")
local EntityProcess = require("../entities/EntityProcess")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local GameState = require("./GameState")
local GlobalVars = require("../logic/GlobalVars")
local Groups = require("../gen/Groups")
local IdleSync = require("../entities/IdleSync")
local InflaterInputStream = require("../java/InflaterInputStream")
local IntSet = require("../arc/struct/IntSet")
local ItemModule = require("../world/modules/ItemModule")
local JavaString = require("../java/JavaString")
local JsonReader = require("../arc/util/serialization/JsonReader")
local JsonValue = require("../arc/util/serialization/JsonValue")
local Locale = require("../java/Locale")
local Log = require("../arc/util/Log")
local Long = require("../java/Long")
local Mathf = require("../arc/math/Mathf")
local NetworkIO = require("../net/NetworkIO")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local ObjectMap = require("../arc/struct/ObjectMap")
local Packets = require("../net/Packets")
local Reads = require("../arc/util/io/Reads")
local ReusableByteInStream = require("../arc/util/io/ReusableByteInStream")
local Seq = require("../arc/struct/Seq")
local ShortSeq = require("../arc/struct/ShortSeq")
local Sounds = require("../gen/Sounds")
local Strings = require("../arc/util/Strings")
local Team = require("../game/Team")
local Threads: any = require("../arc/util/Threads")
local Throwable = require("../java/Throwable")
local Time = require("../arc/util/Time")
local Timekeeper = require("../arc/util/Timekeeper")
local ValidateException = require("../net/ValidateException")
local Version = require("./Version")
local lazy = require("../java/lazy")

local f32 = Num.f32
local ResponseType = CommandHandler.ResponseType
local State = GameState.State

local entitySnapshotTimeout = 1000 * 20
local dataTimeout = 60 * 30
local playerSyncTime = Timekeeper.ofMillis(66)
local planSyncTime = Timekeeper.ofSeconds(0.5)
local pingTime = Timekeeper.ofSeconds(1)

local NetClient = {}
NetClient.__index = NetClient

export type NetClient = any

local Vars: any
local function vars(): any
	Vars = Vars or (require :: any)("../Vars")
	return Vars
end

-- These load the content.
local JsonIO = lazy(function(): any
	return (require :: any)("../io/JsonIO")
end)
local EntityMapping = lazy(function(): any
	return (require :: any)("../gen/EntityMapping")
end)
local SoundControl = lazy(function(): any
	return (require :: any)("../audio/SoundControl")
end)
local TypeIO = lazy(function(): any
	return (require :: any)("../io/TypeIO")
end)

-- Java's try and catch(Exception). What isn't ported yet is no exception of the game's.
local function try(run: () -> (), catch: (Throwable.Throwable) -> ())
	local ok, thrown: any = pcall(run :: any)
	if not ok then
		if type(thrown) == "string" and string.find(thrown, "not yet ported", 1, true) ~= nil then
			error(thrown, 0)
		end
		catch(Throwable.of(thrown))
	end
end

local function updateRPC()
	if vars().platform ~= nil then
		Vars.platform:updateRPC()
	end
end

local function connect(self: NetClient, packet: Packets.Connect)
	Log.info("Connecting to server: @", { packet.addressTCP })

	local player, ui = vars().player, Vars.ui
	player.admin = false

	self:reset()
	if Vars.universe ~= nil then
		Vars.universe:forgetNetSeconds()
	end

	-- connection after reset
	if not Vars.net:client() then
		Log.info("Connection canceled.")
		self:disconnectQuietly()
		return
	end

	ui.loadfrag:hide()
	ui.loadfrag:show("@connecting.establish")

	ui.loadfrag:setButton(function()
		ui.loadfrag:hide()
		self:disconnectQuietly()
	end)

	local locale = Core.settings:getString("locale")
	if locale == "default" then
		locale = Locale.getDefault():toString()
	end

	local c = Packets.ConnectPacket.new()
	-- Java's packet writes the game's own as it is sent
	c.version = Version.build
	c.name = player.name
	c.locale = locale
	c.mods = if Vars.mods == nil then Seq.new() else Vars.mods:getModStrings()
	c.mobile = Vars.mobile
	c.versionType = Version.type
	c.color = player.color:rgba()
	c.usid = self:getUsid(packet.addressTCP)
	c.uuid = Vars.platform:getUUID()

	if c.uuid == nil then
		ui:showErrorMessage("@invalidid")
		ui.loadfrag:hide()
		self:disconnectQuietly()
		return
	end

	Vars.net:send(c, true)
end

local function disconnect(self: NetClient, packet: Packets.Disconnect)
	if self.quietReset then
		return
	end

	local player, ui = vars().player, Vars.ui
	self.connecting = false
	Vars.logic:reset()
	updateRPC()
	player.name = Core.settings:getString("name")
	player.color:setInt(Core.settings:getInt("color-0"))

	if self.quiet then
		return
	end

	Time.runTask(3, function()
		ui.loadfrag:hide()
	end)

	if packet.reason ~= nil then
		ui:showSmall(
			if packet.reason == "closed"
				then "@disconnect.closed"
				elseif packet.reason == "timeout" then "@disconnect.timeout"
				else "@disconnect.error",
			"@disconnect.closed"
		)
	else
		ui:showErrorMessage("@disconnect")
	end
end

local function receiveAssetNames(data: Packets.Streamable)
	local required = NetworkIO.readRequiredAssets(InflaterInputStream.new(data.stream))
	local missing = ShortSeq.new()
	for i = 0, required.size - 1 do
		if not vars().assetCache:has(required:get(i)) then
			missing:add(Num.int16(i))
		end
	end
	Log.info("Requesting @ asset(s) from the server.", { missing.size })
	Call.requestAssets(missing:toArray())
end

local function receiveTexture(data: Packets.Streamable)
	try(function()
		local input = DataInputStream.new(data.stream)
		local name = input:readUTF()
		local pngData = buffer.create(input:readInt())
		input:readFully(pngData)
		if not vars().headless then
			-- empty image data means we're removing the texture instead. see NetServer.removeTexture()
			if buffer.len(pngData) == 0 then
				Vars.state.data:removeTexture(name)
			else
				Vars.state.data:addTexture(name, pngData)
			end
		end
	end, function(e)
		if e.className ~= "java.io.EOFException" and e.className ~= "java.io.UTFDataFormatException" then
			error(e, 0)
		end
		Log.errThrowable("Failed to read server texture stream", e)
	end)
end

local function beginStream(data: Packets.StreamBegin)
	local isWorld, isAssets = data.type == Packets.WorldStream, data.type == Packets.AssetStream
	local size = Strings.formatByteCount(Long.fromNumber(data.total))

	if isWorld or isAssets then
		local loadfrag = vars().ui.loadfrag
		loadfrag:showProgressBar()
		loadfrag:setProgress(0)
		loadfrag:snapProgress()
		loadfrag:setText(Core.bundle:format(if isWorld then "receiving.world" else "receiving.assets", { size }))
	end

	if isAssets then
		Log.info("Receiving asset data: @", { size })
	end
end

local function receiveAssets(self: NetClient, data: Packets.Streamable)
	try(function()
		NetworkIO.loadAssets(data.stream)

		-- after receiving assets, tell the server that the client is ready to handle the world
		Core.app:post(function()
			Call.requestWorld()
		end)
	end, function(e)
		Core.app:post(function()
			vars().ui:showException("@receiving.assets.fail", e)
			self:disconnectQuietly()
		end)
	end)
end

-- A number of random bytes that nobody can guess, from the host: the core has only the simulation's own randomness.
-- Not upstream's: Java's new Rand() seeds itself from the machine.
NetClient.randomBytes = nil :: ((number) -> buffer)?
-- Told of an entity before it reads a snapshot, or nil: a host's to say (src/view/FarUnits). Not upstream's.
NetClient.hears = nil :: ((entity: any) -> ())?

function NetClient.new(): NetClient
	-- A Java process has one, and so begins with timers that are due. Here one can come after another, whose date was later.
	for _, timer in { playerSyncTime, planSyncTime, pingTime } do
		timer.lastTime = 0
	end
	local self: any = setmetatable({
		pingField = 0,
		-- Whether the client is currently connecting.
		connecting = false,
		-- If true, no message will be shown on disconnect.
		quiet = false,
		-- If true, no message or reset will be done on disconnect.
		quietReset = false,
		-- Counter for data timeout.
		timeoutTime = 0,
		-- Timestamp for last UDP state snapshot received.
		lastSnapshotTimestamp = 0,
		-- Last sent client snapshot ID.
		lastSent = 0,

		-- List of entities that were removed, and need not be added while syncing.
		removed = IntSet.new(),
		-- Byte stream for reading in snapshots.
		byteStream = ReusableByteInStream.new(),
		-- Packet handlers for custom types of messages.
		customPacketHandlers = ObjectMap.new(),
		-- Packet handlers for custom types of messages, in binary.
		customBinaryPacketHandlers = ObjectMap.new(),
	}, NetClient)
	self.dataStream = DataInputStream.new(self.byteStream)
	self.dataStreamReads = Reads.new(self.dataStream)

	local net = vars().net
	net:handleClient(Packets.Connect, function(packet)
		connect(self, packet)
	end)
	net:handleClient(Packets.Disconnect, function(packet)
		disconnect(self, packet)
	end)
	net:handleClient(Packets.WorldStream, function(data)
		Log.info("Received world data: @", { Strings.formatByteCount(Long.fromNumber(data.size)) })
		NetworkIO.loadWorld(if data.inflated then data.stream else InflaterInputStream.new(data.stream))

		self:finishConnecting()
	end)
	net:handleClient(Packets.AssetRequirementStream, receiveAssetNames)
	net:handleClient(Packets.TextureStream, receiveTexture)
	net:handleClient(Packets.StreamBegin, beginStream)
	net:handleClient(Packets.AssetStream, function(data)
		receiveAssets(self, data)
	end)
	return self
end

function NetClient.addPacketHandler(self: NetClient, type_: string, handler: (string) -> ())
	self:getPacketHandlers(type_):add(handler)
end

function NetClient.getPacketHandlers(self: NetClient, type_: string): Seq.Seq
	return self.customPacketHandlers:getProv(type_, Seq.new)
end

function NetClient.addBinaryPacketHandler(self: NetClient, type_: string, handler: (buffer) -> ())
	self:getBinaryPacketHandlers(type_):add(handler)
end

function NetClient.getBinaryPacketHandlers(self: NetClient, type_: string): Seq.Seq
	return self.customBinaryPacketHandlers:getProv(type_, Seq.new)
end

function NetClient.clientBinaryPacketReliable(type_: string, contents: buffer)
	local arr = vars().netClient.customBinaryPacketHandlers:get(type_)
	if arr ~= nil then
		for _, c in arr do
			c(contents)
		end
	end
end

function NetClient.clientBinaryPacketUnreliable(type_: string, contents: buffer)
	NetClient.clientBinaryPacketReliable(type_, contents)
end

function NetClient.clientPacketReliable(type_: string, contents: string)
	local arr = vars().netClient.customPacketHandlers:get(type_)
	if arr ~= nil then
		for _, c in arr do
			c(contents)
		end
	end
end

function NetClient.clientPacketUnreliable(type_: string, contents: string)
	NetClient.clientPacketReliable(type_, contents)
end

function NetClient.playMusic(musicName: string?, interrupt: boolean)
	if musicName == nil or vars().headless then
		return
	end

	local music = SoundControl().findMusic(musicName)
	Vars.control.sound:playMusic(music, interrupt)
end

function NetClient.sound(sound: any?, volume: number, pitch: number, pan: number)
	if sound == nil or vars().headless then
		return
	end

	sound:play(
		f32(Mathf.clamp(volume, 0, 8) * (Core :: any).audio.sfxVolume),
		Mathf.clamp(pitch, 0, 20),
		pan,
		false,
		false
	)
end

function NetClient.soundAt(sound: any?, x: number, y: number, volume: number, pitch: number)
	if sound == nil or vars().headless then
		return
	end

	sound:at(x, y, Mathf.clamp(pitch, 0, 20), Mathf.clamp(volume, 0, 4))
end

function NetClient.effect(effect: any?, x: number, y: number, rotation: number, color: any, data: any?)
	if effect == nil then
		return
	end

	effect:at(x, y, rotation, color, data)
end

function NetClient.effectReliable(effect: any?, x: number, y: number, rotation: number, color: any)
	NetClient.effect(effect, x, y, rotation, color)
end

-- A message, already formatted, for the chat. With a sender, their raw text shows over their head.
function NetClient.sendMessage(message: string?, unformatted: string?, playersender: any?)
	if vars().ui ~= nil then
		Vars.ui.chatfrag:addMessage(message)
		Sounds.uiChat:play()
	end

	if playersender ~= nil and unformatted ~= nil then
		-- display raw unformatted text above player head
		playersender.lastText = unformatted
		playersender.textFadeTime = 1

		Events.fire(EventType.PlayerChatEvent.new(playersender, unformatted))
	end
end

-- called when a server receives a chat message from a player
function NetClient.sendChatMessage(player: any, message: string?)
	local netServer = vars().netServer
	local con = if player ~= nil then player.con else nil

	-- do not receive chat messages from clients that are too young or not registered
	if
		Vars.net:server()
		and con ~= nil
		and (Time.timeSinceMillis(con.connectTime) < 500 or not con.hasConnected or not player:isAdded())
	then
		return
	end

	local Config = (require :: any)("../net/Administration").Config

	-- detect and kick for foul play
	if con ~= nil and not con.chatRate:allow(2000, Config.chatSpamLimit:num()) then
		con:kick(Packets.KickReason.kick)
		con:blacklist()
		return
	end

	if message == nil then
		return
	end

	if JavaString.length(message) > Vars.maxTextLength then
		error(ValidateException.new(player, "Player has sent a message above the text limit."), 0)
	end

	local text: string? = (string.gsub(message, "\n", ""))

	Events.fire(EventType.PlayerChatEvent.new(player, text))

	-- log commands before they are handled
	local prefix = netServer.clientCommands:getPrefix()
	if string.sub(text :: string, 1, #prefix) == prefix and Config.logCommands:bool() then
		-- log with brackets
		Log.info("<&fi@: @&fr>", { `&lk{player:plainName()}`, `&lw{text}` })
	end

	-- check if it's a command
	local response = netServer.clientCommands:handleMessage(text, player)
	if response.type == ResponseType.noCommand then -- no command to handle
		text = netServer.admins:filterMessage(player, text)
		-- suppress chat message if it's filtered out
		if text == nil then
			return
		end

		-- special case; graphical server needs to see its message
		if not Vars.headless then
			NetClient.sendMessage(netServer.chatFormatter(player, text), text, player)
		end

		-- server console logging
		Log.info("&fi@: @", { `&lc{player:plainName()}`, `&lw{text}` })

		-- invoke event for all clients but also locally
		-- this is required so other clients get the correct name even if they don't know who's sending it yet
		Call.sendMessage(netServer.chatFormatter(player, text), text, player)
	elseif response.type ~= ResponseType.valid then
		-- a command was sent, now get the output
		local out = netServer.invalidHandler(player, response)
		if out ~= nil then
			player:sendMessage(out)
		end
	end
end

function NetClient.connect(ip: string, port: number)
	if not vars().steam and (string.sub(ip, 1, 6) == "steam:" or string.sub(ip, 1, 12) == "steamserver:") then
		return
	end
	Vars.netClient:disconnectQuietly()
	Vars.logic:reset()

	Vars.ui.join:connect(ip, port)
end

function NetClient.ping(player: any, sentAt: any)
	Call.pingResponse(player.con, sentAt)
end

function NetClient.pingResponse(sentAt: number)
	vars().netClient.pingField = Time.timeSinceMillis(sentAt)
end

function NetClient.traceInfo(player: any?, info: any)
	if player ~= nil then
		vars().ui.traces:show(player, info)
	end
end

function NetClient.kick(reason: any)
	local netClient, ui = vars().netClient, Vars.ui
	netClient:disconnectQuietly()
	Vars.logic:reset()

	if type(reason) == "string" then
		ui:showText("@disconnect", reason, Align.left)
		ui.loadfrag:hide()
		return
	end

	if reason == Packets.KickReason.serverRestarting then
		ui.join:reconnect()
		return
	end

	if not reason.quiet then
		local extra = reason:extraText()
		if extra ~= nil then
			ui:showText(reason:toString(), extra)
		else
			ui:showText("@disconnect", reason:toString())
		end
	end
	ui.loadfrag:hide()
end

function NetClient.setRules(rules: any)
	vars().state.rules = rules
end

function NetClient.setRule(rule: string, jsonData: string)
	try(function()
		-- readField searches for the specified value, so create a fake parent for it.
		local parent = JsonValue.new(JsonValue.ValueType.object)
		parent:addChild(rule, JsonReader.new():parse(jsonData))
		JsonIO().json:readField(vars().state.rules, rule, nil, nil, parent)
	end, function(error_)
		Log.errThrowable("Failed to read rule", error_)
	end)
end

-- NOTE: avoid using this, runs into packet/buffer size limitations
function NetClient.setObjectives(executor: any)
	vars().state.rules.objectives = executor
end

function NetClient.clearObjectives()
	vars().state.rules.objectives:clear()
end

function NetClient.completeObjective(index: number)
	local obj = vars().state.rules.objectives:get(index)
	if obj ~= nil then
		obj:done()
	end
end

function NetClient.worldDataBegin()
	Groups.clear()
	local netClient, ui = vars().netClient, Vars.ui
	netClient.removed:clear()
	Vars.logic:reset()
	netClient.connecting = true

	Vars.net:setClientLoaded(false)

	ui.loadfrag:show("@connecting.establish")

	ui.loadfrag:setButton(function()
		ui.loadfrag:hide()

		netClient:disconnectQuietly()
	end)
end

function NetClient.setPosition(x: number, y: number)
	local player = vars().player
	if player:dead() then
		return
	end
	player.unit:set(x, y)
	player:set(x, y)
end

function NetClient.setCameraPosition(x: number, y: number)
	if Core.camera ~= nil then
		Core.camera.position:set(x, y)
	end
end

function NetClient.playerDisconnect(playerid: number)
	if vars().netClient ~= nil then
		Vars.netClient:addRemovedEntity(playerid)
	end
	Groups.player:removeByID(playerid)
end

function NetClient.readSyncEntity(input: any, read: any)
	local id = input:readInt()
	local typeID = input:readUnsignedByte()

	local player, netClient = vars().player, Vars.netClient
	local entity: any = Groups.sync:getByID(id)
	local add, created = false, false

	if entity == nil and id == player.id then
		entity = player
		add = true
	end

	-- entity must not be added yet, so create it
	if entity == nil then
		entity = EntityMapping().mapInt(typeID)()
		entity.id = id
		if not netClient:isEntityUsed(entity.id) then
			add = true
		end
		created = true
	end

	-- read the entity
	if NetClient.hears ~= nil then
		NetClient.hears(entity)
	end
	entity:readSync(read)

	if created then
		-- snap initial starting position
		entity:snapSync()
	end

	if add then
		entity:add()
		netClient:addRemovedEntity(entity.id)
	end
end

function NetClient.entitySnapshot(amount: number, data: buffer)
	try(function()
		local netClient = vars().netClient
		netClient.lastSnapshotTimestamp = Time.millis()
		netClient.byteStream:setBytes(data)

		for _ = 1, amount do
			-- No entity is half read here.
			Threads.slice()
			NetClient.readSyncEntity(netClient.dataStream, netClient.dataStreamReads)
		end
	end, function(e)
		-- don't disconnect, just log it
		Log.errThrowable("Error reading entity snapshot", e)
	end)
end

function NetClient.hiddenSnapshot(ids: any)
	for i = 0, ids.size - 1 do
		local entity = Groups.sync:getByID(ids:get(i))
		if entity ~= nil then
			entity:handleSyncHidden()
		end
	end
end

function NetClient.blockSnapshot(amount: number, data: buffer)
	try(function()
		local netClient = vars().netClient
		netClient.byteStream:setBytes(data)
		local input = netClient.dataStream

		for _ = 1, amount do
			Threads.slice()
			local pos = input:readInt()
			local block = input:readShort()
			local tile = Vars.world:tile(pos)
			if tile == nil or tile.build == nil then
				Log.warn("Missing entity at @. Skipping block snapshot.", { Obj.toString(tile) })
				break
			end
			if tile.build.block.id ~= block then
				Log.warn(
					"Block ID mismatch at @: @ != @. Skipping block snapshot.",
					{ Obj.toString(tile), tile.build.block.id, block }
				)
				break
			end
			-- build.readSync(), but for one that rests and has it all
			IdleSync.read(tile.build, netClient.dataStreamReads, tile.build:version(), netClient.byteStream, data)
		end
	end, function(e)
		Log.errThrowable(e)
	end)
end

function NetClient.stateSnapshot(
	waveTime: number,
	wave: number,
	enemies: number,
	paused: boolean,
	gameOver: boolean,
	timeData: number,
	tps: number,
	rand0: { number },
	rand1: { number },
	coreData: buffer
)
	local state = vars().state
	if wave > state.wave then
		state.wave = wave
		Events.fire(EventType.WaveEvent.new())
		-- What hears of it may reset the game, which makes a new state.
		state = vars().state
	end

	state.gameOver = gameOver
	state.wavetime = waveTime
	state.wave = wave
	state.enemies = enemies
	if not state:isMenu() then
		state:set(if paused then State.paused else State.playing)
	end
	state.serverTps = tps % 256

	-- note that this is far from a guarantee that random state is synced - tiny changes in delta and ping can throw
	-- everything off again. syncing will only make much of a difference when rand() is called infrequently
	local rand = GlobalVars.rand
	rand.seed0hi, rand.seed0lo = rand0[1], rand0[2]
	rand.seed1hi, rand.seed1lo = rand1[1], rand1[2]

	Vars.universe:updateNetSeconds(timeData)

	local netClient = Vars.netClient
	netClient.byteStream:setBytes(coreData)
	local input, reads = netClient.dataStream, netClient.dataStreamReads

	for _ = 1, input:readUnsignedByte() do
		local data = Team.get(input:readUnsignedByte()):data()
		if data.cores:any() then
			data.cores:first().items:read(reads)
		else
			ItemModule.new():read(reads)
		end
	end
end

function NetClient.update(self: NetClient)
	local net: any = vars().net
	if not net:client() then
		return
	end

	if Vars.state:isGame() then
		if not self.connecting then
			self:sync()

			-- timeout if UDP snapshot packets are not received for a while
			if
				self.lastSnapshotTimestamp > 0
				and Time.timeSinceMillis(self.lastSnapshotTimestamp) > entitySnapshotTimeout
			then
				Log.err("Timed out after not received UDP snapshots.")
				self.quiet = true
				Vars.ui:showErrorMessage("@disconnect.snapshottimeout")
				net:disconnect()
				self.lastSnapshotTimestamp = 0
			end
		end
	elseif not self.connecting then
		net:disconnect()
	else -- ...must be connecting
		self.timeoutTime = f32(self.timeoutTime + Time.delta)
		if self.timeoutTime > dataTimeout then
			Log.err("Failed to load data!")
			Vars.ui.loadfrag:hide()
			self.quiet = true
			Vars.ui:showErrorMessage("@disconnect.data")
			net:disconnect()
			self.timeoutTime = 0
		end
	end
end

-- Resets the world data timeout counter.
function NetClient.resetTimeout(self: NetClient)
	self.timeoutTime = 0
end

function NetClient.isConnecting(self: NetClient): boolean
	return self.connecting
end

function NetClient.getPing(self: NetClient): number
	return self.pingField
end

function NetClient.finishConnecting(self: NetClient)
	vars().state:set(State.playing)
	self.connecting = false
	local ui = Vars.ui
	ui.join:hide()
	Vars.net:setClientLoaded(true)
	Core.app:post(function()
		Call.connectConfirm()
	end)
	Time.runTask(40, updateRPC)
	Core.app:post(function()
		ui.loadfrag:hide()
	end)
	self.lastSnapshotTimestamp = Time.millis()
end

function NetClient.reset(self: NetClient)
	vars().net:setClientLoaded(false)
	self.removed:clear()
	self.timeoutTime = 0
	self.connecting = true
	self.quietReset = false
	self.quiet = false
	self.lastSent = 0
	self.lastSnapshotTimestamp = 0

	Groups.clear()
	Vars.ui.chatfrag:clearMessages()
end

function NetClient.beginConnecting(self: NetClient)
	self.connecting = true
end

-- Disconnects, resetting state to the menu.
function NetClient.disconnectQuietly(self: NetClient)
	self.quiet = true
	self.connecting = false
	vars().net:disconnect()
end

-- Disconnects, causing no further changes or reset.
function NetClient.disconnectNoReset(self: NetClient)
	self.quiet, self.quietReset = true, true
	vars().net:disconnect()
end

-- When set, any disconnects will be ignored and no dialogs will be shown.
function NetClient.setQuiet(self: NetClient)
	self.quiet = true
end

function NetClient.clearRemovedEntity(self: NetClient, id: number)
	self.removed:remove(id)
end

function NetClient.addRemovedEntity(self: NetClient, id: number)
	self.removed:add(id)
end

function NetClient.isEntityUsed(self: NetClient, id: number): boolean
	return self.removed:contains(id)
end

local function sendSnapshot(self: NetClient)
	local player = vars().player
	local dead = player:dead()
	local unit = if dead then nil else player.unit
	local camera = Core.camera

	local id = self.lastSent
	self.lastSent = Num.int32(id + 1)
	Call.clientSnapshot(
		id,
		if unit == nil then -1 else unit.id,
		dead,
		if unit == nil then player.x else unit.x,
		if unit == nil then player.y else unit.y,
		if unit == nil then 0 else unit.aimX,
		if unit == nil then 0 else unit.aimY,
		if unit == nil then 0 else unit.rotation,
		if unit ~= nil and EntityProcess.is(unit, "MechComp") then unit.baseRotation else 0,
		if unit == nil then 0 else unit.vel.x,
		if unit == nil then 0 else unit.vel.y,
		if unit == nil then nil else unit.mineTile,
		player.boosting,
		player.shooting,
		Vars.ui.chatfrag:shown(),
		Vars.control.input.isBuilding,
		player.selectedBlock,
		player.selectedRotation,
		if player:isBuilder() and unit ~= nil then unit.plans else nil,
		camera.position.x,
		camera.position.y,
		camera.width,
		camera.height
	)
end

local function sendPlans()
	local player = vars().player
	player.lastPreviewPlanGroup += 1
	local id = player.lastPreviewPlanGroup

	local ClientBuildPlans = TypeIO().ClientBuildPlans
	local plansOut = ClientBuildPlans.new()
	Vars.control.input:getSyncedPlans(plansOut)
	plansOut:truncate(Vars.maxPlayerPreviewPlans)

	if plansOut:isEmpty() then
		Call.clientPlanSnapshot(id, nil)
	else
		local size = plansOut.size
		-- max snapshot size = 800
		-- max reasonable plan size = 12
		-- divide the two to get the size of plan batches
		local chunkSize = 900 // 12

		if size < chunkSize then
			Call.clientPlanSnapshot(id, plansOut)
		else
			for i = 0, size - 1, chunkSize do
				local len = math.min(i + chunkSize, size) - i
				local cb = ClientBuildPlans.new(len)
				for k = i, i + len - 1 do
					cb:add(plansOut:get(k))
				end

				Call.clientPlanSnapshot(id, cb)
			end
		end
	end
end

function NetClient.sync(self: NetClient)
	if playerSyncTime:poll() then
		sendSnapshot(self)
	end

	if pingTime:poll() then
		Call.ping(Time.millis())
	end

	if planSyncTime:poll() then
		sendPlans()
	end
end

function NetClient.getUsid(_self: NetClient, ip: string): string
	-- consistently use the latter part of an IP, if possible
	local slash = string.find(ip, "/", 1, true)
	if slash ~= nil then
		ip = string.sub(ip, slash + 1)
	end

	local known = Core.settings:getString("usid-" .. ip, nil)
	if known ~= nil then
		return known
	end
	-- A server knows its admins by these: one that could be guessed, or that two clients share, would let another in.
	local randomBytes = NetClient.randomBytes
	if randomBytes == nil then
		error("NetClient: a host must give NetClient.randomBytes before it connects", 0)
	end
	local result = Base64Coder.encode(randomBytes(8))
	Core.settings:put("usid-" .. ip, result)
	return result
end

return NetClient
