--!strict
-- Rodustry: original file (GPL-3.0).
-- Entities as saves and snapshots have them, held to Java's: every unit type at work, written and read back; every form
-- a unit's controller was ever written in; and every revision of every entity's saved state (tests/unitruns.luau).
local Core = require("../../../src/core/arc/Core")
local Vars = require("../../../src/core/Vars")
local keep = require("../../keep")
local unitruns = require("../../unitruns")

return keep({ Core, Vars }, {
	["units, controllers and every old revision are written and read as Java does"] = unitruns.saves,
})
