--!strict
-- Rodustry: original file (GPL-3.0).
-- The unloaders, containers, cores and the item and power sources
-- at work, against Java: the worlds of data/upstream/vectors/distributionstorage.json, which
-- tools/extract/VectorsDistribution.java ran, replayed on the port's own Building, Tile and World and held to Java to
-- the bit (tests/distributionreplay.luau).

local replay = require("../../../../distributionreplay")
local keep = require("../../../../keep")

return keep({}, replay.spec("distributionstorage"))
