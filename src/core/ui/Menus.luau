--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/Menus.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads are told apart by how many arguments they're given.

-- Class for handling menus and notifications across the network.
--
-- The translation:
-- - The remote methods are called through gen/Call, which runs them here.
-- - A MenuBuilder's token, a long, is an array of its two halves, { hi, lo }.
-- - An option of a menu can be nil. A row with nils in it needs its length (JavaArray.of, as TypeIO reads one).
-- - The listeners are functions: (player, option), (player, result) and (player, text).
-- - MenuDialog is made on first use, since a headless server has this module and no dialogs.
local Align = require("../arc/util/Align")
local Call = require("../gen/Call")
local Class = require("../java/Class")
local Core = require("../arc/Core")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local Fonts = require("./Fonts")
local Groups = require("../gen/Groups")
local IntMap = require("../arc/struct/IntMap")
local JavaArray = require("../java/JavaArray")
local MenuResult = require("./builder/MenuResult")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local ObjectMap = require("../arc/struct/ObjectMap")
local Pal = require("../graphics/Pal")
local Seq = require("../arc/struct/Seq")
local Vars = require("../Vars")
local lazy = require("../java/lazy")

local dialogClass = lazy(function(): any
	return require("../arc/scene/ui/Dialog")
end)

local Menus: any = {}
-- Private: what was registered, whose places are the ids.
Menus.menuListeners = Seq.new()
Menus.menuBuilderListeners = Seq.new()
Menus.textInputListeners = Seq.new()

local followUpMenus = IntMap.new()
local menuDialogs = IntMap.new()

-- Of WorldLabel's flags, those of a label without its own.
local flagBackground, flagOutline, flagAutoscale = 1, 2, 16

local menuDialog = lazy(function(): any
	local BaseDialog = (require :: any)("./dialogs/BaseDialog")
	local MenuDialog: any = setmetatable({}, BaseDialog)
	MenuDialog.__index = MenuDialog
	MenuDialog.__newindex = BaseDialog.__newindex
	Class.define(MenuDialog, {
		name = "mindustry.ui.Menus$MenuDialog",
		kind = "class",
		super = "mindustry.ui.dialogs.BaseDialog",
		opaque = true,
	})

	-- refresh images that are received after the dialog is already opened
	Events.on(EventType.TextureStreamEvent, function(e: any)
		for _, dialog in menuDialogs:values() do
			local imgs = dialog.images:get(e.name)
			if imgs ~= nil then
				local drawable = (Core.atlas :: any):drawable(e.name)
				imgs:each(function(img: any)
					img:setDrawable(drawable)
				end)
			end
		end
	end)

	function MenuDialog.new(): any
		local self = setmetatable({}, MenuDialog)
		BaseDialog.construct(self, "")
		-- retained for easy lookup if an element needs to be replaced
		self.idToElement = nil
		-- every streamed image built into this dialog, keyed by the region name
		self.images = ObjectMap.new()
		self.originalListener = nil
		self.wasHidden = false
		return self
	end

	function MenuDialog.addImages(self: any, images: any)
		for _, entry in images do
			self.images:getProv(entry.key, Seq.new):addAll(entry.value)
		end
	end

	return table.freeze(MenuDialog)
end)

-- Register a global menu listener. If no option is chosen, the option is returned as -1. This API is soft-deprecated; use
-- MenuBuilder and registerMenuBuilder instead.
function Menus.registerMenu(listener: (any, number) -> ()): number
	Menus.menuListeners:add(listener)
	return Menus.menuListeners.size - 1
end

-- Register a global menu builder listener. This is not the same as the 'old' MenuListener API; use it with MenuBuilder.
function Menus.registerMenuBuilder(listener: (any, any) -> ()): number
	Menus.menuBuilderListeners:add(listener)
	return Menus.menuBuilderListeners.size - 1
end

-- Register a *global* text input listener. If no text is provided, the text is returned as nil.
function Menus.registerTextInput(listener: (any, string?) -> ()): number
	Menus.textInputListeners:add(listener)
	return Menus.textInputListeners.size - 1
end

local function treeBuilder(): any
	return (require :: any)("./builder/UiTreeBuilder")
end

