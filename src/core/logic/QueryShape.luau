--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/QueryShape.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: plain-table constants.

-- The area a query instruction searches.
local JavaEnum = require("../java/JavaEnum")

local QueryShape: { [string]: any } = {
	circle = JavaEnum.value("circle", 0),
	rect = JavaEnum.value("rect", 1),
}

return table.freeze(QueryShape)
