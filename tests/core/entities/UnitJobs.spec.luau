--!strict
-- Rodustry: original file (GPL-3.0).
-- Whole units in a world, held to Java's: builders, miners and carriers at work, and the unit a block lends its controller (tests/unitruns.luau).
local unitruns = require("../../unitruns")

local tests = unitruns.maps(7, 99)

tests["a block's own unit follows its building as Java's does"] = unitruns.blockUnit
tests["wave groups' units come, and die of caps and environments, as Java's do"] = unitruns.waves

return tests
