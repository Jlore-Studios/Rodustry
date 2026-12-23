--!strict
-- Rodustry: original file (GPL-3.0).
-- The bridges, the mass driver and the liquid source and void
-- at work, against Java: the worlds of data/upstream/vectors/distributionbridges.json, which
-- tools/extract/VectorsDistribution.java ran, replayed on the port's own Building, Tile and World and held to Java to
-- the bit (tests/distributionreplay.luau).

local replay = require("../../../../distributionreplay")
local keep = require("../../../../keep")

return keep(
	{},
	replay.spec("distributionbridges", {
		-- MassDriverBuild.fire: BulletType.create (bullets).
		["mass drivers"] = "BulletType: not yet ported",
	})
)
