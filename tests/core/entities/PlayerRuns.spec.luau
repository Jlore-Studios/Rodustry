--!strict
-- Rodustry: original file (GPL-3.0).
-- Players at work, held to Java's (tests/unitruns.luau): four of them, one the game's own, take units and leave them, die,
-- spawn at cores, change sides and are sent snapshots for 1,500 ticks. Then the plans a player shows others, labels, marks on
-- the ground and cores on their way up.
local unitruns = require("../../unitruns")

return {
	["marks on the ground and launching cores draw as Java's do"] = unitruns.draws,
	["marks are left where Java leaves them, and by wrecks"] = unitruns.marks,
	["players, their plans and labels do as Java's do"] = unitruns.players,
}
