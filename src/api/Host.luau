--!strict
-- Rodustry: original file (GPL-3.0).
-- The game as a host runs it: upstream's dedicated server (HeadlessApplication with ServerLauncher's listeners), one
-- frame at a time. Whatever steps a world steps it through here: the API's worlds, and the parity harness.
--
--   local host = Host.launch()     loads the content and makes the empty game, as the server does when it starts
--   Host.launch(Settings.new())    the same, with settings that last: they are in the files, as a campaign needs them
--   host:reset(seed)               an empty game, the same every time for the same seed
--   host:frame(ticks)              one frame, a tick long if nil: the posted tasks, the clock, the async processes, the logic
--   host:leave(), host:enter()     steps out of the port's globals, and back in
--   host:close()                   leaves for good
--
-- Upstream keeps its one game in statics (Core, Vars, Groups, Events), and so does the port, so a Luau VM runs one host
-- at a time: launch() and enter() error while another is in. leave() empties the entity groups and the timers, puts
-- Core and Vars back as they were, and stops the host's listeners. What a host keeps while it is out is its content and
-- its empty game: after enter(), reset() it and load a map.
--
-- Upstream also runs threads: the flow-field pathfinder's, the control pathfinder's and the fog's. The core has none.
-- The pathfinders make a pass of their thread's loop at the end of each game update (core/ai/PathClock), and the fog a
-- turn of its two (FogControl.run). tools/parity/ParityRun.java runs Java's threads as often, so the two can be
-- compared.
local Blocks = require("../core/content/Blocks")
local Colors = require("../core/arc/graphics/Colors")
local Connections = require("./Connections")
local Core = require("../core/arc/Core")
local Effect = require("../core/entities/Effect")
local Damage: any = require("../core/entities/Damage")
local EntityGroup = require("../core/entities/EntityGroup")
local Events = require("../core/arc/Events")
local Fonts = require("../core/ui/Fonts")
local GlobalVars: any = require("../core/logic/GlobalVars")
local Groups = require("../core/gen/Groups")
local HeadlessApplication = require("./HeadlessApplication")
local Lightning = require("../core/entities/Lightning")
local Log = require("../core/arc/util/Log")
local Mathf = require("../core/arc/math/Mathf")
local NetServer = require("../core/core/NetServer")
local OrderedMap = require("../core/arc/struct/OrderedMap")
local PathClock = require("../core/ai/PathClock")
local Pools = require("../core/arc/util/pooling/Pools")
local PowerNode = require("../core/world/blocks/power/PowerNode")
local RegenProjector: any = require("../core/world/blocks/defense/RegenProjector")
local Scl = require("../core/arc/scene/ui/layout/Scl")
local ServerLauncher = require("./ServerLauncher")
local Team: any = require("../core/game/Team")
local Time = require("../core/arc/util/Time")
local Vars = require("../core/Vars")

-- These listen to events from the moment they load, for good, as Java's static blocks do (Events.onStatic). They load
-- here, so that every host has their listeners in the same order, before those of its launch.
-- (tests/api/Host.spec.luau checks that the list is whole.)
require("../core/ai/RtsAI")
require("../core/logic/LExecutor")
require("../core/mod/Mods")
require("../core/world/blocks/campaign/LandingPad")
require("../core/world/blocks/logic/LogicDisplay")

-- What a map of Arc's that is made without a size has room for.
local MAP_CAPACITY = 51

local Host = {}
Host.__index = Host

type Module = { [string]: any }
-- The fields of Core and Vars, and the statics a game changes.
type Globals = {
	core: Module,
	vars: Module,
	maxSteps: number,
	maxSearch: number,
	maxRange: number,
	level: Log.LogLevel,
	scale: number,
	names: Names,
}
-- What text names, which the server's start fills in: the colors, the icons, and each team's.
type Names = { colors: any, unicode: any, strings: any, emoji: { string } }

