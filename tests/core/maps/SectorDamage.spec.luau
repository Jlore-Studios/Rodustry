--!strict
-- Rodustry: original file (GPL-3.0).
-- What an attack does to a sector no one plays (src/core/maps/SectorDamage), against Java: the bases of
-- data/upstream/vectors/sectordamage.json, which tools/extract/VectorsDistribution.java built and damaged, built again on
-- the port's own tiles and damaged the same. What is left is held to Java to the bit, with the plans to rebuild.

local keep = require("../../keep")
local replay = require("../../distributionreplay")

return keep({}, replay.spec("sectordamage"))
