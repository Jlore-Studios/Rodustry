--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LLocate.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: plain-table constants.

-- What a ulocate instruction looks for. all is upstream's array of them, by ordinal.
local JavaEnum = require("../java/JavaEnum")

local LLocate: { [string]: any } = {
	ore = JavaEnum.value("ore", 0),
	building = JavaEnum.value("building", 1),
	spawn = JavaEnum.value("spawn", 2),
	damaged = JavaEnum.value("damaged", 3),
}

LLocate.all = table.freeze(JavaEnum.values(LLocate))

return table.freeze(LLocate)
