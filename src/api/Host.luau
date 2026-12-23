--!strict
-- Rodustry: original file (GPL-3.0).
-- The game as a host runs it: upstream's dedicated server (HeadlessApplication with ServerLauncher's listeners), one
-- frame at a time. Whatever steps a world steps it through here: the API's worlds, and the parity harness.
--
--   local host = Host.launch()     loads the content and makes the empty game, as the server does when it starts
--   host:reset(seed)               an empty game, the same every time for the same seed
--   host:frame()                   one frame: the posted tasks, the clock, the async processes, the logic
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
local Connections = require("./Connections")
local Core = require("../core/arc/Core")
local EntityGroup = require("../core/entities/EntityGroup")
local Events = require("../core/arc/Events")
local GlobalVars: any = require("../core/logic/GlobalVars")
local Groups = require("../core/gen/Groups")
local HeadlessApplication = require("./HeadlessApplication")
local Lightning = require("../core/entities/Lightning")
local Log = require("../core/arc/util/Log")
local Mathf = require("../core/arc/math/Mathf")
local NetServer = require("../core/core/NetServer")
local PathClock = require("../core/ai/PathClock")
local Pools = require("../core/arc/util/pooling/Pools")
local PowerNode = require("../core/world/blocks/power/PowerNode")
local ServerLauncher = require("./ServerLauncher")
local Time = require("../core/arc/util/Time")
local Vars = require("../core/Vars")

-- These listen to events from the moment they load, for good, as Java's static blocks do. They load here, before a
-- launch collects the listeners that leave() drops. (tests/api/Host.spec.luau checks that the list is whole.)
require("../core/ai/RtsAI")
require("../core/logic/LExecutor")
require("../core/world/blocks/campaign/LandingPad")
require("../core/world/blocks/logic/LogicDisplay")

local Host = {}
Host.__index = Host

type Module = { [string]: any }
-- The fields of Core and Vars, and the statics a game changes.
type Globals = { core: Module, vars: Module, maxSteps: number, maxRange: number, level: Log.LogLevel }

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
	},
	Host
))

local current: Host? = nil

local function take(): Globals
	return {
		core = table.clone(Core) :: any,
		vars = table.clone(Vars) :: any,
		maxSteps = PathClock.maxSteps,
		maxRange = PowerNode.maxRange,
		level = Log.level,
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
	PathClock.maxSteps, PowerNode.maxRange = globals.maxSteps, globals.maxRange
	Log.level = globals.level
end

local function aTick(): number
	return 1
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
function Host.launch(): Host
	checkFree(2)
	local outside = take()
	-- Upstream's server writes who comes and what they say to its console. A host hears of that by events.
	Log.level = Log.LogLevel.warn
	local connections = Connections.provider()
	local launcher = ServerLauncher.new(connections)
	local app: any
	local ok, drop, listen = pcall(Events.collect, function()
		app = HeadlessApplication.new(launcher)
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
	}, Host)
	current = host
	return host
end

-- Whether another game's content has replaced this host's in the static fields that name it (Blocks.air, Items.copper).
-- Such a host can't run any more: launch a new one.
function Host.isStale(self: Host): boolean
	return not rawequal(self.content:block("air"), Blocks.air)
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
	self.connections:closeServer()
	Vars.net:disconnect()
	self.logic:reset()
	-- What was posted for a next frame that never came.
	self.app.runnables:run()
	-- A pooled entity draws its random fields when it's made and when it's freed, so none carries over, nor waits to be
	-- freed.
	Groups.updatePooling()
	Pools.clear()
	-- Entity ids from 0: past the last int, the next one starts over.
	EntityGroup.checkNextId(2147483647)
	-- Game time 0, and a clock a minute on or more, so that nothing timed before is still recent (the longest a module
	-- keeps is NetServer's six seconds between blocks), on a whole minute, so that milliseconds round the same way. No
	-- further: Time.globalTime is a float, which loses parts of a tick past 2^23, some 2,000 resets of a minute away.
	Time.setInternalTime(0)
	local ticks = math.round(Time.nanos() * 60 / 1e9)
	Time.setDeltaProvider(function()
		return 60 * 60 + -ticks % (60 * 60)
	end)
	Time.updateGlobal()
	Time.setDeltaProvider(aTick)
	-- What the server and the universe know from before: who was kicked, how long it has all lasted.
	Core.settings:clear()
	Vars.netServer = NetServer.new()
	local universe: any = Vars.universe
	universe.secondsField, universe.secondCounter, universe.turnField, universe.turnCounter = 0, 0, 0, 0
	Mathf.rand:setSeed(seed)
	GlobalVars.rand:setSeed(seed)
	Lightning.lastSeed = 0
	PowerNode.maxRange = self.maxRange
end

-- One frame of the game, as long as Time's delta provider says (a tick, unless the host sets another).
function Host.frame(self: Host)
	checkIn(self)
	self.app:frame()
end

-- Steps out of the port's globals.
function Host.leave(self: Host)
	checkIn(self)
	Groups.clear()
	Time.clear()
	self.drop()
	local inside = take()
	put(self.swapped)
	self.swapped = inside
	Time.setDeltaProvider(aTick)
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
