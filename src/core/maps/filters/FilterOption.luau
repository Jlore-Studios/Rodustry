--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/FilterOption.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the options as data and their block filters; no widgets.

-- One setting of a map filter, as the editor shows it: a slider, a block picker or a toggle, with the setting's
-- bounds, its getter and its setter.
--
-- Partial (port/status.json): build(table), which makes the widget, waits for the UI and errors "not yet ported". The
-- block filters also ask the atlas whether a block has an icon. There is no atlas here, so a filter that gets that far
-- errors "not yet ported" on a client, and is false headless, as upstream's is.
local Blocks = require("../../content/Blocks")
local Vars = require("../../Vars")

local FilterOption = {}
FilterOption.__index = FilterOption

-- !headless && Core.atlas.isFound(b.fullIcon)
local function hasIcon(_b: any): boolean
	if Vars.headless then
		return false
	end
	error("FilterOption: not yet ported (the atlas)", 3)
end

function FilterOption.floorsOnly(b: any): boolean
	return (b:isFloor() and not b:isOverlay()) and hasIcon(b)
end

function FilterOption.wallsOnly(b: any): boolean
	return (not b:synthetic() and not b:isFloor()) and hasIcon(b) and b.inEditor
end

function FilterOption.floorsOptional(b: any): boolean
	return b == Blocks.air or ((b:isFloor() and not b:isOverlay()) and hasIcon(b))
end

function FilterOption.wallsOptional(b: any): boolean
	return (b == Blocks.air or ((not b:synthetic() and not b:isFloor()) and hasIcon(b))) and b.inEditor
end

function FilterOption.wallsOresOptional(b: any): boolean
	return b == Blocks.air or (((not b:synthetic() and not b:isFloor()) or b:isOverlay()) and hasIcon(b)) and b.inEditor
end

function FilterOption.oresOnly(b: any): boolean
	return b:isOverlay() and hasIcon(b)
end

function FilterOption.oresFloorsOptional(b: any): boolean
	return b:isFloor() and hasIcon(b)
end

function FilterOption.anyOptional(b: any): boolean
	return (FilterOption.floorsOnly(b) or FilterOption.wallsOnly(b) or FilterOption.oresOnly(b) or b == Blocks.air)
		and b.inEditor
end

function FilterOption.construct(self: any)
	-- Runs when the player changes the setting.
	self.changed = function() end
end

function FilterOption.build(_self: any, _table: any)
	error("FilterOption: not yet ported (UI)", 2)
end

local SliderOption = setmetatable({}, FilterOption)
SliderOption.__index = SliderOption
FilterOption.SliderOption = SliderOption

function SliderOption.new(
	name: string,
	getter: () -> number,
	setter: (number) -> (),
	min: number,
	max: number,
	step: number?
): any
	local self: any = setmetatable({}, SliderOption)
	FilterOption.construct(self)
	self.name = name
	self.getter = getter
	self.setter = setter
	self.min = min
	self.max = max
	-- 0.00001f, as a 32-bit float.
	self.step = step or 9.999999747378752e-06
	-- Java's display field; the method that sets it keeps the name.
	self.displayField = true
	return self
end

function SliderOption.display(self: any): any
	self.displayField = true
	return self
end

local BlockOption = setmetatable({}, FilterOption)
BlockOption.__index = BlockOption
FilterOption.BlockOption = BlockOption

function BlockOption.new(name: string, supplier: () -> any, consumer: (any) -> (), filter: (any) -> boolean): any
	local self: any = setmetatable({}, BlockOption)
	FilterOption.construct(self)
	self.name = name
	self.supplier = supplier
	self.consumer = consumer
	self.filter = filter
	return self
end

local ToggleOption = setmetatable({}, FilterOption)
ToggleOption.__index = ToggleOption
FilterOption.ToggleOption = ToggleOption

function ToggleOption.new(name: string, getter: () -> boolean, setter: (boolean) -> ()): any
	local self: any = setmetatable({}, ToggleOption)
	FilterOption.construct(self)
	self.name = name
	self.getter = getter
	self.setter = setter
	return self
end

return FilterOption
