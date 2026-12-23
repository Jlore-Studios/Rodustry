--!strict
-- Rodustry: original file (GPL-3.0).
-- What the other runs of units were shown not to reach, held to Java: tanks over what they break, what a legged unit's
-- end and a dying unit's weapons do, units put down between walls, how much a carrier takes, a snapshot of a player's own
-- unit, a target dummy's hits and the abilities of a unit that was read (tests/unitruns.luau, gaps).
local keep = require("../../keep")
local unitruns = require("../../unitruns")
local Vars = require("../../../src/core/Vars")

return keep({ Vars }, {
	["tanks, ends, drops, loads, own snapshots and dummies are Java's"] = unitruns.gaps,
})
