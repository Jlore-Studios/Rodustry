--!strict
-- Rodustry: original file (GPL-3.0).
-- The game as a host runs it: upstream's dedicated server (HeadlessApplication with ServerLauncher's listeners), one
-- frame at a time. Whatever steps a world steps it through here: the API's worlds, and the parity harness.
--
--   local host = Host.launch()     loads the content and makes the empty game, as the server does when it starts
--   host:frame()                   one frame: the posted tasks, the clock, the async processes, the logic
--   host:close()                   ends it, and puts Core and Vars back as they were
--
-- Upstream keeps its one game in statics (Vars, Groups, Events), and so does the port. So a Luau VM holds one host at a
-- time: launch() errors while another is open. The game's content is made anew by each launch.
--
-- Upstream also runs threads: the flow-field pathfinder's, the control pathfinder's and the fog's. The core has none.
-- The pathfinders make a pass of their thread's loop at the end of each game update (core/ai/PathClock), and the fog
-- does its work inside FogControl.update(). tools/parity/ParityRun.java runs Java's threads as often, so the two can be
-- compared.
local Core = require("../core/arc/Core")
local Events = require("../core/arc/Events")
local Groups = require("../core/gen/Groups")
local HeadlessApplication = require("./HeadlessApplication")
local ServerLauncher = require("./ServerLauncher")
local Time = require("../core/arc/util/Time")
local Vars = require("../core/Vars")

-- These listen to events from the moment they load, for good, as Java's static blocks do. They load here, before a
-- launch collects the listeners that close() drops. (tests/api/Host.spec.luau checks that the list is whole.)
require("../core/ai/RtsAI")
require("../core/logic/LExecutor")
require("../core/world/blocks/campaign/LandingPad")
require("../core/world/blocks/logic/LogicDisplay")

local Host = {}
Host.__index = Host

type Fields = { [string]: any }

export type Host = typeof(setmetatable(
	{} :: {
		app: any,
		-- the game's core/Logic
		logic: any,
		drop: () -> (),
		core: Fields,
		vars: Fields,
	},
	Host
))

local open: Host? = nil

local function putBack(module: any, before: Fields)
	for field in table.clone(module) do
		if before[field] == nil then
			module[field] = nil
		end
	end
	for field, value in before do
		module[field] = value
	end
end

-- The host that is open, or nil.
function Host.current(): Host?
	return open
end

-- Starts the game with its content loaded, in the menu state and with no map.
function Host.launch(): Host
	if open ~= nil then
		error("Host: another host is open, and a VM holds one game: close() it first", 2)
	end
	local core, vars = table.clone(Core) :: any, table.clone(Vars) :: any
	local launcher = ServerLauncher.new()
	local app: any
	local ok, drop = pcall(Events.collect, function()
		app = HeadlessApplication.new(launcher)
		app:init()
	end)
	if not ok then
		putBack(Core, core)
		putBack(Vars, vars)
		error(drop, 0)
	end
	local host = setmetatable({ app = app, logic = launcher.logic, drop = drop, core = core, vars = vars }, Host)
	open = host
	return host
end

-- One frame of the game, as long as Time's delta provider says (a tick, unless the host sets another).
function Host.frame(self: Host)
	if open ~= self then
		error("Host: this host is closed", 2)
	end
	self.app:frame()
end

-- Ends the game: its entities and timers go, its listeners stop, and Core and Vars are what they were at launch().
function Host.close(self: Host)
	if open ~= self then
		error("Host: this host is closed", 2)
	end
	open = nil
	Groups.clear()
	Time.clear()
	self.drop()
	putBack(Core, self.core)
	putBack(Vars, self.vars)
end

return Host
