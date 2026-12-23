--!strict
-- Rodustry: original file (GPL-3.0).
-- Whole units in a world, held to Java's: the other unit types (tests/unitruns.luau).
local unitruns = require("../../unitruns")

local tests = unitruns.maps(4, 6)

tests["loads, short items, strides and ores are judged as Java judges them"] = unitruns.moments

return tests