--use the MenuBuilder version instead of invoking this with Call
function Menus.menuBuilder(
	id: number,
	token: { number },
	title: string?,
	hideOnClick: boolean,
	hidePrevious: boolean,
	fillScreen: boolean,
	builder: any
)
	local dialog = menuDialog().new()
	dialog:setFillParent(fillScreen)
	if title ~= nil then
		dialog.title:setText(title)
	else
		dialog.titleTable:remove()
	end

	dialog:addCloseButton()

	dialog:update(function()
		if not Vars.net:active() then
			dialog:hide()
		end
	end)

	dialog:hidden(function()
		menuDialogs:remove(id)
		--let the server know nothing was selected
		if not dialog.wasHidden then
			local result = MenuResult.new()
			result.tokenHi, result.tokenLo = token[1], token[2]
			if Vars.net:client() then
				Call.menuBuilderChoose(Vars.player, id, result)
			end
		end
	end)

	dialog.originalListener = function(result: any)
		result.tokenHi, result.tokenLo = token[1], token[2]
		if Vars.net:client() then
			Call.menuBuilderChoose(Vars.player, id, result)
		end

		if hideOnClick then
			dialog.wasHidden = true --don't trigger the hidden listener
			dialog:hide()
		end
	end

	local result = treeBuilder().build(dialog.cont, builder, dialog.originalListener)
	dialog.idToElement = result.idElements
	dialog:addImages(result.images)

	local oldDialog = menuDialogs:remove(id)

	if hidePrevious and oldDialog ~= nil then
		--old dialog exists, replace it (show with no action)
		dialog:show(Core.scene, nil)
		oldDialog:hide(nil)
	else
		dialog:show()
	end

	menuDialogs:put(id, dialog)
end

function Menus.menuBuilderUpdate(id: number, tableId: string, builder: any)
	local dialog = menuDialogs:get(id)
	if dialog == nil then
		return
	end
	local Table = (require :: any)("../arc/scene/ui/layout/Table")
	local element = dialog.idToElement:get(tableId)
	if element == nil then
		return
	end
	local inner = if Obj.instanceOf(element, Table) then element else nil
	if
		inner == nil
		and Obj.instanceOf(element, (require :: any)("../arc/scene/ui/ScrollPane"))
		and element:getChildren().size > 0
	then
		local first = element:getChildren():first()
		inner = if Obj.instanceOf(first, Table) then first else nil
	end
	if inner == nil then
		return
	end

	inner:clear()
	local result = treeBuilder().build(inner, builder, function(res: any)
		--forward results to original listener
		dialog.originalListener(res)
	end)
	--save new element IDs and images
	dialog.idToElement:putAll(result.idElements)
	dialog:addImages(result.images)
end

function Menus.hideMenuBuilder(menuId: number)
	if not menuDialogs:containsKey(menuId) then
		return
	end
	menuDialogs:remove(menuId):hide()
end

--do not invoke any of the methods below directly, use Call

function Menus.menuBuilderChoose(player: any, menuId: number, results: any)
	if player ~= nil then
		Events.fire(EventType.MenuBuilderOptionChooseEvent.new(player, menuId, results))

		if menuId >= 0 and menuId < Menus.menuBuilderListeners.size then
			Menus.menuBuilderListeners:get(menuId)(player, results)
		end
	end
end

-- buttonListener: is given the option's number and the dialog.
local function newMenuDialog(
	title: string,
	message: string,
	options: { { any } },
	buttonListener: (number, any) -> ()
): any
	local dialog = dialogClass().new(title)
	local cont, titleTable = dialog.cont, dialog.titleTable
	dialog:setFillParent(true)
	dialog:removeChild(titleTable)
	cont:add(titleTable):width(400)

	cont:row()
	cont:image():width(400):pad(2):colspan(2):height(4):color(Pal.accent):bottom()
	cont:row()
	cont:paneCons(function(inner: any)
		inner:add(message):width(400):wrap():get():setAlignment(Align.center)
		inner:row()

		local option = 0
		for _, optionsRow in options do
			local length = JavaArray.length(optionsRow)
			if length == 0 then
				continue
			end
			local buttonRow = inner:row():table():get():row()
			local fullWidth = 400 - (length - 1) * 8 -- adjust to count padding as well
			local width = Num.idiv(fullWidth, length)
			local lastWidth = fullWidth - width * (length - 1) -- take the rest of space for uneven table

			for i = 1, length do
				local optionName = optionsRow[i]
				if optionName == nil then
					continue
				end

				local finalOption = option
				buttonRow
					:button(optionName, function()
						buttonListener(finalOption, dialog)
					end)
					:size(if i == length then lastWidth else width, 50)
					:pad(4)
				option += 1
			end
		end
	end):growX()
	return dialog
end

-- Shows a menu that fires a callback when an option is selected. If nothing is selected, -1 is returned.
function Menus.showMenu(title: string, message: string, options: { { any } }, callback: (number) -> ())
	local dialog = newMenuDialog(title, message, options, function(option: number, myself: any)
		callback(option)
		myself:hide()
	end)
	dialog:closeOnBack(function()
		callback(-1)
	end)
	dialog:show()
end

-- Shows a menu that hides when another followUp-menu is shown or when nothing is selected. See showMenu.
function Menus.showFollowUpMenu(
	menuId: number,
	title: string,
	message: string,
	options: { { any } },
	callback: (number) -> ()
)
	local dialog = newMenuDialog(title, message, options, function(option: number, myself: any)
		callback(option)
		if not Vars.state:isGame() then
			myself:hide()
		end
	end)
	dialog:closeOnBack(function()
		followUpMenus:remove(menuId)
		callback(-1)
	end)

	local oldDialog = followUpMenus:remove(menuId)
	if oldDialog ~= nil then
		dialog:show(Core.scene, nil)
		oldDialog:hide(nil)
	else
		dialog:show()
	end
	followUpMenus:put(menuId, dialog)
