--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/meta/BlockStatus.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: translated to Luau.

-- A JavaEnum whose constants also carry the color the status is drawn with.
local Color = require("../../arc/graphics/Color")
local JavaEnum = require("../../java/JavaEnum")
local Pal = require("../../graphics/Pal")

export type BlockStatus = JavaEnum.Value & { color: any }

local function value(name: string, ordinal: number, color: any): BlockStatus
	return table.freeze({ name = name, ordinal = ordinal, color = color })
end

local BlockStatus = table.freeze({
	active = value("active", 0, Color.valueOf("5ce677")),
	noOutput = value("noOutput", 1, Color.orange),
	noInput = value("noInput", 2, Pal.remove),
	logicDisable = value("logicDisable", 3, Color.valueOf("8a73c6")),
	-- identical to inactive, but makes blocks draw a special timer over them when hovered
	inactiveUnitFactory = value("inactiveUnitFactory", 4, Color.lightGray),
	inactive = value("inactive", 5, Color.lightGray),
})

return BlockStatus
