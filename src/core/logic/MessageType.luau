--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/MessageType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: plain-table constants.

-- How a message instruction shows its text. all is upstream's array of them, by ordinal.
local JavaEnum = require("../java/JavaEnum")

local MessageType: { [string]: any } = {
	notify = JavaEnum.value("notify", 0),
	announce = JavaEnum.value("announce", 1),
	toast = JavaEnum.value("toast", 2),
	mission = JavaEnum.value("mission", 3),
}

MessageType.all = table.freeze(JavaEnum.values(MessageType))

return table.freeze(MessageType)
