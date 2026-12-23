--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/FetchType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: plain-table constants.

-- What a fetch instruction reads from a team. all is upstream's array of them, by ordinal.
local JavaEnum = require("../java/JavaEnum")

local FetchType: { [string]: any } = {
	unit = JavaEnum.value("unit", 0),
	unitCount = JavaEnum.value("unitCount", 1),
	player = JavaEnum.value("player", 2),
	playerCount = JavaEnum.value("playerCount", 3),
	core = JavaEnum.value("core", 4),
	coreCount = JavaEnum.value("coreCount", 5),
	build = JavaEnum.value("build", 6),
	buildCount = JavaEnum.value("buildCount", 7),
}

FetchType.all = table.freeze(JavaEnum.values(FetchType))

return table.freeze(FetchType)
