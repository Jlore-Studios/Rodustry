--!strict
-- Rodustry: original file (GPL-3.0).
-- NetClient against Java's: the scripts of tools/extract/VectorsClient.java, step by step, on a real world, units, players
-- and rules. What the client shows, sends and logs, and what became of the game, are Java's. Then what Java's scripts
-- leave out: the streams of assets, textures and worlds, sounds and effects.
local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local keep = require("../../keep")
local longhex = require("../../longhex")
local Administration = require("../../../src/core/net/Administration")
local Blocks = require("../../../src/core/content/Blocks") :: any
local BuildPlan = require("../../../src/core/entities/units/BuildPlan")
local BundleAsset = require("../../../src/core/mod/data/BundleAsset") :: any
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local CallData = require("../../../src/core/gen/CallData") :: any
local Class = require("../../../src/core/java/Class") :: any
local Core = require("../../../src/core/arc/Core") :: any
local EntityIO = require("../../../src/core/entities/EntityIO")
local Events = require("../../../src/core/arc/Events")
local DataAssetCache = require("../../../src/core/mod/DataAssetCache") :: any
local EventType = require("../../../src/core/game/EventType")
local FastDeflaterOutputStream = require("../../../src/core/arc/util/io/FastDeflaterOutputStream")
local GameState = require("../../../src/core/core/GameState")
local GlobalVars = require("../../../src/core/logic/GlobalVars") :: any
local Groups = require("../../../src/core/gen/Groups") :: any
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local IntSeq = require("../../../src/core/arc/struct/IntSeq")
local JsonIO = require("../../../src/core/io/JsonIO") :: any
local Log = require("../../../src/core/arc/util/Log") :: any
local Logic = require("../../../src/core/core/Logic") :: any
local Long = require("../../../src/core/java/Long")
local MockApplication = require("../../../src/core/arc/mock/MockApplication")
local MockGraphics = require("../../../src/core/arc/mock/MockGraphics")
local MockSettings = require("../../../src/core/arc/mock/MockSettings")
local Net = require("../../../src/core/net/Net")
local NetClient = require("../../../src/core/core/NetClient") :: any
local NetworkIO = require("../../../src/core/net/NetworkIO") :: any
local Num = require("../../../src/core/java/Num")
local Packets = require("../../../src/core/net/Packets") :: any
local Player = require("../../../src/core/entities/Player") :: any
local Remote = require("../../../src/core/gen/Remote")
local Seq = require("../../../src/core/arc/struct/Seq")
local Streams = require("../../../src/core/arc/util/io/Streams")
local Team = require("../../../src/core/game/Team")
local Throwable = require("../../../src/core/java/Throwable")
local Tiles = require("../../../src/core/world/Tiles")
local Time = require("../../../src/core/arc/util/Time") :: any
local Timer = require("../../../src/core/arc/util/Timer")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local Vars = require("../../../src/core/Vars") :: any
local Version = require("../../../src/core/core/Version") :: any

local null = json.null
local SIZE, ME = 24, 1
local WORLD = { "container", "router", "battery", "conveyor", "vault", "duo" }

-- A little past the last test's end, since NetClient's timers are its module's.
local now = 1766000000000

local happened: { any } = {}
local posted: { () -> () } = {}
local synced: { any } = {}
local client: any
local button: () -> () = function() end
local chatting = false
local uuid: string? = nil
local units = 0
local usids = 0

-- What the client talks to --------------------------------------------------------------------------------------------