end

function Menus.menu(menuId: number, title: string?, message: string?, options: { { any } }?)
	Menus.showMenu(title or "", message or "", options or {}, function(option: number)
		Call.menuChoose(Vars.player, menuId, option)
	end)
end

function Menus.followUpMenu(menuId: number, title: string?, message: string?, options: { { any } }?)
	Menus.showFollowUpMenu(menuId, title or "", message or "", options or {}, function(option: number)
		Call.menuChoose(Vars.player, menuId, option)
	end)
end

function Menus.hideFollowUpMenu(menuId: number)
	if not followUpMenus:containsKey(menuId) then
		return
	end
	followUpMenus:remove(menuId):hide()
end

function Menus.menuChoose(player: any, menuId: number, option: number)
	if player ~= nil then
		Events.fire(EventType.MenuOptionChooseEvent.new(player, menuId, option))
		if menuId >= 0 and menuId < Menus.menuListeners.size then
			Menus.menuListeners:get(menuId)(player, option)
		end
	end
end

function Menus.textInput(
	textInputId: number,
	title: string?,
	message: string?,
	textLength: number,
	def: string?,
	numeric: boolean,
	allowEmpty: boolean?
)
	Vars.ui:showTextInput(
		title or "",
		message or "",
		textLength,
		def or "",
		numeric,
		allowEmpty or false,
		function(text: string)
			Call.textInputResult(Vars.player, textInputId, text)
		end,
		function()
			Call.textInputResult(Vars.player, textInputId, nil)
		end
	)
end

function Menus.textInputResult(player: any, textInputId: number, text: string?)
	if player ~= nil then
		Events.fire(EventType.TextInputEvent.new(player, textInputId, text))
		if textInputId >= 0 and textInputId < Menus.textInputListeners.size then
			Menus.textInputListeners:get(textInputId)(player, text)
		end
	end
end

function Menus.setHudText(message: string?)
	if message == nil then
		return
	end

	Vars.ui.hudfrag:setHudText(message)
end

function Menus.hideHudText()
	Vars.ui.hudfrag:toggleHudText(false)
end

-- TCP version
function Menus.setHudTextReliable(message: string?)
	Menus.setHudText(message)
end

function Menus.announce(message: string?)
	if message == nil then
		return
	end

	Vars.ui:announce(message)
end

function Menus.infoMessage(message: string?)
	if message == nil then
		return
	end

	Vars.ui:showText("", message)
end

-- (message, id, duration, align, top, left, bottom, right), or without the id.
function Menus.infoPopup(message: string?, ...: any)
	if select("#", ...) == 6 then
		Vars.ui:showInfoPopup(message, nil, ...)
	else
		Vars.ui:showInfoPopup(message, ...)
	end
end

Menus.infoPopupReliable = Menus.infoPopup

-- (message, id, duration, worldx, worldy, flags), (message, id, duration, worldx, worldy) or
-- (message, duration, worldx, worldy).
function Menus.label(message: string?, ...: any)
	local count = select("#", ...)
	if count == 5 then
		Vars.ui:showLabel(message, ...)
	elseif count == 4 then
		local id, duration, worldx, worldy = ...
		local flags = flagBackground + flagAutoscale + flagOutline
		Vars.ui:showLabel(message, id, duration, worldx, worldy, flags)
	else
		Menus.label(message, -1, ...)
	end
end

Menus.labelReliable = Menus.label

function Menus.infoToast(message: string?, duration: number)
	if message == nil then
		return
	end

	Vars.ui:showInfoToast(message, duration)
end

function Menus.warningToast(unicode: number, text: string?)
	local icons = (Fonts :: any).icon
	local char = unicode % 0x10000
	if text == nil or icons:getData():getGlyph(char) == nil then
		return
	end

	Vars.ui.hudfrag:showToast(Fonts.getGlyph(icons, char), text)
end

function Menus.openURI(uri: string?)
	if uri == nil then
		return
	end

	Vars.ui:showConfirm((Core.bundle :: any):format("linkopen", { uri }), function()
		Core.app:openURI(uri)
	end)
end

function Menus.copyToClipboard(text: string?)
	if text == nil then
		return
	end

	Vars.ui:showConfirm((Core.bundle :: any):format("clipboardcopy", { text }), function()
		Core.app:setClipboardText(text)
	end)
end

--internal use only
function Menus.removeWorldLabel(id: number)
	local label = (Groups.sync :: any):getByID(id)
	-- WorldLabelc is WorldLabel's own interface.
	local class = if label ~= nil then Class.of(label) else nil
	if class ~= nil and (class :: any):getSimpleName() == "WorldLabel" then
		label:remove()
	end
end

return table.freeze(Menus)
