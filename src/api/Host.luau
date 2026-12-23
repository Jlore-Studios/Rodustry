--!strict
-- Rodustry: original file (GPL-3.0).
-- One frame of the game, in the order upstream's dedicated server runs it (HeadlessApplication.mainLoop with
-- ServerLauncher's listeners): the clock, the async processes' begin, the logic, and
-- their end. Whatever steps a world steps it through here: the API's worlds, and the parity harness.
--
-- Upstream also runs threads: the flow-field pathfinder's, the control pathfinder's and the fog's. The core has none.
-- A class whose Java has a thread gives one turn of the thread's loop as a method, and frame() calls it between frames,
-- as often as the thread's own sleep would let it, on the frames' clock (Time.millis). tools/parity/ParityRun.java runs
-- Java's threads the same way, so the two can be compared.
--
-- What isn't ported yet is nil in Vars, and its turn is passed over: whatever needs it errors where it is used.
local Time = require("../core/arc/util/Time")
local Vars = require("../core/Vars")

local Host = {}

-- The sleep between two turns of each pathfinder's thread, in milliseconds: upstream's updateInterval in each.
Host.PATHFINDER_INTERVAL = 16
Host.CONTROL_PATH_INTERVAL = 33

local lastPathfinder = -math.huge
local lastControlPath = -math.huge

-- Call this once a world has loaded, before its first frame: each thread starts with a turn, then sleeps.
function Host.loaded()
	lastPathfinder = -math.huge
	lastControlPath = -math.huge
end

-- One turn of each thread that is due.
local function turns()
	local vars = Vars :: any
	local now = Time.millis()
	if vars.pathfinder ~= nil and now - lastPathfinder >= Host.PATHFINDER_INTERVAL then
		lastPathfinder = now
		vars.pathfinder:run()
	end
	if vars.controlPath ~= nil and now - lastControlPath >= Host.CONTROL_PATH_INTERVAL then
		lastControlPath = now
		vars.controlPath:run()
	end
	if vars.fogControl ~= nil then
		vars.fogControl:run()
	end
end

-- One frame of `logic`'s game (a core/Logic).
function Host.frame(logic: any)
	-- Not yet ported: the tasks upstream posts for the next frame (Core.app.post), which run here. Arc's Core has them.
	Time.updateGlobal()
	local asyncCore = (Vars :: any).asyncCore
	if asyncCore ~= nil then
		asyncCore:begin()
	end
	logic:update()
	if asyncCore ~= nil then
		asyncCore:end_()
	end
	turns()
end

return Host
