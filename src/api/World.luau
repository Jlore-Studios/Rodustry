--!strict
-- Rodustry: original file (GPL-3.0).
-- A world of the public API (docs/API.md): a map, its rules and the game that runs on it, for code outside this
-- repository. It is one game on the Host, and it hands out plain frozen data only: numbers, strings and tables of them,
-- with content and teams by upstream's names. The world itself is a frozen handle, and what it stands for stays here, so
-- code that holds one can't reach into the port's state.
--
-- The port keeps its game in statics, as upstream does, so a Luau VM has one world at a time: close() one before
-- create() makes the next. The host stays for it, since loading the content is the slow part.
local Administration = require("../core/net/Administration")
local Appearance = require("../net/Appearance")
local Appearances = require("./Appearances")
local Built = require("./Built")
local ByteArrayOutputStream = require("../core/java/ByteArrayOutputStream")
local ContentType = require("../core/ctype/ContentType")
local CoreBlock = require("../core/world/blocks/storage/CoreBlock")
local Campaign = require("./Campaign")
local CRC32 = require("../core/java/CRC32")
local DataOutputStream = require("../core/java/DataOutputStream")
local EventType = require("../core/game/EventType")
local Events = require("../core/arc/Events")
local FileSystem = require("../core/java/FileSystem")
local Files = require("./Files")
local Gamemode = require("../core/game/Gamemode")
local GameState: any = require("../core/core/GameState")
local GlobalVars: any = require("../core/logic/GlobalVars")
local Groups: any = require("../core/gen/Groups")
local Color = require("../core/arc/graphics/Color")
local Connections = require("./Connections")
local Host = require("./Host")
local Intents = require("./Intents")
local Mathf = require("../core/arc/math/Mathf")
local Packets = require("../core/net/Packets")
local Plain = require("./Plain")
local Remote = require("../core/gen/Remote")
local Packs = require("./Packs")
local Rounds = require("./Rounds")
local Rules = require("../core/game/Rules")
local SaveAhead = require("../core/io/SaveAhead")
local SchematicText = require("./SchematicText")
local Seq = require("../core/arc/struct/Seq")
local Team = require("../core/game/Team")
local Time = require("../core/arc/util/Time")
local Title = require("../net/Title")
local Throwable = require("../core/java/Throwable")
local Core: any = require("../core/arc/Core")
local Vars: any = require("../core/Vars")
local Watchers = require("./Watchers")
local Version: any = require("../core/core/Version")
local Writes = require("../core/arc/util/io/Writes")

local World = {}
World.__index = World

local MAX_SIZE = Files.MAX_SIZE

-- A block to put on the map. x and y are its origin tile, from 0; rotation is 0 to 3, from the right, counterclockwise.
export type Placed = { block: string, x: number, y: number, rotation: number?, team: string? }
-- What to lay on a tile, or on the rectangle to x2, y2.
export type Ground = { x: number, y: number, x2: number?, y2: number?, floor: string?, overlay: string? }

export type MapOptions = {
	width: number,
	height: number,
	-- the floor everywhere: "stone" if nil
	floor: string?,
	ground: { Ground }?,
	-- put down in order, cores too; a building is "sharded"'s unless it says another team
	blocks: { Placed }?,
}

