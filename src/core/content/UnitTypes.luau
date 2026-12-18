--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/UnitTypes.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the unit types' values are data.

-- The base game's unit types. Upstream's load() constructs each with its values in code. Here load() has
-- ContentData build them from the content dump (./data/unit.luau), which sets these fields, upstream's
-- names (UnitTypes.dagger), as it goes; each is nil until load() runs, and a block's constructor that
-- reads one made before it (TargetDummy's unitType, UnitTypes.dummy) finds it, as in Java.
-- ContentData.finish sets their values once every type is loaded.
local ContentData = require("./ContentData")

local UnitTypes: { [string]: any } = {}

function UnitTypes.load()
	ContentData.load("unit", "UnitTypes", UnitTypes)
end

return UnitTypes
