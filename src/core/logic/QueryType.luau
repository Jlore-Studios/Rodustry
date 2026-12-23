--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/QueryType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: plain-table constants.

-- What a query instruction searches for.
local JavaEnum = require("../java/JavaEnum")

local QueryType: { [string]: any } = {
	unit = JavaEnum.value("unit", 0),
	building = JavaEnum.value("building", 1),
	bullet = JavaEnum.value("bullet", 2),
}

--TODO: bullets are bugged due to stale references w/ pooling and thus not query-able.
QueryType.queryable = table.freeze({ QueryType.unit, QueryType.building })

return table.freeze(QueryType)