export type Host = typeof(setmetatable(
	{} :: {
		-- the HeadlessApplication, which is Core.app while the host is in
		app: any,
		-- the game's core/Logic
		logic: any,
		-- the server's connections, all of them the host's own
		connections: Connections.Provider,
		-- the ContentLoader, which is Vars.content while the host is in
		content: any,
		-- the globals to put back at the next enter() or leave()
		swapped: Globals,
		drop: () -> (),
		listen: () -> (),
		closed: boolean,
		-- PowerNode.maxRange before any node was built
		maxRange: number,
		-- How many effects the game has without a pack's.
		effects: number,
	},
	Host
))

local current: Host? = nil

local function takeNames(): Names
	local icons = Fonts.maps()
	local colors, emoji = OrderedMap.new(), {}
	colors:putAllOrderedMap(Colors.getColors())
	for i, team in Team.baseTeams do
		emoji[i] = team.emoji
	end
	return { colors = colors, unicode = icons.unicodeIcons:copy(), strings = icons.stringIcons:copy(), emoji = emoji }
end

local function putNames(names: Names)
	local icons, colors = Fonts.maps(), Colors.getColors()
	colors:clear()
	colors:putAllOrderedMap(names.colors)
	icons.unicodeIcons:clear()
	icons.unicodeIcons:putAll(names.unicode)
	icons.stringIcons:clear()
	icons.stringIcons:putAll(names.strings)
	for i, team in Team.baseTeams do
		team.emoji = names.emoji[i]
	end
end

local function take(): Globals
	return {
		core = table.clone(Core) :: any,
		vars = table.clone(Vars) :: any,
		maxSteps = PathClock.maxSteps,
		maxSearch = PathClock.maxSearch,
		maxRange = PowerNode.maxRange,
		level = Log.level,
		scale = Scl.getProduct(),
		names = takeNames(),
	}
end

local function putBack(module: Module, before: Module)
	for field in table.clone(module) do
		if before[field] == nil then
			module[field] = nil
		end
	end
	for field, value in before do
		module[field] = value
	end
end

local function put(globals: Globals)
	putBack(Core :: any, globals.core)
	putBack(Vars :: any, globals.vars)
	PathClock.maxSteps, PathClock.maxSearch = globals.maxSteps, globals.maxSearch
	PowerNode.maxRange = globals.maxRange
	Log.level = globals.level
	Scl.setProduct(globals.scale)
	putNames(globals.names)
end

-- How long the frame that runs is, in ticks.
local length = 1

local function frameLength(): number
	return length
end

local function checkFree(level: number)
	if current ~= nil then
		error("Host: another host is in, and a VM runs one game at a time: leave() it first", level + 1)
	end
end

-- The host that is in, or nil.
function Host.current(): Host?
	return current
end

-- Starts the game with its content loaded, in the menu state and with no map. The new host is in.
function Host.launch(store: any?): Host
	checkFree(2)
	local outside = take()
	-- Upstream's server writes who comes and what they say to its console. A host hears of that by events.
	Log.level = Log.LogLevel.warn
	local connections = Connections.provider()
	local launcher = ServerLauncher.new(connections)
	local app: any
	local ok, drop, listen = pcall(Events.collect, function()
		app = HeadlessApplication.new(launcher, store)
		app:init()
	end)
	if not ok then
		put(outside)
		error(drop, 0)
	end
	local host = setmetatable({
		app = app,
		logic = launcher.logic,
		connections = connections,
		content = Vars.content,
		swapped = outside,
		drop = drop,
		listen = listen :: any,
		closed = false,
		maxRange = PowerNode.maxRange,
		effects = #Effect.all,
	}, Host)
	current = host
	return host
end

-- Whether another game's content has replaced this host's in the static fields that name it (Blocks.air, Items.copper).
-- Such a host can't run any more: launch a new one.
function Host.isStale(self: Host): boolean
	return not rawequal(self.content:block("air"), Blocks.air)
end

