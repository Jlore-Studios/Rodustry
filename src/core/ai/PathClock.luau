--!strict
-- Rodustry: original file (GPL-3.0).

-- What the two pathfinders (Pathfinder and ControlPathfinder) use in place of threads and the wall clock.
--
-- Upstream runs each pathfinder's loop on a thread of its own, which sleeps between passes, stops a pass after so many
-- milliseconds, and reads the wall clock for its refresh intervals. The pure core has no threads and no clock
-- (CLAUDE.md, rule 2), and the same intents must give the same paths, so here:
-- - Each game update (Trigger.afterGameUpdate) ends with a pass of each loop that is due. Nothing else runs meanwhile, so
--   upstream's synchronized blocks and volatile fields have nothing to do, and what a loop posts to the main thread
--   runs at once.
-- - Time is the game time the passes have seen, in ticks: advance() adds Time.delta once an update. It counts from 0
--   and only grows, whatever the world loaded; only differences are ever read. A tick is 1000/60 ms. Upstream's clock
--   moves by itself, so who asks within an update, before its passes, has to see that update's time too: now().
-- - The time limit of a pass is a number of tiles taken off a field's frontier: maxSteps, for each field and pass.
--   Upstream's limits (8 and 12 ms) let a small map's field finish in one pass, and a large one's in a few. A host that
--   has the time may raise it, and one that hasn't may lower it: a field's result is the same, only later. It must be
--   the same wherever the same game has to play the same way.
-- - ControlPathfinder's searches have a limit too: maxSearch, for each update, in nodes looked at. Upstream's have none,
--   since its thread takes as long as it takes, while the game goes on and units wait for their way. Here a pass that
--   has used up its update rests, and goes on where it was in the next one, so a big order's ways come some updates
--   later and are the same ways, in the same order.
local Time = require("../arc/util/Time")

local PathClock = {}

-- Ticks since the first update.
PathClock.ticks = 0

-- Whether an update is under way whose time isn't in ticks yet.
local within = false

-- How many tiles one pass may take off one flow field's frontier. A negative number is no limit.
PathClock.maxSteps = 5000

-- How many nodes ControlPathfinder's searches may look at in one update. What else takes time counts as so many nodes
-- (ControlPathfinder's REQUEST_STEPS and CLUSTER_STEPS). 20000 take about 12 ms under Lune. A negative number is no
-- limit. Like maxSteps, it must be the same wherever the same game has to play the same way.
PathClock.maxSearch = 20000

-- An update begins (Trigger.beforeGameUpdate).
function PathClock.begin()
	within = true
end

-- Counts an update.
function PathClock.advance()
	within = false
	PathClock.ticks += Time.delta
end

-- What ticks is in the passes of the update that is under way, or after the last one.
function PathClock.now(): number
	return if within then PathClock.ticks + Time.delta else PathClock.ticks
end

-- The milliseconds between an earlier now() and now(). Whole numbers of ticks come out exact enough to compare
-- with whole milliseconds: 6 ticks are 100 ms, not 99.99.
function PathClock.millisSince(ticks: number): number
	return (PathClock.now() - ticks) * 1000 / Time.toSeconds
end

return PathClock
