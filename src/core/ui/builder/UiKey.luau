--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/builder/UiKey.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau; valueOf is a function of the module.

-- Enum used for encoding properties as single bytes instead of passing strings around.
--
-- The translation: UiKey.all is Java's values() (from 1: Java's all[i] is all[i + 1]), and UiKey.valueOf(name) gives
-- nil where Java's throws.
local JavaEnum = require("../../java/JavaEnum")

-- Upstream's constants, in its order.
local NAMES = {
	-- node types
	"table",
	"pane",
	"stack",
	"label",
	"image",
	"button",
	"imageButton",
	"field",
	"check",
	"slider",
	"space",
	"defaults",
	"buttonTable",
	"row", -- NOTE: all node types must be before 'row'

	-- node-specific properties
	"text",
	"wrap",
	"region",
	"icon",
	"placeholder",
	"scaling",
	"background",
	"margin",
	"id",
	"hint",
	"maxLength",
	"checked",
	"min",
	"max",
	"step",
	"defaultValue",
	"clicked",
	"enter",
	"style",
	"group",
	"condition",
	"color",
	"disabled",

	-- cell properties
	"grow",
	"growX",
	"growY",
	"fill",
	"fillX",
	"fillY",
	"expand",
	"expandX",
	"expandY",
	"width",
	"height",
	"size",
	"minWidth",
	"maxWidth",
	"minHeight",
	"maxHeight",
	"pad",
	"padTop",
	"padLeft",
	"padBottom",
	"padRight",
	"align",
	"labelAlign",
	"colspan",
	"uniform",
	"uniformX",
	"uniformY",
}

local constants: { [string]: JavaEnum.Value } = {}
for i, name in NAMES do
	constants[name] = JavaEnum.value(name, i - 1)
end

local UiKey: { [string]: any } = table.clone(constants) :: any

UiKey.all = table.freeze(JavaEnum.values(constants))

function UiKey.valueOf(name: string): JavaEnum.Value?
	return constants[name]
end

return table.freeze(UiKey)
