--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LCategory.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an icon is the name of the Icon that holds it.

-- The groups the logic editor sorts its instructions into.
--
-- icon is the name of the field of upstream's Icon that holds it, or nil.
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Pal = require("../graphics/Pal")
local Seq = require("../arc/struct/Seq")

local LCategory = {}
LCategory.__index = LCategory

export type LCategory = typeof(setmetatable(
	{} :: { name: string, id: number, color: Color.Color, icon: string? },
	LCategory
))

LCategory.all = Seq.new()

function LCategory.new(name: string, color: Color.Color, icon: string?): LCategory
	local self = setmetatable({ name = name, id = LCategory.all.size, color = color, icon = icon }, LCategory)
	LCategory.all:add(self)
	return self
end

LCategory.unknown = LCategory.new("unknown", Pal.darkishGray)
LCategory.io = LCategory.new("io", Pal.logicIo, "logicSmall")
LCategory.block = LCategory.new("block", Pal.logicBlocks, "effectSmall")
LCategory.operation = LCategory.new("operation", Pal.logicOperations, "settingsSmall")
LCategory.control = LCategory.new("control", Pal.logicControl, "rotateSmall")
LCategory.unit = LCategory.new("unit", Pal.logicUnits, "unitsSmall")
LCategory.world = LCategory.new("world", Pal.logicWorld, "terrainSmall")

function LCategory.localized(self: LCategory): string
	return Core.bundle:get("lcategory." .. self.name)
end

function LCategory.description(self: LCategory): string
	return Core.bundle:get("lcategory." .. self.name .. ".description")
end

function LCategory.compareTo(self: LCategory, o: LCategory): number
	return self.id - o.id
end

return LCategory
