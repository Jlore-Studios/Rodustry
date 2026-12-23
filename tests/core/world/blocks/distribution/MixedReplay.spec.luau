--!strict
-- Rodustry: original file (GPL-3.0).
-- The lane's blocks thrown together at random, against Java: belts, ducts, stack conveyors, unloaders and bridges that
-- run while they are set, filled, boosted, switched off and torn down. data/upstream/vectors/distributionmixed.json,
-- which tools/extract/VectorsDistribution.java ran (jumble), replayed by tests/distributionreplay.luau.

local replay = require("../../../../distributionreplay")
local keep = require("../../../../keep")

return keep({}, replay.spec("distributionmixed"))
