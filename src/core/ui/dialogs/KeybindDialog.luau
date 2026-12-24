--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/KeybindDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Shows and changes the keys.
local Align = require("../../arc/util/Align")
local Binding = require("../../input/Binding")
local Class = require("../../java/Class")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Dialog = require("../../arc/scene/ui/Dialog")
local Icon = require("../../gen/Icon")
local Image = require("../../arc/scene/ui/Image")
local InputListener = require("../../arc/scene/event/InputListener")
local JavaString = require("../../java/JavaString")
local KeyBind = require("../../arc/input/KeyBind")
local KeyCode = require("../../arc/input/KeyCode")
local Pal = require("../../graphics/Pal")
local ScrollPane = require("../../arc/scene/ui/ScrollPane")
local Strings = require("../../arc/util/Strings")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local Time = require("../../arc/util/Time")

local Axis = KeyBind.Axis

local KeybindDialog: any = setmetatable({}, Dialog)
KeybindDialog.__index = KeybindDialog
KeybindDialog.__newindex = (Dialog :: any).__newindex

export type KeybindDialog = any

local rebuildBinds: (any) -> ()

function KeybindDialog.construct(self: any)
	(Dialog :: any).construct(self, Core.bundle:get("keybind.title"))
	self.rebindKey = nil
	self.rebindAxis = false
	self.rebindMin = true
	self.minKey = nil
	self.rebindDialog = nil
	self.searchText = ""
	self:addCloseButton()
	self:setFillParent(true)
	self.title:setAlignment(Align.center)
	self.titleTable:row()
	self.titleTable:add(Image.new()):growX():height(3):pad(4):get():setColor(Pal.accent)
	self.bindsTable = Table.new()
	local pane = ScrollPane.new(self.bindsTable)
	pane:setFadeScrollBars(false)

	self:top()

	self.cont
		:tableCons(function(t: any)
			t:left()
			t:image(Icon.zoom)
			local field = t:field(self.searchText, function(res: string)
				self.searchText = res
				rebuildBinds(self)
			end)
				:growX()
				:get()

			self:shown(function()
				self.searchText = ""
				field:setText("")
				rebuildBinds(self)
				Core.app:post(function()
					field:requestKeyboard()
				end)
			end)
		end)
		:fillX()
		:padBottom(4)
		:top()

	self.cont:row()
	self.cont:add(pane):grow()
	-- Its rows come with each showing. Upstream makes them here too, which nobody sees.
end

function KeybindDialog.new(): KeybindDialog
	local self = setmetatable({}, KeybindDialog)
	KeybindDialog.construct(self)
	return self
end

function KeybindDialog.addCloseButton(self: KeybindDialog)
	self.buttons
		:button("@back", Icon.left, function()
			self:hide()
		end)
		:size(210, 64)

	self:keyDown(function(key: any)
		if key == KeyCode.escape or key == KeyCode.back then
			self:hide()
		end
	end)
end

function rebuildBinds(self: any)
	local bindsTable = self.bindsTable
	bindsTable:clear()

	bindsTable:add():height(10)
	bindsTable:row()

	local bundle = Core.bundle :: any
	local lastCategory: string? = nil
	local tstyle = Styles.grayt

	local bw, bh = 140, 40

	for _, keybind in KeyBind.all do
		local name = keybind.name
		if
			self.searchText ~= ""
			and string.find(
					JavaString.toLowerCase(bundle:get(`keybind.{name}.name`, name)),
					JavaString.toLowerCase(self.searchText),
					1,
					true
				)
				== nil
		then
			continue
		end

		if lastCategory ~= keybind.category and keybind.category ~= nil then
			bindsTable
				:add(bundle:get(`category.{keybind.category}.name`, Strings.capitalize(keybind.category)))
				:color(Color.gray)
				:colspan(4)
				:pad(10)
				:padBottom(4)
				:row()
			bindsTable:image():color(Color.gray):fillX():height(3):pad(6):colspan(4):padTop(0):padBottom(10):row()
			lastCategory = keybind.category
		end

		if Axis.instanceOf(keybind.defaultValue) then
			bindsTable
				:add(bundle:get(`keybind.{name}.name`, Strings.capitalize(name)), Color.white)
				:left()
				:padRight(40)
				:padLeft(8)

			bindsTable
				:labelWrap(function(): string
					local axis = keybind.value
					return if axis.key ~= nil
						then axis.key:getName()
						else axis.min:getName() .. " [red]/[] " .. axis.max:getName()
				end)
				:color(Pal.accent)
				:left()
				:minWidth(90)
				:fillX()
				:padRight(20)

			bindsTable
				:button("@settings.rebind", tstyle, function()
					self.rebindAxis = true
					self.rebindMin = true
					self:openDialog(keybind)
				end)
				:size(bw, bh)
		else
			bindsTable
				:add(bundle:get(`keybind.{name}.name`, Strings.capitalize(name)), Color.white)
				:left()
				:padRight(40)
				:padLeft(8)
			bindsTable
				:add(keybind.value.key:getName())
				:update(function(l: any)
					l:setText(keybind.value.key:getName())
					l:setColor(if keybind.value.key == KeyCode.unset then Color.darkGray else Pal.accent)
				end)
				:color(Pal.accent)
				:left()
				:minWidth(90)
				:padRight(20)

			bindsTable
				:button("@settings.rebind", tstyle, function()
					self.rebindAxis = false
					self.rebindMin = false
					self:openDialog(keybind)
				end)
				:size(bw, bh)
		end
		if keybind ~= Binding.menu then
			bindsTable
				:button("@settings.resetKey", tstyle, function()
					keybind:resetToDefault()
				end)
				:disabledBoolf(function(_t: any): boolean
					return keybind:isDefault()
				end)
				:size(bw, bh)
				:pad(2)
				:padLeft(4)
		end
		bindsTable:row()
	end

	bindsTable
		:button("@settings.reset", Icon.refresh, tstyle, KeyBind.resetAll)
		:minWidth(200)
		:colspan(4)
		:padTop(4)
		:margin(10)
		:height(50)
		:fill()