local function ui(name: string, ...: any)
	local parts = {}
	for i = 1, select("#", ...) do
		parts[i] = tostring((select(i, ...)))
	end
	table.insert(happened, "ui." .. name .. (if #parts == 0 then "" else " " .. table.concat(parts, " | ")))
end

-- A part of the interface that writes down each of its methods it is told to.
local function part(name: string, methods: { string }): any
	local out = {}
	for _, method in methods do
		out[method] = function(_self: any, ...: any)
			ui(name .. method, ...)
		end
	end
	return out
end

local function interface(): any
	local screens = part("", { "showErrorMessage", "showSmall", "showText", "showException" })
	screens.loadfrag =
		part("loadfrag.", { "show", "hide", "setText", "showProgressBar", "setProgress", "snapProgress" })
	function screens.loadfrag.setButton(_: any, listener: () -> ())
		ui("loadfrag.setButton")
		button = listener
	end
	screens.chatfrag = part("chatfrag.", { "addMessage", "clearMessages" })
	function screens.chatfrag.shown(): boolean
		return chatting
	end
	screens.join = part("join.", { "connect", "reconnect", "hide" })
	screens.traces = {
		show = function(_: any, player: any, info: any)
			ui("traces.show", player.name, info.ip)
		end,
	}
	return screens
end

local function find(name: any): any
	return if name == null then nil else Vars.content:block(name)
end

local function plan(p: any): any
	local out = BuildPlan.new(p[1], p[2], p[3], find(p[4]))
	out.breaking = p[5]
	return out
end

local function shown(v: any): any
	if type(v) ~= "table" then
		return v
	end
	if v.breaking ~= nil then
		return { v.x, v.y, v.rotation, if v.block == nil then null else v.block.name, v.breaking } :: { any }
	elseif v.floor ~= nil then
		return { v.x, v.y }
	elseif v.name ~= nil then
		return v.name
	end
	local list = {}
	if v.size ~= nil then
		for _, one in v do
			table.insert(list, shown(one))
		end
	else
		for i, one in v do
			list[i] = shown(one)
		end
	end
	return list
end

-- A packet's fields that aren't null, by name.
local function fields(packet: any): (string, { [string]: any })
	local out: { [string]: any } = {}
	if Remote.is(packet) then
		for _, overload in CallData[packet.call] do
			for _, param in overload.params do
				local kind, name = string.match(param, "^(%S+) (%S+)$")
				local value = packet[name :: string]
				if value ~= nil then
					out[name :: string] = if kind == "long" and math.abs(value - Time.millis()) < 1000
						then "now"
						elseif kind == "long" then tostring(value)
						else shown(value)
				end
			end
		end
		return string.upper(string.sub(packet.call, 1, 1)) .. string.sub(packet.call, 2), out
	end
	for name, value in packet do
		out[name] = shown(value)
	end
	return "ConnectPacket", out
end

local provider: any = setmetatable({}, Net.NetProvider)

function provider.connectClient(_: any, ip: string, port: number, _success: () -> ())
	table.insert(happened, `connection to {ip} {port}`)
end

function provider.sendClient(_: any, packet: any, reliable: boolean)
	local name, all = fields(packet)
	if name == "ConnectPacket" then
		assert.equal(all.version, 160)
		all.version = nil
		for _, key in Core.settings:keys() do
			if string.sub(key, 1, 5) == "usid-" and Core.settings:getString(key) == all.usid then
				all.usid = key
				break
			end
		end
	end
	table.insert(happened, { name, reliable, all } :: { any })
end

function provider.disconnectClient()
	table.insert(happened, "connection closes")
end

local function posts()
	local all = posted
	posted = {}
	for _, run in all do
		run()
	end
end

-- What was to run a moment later runs now, in turn, as in the extractor.
local function later()
	local all = {}
	for _, task in (Timer.instance() :: any).tasks do
		table.insert(all, task)
	end
	Timer.instance():clear()
	for _, task in all do
		table.insert(happened, "later")
		task.run()
	end
end

-- The game --------------------------------------------------------------------------------------------------------------

-- The content, the client's surroundings and nothing that listens, once a test.
local function setup()
	Core.bundle = I18NBundle.createEmptyBundle()
	Core.graphics = MockGraphics.new()
	Core.settings = MockSettings.new()
	Core.app = MockApplication.new()
	Core.app.post = function(_: any, run: () -> ())
		table.insert(posted, run)
	end
	Core.camera = { position = Vec2.new(), width = 0, height = 0 }
	Vars.headless = true
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	for i = 0, 5, 2 do
		Vars.assetCache:add(buffer.fromstring(`asset {i}`))
	end
	Vars.initWorld()
	Events.clear()
	Events.collect(function()
		Vars.logic = Logic.new()
	end)()
	local reset = Logic.reset
	Vars.logic.reset = function(self: any)
		table.insert(happened, "logic resets")
		reset(self)
	end
	Vars.ui = interface()
	Vars.control = { input = { isBuilding = false } }
	function Vars.control.input.getSyncedPlans(_: any, out: any)
		for _, p in synced do
			out:add(plan(p))
		end
	end
	Vars.platform = {
		updateRPC = function()
			table.insert(happened, "updateRPC")
		end,
	}
	function Vars.platform.getUUID(): string?
		return uuid
	end
	-- a stack trace is Java's own: only what it is of, without the exception
	Log.level = Log.LogLevel.debug
	Log.useColors = false
	Log.logger = function(level: any, text: string)
		local at = string.find(text, "[%w_.$]+Exception") or string.find(text, "[%w_.$]+Error")
		if string.find(text, "\n", 1, true) ~= nil and at ~= nil then
			text = string.sub(text, 1, at - 1) .. "an exception"
		end
		table.insert(happened, `{level.name}: {text}`)
	end
	Version.type, Version.build = "official", 160
end

local function hear(class: any, name: string, text: (any) -> string)
	Events.on(class, function(e: any)
		table.insert(happened, `{name} {text(e)}`)
	end)
end

-- A new client, that isn't connected.
local function start()
	hear(EventType.ClientServerConnectEvent, "ClientServerConnectEvent", function(e)
		return `{e.ip} {e.port}`
	end)
	hear(EventType.WaveEvent, "WaveEvent", function()
		return ""
	end)
	hear(EventType.StateChangeEvent, "StateChangeEvent", function(e)
		return `{e.from.name} {e.to.name}`
	end)
	hear(EventType.PlayerChatEvent, "PlayerChatEvent", function(e)
		return `{e.player.name} {e.message}`
	end)
	Core.settings:clear()
	Core.settings:put("name", "Frog")
	Core.settings:put("color-0", 0x336699ff)
	Core.settings:put("locale", "fr")
	table.clear(happened)
	table.clear(posted)
	table.clear(synced)
	Time.clear()
	Groups.clear()
	units = 0
	chatting = false
	button = function() end
	Vars.control.input.isBuilding = false
	Core.camera.position:set(0, 0)
	Core.camera.width, Core.camera.height = 0, 0
	GlobalVars.rand:setState(0, 1, 0, 1)
	Vars.world.tiles = Tiles.new(0, 0)
	Vars.state = GameState.new()
	Vars.net = Net.new(provider)
	Vars.player = Player.create()
	Vars.player.id = ME
	Vars.player.name = "me"
	client = NetClient.new()
	Vars.netClient = client
	client:addPacketHandler("a", function(text)
		table.insert(happened, "a hears " .. text)
	end)
	client:addPacketHandler("a", function(text)
		table.insert(happened, "a hears " .. text .. " too")
	end)
	client:addBinaryPacketHandler("b", function(bytes)
		table.insert(happened, "b hears " .. buffer.len(bytes))
	end)
	now += 100000
	Time.setMillis(now)
end

-- As many bytes as asked, that no other call gives.
local function randomBytes(count: number): buffer
	usids += 1
	local out = buffer.create(count)
	buffer.writeu32(out, 0, usids)
	return out
end

local function test(run: () -> ()): () -> ()
	return function()
		local logger, level, useColors, delta = Log.logger, Log.level, Log.useColors, Time.delta
		local version, build = Version.type, Version.build
		local reset = Logic.reset
		-- the date, as what the game's own time is short of it
		local date = Time.millis() - EntityIO.millis()
		local ok, err = pcall(function()
			NetClient.randomBytes = randomBytes
			setup()
			start()
			run()
		end)
		Log.logger, Log.level, Log.useColors, Time.delta = logger, level, useColors, delta
		Version.type, Version.build = version, build
		Logic.reset = reset
		Time.setMillis(date + EntityIO.millis())
		NetClient.randomBytes = nil
		Time.clear()
		-- while there is still content for units to leave their teams' counts of
		Groups.clear()
		if not ok then
			error(err, 0)
		end
	end
end

-- The operations --------------------------------------------------------------------------------------------------------

local ops: { [string]: (any) -> () } = {}

function ops.join(a)
	Vars.net:connect(a[1], a[2], function() end)
end

function ops.connected(a)
	uuid = if a[2] == null then nil else a[2]
	local packet = Packets.Connect.new()
	packet.addressTCP = a[1]
	Vars.net:handleClientReceived(packet)
end

function ops.disconnect(a)
	Vars.net:disconnect()
	local packet = Packets.Disconnect.new()
	packet.reason = if a[1] == null or a[1] == "null" then nil else a[1]
	Vars.net:handleClientReceived(packet)
end

function ops.quiet(a)
	client[a[1]](client)
end

function ops.player(a)
	Vars.player.name, Vars.player.admin = a[1], a[2]
end

local function receive(kind: any, stream: any)
	Vars.net:handleClientReceived(Packets.Streamable.new(kind, stream:toByteArray()))
end

function ops.required(a)
	local assets = Seq.new()
	for _, n in a[1] do
		local asset = BundleAsset.new()
		asset:setHash(Streams.sha256(buffer.fromstring(`asset {n}`)))
		assets:add(asset)
	end
	local bytes = ByteArrayOutputStream.new()
	NetworkIO.writeRequiredAssets(FastDeflaterOutputStream.new(bytes), assets)
	receive(Packets.AssetRequirementStream, bytes)
end

function ops.begin(a)
	Vars.net:handleClientReceived(
		Packets.StreamBegin.new(if a[1] == "world" then Packets.WorldStream else Packets.TextureStream, a[2])
	)
end

-- NetworkIO.loadWorld, but of the small world the extractor makes.
local function loadWorld()
	Groups.clear()
	Vars.world:resize(SIZE, SIZE):fill()
	for _, tile in Vars.world.tiles do
		tile:setFloor(Blocks.stone)
	end
	Vars.world:tile(12, 4):setBlock(Blocks.coreShard, Team.sharded, 0)
	for i, name in WORLD do
		Vars.world:tile(2 + i * 3, 12):setBlock(find(name), Team.sharded, 0)
	end
	Vars.player:reset()
	Vars.player.id = ME
	Vars.player:add()
end

function ops.world()
	client:resetTimeout()
	loadWorld()
	client:finishConnecting()
end

function ops.kick(a)
	NetClient.kick(Packets.KickReason[a[1]])
end

function ops.kickText(a)
	NetClient.kick(a[1])
end

function ops.cancel()
	button()
end

function ops.worldDataBegin()
	NetClient.worldDataBegin()
end

function ops.message(a)
	NetClient.sendMessage(a[1], if a[2] == null then nil else a[2], if a[3] then Vars.player else nil)
end

function ops.ping(a)
	NetClient.pingResponse(Time.millis() - a[1])
	NetClient.ping(Vars.player, 5)
end

function ops.rule(a)
	NetClient.setRule(a[1], a[2])
end

function ops.rules(a)
	NetClient.setRules(JsonIO.read(Class.forName("mindustry.game.Rules"), a[1]))
end

ops.clearObjectives = NetClient.clearObjectives

function ops.completeObjective(a)
	NetClient.completeObjective(a[1])
end

function ops.setPosition(a)
	NetClient.setPosition(a[1], a[2])
end

function ops.camera(a)
	NetClient.setCameraPosition(a[1], a[2])
end

function ops.gone(a)
	NetClient.playerDisconnect(a[1])
end

function ops.used(a)
	if a[1] == "clear" then
		client:clearRemovedEntity(a[2])
	else
		client:addRemovedEntity(a[2])
	end
	table.insert(happened, `used {client:isEntityUsed(a[2])}`)
end

function ops.entities(a)
	NetClient.entitySnapshot(a[2], longhex.hexToBytes(a[3]))
end

function ops.hidden(a)
	NetClient.hiddenSnapshot(IntSeq.with(a[1], a[2], a[3]))
end

function ops.blocks(a)
	NetClient.blockSnapshot(a[1], longhex.hexToBytes(a[2]))
end

-- { hi, lo } of a long's decimal digits.
local function long(text: string): { number }
	local negative = string.sub(text, 1, 1) == "-"
	local hi, lo = 0, 0
	for digit in string.gmatch(text, "%d") do
		hi, lo = Long.mul(hi, lo, 0, 10)
		hi, lo = Long.add(hi, lo, 0, tonumber(digit) :: number)
	end
	if negative then
		hi, lo = Long.neg(hi, lo)
	end
	return { hi, lo }
end

function ops.state(a)
	NetClient.stateSnapshot(a[1], a[2], a[3], a[4], a[5], a[6], a[7], long(a[8]), long(a[9]), longhex.hexToBytes(a[10]))
end

function ops.custom(a)
	local contents: any = if a[2] then "text" else buffer.create(2)
	NetClient[`client{if a[2] then "" else "Binary"}Packet{if a[3] then "Reliable" else "Unreliable"}`](a[1], contents)
end

function ops.redirect(a)
	NetClient.connect(a[1], a[2])
end

function ops.trace(a)
	NetClient.traceInfo(
		if a[1] then nil else Vars.player,
		Administration.TraceInfo.new("1.2.3.4", "u", "en", false, false, 1, 2, {}, {})
	)
end

function ops.control(a)
	local player = Vars.player
	local old = player.unit
	player:clearUnit()
	if old ~= nil then
		old:remove()
	end
	if a[1] == null then
		player:set(a[2], a[3])
		return
	end
	local unit = Vars.content:unit(a[1]):create(player.team)
	unit.id = 5000 + units
	units += 1
	unit:set(a[2], a[3])
	unit.rotation = a[4]
	if unit.baseRotation ~= nil then
		unit.baseRotation = a[5]
	end
	unit:aim(a[6], a[7])
	unit.vel:set(a[8], a[9])
	unit.mineTile = if a[10] == null then nil else Vars.world:tile(a[10][1], a[10][2])
	for _, p in a[11] do
		unit.plans:addLast(plan(p))
	end
	unit:add()
	player:setUnit(unit)
	player.boosting, player.shooting = a[12], a[13]
	chatting, Vars.control.input.isBuilding = a[14], a[15]
	player.selectedBlock, player.selectedRotation = find(a[16]), a[17]
	Core.camera.position:set(a[18], a[19])
	Core.camera.width, Core.camera.height = a[20], a[21]
end

function ops.plans(a)
	synced = a[1]
end

function ops.update(a)
	Time.setDeltaProvider(function()
		return a[2]
	end)
	Time.update()
	posts()
	client:update()
end

-- What each part of the game is now, as the extractor's state() has it.
local function state(): { [string]: any }
	local removed = {}
	for _, id in client.removed:iterator():toArray():toArray() do
		table.insert(removed, id)
	end
	table.sort(removed)
	local s, p = Vars.state, Vars.player
	local rand = GlobalVars.rand
	local objectives, entities, builds = {}, {}, {}
	for _, o in s.rules.objectives do
		table.insert(objectives, o:isCompleted())
	end
	for _, e in Groups.sync do
		table.insert(entities, { e.id, getmetatable(e).className, e.x, e.y } :: { any })
	end
	table.sort(entities, function(a: any, b: any): boolean
		return a[1] < b[1]
	end)
	for _, tile in Vars.world.tiles do
		if tile.build ~= nil and tile:isCenter() then
			local items = {}
			if tile.build.items ~= nil then
				tile.build.items:each(function(item: any, amount: number)
					table.insert(items, { item.name, amount } :: { any })
				end)
			end
			table.insert(builds, { tile.build.block.name, tile.build.health, items } :: { any })
		end
	end
	return {
		connecting = client:isConnecting(),
		quiet = { client.quiet, client.quietReset },
		timeout = client.timeoutTime,
		snapshots = { client.lastSent, client.lastSnapshotTimestamp > 0 } :: { any },
		ping = Num.idiv(client:getPing(), 50),
		net = { Vars.net:active(), Vars.net:client(), Vars.net.clientLoaded },
		removed = removed,
		game = {
			s:getState().name,
			s.wave,
			s.wavetime,
			s.enemies,
			s.gameOver,
			s.serverTps,
			Vars.universe:seconds(),
		} :: { any },
		rand = { Long.toDecimal(rand.seed0hi, rand.seed0lo), Long.toDecimal(rand.seed1hi, rand.seed1lo) },
		rules = JsonIO.write(s.rules),
		objectives = objectives,
		player = {
			p.name,
			p.admin,
			p.color:toString(),
			p.x,
			p.y,
			p.team.id,
			p.lastText,
			p.textFadeTime,
			p.lastPreviewPlanGroup,
			if p.unit == nil then null else { p.unit.id, p.unit.x, p.unit.y },
		} :: { any },
		entities = entities,
		builds = builds,
		camera = { Core.camera.position.x, Core.camera.position.y },
	}
end

local tests: { [string]: () -> () } = {}

-- What happened, as the extractor wrote it, with a packet's fields by name.
local function expected(all: { any }): { any }
	local out = {}
	for i, one in all do
		if type(one) == "table" then
			local byName = {}
			for _, field in one[3] do
				byName[field[1]] = field[2]
			end
			out[i] = { one[1], one[2], byName } :: { any }
		else
			out[i] = one
		end
	end
	return out
end

local loaded: any = nil

local function vectors(): any
	loaded = loaded or json.decode(fs.readFile("data/upstream/vectors/net-client.json"))
	return loaded
end

for r = 1, 12 do
	tests[`script {r} does as Java's client does`] = function()
		Vars.mobile = r % 2 == 0
		local known: { [string]: any } = {}
		for i, step in vectors().runs[r] do
			local op, args = step[1], step[2]
			local at = `step {i}, {op}`
			table.clear(happened)
			if op == "update" then
				now += args[1]
				Time.setMillis(now)
			end
			ops[op](args)
			later()
			assert.equal(happened, expected(step[3]), at)
			for name, value in step[4] do
				known[name] = value
			end
			for name, value in state() do
				assert.equal(value, known[name], `{at}: {name}`)
			end
		end
	end
end

tests["what went wrong with a connection is told as Java tells it"] = function()
	Core.bundle:getProperties():put("connectfail", "Failed: {0}")
	Vars.ui.showException = function(_: any, text: string, e: any)
		ui("showException", text, e.className)
	end
	Vars.headless = false
	for i, case in vectors().errors do
		local e: any = nil
		local chain, frame = case[1][1], case[1][2]
		for k = #chain, 1, -1 do
			e = Throwable.new(chain[k][1], if chain[k][2] == null then nil else chain[k][2], e)
			if frame ~= null then
				e.stackTrace = { Throwable.StackTraceElement.new(frame, "get", nil, -1) }
			end
		end
		Vars.net = Net.new(provider)
		if case[2] then
			Vars.net:connect("10.0.0.1", 1, function() end)
		end
		table.clear(happened)
		Vars.net:showError(e)
		assert.equal(happened, case[3], `error {i}`)
	end
	Vars.headless = true
end

tests["music plays by its name, and not without a screen"] = function()
	local done: { any } = {}
	local music = {}
	Core.assets = {
		getOrNull = function(_: any, name: string): any
			return if name == "music/a.ogg" then music else nil
		end,
	}
	Vars.control.sound = {
		playMusic = function(_: any, played: any, interrupt: boolean)
			table.insert(done, { played == music, interrupt })
		end,
	}
	NetClient.playMusic("a", true)
	Vars.headless = false
	NetClient.playMusic(nil, true)
	NetClient.playMusic("a", true)
	NetClient.playMusic("b", false)
	Vars.headless = true
	assert.equal(done, { { true, true }, { false, false } })
end

-- Joins 10.0.0.1, and forgets what that showed.
local function joined()
	ops.join({ "10.0.0.1", 6567 })
	ops.connected({ "/10.0.0.1", "AAAAAAAAAAA=" })
	table.clear(happened)
end

tests["the assets a server sends are kept, and it is asked for the world"] = function()
	joined()
	local bytes = buffer.fromstring("asset 3")
	local asset = BundleAsset.new()
	local hash = Vars.assetCache:add(bytes)
	asset:setHash(hash)
	local out = ByteArrayOutputStream.new()
	NetworkIO.writeAssets(out, Seq.with(asset))
	Vars.assetCache = DataAssetCache.new()
	assert.equal(Vars.assetCache:getBytes(hash), nil)
	Vars.net:handleClientReceived(Packets.StreamBegin.new(Packets.AssetStream, 2048))
	assert.equal(happened, {
		"ui.loadfrag.showProgressBar",
		"ui.loadfrag.setProgress 0",
		"ui.loadfrag.snapProgress",
		"ui.loadfrag.setText ???receiving.assets???",
		"info: Receiving asset data: 2.0 kB",
	})
	table.clear(happened)
	receive(Packets.AssetStream, out)
	assert.equal(buffer.tostring(Vars.assetCache:getBytes(hash):readBytes()), "asset 3")
	assert.equal(happened, {})
	posts()
	assert.equal(happened, { { "RequestWorld", true, {} } } :: { any })
end

tests["assets cut short end the joining"] = function()
	joined()
	local out = ByteArrayOutputStream.new()
	NetworkIO.writeAssets(out, Seq.with())
	local whole = out:toByteArray()
	local cut = buffer.create(buffer.len(whole) - 1)
	buffer.copy(cut, 0, whole, 0, buffer.len(cut))
	Vars.net:handleClientReceived(Packets.Streamable.new(Packets.AssetStream, cut))
	posts()
	assert.truthy(string.find(happened[1], "ui.showException @receiving.assets.fail | ", 1, true) == 1, happened[1])
	assert.truthy(table.find(happened, "connection closes") ~= nil)
	assert.truthy(not client:isConnecting() and not Vars.net:client())
end

tests["a texture is added, or removed when it is empty, but not on a server's own"] = function()
	local done: { any } = {}
	Vars.state.data = {
		addTexture = function(_: any, name: string, data: buffer)
			table.insert(done, { "add", name, buffer.tostring(data) })
		end,
		removeTexture = function(_: any, name: string)
			table.insert(done, { "remove", name })
		end,
		unload = function() end,
	}
	joined()
	Vars.net:setClientLoaded(true)
	local function texture(name: string, data: string): any
		local out = ByteArrayOutputStream.new()
		NetworkIO.packTexture(out, name, buffer.fromstring(data))
		return out
	end
	receive(Packets.TextureStream, texture("a", "png"))
	assert.equal(done, {})
	Vars.headless = false
	receive(Packets.TextureStream, texture("a", "png"))
	receive(Packets.TextureStream, texture("b", ""))
	assert.equal(done, { { "add", "a", "png" }, { "remove", "b" } })
	-- one cut short is logged, and changes nothing
	table.clear(happened)
	Vars.net:handleClientReceived(Packets.Streamable.new(Packets.TextureStream, buffer.fromstring("\0\1a\0\0\0\5png")))
	Vars.net:handleClientReceived(Packets.Streamable.new(Packets.TextureStream, buffer.fromstring("\0\1\255\0\0\0\0")))
	Vars.headless = true
	local failed = "err: Failed to read server texture stream: an exception"
	assert.equal(happened, { failed, failed })
	assert.equal(#done, 2)
end

tests["the world a server sends is loaded, and the client has joined"] = function()
	joined()
	local before = NetworkIO.loadWorld
	local read: string? = nil
	NetworkIO.loadWorld = function(is: any)
		local data = buffer.create(5)
		is:read(data)
		read = buffer.tostring(data)
		loadWorld()
	end
	local out = ByteArrayOutputStream.new()
	local deflated = FastDeflaterOutputStream.new(out)
	deflated:write(buffer.fromstring("world"))
	deflated:close()
	local ok, err = pcall(receive, Packets.WorldStream, out)
	NetworkIO.loadWorld = before
	assert.truthy(ok, err)
	assert.equal(read, "world")
	assert.truthy(not client:isConnecting() and Vars.net.clientLoaded)
	assert.truthy(Vars.state:isPlaying())
end

tests["who joins another server forgets the last one's time"] = function()
	joined()
	Vars.universe:updateNetSeconds(500)
	assert.equal(Vars.universe.netKnown, true)
	joined()
	assert.equal(Vars.universe.netKnown, false)
end

tests["a client gives each server a usid of its own, and always the same one"] = function()
	local first = client:getUsid("host/10.0.0.1")
	assert.equal(client:getUsid("10.0.0.1"), first)
	assert.equal(#first, 12)
	assert.truthy(client:getUsid("10.0.0.2") ~= first)
	-- one that could be guessed would let another in as an admin
	NetClient.randomBytes = nil
	assert.equal(client:getUsid("10.0.0.1"), first)
	assert.errors(function()
		client:getUsid("10.0.0.3")
	end, "NetClient: a host must give NetClient.randomBytes")
end

tests["sounds and effects play as loud and as high as is allowed, and not without a screen"] = function()
	local done: { any } = {}
	local sound = {
		play = function(_: any, ...: any)
			table.insert(done, { "play", ... } :: { any })
		end,
		at = function(_: any, ...: any)
			table.insert(done, { "at", ... } :: { any })
		end,
	}
	Core.audio = { sfxVolume = 0.5 }
	NetClient.sound(sound, 1, 1, 0)
	NetClient.soundAt(sound, 1, 2, 1, 1)
	assert.equal(done, {})
	Vars.headless = false
	NetClient.sound(nil, 1, 1, 0)
	NetClient.soundAt(nil, 1, 2, 1, 1)
	NetClient.sound(sound, 9, 21, 0.5)
	NetClient.sound(sound, -1, -1, 0)
	NetClient.soundAt(sound, 1, 2, 5, 21)
	NetClient.effect(nil, 1, 2, 3, nil)
	NetClient.effect(sound, 1, 2, 3, "color", "data")
	NetClient.effectReliable(sound, 1, 2, 3, "color")
	Vars.headless = true
	assert.equal(
		done,
		{
			{ "play", 4, 20, 0.5, false, false },
			{ "play", 0, 0, 0, false, false },
			{ "at", 1, 2, 20, 4 },
			{ "at", 1, 2, 3, "color", "data" },
			{ "at", 1, 2, 3, "color" },
		} :: { any }
	)
end

for name, run in tests do
	tests[name] = test(run)
end

return keep({ Core, Vars }, tests)
