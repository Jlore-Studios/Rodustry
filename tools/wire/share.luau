--!strict
-- Rodustry: original file (GPL-3.0).
-- How much of a server's update is only there so that somebody sees it: a world whose players have clients, played as the demo place's
-- server plays it, for bench/native-falls.sh, which says what each function takes of it (docs/lanes/roughnet.md):
--
--   SCENE=walk sh bench/native-falls.sh tools/wire/share 100 spent                       a server's update by function, everything interpreted
--   SCENE=walk sh bench/native-falls.sh tools/wire/share 100 spent Connections.take      and of what this one calls
--
-- SCENE   walk    tools/crowds/wave.txt: 400 units on the path of Tower Defense and 36 turrets, one player
--         fight   tools/play/fight.txt: the same with 120
--         sector  sector 27 of Serpulo, one player at its core
--         base    sector 27 with a hundred units at its most crowded place (tools/bases/battle), one player there
--         hex     the bench's round of Hex PvP
--         crowd   bench/crowd's fight, where all shoot: UNITS of them
--         round   the played round of bench/rounds/full-5
-- PLAYERS how many: 1, or 8 in Hex PvP
-- LENGTH  how many ticks an update has: 1, or what the server's own are. Snapshots go by the clock, so the slower a server, the more of
--         an update they are
-- SETTLE  updates before the scene is given out: 60
-- STEADY  from how many units on some are passed over (src/net/Steady.FROM), or none are
--
-- PARTS   in how many parts each snapshot is written (Connections.PARTS)
-- READS   1: the first client reads what it is sent of units, into units that are in no world (reads)
--
-- What a client would do is done in `client`, whose time isn't a server's: take it off.
local process = require("@lune/process") :: any
local Api = require("../../src/api")
local Connections: any = require("../../src/api/Connections")
local DataInputStream: any = require("../../src/core/java/DataInputStream")
local EntityDeltas = require("../../src/net/EntityDeltas")
local EntityIO: any = require("../../src/core/entities/EntityIO")
local EntityMapping: any = require("../../src/core/gen/EntityMapping")
local Frames = require("../../roblox/shared/Frames")
local Groups: any = require("../../src/core/gen/Groups")
local Plain = require("../../roblox/shared/Plain")
local Reads: any = require("../../src/core/arc/util/io/Reads")
local ReusableByteInStream: any = require("../../src/core/arc/util/io/ReusableByteInStream")
local Steady = require("../../src/net/Steady")
local players: any = require("../../bench/players")
local Team: any = require("../../src/core/game/Team")
local Vars: any = require("../../src/core/Vars")

local function number(name: string, otherwise: number): number
	return tonumber(process.env[name] or "") or otherwise
end

local SCENE: string = process.env.SCENE or "walk"
local HEX = SCENE == "hex" or SCENE == "round"
local PLAYERS = number("PLAYERS", if HEX then 8 else 1)
local LENGTH = number("LENGTH", 1)
local SETTLE = number("SETTLE", 60)
local READS = number("READS", 0) == 1
-- Ticks until the server hears that a packet came: 100 ms.
local ANSWER = 6

type Client = { id: string, intents: { { at: number, data: buffer } }, sent: number, bytes: number }

local clients: { Client } = {}
local world: any
local ticks, began = 0, 0
local bots: { any } = {}
-- What a scene does by itself in a tick.
local more: ((tick: number) -> ())? = nil

local function join(it: any, id: string, team: string?)
	local names = (Api :: any).packetReader().names
	assert(it:join({ id = id, name = id, team = team, client = true, deltas = true, names = names }))
	it:packets(id)
	assert(it:apply(id, { type = "connectConfirm" }))
	table.insert(clients, { id = id, intents = {}, sent = 0, bytes = 0 })
end
players.join = join

-- What NetClient.entitySnapshot does with the units of a snapshot, and what is before it: the part of a client's frame that goes into reading.
local reader: any = nil
-- For tools/wire/long: the seconds it took, and the bytes.
local spent = { reads = 0, bytes = 0 }
local ghosts: { [number]: any } = {}
local input = ReusableByteInStream.new()
local source = DataInputStream.new(input)
local reading = Reads.new(source)
local function reads(data: buffer)
	reader = reader or Api.packetReader()
	local packet = reader:read(data)
	if packet == nil or packet.call ~= "entitySnapshot" then
		return
	end
	EntityIO.spacing = packet.spacing
	input:setBytes(packet.data)
	for _ = 1, packet.amount do
		local id, class = source:readInt(), source:readUnsignedByte()
		local ghost = ghosts[id]
		if ghost == nil then
			ghost = EntityMapping.mapInt(class)()
			ghosts[id] = ghost
			ghost:readSync(reading)
			ghost:snapSync()
		else
			ghost:readSync(reading)
		end
	end
	EntityIO.spacing = nil
