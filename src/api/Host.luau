--!strict
-- Rodustry: original file (GPL-3.0).
-- One frame of the game, in the order upstream's dedicated server runs it (HeadlessApplication.mainLoop with
-- ServerLauncher's listeners): the clock, the async processes' begin, the logic, and their end. Whatever steps a world
-- steps it through here: the API's worlds, and the parity harness.
--
-- Upstream also runs threads: the flow-field pathfinder's, the control pathfinder's and the fog's. The core has none.
-- The pathfinders make a pass of their thread's loop at the end of each game update (core/ai/PathClock). The fog's
-- threads work whenever there are events for them, so FogControl gives one turn of each as run(), and frame() calls it.
-- tools/parity/ParityRun.java runs Java's threads as often, so the two can be compared.
--
-- What isn't ported yet is nil in Vars, and its turn is passed over: whatever needs it errors where it is used.
local Time = require("../core/arc/util/Time")
local Vars = require("../core/Vars")

local Host = {}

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
	local fogControl = (Vars :: any).fogControl
	if fogControl ~= nil then
		fogControl:run()
	end
end

return Host
