--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/TileLayer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: plain-table constants.

-- The part of a tile getblock and setblock work on. all is upstream's array of them, by ordinal.
local JavaEnum = require("../java/JavaEnum")

local TileLayer: { [string]: any } = {
	floor = JavaEnum.value("floor", 0),
	ore = JavaEnum.value("ore", 1),
	block = JavaEnum.value("block", 2),
	building = JavaEnum.value("building", 3),
}

TileLayer.all = table.freeze(JavaEnum.values(TileLayer))
TileLayer.settable = table.freeze({ TileLayer.floor, TileLayer.ore, TileLayer.block })

return table.freeze(TileLayer)
