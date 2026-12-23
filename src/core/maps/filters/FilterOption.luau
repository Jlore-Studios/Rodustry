--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/FilterOption.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language's.

-- One setting of a map filter, as the editor shows it: a slider, a block picker or a toggle, with the setting's
-- bounds, its getter and its setter.
--
-- build(table) requires the interface's modules where it uses them: a game without a screen never does.
local Align = require("../../arc/util/Align")
local Blocks = require("../../content/Blocks")
local Core = require("../../arc/Core")
local KeyCode = require("../../arc/input/KeyCode")
local Strings = require("../../arc/util/Strings")
local Vars = require("../../Vars")

local FilterOption = {}
FilterOption.__index = FilterOption

-- !headless && Core.atlas.isFound(b.fullIcon)
local function hasIcon(b: any): boolean
	if Vars.headless then
		return false
	end
	return (Core.atlas :: any):isFound(b.fullIcon)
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
	error("AbstractMethodError: FilterOption.build", 2)
end

local function class(path: string): any
	return (require :: any)(path)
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

function SliderOption.build(self: any, parent: any)
	local Label = class("../../arc/scene/ui/Label")
	local Slider = class("../../arc/scene/ui/Slider")
	local Styles = class("../../ui/Styles")
	local Table = class("../../arc/scene/ui/layout/Table")
	local Touchable = class("../../arc/scene/event/Touchable")

	local base: any
	if not self.displayField then
		local l = Label.new("@filter.option." .. self.name)
		l:setWrap(true)
		l:setStyle(Styles.outlineLabel)
		base = l
	else
		local t = Table.new():marginLeft(11):marginRight(11)
		base = t
		t:add("@filter.option." .. self.name):growX():wrap():style(Styles.outlineLabel)
		t:label(function(): string
			return Strings.autoFixed(self.getter(), 2)
		end)
			:style(Styles.outlineLabel)
			:right()
			:labelAlign(Align.right)
			:padLeft(6)
	end
	base.touchableField = Touchable.disabled

	local slider = Slider.new(self.min, self.max, self.step, false)
	slider:moved(self.setter)
	slider:setValue(self.getter())
	if Vars.updateEditorOnChange then
		slider:changed(self.changed)
	else
		slider:released(self.changed)
	end

	parent:stack({ slider, base }):colspan(2):pad(3):growX():row()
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

function BlockOption.build(self: any, parent: any)
	local BaseDialog = class("../../ui/dialogs/BaseDialog")
	local Icon = class("../../gen/Icon")

	local button = parent
		:buttonCons(function(b: any)
			b:image(self.supplier().uiIcon)
				:update(function(i: any)
					i:getDrawable()
						:setRegion(
							if self.supplier() == Blocks.air then Icon.none:getRegion() else self.supplier().uiIcon
						)
				end)
				:size(Vars.iconSmall)
		end, function()
			local dialog = BaseDialog.new("@filter.option." .. self.name)
			dialog.cont
				:paneCons(function(t: any)
					local i = 0
					for _, block in Vars.content:blocks() do
						if not self.filter(block) then
							continue
						end

						t:image(if block == Blocks.air then Icon.none:getRegion() else block.uiIcon)
							:size(Vars.iconMed)
							:pad(3)
							:tooltip(if block == Blocks.air then "@none" else block.localizedName)
							:get()
							:clicked(function()
								self.consumer(block)
								dialog:hide()
								self.changed()
							end)
						i += 1
						if i % 10 == 0 then
							t:row()
						end
					end
					dialog:setFillParent(i > 100)
				end)
				:scrollX(false)

			dialog:addCloseButton()
			dialog:show()
		end)
		:pad(4)
		:margin(12)
		:get()

	button:clicked(KeyCode.mouseMiddle, function()
		Core.app:setClipboardText(self.supplier().name)
		Vars.ui:showInfoFade("@copied")
	end)

	button:clicked(KeyCode.mouseRight, function()
		local block = Vars.content:block(Core.app:getClipboardText())
		if block ~= nil and self.filter(block) then
			self.consumer(block)
			self.changed()
		end
	end)

	parent:add("@filter.option." .. self.name)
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

function ToggleOption.build(self: any, parent: any)
	parent:row()
	local check =
		parent:check("@filter.option." .. self.name, self.setter):growX():padBottom(5):padTop(5):center():get()
	check:setChecked(self.getter())
	check:changed(self.changed)
end

return FilterOption
