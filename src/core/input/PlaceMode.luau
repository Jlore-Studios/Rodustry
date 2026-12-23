--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/input/PlaceMode.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- What dragging the cursor does.
local JavaEnum = require("../java/JavaEnum")

return table.freeze({
	none = JavaEnum.value("none", 0),
	breaking = JavaEnum.value("breaking", 1),
	placing = JavaEnum.value("placing", 2),
	schematicSelect = JavaEnum.value("schematicSelect", 3),
	rebuildSelect = JavaEnum.value("rebuildSelect", 4),
})
