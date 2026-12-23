--!strict
-- Rodustry: original file (GPL-3.0).
-- The conveyors, ducts, junctions, routers, sorters and gates
-- at work, against Java: the worlds of data/upstream/vectors/distributionitems.json, which
-- tools/extract/VectorsDistribution.java ran, replayed on the port's own Building, Tile and World and held to Java to
-- the bit (tests/distributionreplay.luau).

local replay = require("../../../../distributionreplay")
local keep = require("../../../../keep")

return keep({}, replay.spec("distributionitems"))