end

function KeybindDialog.rebind(self: KeybindDialog, bind: any, newKey: any)
	if self.rebindKey == nil then
		return
	end
	self.rebindDialog:hide()
	local isAxis = Axis.instanceOf(bind.defaultValue)

	if isAxis then
		if newKey.axis or not self.rebindMin then
			bind.value = if newKey.axis then Axis.new(newKey) else Axis.new(self.minKey, newKey)
		end
	else
		bind.value = Axis.new(newKey)
	end
	bind:save()

	if self.rebindAxis and isAxis and self.rebindMin and not newKey.axis then
		self.rebindMin = false
		self.minKey = newKey
		self:openDialog(self.rebindKey)
	else
		self.rebindKey = nil
		self.rebindAxis = false
	end
end

-- Private.
function KeybindDialog.openDialog(self: KeybindDialog, keyBind: any)
	local blocker: any = InputListener.new()
	function blocker.touchDown(_: any, event: any, _x: number, _y: number, _pointer: number, _button: any): boolean
		event:cancel()
		return true
	end

	local bundle = Core.bundle :: any
	local bw, bh = 210, 64
	local rebindDialog = Dialog.new(bundle:get(`keybind.{keyBind.name}.name`, Strings.capitalize(keyBind.name)))
	rebindDialog.title:setAlignment(Align.center)
	rebindDialog.cont
		:add(if self.rebindAxis then bundle:get("keybind.press.axis") else bundle:get("keybind.press"))
		:pad(40)

	rebindDialog.buttons
		:button("@back", Icon.left, function()
			rebindDialog:hide()
		end)
		:size(bw, bh)
		:get()
		:addListener(blocker)
	rebindDialog.buttons
		:button("@settings.unbindKey", Icon.cancel, function()
			keyBind:unset()
			keyBind:save()
			rebindDialog:hide()
		end)
		:size(bw, bh)
		:get()
		:addListener(blocker)
	self.rebindDialog = rebindDialog

	self.rebindKey = keyBind

	rebindDialog.titleTable:getCells():first():pad(4)
	-- Java's reads the field each time: the dialog that is open then, and not always this one.
	local listener: any = InputListener.new()
	function listener.touchDown(_: any, _event: any, _x: number, _y: number, _pointer: number, button: any): boolean
		if Core.app:isAndroid() then
			return false
		end
		self:rebind(keyBind, button)
		return false
	end
	function listener.keyDown(_: any, _event: any, keycode: any): boolean
		self.rebindDialog:hide()
		self:rebind(keyBind, keycode)
		return false
	end
	function listener.scrolled(_: any, _event: any, _x: number, _y: number, _amountX: number, _amountY: number): boolean
		if not self.rebindAxis then
			return false
		end
		self.rebindDialog:hide()
		self:rebind(keyBind, KeyCode.scroll)
		return false
	end
	rebindDialog:addListener(listener)

	rebindDialog:show()
	Time.runTask(1, function()
		self:getScene():setScrollFocus(self.rebindDialog)
	end)
end

Class.define(KeybindDialog, {
	name = "mindustry.ui.dialogs.KeybindDialog",
	kind = "class",
	super = "arc.scene.ui.Dialog",
	opaque = true,
})

return table.freeze(KeybindDialog) :: any
