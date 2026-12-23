--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/CutsceneAction.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: plain-table constants.

-- What a cutscene instruction does to the player's camera and HUD. all is upstream's array of them, by ordinal.
local JavaEnum = require("../java/JavaEnum")

local CutsceneAction: { [string]: any } = {
	active = JavaEnum.value("active", 0),
	pan = JavaEnum.value("pan", 1),
	zoom = JavaEnum.value("zoom", 2),
	stop = JavaEnum.value("stop", 3),
	shake = JavaEnum.value("shake", 4),
	getHud = JavaEnum.value("getHud", 5),
	setHud = JavaEnum.value("setHud", 6),
}

CutsceneAction.all = table.freeze(JavaEnum.values(CutsceneAction))

return table.freeze(CutsceneAction)