end

-- What a client does with what came, as far as the server hears of it.
local function client(one: Client, bundles: { buffer }, stream: { buffer })
	local ranges: { number } = {}
	for _, bundle in bundles do
		one.sent += 1
		one.bytes += buffer.len(bundle)
		for _, data in Frames.open(bundle) do
			if EntityDeltas.is(data) then
				if READS and one == clients[1] then
					local from = os.clock()
					reads(data)
					spent.reads += os.clock() - from
					spent.bytes += buffer.len(data)
				end
				local n = buffer.readu16(data, 1)
				if #ranges > 0 and (n - ranges[#ranges]) % 65536 == 1 then
					ranges[#ranges] = n
				else
					table.insert(ranges, n)
					table.insert(ranges, n)
				end
			end
		end
	end
	for _, chunk in stream do
		one.sent += 1
		one.bytes += buffer.len(chunk)
	end
	if #ranges > 0 then
		table.insert(
			one.intents,
			{ at = ticks + ANSWER, data = Plain.encode({ type = "packetsReceived", ranges = ranges }) }
		)
	end
end

-- roblox/server's Link.send and Game.flush, without Roblox's remotes.
local function flush(one: Client)
	local must: { buffer }, may: { buffer } = {}, {}
	for _, sent in world:packets(one.id) do
		table.insert(if sent.reliable or not Frames.fits(sent.data) then must else may, sent.data)
	end
	local stream = Frames.stream(must)
	local bundles = Frames.bundle(may)
	client(one, bundles, stream)
end

-- Game.take, without the filter of texts.
local function take(one: Client)
	while #one.intents > 0 and one.intents[1].at <= ticks do
		local data = (table.remove(one.intents, 1) :: any).data
		world:apply(one.id, Plain.decode(data))
	end
end

local FEET = { "mace", "nova", "mace", "atrax", "mace", "nova", "dagger", "fortress", "mace", "nova", "dagger" }
local FEW = { "dagger", "nova", "mace", "dagger", "atrax", "dagger", "fortress", "nova" }
local TURRETS = { "lancer", "scatter", "duo", "arc", "ripple", "hail", "wave", "cyclone", "salvo" }

-- tools/crowds/wave.txt, or tools/play/fight.txt with few.
local function road(units: number): any
	local TowerMaps: any = require("../../src/core/modes/TowerMaps")
	local EventType: any = require("../../src/core/game/EventType")
	local Events: any = require("../../src/core/arc/Events")
	local few = units < 200
	local it: any = Api.createWorld({ mode = "towerDefense", seed = 31 } :: any)
	for i = 1, PLAYERS do
		join(it, `player {i}`)
	end
	if it.startRound ~= nil then
		pcall(it.startRound, it)
		for _, one in clients do
			it:packets(one.id)
			it:apply(one.id, { type = "connectConfirm" })
		end
	end
	local rules = Vars.state.rules
	rules.waveTimer, rules.canGameOver = false, false
	rules.teams:get(rules.waveTeam).unitHealthMultiplier = 10000
	local path = TowerMaps[1].path
	local function along(far: number): (number, number)
		for i = 2, #path do
			local a, b = path[i - 1], path[i]
			local long = math.abs(b[1] - a[1]) + math.abs(b[2] - a[2])
			if far <= long then
				return a[1] + (b[1] - a[1]) * far / long, a[2] + (b[2] - a[2]) * far / long
			end
			far -= long
		end
		error("the path is shorter")
	end
	local put, armed = 0, {}
	for _, y in { 41, 49, 37, 53 } do
		for x = 32, 64, 4 do
			put += 1
			Vars.world:tile(x, y):setNet(Vars.content:block(TURRETS[(put - 1) % #TURRETS + 1]), Team.sharded, 0)
			if not few or put % 3 == 0 then
				table.insert(armed, Vars.world:build(x, y))
			end
		end
	end
	local graphite = Vars.content:item("graphite")
	more = function(tick: number)
		if tick % 20 < LENGTH then
			for _, build in armed do
				local room = build:acceptStack(graphite, 20, nil)
				if room > 0 then
					build:handleStack(graphite, room, nil)
				end
			end
		end
	end
	local kinds = if few then FEW else FEET
	for i = 0, units - 1 do
		local far = if few then 80 + i * 0.7 else 84 + i * 0.16
		local x, y = along(far)
		local unit =
			Vars.content:unit(kinds[i % #kinds + 1]):spawn(rules.waveTeam, (x + i % 3 - 1) * 8, (y + i % 5 / 2 - 1) * 8)
		unit.health = unit.maxHealth
		Events.fire(EventType.UnitSpawnEvent.new(unit))
		unit.controller.along, unit.controller.mark = far * 8, far * 8
	end
	for i, one in clients do
		table.insert(bots, { id = one.id, x = 48 * 8, y = (43 + i) * 8 })
	end
	return it
end

local function sector(units: number): any
	local host = require("../../tests/hostcampaign")
	Api.useFiles(host.read)
	require("../bases/landing").open(require("../../src/core/ui/dialogs/PlanetDialog"))
	local it: any = (host :: any).create({ campaign = { sector = { planet = "serpulo", id = 27 } } })
	local core = Vars.state.rules.defaultTeam:core()
	local x, y = core.x, core.y
	for i = 1, PLAYERS do
		join(it, `player {i}`)
	end
	if units > 0 then
		x, y = 520 * 8, 54 * 8
		require("../bases/scene")(function(name: string): any
			assert(name == "src/core/Vars", name)
			return Vars
		end, units)
	end
	for _, one in clients do
		table.insert(bots, { id = one.id, x = x, y = y })
	end
	return it
end

local function start(): any
	if SCENE == "walk" then
		return road(400)
	elseif SCENE == "fight" then
		return road(120)
	elseif SCENE == "sector" then
		return sector(0)
	elseif SCENE == "base" then
		return sector(100)
	elseif SCENE == "hex" then
		local scene: any = require("../../bench/scenarios/hex")
		more = function(tick: number)
			scene.act(world, tick)
		end
		return scene.start(scene.seed, PLAYERS)
	elseif SCENE == "crowd" then
		local scene: any = require("../../bench/crowd")
		more = function(tick: number)
			scene.act(world, tick)
		end
		return scene.start(scene.seed)
	elseif SCENE == "round" then
		local round: any = require("../../bench/round").start("full-5", { among = PLAYERS, clients = true })
		more = round.act
		for _, one in round.world:players() do
			table.insert(clients, { id = one.id, intents = {}, sent = 0, bytes = 0 })
		end
		return round.world
	end
	error(`no scene {SCENE}`)
end

-- A step of the world is one update of the server's: what came is taken, the game goes on, and what is due is sent.
local shown: any = {}
-- What the players and the scene do in an update.
local function act()
	if more ~= nil then
		more(ticks)
	end
	-- Fifteen times a second, or with each update of a slower server.
	if #bots > 0 then
		players.act(world, bots, if LENGTH == 1 then ticks else ticks // LENGTH * 4)
	end
end
function shown.step()
	for _, one in clients do
		take(one)
	end
	world:step(LENGTH, LENGTH)
	ticks += LENGTH
	for _, one in clients do
		flush(one)
	end
end
function shown.hash(): string
	local bytes, sent = 0, 0
	for _, one in clients do
		bytes += one.bytes
		sent += one.sent
	end
	return string.format(
		"%s; %d units, %d buildings, %d players, %.0f bytes and %.1f events a second to one; %d entities passed over, %d not",
		world:hash(),
		Groups.unit:size(),
		Groups.build:size(),
		PLAYERS,
		bytes / math.max(#clients, 1) / ((ticks - began) / 60),
		sent / math.max(#clients, 1) / ((ticks - began) / 60),
		Vars.net.provider.steady.passed,
		Vars.net.provider.steady.written
	)
end
function shown.close()
	world:close()
end

return table.freeze({
	seed = 1,
	spent = spent,
	warm = 0,
	start = function(_seed: number): any
		Steady.FROM = number("STEADY", Steady.FROM)
		Connections.PARTS = number("PARTS", Connections.PARTS)
		world = start()
		for _ = 1, SETTLE do
			act()
			shown.step()
		end
		began = ticks
		for _, one in clients do
			one.bytes, one.sent = 0, 0
		end
		return shown
	end,
	act = function(_world: any, _step: number)
		act()
	end,
	stop = function()
		world:close()
	end,
})
