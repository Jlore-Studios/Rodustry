--!strict
-- Rodustry: original file (GPL-3.0).
-- The bridges, the mass driver and the liquid source and void
-- at work, against Java: the worlds of data/upstream/vectors/distributionbridges.json, which
-- tools/extract/VectorsDistribution.java ran, replayed on the port's own Building, Tile and World and held to Java to
-- the bit (tests/distributionreplay.luau).

local replay = require("../../../../distributionreplay")

return replay.spec("distributionbridges", {
	-- The bolt it fires: MassDriverBolt.update (bullets).
	["mass drivers"] = "MassDriverBolt: not yet ported",
})