-- A pack's effects end with its game. Upstream never forgets one, so there the next game's effects get other ids on a
-- machine that has played a pack than on one that hasn't, and TypeIO sends an effect as its id.
local function dropEffects(host: Host)
	for i = #Effect.all, host.effects + 1, -1 do
		Effect.all[i] = nil
	end
end

local function checkIn(host: Host)
	if current ~= host then
		error(`Host: this host is {if host.closed then "closed" else "out: enter() it first"}`, 3)
	end
end

-- An empty game in the menu state, with new Rules, that knows nothing of the one before it: the same seed and the same
-- steps from here on give the same game. Set its rules and load a map, then call logic:play().
function Host.reset(self: Host, seed: number)
	checkIn(self)
	-- Whatever the last frame's was: making a world reads it.
	Time.delta = 1
	self.connections:closeServer()
	Vars.net:disconnect()
	self.logic:reset()
	dropEffects(self)
	-- What was posted for a next frame that never came.
	self.app.runnables:run()
	-- A pooled entity draws its random fields when it's made and when it's freed, so none carries over, nor waits to be
	-- freed.
	Groups.updatePooling()
	Pools.clear()
	-- Entity ids from 0: past the last int, the next one starts over.
	EntityGroup.checkNextId(2147483647 - 1)
	-- Game time 0, and a clock a minute on: the longest a module keeps a time is NetServer's six seconds between blocks.
	-- No further, since Time.globalTime is a float, which loses parts of a tick past 2^23, some 1,500 resets away.
	Time.setInternalTime(0)
	Time.nextMinute()
	Time.setDeltaProvider(frameLength)
	-- What the server and the universe know from before: who was kicked, how long it has all lasted. A campaign with
	-- settings that last is gone too, so one that goes on isn't reset.
	Core.settings:clear()
	Vars.netServer = NetServer.new()
	local universe: any = Vars.universe
	universe.secondsField, universe.secondCounter, universe.turnField, universe.turnCounter = 0, 0, 0, 0
	Mathf.rand:setSeed(seed)
	GlobalVars.rand:setSeed(seed)
	Lightning.lastSeed = 0
	-- What regen projectors had yet to mend, by position, would mend what stands there now.
	RegenProjector.mendMap:clear(MAP_CAPACITY)
	RegenProjector.lastUpdateFrameHi, RegenProjector.lastUpdateFrameLo = 4294967295, 4294967295
	-- A map that has grown never shrinks, and goes through what it has in another order: the one that a blast hits in.
	Damage.damages:clear(MAP_CAPACITY)
	PowerNode.maxRange = self.maxRange
	-- A tile that changed in the last world's last tenth of a second would have this one's flow fields refreshed at another time.
	Vars.pathfinder.needsRefresh, Vars.pathfinder.lastRefreshTime = false, -math.huge
end

-- One frame of the game: a tick, or as many at once as it is told, as upstream's server takes when it is late
-- (ServerControl). Time's delta provider says so, unless someone set another.
function Host.frame(self: Host, ticks: number?)
	checkIn(self)
	length = ticks or 1
	self.app:frame()
	length = 1
end

-- Steps out of the port's globals.
function Host.leave(self: Host)
	checkIn(self)
	-- What a map or a pack changed of the content, which outlives the game.
	Vars.state.data:unload()
	dropEffects(self)
	Groups.clear()
	Time.clear()
	Time.delta = 1
	self.drop()
	local inside = take()
	put(self.swapped)
	self.swapped = inside
	Time.setDeltaProvider(frameLength)
	current = nil
end

-- Steps back in. Its game has no entities, so reset() it and load a map next.
function Host.enter(self: Host)
	if self.closed then
		error("Host: this host is closed", 2)
	end
	checkFree(2)
	if self:isStale() then
		error("Host: other content has been loaded since: launch() a new host", 2)
	end
	local outside = take()
	put(self.swapped)
	self.swapped = outside
	self.listen()
	current = self
end

-- Leaves for good, if it is in.
function Host.close(self: Host)
	if current == self then
		self:leave()
	end
	self.closed = true
end

return Host
