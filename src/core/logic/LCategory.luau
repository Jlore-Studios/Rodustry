--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LCategory.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: no icons or bundle text.

-- The groups the logic editor sorts its instructions into.
--
-- Partial (port/status.json): icon is nil, as the icons are the renderer's, and localized() and description() error
-- "not yet ported" until Core.bundle is.
local Color = require("../arc/graphics/Color")
local Pal = require("../graphics/Pal")
local Seq = require("../arc/struct/Seq")

local LCategory = {}
LCategory.__index = LCategory

export type LCategory = typeof(setmetatable(
	{} :: { name: string, id: number, color: Color.Color, icon: any },
	LCategory
))

LCategory.all = Seq.new()

function LCategory.new(name: string, color: Color.Color, icon: any?): LCategory
	local self = setmetatable({ name = name, id = LCategory.all.size, color = color, icon = icon }, LCategory)
	LCategory.all:add(self)
	return self
end

LCategory.unknown = LCategory.new("unknown", Pal.darkishGray)
LCategory.io = LCategory.new("io", Pal.logicIo)
LCategory.block = LCategory.new("block", Pal.logicBlocks)
LCategory.operation = LCategory.new("operation", Pal.logicOperations)
LCategory.control = LCategory.new("control", Pal.logicControl)
LCategory.unit = LCategory.new("unit", Pal.logicUnits)
LCategory.world = LCategory.new("world", Pal.logicWorld)

function LCategory.localized(_self: LCategory): string
	error("LCategory: not yet ported (Core.bundle)", 2)
end

function LCategory.description(_self: LCategory): string
	error("LCategory: not yet ported (Core.bundle)", 2)
end

function LCategory.compareTo(self: LCategory, o: LCategory): number
	return self.id - o.id
end

return LCategory
