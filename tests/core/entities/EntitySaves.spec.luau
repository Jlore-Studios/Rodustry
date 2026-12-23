--!strict
-- Rodustry: original file (GPL-3.0).
-- Entities as saves and snapshots have them, held to Java's: every unit type at work, written and read back; every form
-- a unit's controller was ever written in; and every revision of every entity's saved state (tests/unitruns.luau).
local keep = require("../../keep")
local unitruns = require("../../unitruns")
local Vars = require("../../../src/core/Vars")

-- The first payload makes Vars.emptyTile.
return keep({ Vars }, {
	["units, controllers and every old revision are written and read as Java does"] = unitruns.saves,
})