export type Options = {
	-- what to make it of, or the bytes of a map's file, Mindustry's .msav; nil for "hexPvp" and "towerDefense", which
	-- bring their own
	map: (MapOptions | buffer)?,
	-- a preset: upstream's Gamemode ("survival", "sandbox", "attack", "pvp"), "survival" if nil, or one of Rodustry's own,
	-- "hexPvp" and "towerDefense", which play in rounds
	mode: string?,
	-- for Rodustry's own modes: changes to the mode's numbers (HexConfig, TowerConfig), the maps that "towerDefense"
	-- plays in turn (TowerMaps' if nil), and what the first round is, as startRound takes it
	config: { [string]: any }?,
	maps: { any }?,
	round: (number | string)?,
	-- fields of upstream's Rules, set after the preset: numbers, booleans and strings, defaultTeam and waveTeam by
	-- name, and loadout by item name
	rules: { [string]: any }?,
	-- a campaign with this server as its host, in place of a map and a mode
	campaign: Campaign.Options?,
	-- the planets whose content the world allows, by name; every planet's if nil. A campaign's are where it can go.
	planets: { string }?,
	-- content packs, each a JSON text
	packs: { string }?,
	-- the same seed, options and intents give the same game
	seed: number?,
}

export type LoadOptions = {
	-- the same seed, save and intents give the same game
	seed: number?,
}

export type MapInfo = Files.Info

export type Event =
	{ type: "wave", tick: number, wave: number }
	| { type: "teamOut", tick: number, team: string }
	-- watcher: whether they only watch, and watches: whom
	| { type: "joined", tick: number, player: string, team: string, watcher: boolean?, watches: string? }
	| { type: "left", tick: number, player: string, reason: string, watcher: boolean?, watches: string? }
	-- One who watches follows another, or nobody. before: whom they followed, who may be gone
	| { type: "watches", tick: number, player: string, watches: string?, before: string? }
	| { type: "chat", tick: number, player: string, text: string }
	| { type: "roundOver", tick: number, wave: number, winner: string, placements: { { string } } }
	-- what a player finished in a second, how many of each block
	| { type: "blocksBuilt", tick: number, player: string, team: string, blocks: { [string]: number } }
	-- a factory made a unit, or a better core gave its player one. player: whose factory it is, if they still play
	| { type: "unitBuilt", tick: number, unit: number, unitType: string, block: string, team: string, player: string? }
	| Rounds.Event
	| Campaign.Event

export type Status = {
	-- ticks since the start, or since the round's
	tick: number,
	wave: number,
	-- ticks until the next wave
	waveCountdown: number,
	enemies: number,
	gameOver: boolean,
	-- no update runs: a "pvp" world without players on two teams waits, unless the rule pvpAutoPause is false
	paused: boolean,
	units: number,
	buildings: number,
	-- the teams with a core, by id
	teams: { string },
	-- how the round stands, in a mode that plays in rounds
	round: Rounds.Status?,
}

export type CampaignOptions = Campaign.Options
export type CampaignStatus = Campaign.Status
export type CampaignRules = Campaign.CampaignRules
export type SectorStatus = Campaign.SectorStatus

export type Hex = Rounds.Hex
export type View = Rounds.View
export type RoundStatus = Rounds.Status

export type JoinOptions = {
	-- who it is, by a name of the host's that never changes, such as a user id
	id: string,
	-- what the others see
	name: string,
	-- the mode's pick if nil; "derelict" watches
	team: string?,
	-- "rrggbb", white if nil
	color: string?,
	admin: boolean?,
	mobile: boolean?,
	-- "en" if nil
	locale: string?,
	-- Whether they have a client that runs the port: the server's packets for them are kept for packets(), and they play
	-- once it has said connectConfirm. If not, they play at once.
	client: boolean?,
	-- Whether that client reads with packetReader() and says what came, so that its snapshots can be deltas.
	deltas: boolean?,
	-- Which names of content that client has: its packetReader()'s `names`. They are then left out of the world it is sent.
	names: string?,
	-- Whether the campaign is theirs: they may research, launch and go to other sectors.
	owner: boolean?,
	-- They only watch, and this is what they may see: no team, no admin and no owner then.
	watches: Watchers.Watches?,
}

export type Watches = Watchers.Watches
export type Watcher = Watchers.Watcher

export type Sent = Connections.Sent
export type Look = Appearances.Look
export type Target = Appearances.Target

export type Player = {
	id: string,
	name: string,
	team: string,
	admin: boolean,
	-- the unit they are, by id; nil while they have none
	unit: number?,
	x: number,
	y: number,
}

export type Intent = Intents.Intent

export type World = typeof(setmetatable({} :: {}, World))

type Game = {
	host: Host.Host,
	pending: { Event },
	built: Built.Built,
	-- the teams that had a core when the world started or since, in the order they were seen
	seen: { any },
	-- Upstream counts updates, and the API's ticks are sixtieths of a second. How many there had been after the update
	-- `update`, and how many one is since.
	ticks: number,
	update: number,
	length: number,
	-- those that lost their last one, each with the tick
	out: { { team: any, tick: number } },
	over: boolean,
	-- the mode, if it is one of Rodustry's own
	round: Rounds.Round?,
	campaign: Campaign.Campaign?,
	-- the tick, while a world makes way for the next and its updates can't tell
	held: number?,
	drop: () -> (),
	-- no longer takes down what is nowhere, as another world begins
	keep: () -> (),
	packs: { Packs.Loaded },
	appearances: Appearances.Appearances,
	watchers: Watchers.Watchers,
}

-- The game of each world that is open.
local games: { [World]: Game } = {}

-- The host the worlds run on, one after another.
local idle: Host.Host? = nil

local function fail(message: string): never
	error(`World: {message}`, 0)
end

--#region options

local function byName(kind: any, what: string, name: any): any
	local found = if type(name) == "string" then Vars.content:getByName(kind, name) else nil
	return found or fail(`no {what} "{name}"`)
end

local function teamOf(name: any): any
	for _, team in Team.all do
		if team.name == name then
			return team
		end
	end
	return fail(`no team "{name}"`)
end

local function whole(what: string, value: any, min: number, max: number): number
	if type(value) ~= "number" or value % 1 ~= 0 or value < min or value > max then
		fail(`{what} is a whole number from {min} to {max}, not {value}`)
	end
	return value
end

local function known(what: string, options: any, keys: { [string]: boolean })
	if type(options) ~= "table" then
		fail(`{what} is a table`)
	end
	local unknown: { string } = {}
	for key in options do
		if not keys[key] then
			table.insert(unknown, tostring(key))
		end
	end
	if #unknown > 0 then
		table.sort(unknown)
		fail(`{what} has no "{unknown[1]}"`)
	end
end

local OPTIONS = {
	map = true,
	mode = true,
	rules = true,
	planets = true,
	packs = true,
	seed = true,
	config = true,
	maps = true,
	round = true,
	campaign = true,
}
local MAP = { width = true, height = true, floor = true, ground = true, blocks = true }
local CAMPAIGN = { state = true, sector = true }
local PLACED = { block = true, x = true, y = true, rotation = true, team = true }
local GROUND = { x = true, y = true, x2 = true, y2 = true, floor = true, overlay = true }

local setRules: (rules: any, values: { [string]: any }) -> ()

-- One team's own rules (Rules.TeamRule), by its name.
local function setTeams(rules: any, teams: any)
	if type(teams) ~= "table" then
		fail("the rule teams is a table of rules by team")
	end
	local names: { string } = {}
	for name in teams do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		if type(teams[name]) ~= "table" then
			fail(`the rules of the team {name} are a table`)
		end
		setRules(rules.teams:get(teamOf(name)), teams[name])
	end
end

function setRules(rules: any, values: { [string]: any })
	-- In order of their names, so that of two mistakes it is always the same one that is told.
	local names: { string } = {}
	for name in values do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		local value, was = values[name], rules[name]
		if name == "teams" and was ~= nil then
			setTeams(rules, value)
		elseif (name == "defaultTeam" or name == "waveTeam") and was ~= nil then
			rules[name] = teamOf(value)
		elseif name == "loadout" and was ~= nil then
			if type(value) ~= "table" then
				fail("the rule loadout is a table of amounts by item")
			end
			rules.loadout:clear()
			local ItemStack = (require :: any)("../core/type/ItemStack")
			-- In the items' own order. A name that isn't an item's is left over.
			local left = table.clone(value)
			for _, item in Vars.content:items() do
				if left[item.name] ~= nil then
					rules.loadout:add(
						ItemStack.new(item, whole(`{item.name} in loadout`, left[item.name], 0, 2147483647))
					)
					left[item.name] = nil
				end
			end
			for item in left do
				fail(`no item "{item}"`)
			end
		elseif type(was) == "number" or type(was) == "boolean" or type(was) == "string" then
			if type(value) ~= type(was) or value ~= value then
				fail(`the rule {name} is a {type(was)}, not {value}`)
			end
			rules[name] = value
		else
			fail(`no rule "{name}" that can be set here`)
		end
	end
end

-- The planets of these names.
local function planetsOf(names: { string }): { any }
	if type(names) ~= "table" or #names == 0 then
		fail("planets names one planet or more, or is nil for all")
	end
	local planets = {}
	for i, name in names do
		planets[i] = byName(ContentType.planet, "planet", name)
	end
	return planets
end

-- Bans what none of the planets has.
local function allowPlanets(rules: any, planets: { any })
	local function allowed(content: any): boolean
		for _, planet in planets do
			if content:isOnPlanet(planet) then
				return true
			end
		end
		return false
	end
	for _, block in Vars.content:blocks() do
		if not allowed(block) then
			rules.bannedBlocks:add(block)
		end
	end
	for _, unit in Vars.content:units() do
		if not allowed(unit) then
			rules.bannedUnits:add(unit)
		end
	end
	rules.hideBannedBlocks = true
end

local function loadPacks(
	texts: { string },
	planets: { string }?,
	loadMap: (() -> ())?,
	before: (() -> ())?
): { Packs.Loaded }
	local ok, result = (pcall :: any)(Packs.load, texts, planets, loadMap, before)
	if not ok then
		fail(Throwable.of(result):getMessage() or tostring(result))
	end
	return result
end

local function put(tiles: any, placed: Placed)
	known("a block of the map", placed, PLACED)
	local block = byName(ContentType.block, "block", placed.block)
	local x, y = whole("a block's x", placed.x, 0, tiles.width - 1), whole("a block's y", placed.y, 0, tiles.height - 1)
	local tile = tiles:get(x, y)
	if block:isFloor() or block:isOverlay() then
		fail(`{block.name} is ground, not a block: give it to ground`)
	end
	-- Java lays a block over the map's edge without its missing tiles, and it can't work.
	local offset = (block.size - 1) // 2
	if
		x - offset < 0
		or y - offset < 0
		or x - offset + block.size > tiles.width
		or y - offset + block.size > tiles.height
	then
		fail(`{block.name} at {x},{y} sticks out of the map`)
	end
	tile:setBlock(block, teamOf(placed.team or "sharded"), whole("a rotation", placed.rotation or 0, 0, 3))
end

local function lay(tiles: any, ground: Ground)
	known("the map's ground", ground, GROUND)
	local x, y = whole("ground's x", ground.x, 0, tiles.width - 1), whole("ground's y", ground.y, 0, tiles.height - 1)
	local x2 = whole("ground's x2", ground.x2 or x, x, tiles.width - 1)
	local y2 = whole("ground's y2", ground.y2 or y, y, tiles.height - 1)
	local floor = if ground.floor == nil then nil else byName(ContentType.block, "floor", ground.floor)
	local overlay = if ground.overlay == nil then nil else byName(ContentType.block, "overlay", ground.overlay)
	if floor ~= nil and (not floor:isFloor() or floor:isOverlay()) then
		fail(`{floor.name} is no floor`)
	elseif overlay ~= nil and not overlay:isOverlay() then
		fail(`{overlay.name} is no overlay`)
	end
	for ty = y, y2 do
		for tx = x, x2 do
			local tile = tiles:get(tx, ty)
			if floor ~= nil then
				tile:setFloor(floor)
			end
			if overlay ~= nil then
				tile:setOverlay(overlay)
			end
		end
	end
end

--#endregion

-- The names of the teams that have a core, by id.
local function teamsWithCores(): { any }
	local out = {}
	-- Team.core of each, which would make the data of those that have none
	local map = Vars.state.teams.map
	for i, team in Team.all do
		local data = map[i]
		if data ~= nil and data.cores.size > 0 then
			table.insert(out, team)
		end
	end
	return out
end

local function push(world: Game, event: any)
	table.insert(world.pending, table.freeze(event))
end

-- The ticks so far, those of the update that runs included.
local function now(world: Game): number
	if world.held ~= nil then
		return world.held
	end
	local update = Vars.state.updateId
	-- A new round counts from 0 again.
	return if update < world.update then update * world.length else world.ticks + (update - world.update) * world.length
end

-- Notes the teams that got their first core, and those that lost their last.
local function watchTeams(world: Game)
	local at = now(world)
	for _, team in teamsWithCores() do
		if table.find(world.seen, team) == nil then
			table.insert(world.seen, team)
		end
		for i, gone in world.out do
			if gone.team == team then
				-- It built a core again.
				table.remove(world.out, i)
				break
			end
		end
	end
	for _, team in world.seen do
		if (team :: any):core() == nil then
			local known_ = false
			for _, gone in world.out do
				known_ = known_ or gone.team == team
			end
			if not known_ then
				table.insert(world.out, { team = team, tick = at })
				push(world, { type = "teamOut", tick = at, team = team.name })
			end
		end
	end
end

-- The teams from first to last: the winner, those that still have a core, and those that lost theirs, the last to go
-- first. Teams that can't be told apart share a place.
local function placements(world: Game, winner: any): { { string } }
	local places: { { string } } = { table.freeze({ winner.name }) }
	local alive: { string } = {}
	for _, team in teamsWithCores() do
		if team ~= winner then
			table.insert(alive, team.name)
		end
	end
	if #alive > 0 then
		table.insert(places, table.freeze(alive))
	end
	local i = #world.out
	while i >= 1 do
		local at = world.out[i].tick
		local together: { string } = {}
		while i >= 1 and world.out[i].tick == at do
			if world.out[i].team ~= winner then
				table.insert(together, 1, world.out[i].team.name)
			end
			i -= 1
		end
		if #together > 0 then
			table.insert(places, table.freeze(together))
		end
	end
	return table.freeze(places)
end

local function listen(world: Game)
	world.built = Built.listen(function(): number
		return now(world)
	end, function(event: any)
		push(world, event)
	end)
	world.appearances:listen()
	Events.on(EventType.PlayerConnectionConfirmed, function(e: any)
		world.appearances:greet(e.player.con)
		world.watchers:greet(e.player.con)
	end)
	Events.on(EventType.PlayerJoin, function(e: any)
		local player = e.player
		push(world, {
			type = "joined",
			tick = now(world),
			player = player.con.uuid,
			team = player.team.name,
		})
	end)
	Events.on(EventType.PlayerLeave, function(e: any)
		local con = e.player.con
		world.built:flush()
		push(world, { type = "left", tick = now(world), player = con.uuid, reason = con.refusal })
	end)
	Events.on(EventType.PlayerChatEvent, function(e: any)
		push(world, {
			type = "chat",
			tick = now(world),
			player = e.player.con.uuid,
			text = e.message,
		})
	end)
	Events.on(EventType.WaveEvent, function()
		push(world, { type = "wave", tick = now(world), wave = Vars.state.wave })
	end)
	if world.round ~= nil then
		-- The mode says when a round is over.
		Rounds.listen(world.round, function(): number
			return now(world)
		end, function(event: any)
			push(world, event)
		end)
		return
	elseif world.campaign ~= nil then
		-- It says what becomes of its sectors.
		return
	end
	Events.on(EventType.GameOverEvent, function(e: any)
		if world.over then
			return
		end
		world.over = true
		watchTeams(world)
		push(world, {
			type = "roundOver",
			tick = now(world),
			wave = Vars.state.wave,
			winner = e.winner.name,
			placements = placements(world, e.winner),
		})
	end)
end

-- Lets the server take players.
local function serve(world: Game)
	local server = Vars.netServer
	-- How many may play, and what is told of them, is the host's to say.
	server.admins:setPlayerLimit(0)
	Administration.Config.showConnectMessages:set(false)
	-- The world itself, which upstream streams to a player who joins or says /sync, is for those with a client.
	for _, name in { "sendWorldAndAssets", "sendWorldData" } do
		local send = server[name]
		server[name] = function(self: any, player: any)
			if player.con.sent ~= nil then
				if world.campaign ~= nil then
					Campaign.filter(world.campaign)
				end
				local function write()
					if name == "sendWorldData" and player.con.deltas ~= nil then
						player.con:sendWorld()
					else
						send(self, player)
					end
				end
				local watching = player.con.watching
				if watching ~= nil and watching.open then
					world.host.connections:unveiled(write)
				else
					write()
				end
			end
		end
	end
	Vars.net.provider:watch(server)
	local assign = server.assigner
	server.assigner = function(player: any, players: any): any
		if player.con.watching ~= nil then
			return world.watchers:admit(player)
		end
		-- Where no team can take a player, they watch.
		return player.con.team or assign(player, players) or Team.derelict
	end
	Vars.net:host(Vars.port)
end

-- A game of one of Rodustry's own modes, which makes its maps and rules.
local function startRounds(world: Game, options: Options)
	for _, name in { "map", "planets" } do
		if (options :: any)[name] ~= nil then
			fail(`"{options.mode}" has no {name} option: see config`)
		end
	end
	local round = Rounds.new(options, function(planet: string)
		-- Each round starts with the game's own content again.
		if options.packs ~= nil then
			world.packs = loadPacks(options.packs, { planet })
		end
	end, function(rules: any)
		setRules(rules, options.rules or {})
	end)
	world.round = round
	world.drop = Events.collect(function()
		listen(world)
	end)
	Rounds.start(round, options.round)
	Files.checkBases(Vars.state.rules)
end

-- A game on a map: the options' own, or a file's.
local function startMap(world: Game, options: Options)
	for _, name in { "config", "maps", "round" } do
		if (options :: any)[name] ~= nil then
			fail(`{name} is for "hexPvp", "towerDefense" and "show"`)
		end
	end
	local mode = options.mode or "survival"
	local preset = (Gamemode :: any)[mode]
	if mode == "all" or preset == nil or preset.hidden then
		fail(`no mode "{mode}"`)
	end
	local planets = if options.planets == nil then nil else planetsOf(options.planets)
	-- Upstream's own switch for it is a rule too: the planet whose content the game shows, and the sun for all of them
	-- mixed.
	local function setPlanet(rules: any)
		if planets ~= nil then
			rules.planet = if #planets == 1 then planets[1] else (require :: any)("../core/content/Planets").sun
		end
	end

	-- The packs come first of all, since the rules and the map can name what is in them. A patch's requiredPlanets asks
	-- the rules' planet.
	local map = options.map
	local rules: any
	if type(map) == "buffer" then
		if options.packs == nil then
			rules = Files.loadMap(map, preset)
		else
			local ok, result
			world.packs = loadPacks(options.packs, options.planets, function()
				ok, result = pcall(Files.loadMap, map, preset)
			end, function()
				setPlanet(Vars.state.rules)
			end)
			if not ok then
				error(result, 0)
			end
			rules = result
		end
		setPlanet(rules)
	else
		rules = Rules.new()
		preset:apply(rules)
		setPlanet(rules)
		-- As Map.rules() does for a map that brings no waves.
		rules.spawns = Vars.waves:get()
		Vars.state.rules = rules
		if options.packs ~= nil then
			world.packs = loadPacks(options.packs, options.planets)
		end
	end
	setRules(rules, options.rules or {})
	if planets ~= nil then
		allowPlanets(rules, planets)
	end
	Vars.state.rules = rules

	if type(map) == "buffer" then
		Files.checkBases(rules)
		Files.checkWaves(rules)
		-- As the server's "host" command does, once the map is there.
		Events.fire(EventType.RulesLoadEvent.new(rules))
	else
		known("map", map, MAP)
		local made: MapOptions = map :: any
		local width, height = whole("width", made.width, 1, MAX_SIZE), whole("height", made.height, 1, MAX_SIZE)
		Vars.world:loadGenerator(width, height, function(tiles: any)
			tiles:fill()
			lay(tiles, { x = 0, y = 0, x2 = width - 1, y2 = height - 1, floor = made.floor or "stone" })
			for _, ground in (made.ground or {}) :: { Ground } do
				lay(tiles, ground)
			end
			for _, placed in (made.blocks or {}) :: { Placed } do
				put(tiles, placed)
			end
		end)
	end
	world.drop = Events.collect(function()
		listen(world)
	end)
	world.host.logic:play()
	world.seen = teamsWithCores()
end

-- One without a client has loaded the world as soon as it is there.
local function confirm(running: Game, con: any)
	if con.watching ~= nil then
		running.watchers:confirm(con)
	else
		Remote.handleServer({ call = "connectConfirm" }, con)
	end
end

-- Runs what makes another world of the server's, with everyone who is here: whoever has a client is sent the new one, and
-- is back once it has loaded.
local function travel(running: Game, go: () -> ())
	-- Those who are still loading the world that ends here. WorldReloader passes over them.
	local loading: { any } = {}
	for _, con in running.host.connections:getConnections() do
		if con.player ~= nil and not con.player:isAdded() then
			table.insert(loading, con.player)
		end
	end
	running.watchers:travel()
	running.host.connections:together(go)
	running.watchers:arrive()
	for _, player in loading do
		Vars.netServer:sendWorldAndAssets(player)
	end
	for _, con in running.host.connections:getConnections() do
		if con.sent == nil and con.player ~= nil then
			confirm(running, con)
		end
	end
end

-- A sector of a campaign, which its owner goes on from.
local function startCampaign(world: Game, options: Options)
	for _, name in { "map", "mode", "rules", "packs", "config", "maps", "round" } do
		if (options :: any)[name] ~= nil then
			fail(`a campaign has no {name}: its sectors bring what they need`)
		end
	end
	local given: Campaign.Options = options.campaign :: any
	known("campaign", given, CAMPAIGN)
	local planets = if options.planets == nil then nil else planetsOf(options.planets)
	local campaign: Campaign.Campaign
	world.drop = Events.collect(function()
		campaign = Campaign.new(planets, {
			now = function(): number
				return now(world)
			end,
			push = function(event: any)
				push(world, event)
			end,
			travel = function(go: () -> ())
				-- A campaign's ticks go on from sector to sector.
				world.held = now(world)
				local ok, err = (pcall :: any)(travel, world, go)
				world.ticks, world.update, world.held = now(world), Vars.state.updateId, nil
				if not ok then
					error(err, 0)
				end
			end,
		})
		world.campaign = campaign
		listen(world)
	end)
	Campaign.start(campaign, given)
end

local function start(world: Game, options: Options)
	world.host:reset(whole("the seed", options.seed or 1, 0, 4294967295))
	if options.campaign ~= nil then
		startCampaign(world, options)
		serve(world)
		return
	elseif Rounds.isPreset(options.mode) then
		startRounds(world, options)
	else
		startMap(world, options)
	end
	world.ticks, world.update = Vars.state.updateId, Vars.state.updateId
	serve(world)
end

-- Goes on with a save's game, as the server's "load" command does.
local function resume(world: Game, data: buffer, options: LoadOptions)
	world.host:reset(whole("the seed", options.seed or 1, 0, 4294967295))
	Files.load(data)
	Files.checkBases(Vars.state.rules)
	world.drop = Events.collect(function()
		listen(world)
	end)
	Vars.state:set(GameState.State.playing)
	world.seen = teamsWithCores()
	world.ticks, world.update = Vars.state.updateId, Vars.state.updateId
	serve(world)
end

-- Steps into the host the worlds run on, made if there is none.
local function enter(): Host.Host
	if idle ~= nil and not idle:isStale() then
		idle:enter()
		-- The files may have come since the game was launched: a place's server looks at its maps before.
		if Vars.bases.parts.size == 0 and Core.files:internal("basepartnames"):exists() then
			Vars.bases:load()
		end
		return idle
	end
	local host = Host.launch()
	idle = host
	return host
end

-- Runs what needs the game's content, in the world that is open or in none.
function World.inGame<F>(f: F): F
	local call: any = f
	local function run(...: any): ...any
		if Host.current() ~= nil then
			return call(...)
		end
		local host = enter()
		local results = table.pack((pcall :: any)(call, ...))
		host:leave()
		if not results[1] then
			error(results[2], 0)
		end
		return (table.unpack :: any)(results, 2, results.n)
	end
	return run :: any
end

-- Gives the worlds from here on the game's own files: read returns the bytes of one in core/assets, by its path there
-- ("baseparts/x.msch"), or nil if it isn't there. A world reads them as the first of them starts.
function World.useFiles(read: (path: string) -> buffer?)
	if type(read) ~= "function" then
		fail("useFiles takes a function that reads a file")
	elseif Host.current() ~= nil then
		fail("useFiles comes before a world, and one is open")
	end
	FileSystem.current.resource = read
	-- The next world launches the game anew.
	idle = nil
end

-- The worlds from here on have none of these blocks, whatever their rules, their map, their save or their campaign say: nobody
-- can build one, and what stands of them is taken down as a world begins. A client's Rules.nowhere has to say the same.
function World.banBlocks(names: { string })
	if type(names) ~= "table" then
		fail("banBlocks takes a list of blocks by name")
	elseif Host.current() ~= nil then
		fail("banBlocks comes before a world, and one is open")
	end
	local nowhere: { [string]: true } = {}
	for _, name in names do
		if type(name) ~= "string" then
			fail(`banBlocks takes blocks by name, not {tostring(name)}`)
		end
		nowhere[name] = true
	end
	table.clear(Rules.nowhere)
	for name in nowhere do
		Rules.nowhere[name] = true
	end
end

-- What banBlocks named is checked once the content is there: only what is built can be banned, and a world needs its cores.
local function checkNowhere()
	local names: { string } = {}
	for name in Rules.nowhere do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		local block = byName(ContentType.block, "block", name)
		if not block:canBeBuilt() then
			fail(`nobody can build the block "{name}" as it is`)
		elseif CoreBlock.instanceOf(block) then
			fail(`"{name}" is a core, and can't be banned`)
		end
	end
end

-- Takes down what a map or a save has of the blocks that are nowhere, before anybody is sent the world.
local function takeDown()
	if next(Rules.nowhere) == nil then
		return
	end
	local found: { any } = {}
	Vars.world.tiles:eachTile(function(tile: any)
		if Rules.nowhere[tile:block().name] and tile:isCenter() then
			table.insert(found, tile)
		end
	end)
	for _, tile in found do
		tile:remove()
	end
end

-- Makes a world whose game begin starts.
-- The world that is being made, and the thread that does it.
local making: { world: World, thread: thread }? = nil

local function make(begin: (world: Game) -> ()): World
	if making ~= nil and coroutine.status(making.thread) == "dead" then
		-- Roblox stops a thread that goes on for too long, and nothing in it runs after that.
		local left = making.world
		making = nil
		left:close()
	end
	local host = enter()
	local running: Game = {
		host = host,
		appearances = Appearances.new(host.connections),
		pending = {},
		-- listen has it, before anything can be built.
		built = nil :: any,
		seen = {},
		out = {},
		over = false,
		ticks = 0,
		update = 0,
		length = 1,
		drop = function() end,
		keep = Events.collect(function()
			Events.on(EventType.WorldLoadEvent, takeDown)
		end),
		watchers = nil :: any,
		packs = table.freeze({}) :: any,
	}
	running.watchers = Watchers.new(host.connections, function(event: any)
		event.tick = now(running)
		push(running, event)
	end)
	local world: World = table.freeze(setmetatable({}, World))
	games[world] = running
	making = { world = world, thread = coroutine.running() }
	local ok, err = pcall(function()
		checkNowhere()
		begin(running)
	end)
	making = nil
	if not ok then
		world:close()
		error(err, 0)
	end
	return world
end

-- Makes a world and starts its game. Errors, saying what is wrong, when an option can't be.
function World.create(options: Options): World
	known("the options", options, OPTIONS)
	return make(function(world)
		start(world, options)
	end)
end

local LOAD = { seed = true }

-- Makes a world that goes on where a save left off: one of save()'s, or one of Mindustry's own (.msav).
function World.load(data: buffer, options: LoadOptions?): World
	local with: LoadOptions = options or {}
	known("the options", with, LOAD)
	return make(function(world)
		resume(world, data, with)
	end)
end

-- What a map's file, or a save, says of itself, or nil and what is wrong with it. A world may be open or not.
function World.readMap(data: buffer): (MapInfo?, string?)
	local ok, info = pcall(World.inGame(Files.info :: any), data)
	if ok then
		return info
	end
	return nil, (string.gsub(tostring(info), "^World: ", ""))
end

-- Whether a map's file is one for this mode ("attack"), as upstream's own list of maps has it (Gamemode.valid): attack and
-- pvp want cores of two teams, and survival a place where waves begin. Errors for a file that is no map.
function World.mapSuits(data: buffer, mode: string): boolean
	return World.inGame(function(): boolean
		for _, one in Gamemode.all do
			if one.name == mode and not one.hidden then
				return Files.suits(data, one)
			end
		end
		return fail(`no mode "{mode}": it is one of upstream's`)
	end)()
end

local function open(world: World): Game
	return games[world] or error("World: this world is closed", 3)
end

-- Runs the game on by `ticks` (1 if nil), sixty of which are a second, in updates of `length` ticks each (1 if nil, and 4 at
-- most); the last takes what is left. A longer update costs hardly more than one of a tick, and the rules scale by its
-- length, so it is what a server does that is late, as upstream's. But it is another game than the same ticks one by one:
-- who keeps the intents to play a game again keeps the arguments of every step among them.
function World.step(self: World, ticks: number?, length: number?)
	local running = open(self)
	local left = whole("the number of ticks", ticks or 1, 0, 2147483647)
	local most = whole("the length of an update", length or 1, 1, Vars.maxDeltaServer)
	while left > 0 do
		running.length = math.min(left, most)
		left -= running.length
		running.host:frame(running.length)
		running.built:update()
		if running.campaign ~= nil then
			Campaign.update(running.campaign, running.host.connections:owners())
			Campaign.tell(running.campaign, running.host.connections:getConnections())
		elseif running.round == nil then
			watchTeams(running)
		end
		running.ticks, running.update = now(running), Vars.state.updateId
	end
	running.appearances:sweep()
	running.watchers:update()
end

-- For a host whose world stands still, since nobody plays, while someone watches: sends those who are in what is due after so
-- many milliseconds, and leaves the game as it is. To their clients it is paused.
function World.idle(self: World, milliseconds: number)
	local running = open(self)
	Time.setMillis(Time.millis() + whole("the milliseconds", milliseconds, 0, 2147483647))
	local state = Vars.state
	local was = state.state
	if was == GameState.State.playing then
		-- Not by set(), which the game hears.
		state.state = GameState.State.paused
	end
	local ok, problem = pcall(Vars.netServer.sync, Vars.netServer)
	state.state = was
	if not ok then
		error(problem, 0)
	end
	running.watchers:update()
end

local JOIN = {
	id = true,
	name = true,
	team = true,
	color = true,
	admin = true,
	mobile = true,
	locale = true,
	client = true,
	deltas = true,
	names = true,
	owner = true,
	watches = true,
}
local WATCHES = { player = true, everything = true, canStep = true, canPlay = true }

local function watchesOf(watches: Watches): Watches
	known("watches", watches, WATCHES)
	if watches.player ~= nil and type(watches.player) ~= "string" then
		fail("whom one watches is given by their id, a text")
	end
	return watches
end

-- Lets a player in. Returns whether the server took them, and if not why: upstream's KickReason ("nameInUse"), or a text.
function World.join(self: World, options: JoinOptions): (boolean, string?)
	local running = open(self)
	known("a player", options, JOIN)
	local id, color = options.id, options.color or "ffffff"
	for _, field in { "id", "name" } do
		local value = (options :: any)[field]
		if type(value) ~= "string" or value == "" or utf8.len(value) == nil then
			fail(`a player's {field} is a text`)
		end
	end
	if type(color) ~= "string" or string.match(color, "^%x%x%x%x%x%x$") == nil then
		fail(`a player's color is "rrggbb", not {color}`)
	end
	if options.deltas and not options.client then
		fail("deltas are for a player with a client")
	elseif options.names ~= nil and (type(options.names) ~= "string" or not options.deltas) then
		fail("names are a text, for a player with deltas")
	elseif options.owner and running.campaign == nil then
		fail("owner is for a campaign")
	end
	local team = if options.team == nil then nil else teamOf(options.team)
	if team ~= nil and running.round ~= nil then
		fail(`"{running.round.name}" gives out the teams`)
	end

	local watches = options.watches
	if watches ~= nil then
		watchesOf(watches)
		if options.team ~= nil or options.admin or options.owner then
			fail("one who watches has no team, and is no admin and no owner")
		end
	end

	if options.admin then
		Vars.netServer.admins:adminPlayer(id, id)
	else
		-- Upstream's server remembers whom it made one, and this is for the host to say each time.
		Vars.netServer.admins:unAdminPlayer(id)
	end
	local con = running.host.connections:connect(id)
	con.team = team
	con.owner = options.owner == true
	if options.client then
		running.host.connections:serve(con, id, options.deltas, options.names)
	end
	if watches ~= nil then
		running.watchers:add(con, watches)
	end
	local connect = Packets.Connect.new()
	connect.addressTCP = id
	Vars.net:handleServerReceived(con, connect)
	local packet = Packets.ConnectPacket.new()
	packet.version, packet.versionType, packet.mods = Version.build, Version.type, Seq.new()
	packet.name, packet.locale, packet.mobile = options.name, options.locale, options.mobile == true
	packet.uuid, packet.usid = id, id
	packet.color = Color.valueOf(color):rgba()
	Vars.net:handleServerReceived(con, packet)
	if con.player == nil then
		running.host.connections:remove(con)
		running.watchers:remove(con)
		return false, con.refusal or "refused"
	end
	if not options.client then
		confirm(running, con)
	end
	return true
end

local LOOK = { skin = true, nameStyle = true, title = true, units = true, turrets = true }
local TARGET = { unit = true, building = true, player = true, team = true }
local SPOT = { x = true, y = true }

local function targetOf(target: Target): Target
	known("a target", target, TARGET)
	local kind, inner = next(target :: any)
	if kind == nil or next(target :: any, kind) ~= nil then
		fail("a target is one of unit, building, player and team")
	end
	if kind == "unit" then
		whole("a unit's id", inner, 0, 2147483647)
	elseif kind == "building" then
		known("a building", inner, SPOT)
		whole("a building's x", inner.x, 0, MAX_SIZE - 1)
		whole("a building's y", inner.y, 0, MAX_SIZE - 1)
	elseif kind == "team" then
		teamOf(inner)
	elseif type(inner) ~= "string" then
		fail("a player is given by their id, a text")
	end
	return target
end

-- Gives a unit, a building or a player the skin and the name style that clients show it with, and a player a title, or none, and what
-- a player or a team makes its skins. Returns whether it is there, or why not. The game never reads them.
function World.setAppearance(self: World, target: Target, look: Look): (boolean, string?)
	local running = open(self)
	known("an appearance", look, LOOK)
	for _, field in { "skin", "nameStyle", "units", "turrets" } do
		local id = (look :: any)[field]
		if id ~= nil and not Appearance.isId(id) then
			fail(`{field} is an id: 1 to 64 letters, digits, "_", "-", ".", ":" and "/"`)
		end
	end
	targetOf(target)
	if target.team ~= nil and (look.skin ~= nil or look.nameStyle ~= nil) then
		fail("a team has units and turrets alone")
	elseif target.team == nil and target.player == nil and (look.units ~= nil or look.turrets ~= nil) then
		fail("only a player and a team have units and turrets")
	end
	if look.title ~= nil then
		local wrong = if target.player == nil then "only a player has a title" else Title.wrong(look.title)
		if wrong ~= nil then
			fail(wrong)
		end
	end
	return running.appearances:set(target, look)
end

-- What it was given, or nil.
function World.appearance(self: World, target: Target): Look?
	return open(self).appearances:get(targetOf(target))
end

-- What the server has sent this player since the last call, as bytes, in order: nothing for one without a client. A
-- player who was kicked has their last ones.
-- For a client with deltas, the world they are sent on joining is written as they join and made a packet of here, which takes longer. With
-- `enough`, that stops when `enough` returns true, and goes on in the next call: the world, and all that comes after it, are then in a later
-- one's list. It is asked every millisecond or so. One who has left gets no world any more. Without it, all is there at once.
function World.packets(self: World, player: string, enough: (() -> boolean)?): { Sent }
	if enough ~= nil and type(enough) ~= "function" then
		fail("enough is a function")
	end
	return table.freeze(open(self).host.connections:take(player, enough))
end

-- Takes a player out, if they are there. With a reason, a text, their client is told it as upstream's server tells whom it
-- kicks, and it is the event's. They may be back at once.
function World.leave(self: World, player: string, reason: string?)
	local con = open(self).host.connections:find(player)
	if reason ~= nil and (type(reason) ~= "string" or utf8.len(reason) == nil) then
		fail("the reason is a text")
	end
	if con ~= nil then
		con.refusal = reason
		con:disconnect("left", if reason ~= nil then { call = "kick", reason = reason } else nil)
	end
end

-- Those who play, in the order they joined.
function World.players(self: World): { Player }
	local out: { Player } = {}
	for _, con in open(self).host.connections:getConnections() do
		local player = con.player
		if player ~= nil and con.hasConnected and player:isAdded() then
			table.insert(
				out,
				table.freeze({
					id = con.uuid,
					name = player.name,
					team = player.team.name,
					admin = player.admin,
					unit = if player:dead() then nil else player.unit.id,
					x = player.x,
					y = player.y,
				})
			)
		end
	end
	return table.freeze(out)
end

-- Lets one who watches see something else: as `watches` of join says it. Returns whether there is such a one, or why not. A player isn't: they
-- leave, and join again to watch.
function World.watch(self: World, watcher: string, watches: Watches): (boolean, string?)
	local running = open(self)
	watchesOf(watches)
	local con = running.host.connections:find(watcher)
	if con == nil or con.watching == nil then
		return false, "nobody of this id watches"
	end
	running.watchers:set(con, watches)
	return true
end

-- Those who watch, in the order they joined.
function World.watchers(self: World): { Watcher }
	return open(self).watchers:list()
end

-- Does what a player asks, now (docs/API.md lists the intents). Returns whether the server took it, and if not, why.
function World.apply(self: World, player: string, intent: Intent): (boolean, string?)
	local running = open(self)
	local con = running.host.connections:find(player)
	if con == nil then
		return false, "no such player"
	end
	return Intents.apply(con, intent, running.round, running.campaign, running.watchers)
end

function World.status(self: World): Status
	local running = open(self)
	local state = Vars.state
	local teams: { string } = {}
	for i, team in teamsWithCores() do
		teams[i] = team.name
	end
	return table.freeze({
		tick = now(running),
		wave = state.wave,
		waveCountdown = state.wavetime,
		enemies = state.enemies,
		gameOver = state.gameOver,
		paused = state:isPaused(),
		units = Groups.unit:size(),
		buildings = Groups.build:size(),
		teams = table.freeze(teams),
		round = if running.round == nil then nil else Rounds.status(running.round),
	})
end

-- Starts the next round, in a mode that plays in them, with everyone who is here. `which` is the round's seed in "hexPvp",
-- drawn from the world's if nil, and the map's name in "towerDefense", the next one if nil. Whoever has a client is sent
-- the new world, and is back once it has loaded.
function World.startRound(self: World, which: (number | string)?)
	local running = open(self)
	local round = running.round
	if round == nil then
		fail("this world's mode has no rounds")
	end
	assert(round ~= nil, "a round")
	travel(running, function()
		Rounds.start(round, which)
		running.ticks, running.update = now(running), Vars.state.updateId
	end)
end

-- The campaign that this world is one sector of: what is researched, and every sector there is a save of. Nil in any other
-- world.
function World.campaign(self: World): CampaignStatus?
	local campaign = open(self).campaign
	return if campaign == nil then nil else Campaign.status(campaign)
end

-- The whole campaign as a buffer, for createWorld's campaign.state: the sector that is played is saved in it first.
function World.saveCampaign(self: World): buffer
	local campaign = open(self).campaign
	if campaign == nil then
		fail("this world is no campaign")
	end
	return Campaign.save(campaign :: Campaign.Campaign)
end

-- The same as saveCampaign() gives in this tick, but only the writing of the world is done in it. The rest takes longer than that, reads nothing of the
-- game, and is the function that this returns: call it once, whenever you like, and it gives the buffer. It calls what setRest was given where it can
-- wait.
-- ahead: a large base takes a third of a second to write, all in one tick. With true most of that is done before, and this calls what setRest was given
-- on the way, which may yield, and then the world may be stepped: this returns some ticks later, and what the function gives is the campaign as it is then.
-- Only what buildings other than cores and storages hold, and their health, are a second or so older (SaveAhead). Errors if the world was closed.
function World.captureCampaign(self: World, ahead: boolean?): () -> buffer
	if open(self).campaign == nil then
		fail("this world is no campaign")
	end
	local options = if ahead then SaveAhead.write() else nil
	return Campaign.capture(open(self).campaign :: Campaign.Campaign, options)
end

-- The hexes of a "hexPvp" world, and who holds each: hex 0 of the events is the first. Other worlds have none.
function World.hexes(self: World): { Hex }
	local round = open(self).round
	return if round == nil then table.freeze({}) else Rounds.hexes(round)
end

-- Where each scene of a "show" world is to be seen: its name, the middle of the view in tiles, and how many of them from left to right and
-- from top to bottom. Other worlds have none.
function World.views(self: World): { View }
	local round = open(self).round
	return if round == nil then table.freeze({}) else Rounds.views(round)
end

-- Says where somebody looks: views, or other places of the world, as { x, y, width, height } in tiles. The scenes of a "show" world that nobody sees rest
-- then, each once its battle has begun. With nil all go on, as they do until this is called. Other worlds go on in any case.
function World.look(self: World, places: { Rounds.Place }?)
	local round = open(self).round
	if places ~= nil then
		if type(places) ~= "table" then
			fail("where somebody looks is a list of places")
		end
		for _, place in places do
			for _, field in { "x", "y", "width", "height" } do
				local value = if type(place) == "table" then (place :: any)[field] else nil
				if type(value) ~= "number" or value - value ~= 0 then
					fail(`a place's {field} is a number of tiles`)
				end
			end
		end
	end
	if round ~= nil then
		Rounds.look(round, places)
	end
end

-- What has happened since the last call, in order.
function World.events(self: World): { Event }
	local running = open(self)
	local events = running.pending
	running.pending = {}
	return table.freeze(events)
end

-- What a player asks to build for a schematic with its middle at a tile, turned by quarters counterclockwise (0 if nil).
function World.schematicPlans(
	self: World,
	schematic: SchematicText.Text,
	x: number,
	y: number,
	rotation: number?
): { SchematicText.Plan }
	open(self)
	local ok, result = (pcall :: any)(
		SchematicText.plans,
		schematic,
		whole("a schematic's x", x, -MAX_SIZE, 2 * MAX_SIZE),
		whole("a schematic's y", y, -MAX_SIZE, 2 * MAX_SIZE),
		whole("a rotation", rotation or 0, 0, 3)
	)
	if not ok then
		fail(Plain.refused(result) or tostring(result))
	end
	return result
end

-- The game now as a file (.msav), which load() goes on from and Mindustry reads too. It holds what upstream's saves do:
-- not the players, nor bullets, nor the random state, so what it goes on as isn't this same game to the bit.
function World.save(self: World): buffer
	open(self)
	return Files.save()
end

-- save() in two halves, as captureCampaign() is saveCampaign(): the world is written now, or with `ahead` over some ticks, and the function that this
-- returns gives the file. It is the same to the byte as save() is in the tick in which this returns, but for what captureCampaign says is older.
function World.capture(self: World, ahead: boolean?): () -> buffer
	open(self)
	local options = if ahead then SaveAhead.write() else nil
	open(self)
	return Files.capture(options)
end

-- A hash of the game's whole state: the ground, every building and entity as a save writes them, the wave, the rules'
-- timers and the random state. Two worlds with the same one are the same game, and stay so if they are stepped alike.
function World.hash(self: World): string
	local running = open(self)
	local state = Vars.state
	local bytes = ByteArrayOutputStream.new(4096)
	local out = Writes.new(DataOutputStream.new(bytes))
	out:i(state.updateId)
	out:d(state.tick)
	out:i(state.wave)
	out:f(state.wavetime)
	out:i(state.enemies)
	out:bool(state.gameOver)
	for _, rand in { Mathf.rand, GlobalVars.rand } :: { any } do
		out:l(rand.seed0hi, rand.seed0lo)
		out:l(rand.seed1hi, rand.seed1lo)
	end
	for _, entry in state.rules.weather do
		out:f(entry.cooldown)
	end
	local tiles = Vars.world.tiles
	out:i(tiles.width)
	out:i(tiles.height)
	for _, tile in tiles do
		out:s(tile:floorID())
		out:s(tile:overlayID())
		out:s(tile:blockID())
		out:l(tile:getPackedData())
		local build = tile.build
		if build ~= nil and build.tile == tile then
			build:writeAll(out)
		end
	end
	for _, team in Team.all do
		local data = state.teams:getOrNull(team)
		if data ~= nil then
			for _, plan in data.plans do
				out:i(team.id)
				out:i(plan.x)
				out:i(plan.y)
				out:i(plan.rotation)
				out:i(plan.block.id)
			end
		end
	end
	for _, player in Groups.player do
		out:str(player:uuid())
		out:i(player.team.id)
		out:i(if player.unit == nil then -1 else player.unit.id)
		for _, value in { player.x, player.y, player.mouseX, player.mouseY, player.deathTimer } do
			out:f(value)
		end
		out:bool(player.shooting)
		out:bool(player.boosting)
		-- How far they may have gone since.
		out:i(math.min(Time.timeSinceMillis(player.con.lastReceivedClientTime), 1500))
	end
	-- Groups.all leaves units and bullets out. Effects only show, but draw from the random state above.
	for _, group in { Groups.all, Groups.unit, Groups.bullet } do
		out:i(group:size())
		for _, entity in group do
			-- A building was written with its tile.
			if type(entity.tile) == "table" and entity.tile.build == entity then
				continue
			end
			out:i(entity.id)
			out:b(entity:classId())
			if entity.x ~= nil then
				out:f(entity.x)
				out:f(entity.y)
			end
			if entity:serialize() then
				entity:write(out)
			elseif entity.vel ~= nil then
				-- A bullet, which no save holds.
				out:f(entity.vel.x)
				out:f(entity.vel.y)
				out:f(entity.damage or 0)
				out:f(entity.time or 0)
			end
		end
	end
	if running.round ~= nil then
		Rounds.write(running.round, out)
	end
	if running.campaign ~= nil then
		Campaign.write(running.campaign, out)
	end
	return string.format("%08x-%x", CRC32.of(bytes:toByteArray()), bytes:size())
end

-- The packs the world was made with, but for those of planets it doesn't allow.
function World.packs(self: World): { Packs.Loaded }
	return open(self).packs
end

function World.isClosed(self: World): boolean
	return games[self] == nil
end

-- Ends the world, and makes room for another.
function World.close(self: World)
	local running = games[self]
	if running == nil then
		return
	end
	games[self] = nil
	running.drop()
	running.keep()
	if running.round ~= nil then
		Rounds.stop(running.round)
	end
	if Host.current() == running.host then
		if running.campaign ~= nil then
			Campaign.close(running.campaign)
		end
		Vars.net:closeServer()
		running.host:leave()
	end
end

table.freeze(World)

return World
