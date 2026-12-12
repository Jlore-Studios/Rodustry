--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/Category.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: translated to Luau.

-- The place menu's categories. A JavaEnum whose constants also have Java's methods, prev() and next(), through their
-- metatable; all is values(), in ordinal order: iterate that.
local JavaEnum = require("../java/JavaEnum")

local Category: { [string]: any } = {}

local Methods = {}
Methods.__index = Methods

local function value(name: string, ordinal: number): any
	return table.freeze(setmetatable({ name = name, ordinal = ordinal }, Methods))
end

-- Offensive turrets.
Category.turret = value("turret", 0)
-- Blocks that produce raw resources, such as drills.
Category.production = value("production", 1)
-- Blocks that move items around.
Category.distribution = value("distribution", 2)
-- Blocks that move liquids around.
Category.liquid = value("liquid", 3)
-- Blocks that generate or transport power.
Category.power = value("power", 4)
-- Walls and other defensive structures.
Category.defense = value("defense", 5)
-- Blocks that craft things.
Category.crafting = value("crafting", 6)
-- Blocks that create units.
Category.units = value("units", 7)
-- Things for storage or passive effects.
Category.effect = value("effect", 8)
-- Blocks related to logic.
Category.logic = value("logic", 9)

-- values(): computed before the all field joins the table, which JavaEnum.values would trip on.
local all = JavaEnum.values(Category :: any)
Category.all = table.freeze(all)

function Methods.prev(self: any): any
	return all[(self.ordinal - 1 + #all) % #all + 1]
end

function Methods.next(self: any): any
	return all[(self.ordinal + 1) % #all + 1]
end

return table.freeze(Category)
