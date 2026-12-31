--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/UI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: DiscordDialog, a link out of Roblox, is left out: a stand-in that is never shown. A text's tooltip is made when it is first shown. With UI.later, a host's switch, so are the dialogs that few players open. With ui.quick, a host's too, a dialog shows in the frame that opens it.

-- The game's user interface: its fragments and dialogs, and the messages anything can show.
--
-- The translation:
-- - Every showTextInput is one method, told apart by how many arguments it's given, and so is every other method whose
--   overloads differ in that.
-- - Upstream's fields are there once init makes them, so a host or a test can set hudfrag, loadfrag and the rest itself.
-- - loadUnits is the part of init that formatAmount needs.
-- - init requires what it makes as it makes it, since the fragments and dialogs use this module.
-- - init lets a host rest (Threads.rest) between the dialogs, which take long to make.
-- - printed and shown are the port's own: Roblox has every text filtered that another player sees.
-- - DiscordDialog opens a link that Roblox doesn't allow, so leftOut(name) stands for it: it isn't shown, which it never
--   is, and errors on anything else. A host removes the menu's button for it.
-- - later is a host's to set: the dialogs in LATER, the map editor above all, are made when one of the methods that others call opens
--   them, and their modules are loaded then. Until then what stands for one isn't shown.
-- - quick is a host's as well, before init: a dialog begins to show in the frame that opens it. Upstream's is wholly clear in that one, and is
--   seen from the second on.
local Actions = require("../arc/scene/actions/Actions")
local Align = require("../arc/util/Align")
local AssetDescriptor = require("../arc/assets/AssetDescriptor")
local ClickListener = require("../arc/scene/event/ClickListener")
local Collapser = require("../arc/scene/ui/layout/Collapser")
local Color = require("../arc/graphics/Color")
local Colors = require("../arc/graphics/Colors")
local Core = require("../arc/Core")
local Dialog = require("../arc/scene/ui/Dialog")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local Font = require("../arc/graphics/g2d/Font")
local Fonts = require("../ui/Fonts")
local Icon = require("../gen/Icon")
local Iconc = require("../gen/Iconc")
local IntMap = require("../arc/struct/IntMap")
local Interp = require("../arc/math/Interp")
local JavaString = require("../java/JavaString")
local KeyCode = require("../arc/input/KeyCode")
local Loadable = require("../arc/assets/Loadable")
local Log = require("../arc/util/Log")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local ObjectMap = require("../arc/struct/ObjectMap")
local Pal = require("../graphics/Pal")
local PerfCounter = require("./PerfCounter") :: any
local Scene = require("../arc/scene/Scene")
local Scl = require("../arc/scene/ui/layout/Scl")
local Seq = require("../arc/struct/Seq")
local Strings = require("../arc/util/Strings")
local Styles = require("../ui/Styles")
local Table = require("../arc/scene/ui/layout/Table")
local Tex = require("../gen/Tex")
local TextField = require("../arc/scene/ui/TextField")
local Threads = require("../arc/util/Threads")
local Time = require("../arc/util/Time")
local Tooltip = require("../arc/scene/ui/Tooltip")
local Touchable = require("../arc/scene/event/Touchable")
local Vars = require("../Vars")
local Vec2 = require("../arc/math/geom/Vec2")
local WidgetGroup = require("../arc/scene/ui/layout/WidgetGroup") :: any

local f32 = Num.f32

local UI = {}
UI.__index = UI

export type UI = any

-- Float.MAX_VALUE
local FLOAT_MAX = 3.4028234663852886e38

-- What stands for a dialog that is left out.
local function leftOut(name: string): any
	return setmetatable({
		isShown = function(): boolean
			return false
		end,
	}, {
		__index = function(_, key: any): never
			return error(`UI: left out ({name}.{key})`, 0)
		end,
		__newindex = function(_, key: any): never
			return error(`UI: left out ({name}.{key})`, 0)
		end,
	})
end

-- Whether the dialogs in LATER wait until somebody opens them. Off, as upstream's.
UI.later = false

-- Of the dialogs that others only call methods of: their modules, and those methods.
local LATER: { [string]: { make: () -> any, opens: { string } } } = {
	picker = {
		make = function()
			return (require :: any)("../ui/dialogs/ColorPicker")
		end,
		opens = { "showColor" },
	},
	effects = {
		make = function()
			return (require :: any)("../ui/dialogs/EffectsDialog")
		end,
		opens = { "show", "showCons" },
	},
	editor = {
		make = function()
			return (require :: any)("../editor/MapEditorDialog")
		end,
		opens = { "show", "beginEditMap", "resumeAfterPlaytest", "resumeEditing", "save" },
	},
	bans = {
		make = function()
			return (require :: any)("../ui/dialogs/BansDialog")
		end,
		opens = { "show" },
	},
	admins = {
		make = function()
			return (require :: any)("../ui/dialogs/AdminsDialog")
		end,
		opens = { "show" },
	},
	traces = {
		make = function()
			return (require :: any)("../ui/dialogs/TraceDialog")
		end,
		opens = { "show" },
	},
	fullText = {
		make = function()
			return (require :: any)("../ui/dialogs/FullTextDialog")
		end,
		opens = { "showText" },
	},
	campaignComplete = {
		make = function()
			return (require :: any)("../ui/dialogs/CampaignCompleteDialog")
		end,
		opens = { "showPlanet" },
	},
}

-- One of the dialogs in LATER, or what stands for it until it is opened.
local function dialogOf(self: any, name: string): any
	local of = LATER[name]
	if not UI.later then
		local class = of.make()
		Threads.rest()
		return class.new()
	end
	local stands: any = leftOut(name)
	-- It is hidden as it is.
	rawset(stands, "hide", function() end)
	for _, method in of.opens do
		rawset(stands, method, function(_: any, ...: any): ...any
			if self[name] == stands then
				self[name] = of.make().new()
			end
			local real = self[name]
			return real[method](real, ...)
		end)
	end
	return stands
end

-- A string of the bundle's, if it starts with "@".
local function translated(text: string): string
	return if string.sub(text, 1, 1) == "@" then (Core.bundle :: any):get(string.sub(text, 2)) else text
end

-- The units' letters, from the bundle: loadUnits sets them.
UI.billions, UI.millions, UI.thousands = nil :: string?, nil :: string?, nil :: string?

function UI.new(): UI
	local self: any = setmetatable({}, UI)
	self.quick = false
	self.lastAnnouncement = nil
	-- Maps popups to ids so that they can be removed or updated by id.
	self.popups = ObjectMap.new()
	-- Maps labels to ids so that they can be removed or updated by id.
	self.labels = IntMap.new()

	Events.on(EventType.ResetEvent, function()
		self.labels:clear()
		self.popups:clear()
	end)

	Fonts.loadFonts()
	return self
end

UI.getName = Loadable.getName

function UI.getDependencies(_self: UI): any
	return Seq.with(
		AssetDescriptor.new((require :: any)("./Control")),
		AssetDescriptor.new("outline", Font),
		AssetDescriptor.new("default", Font),
		AssetDescriptor.new((require :: any)("../mod/Mods"))
	)
end

function UI.loadColors()
	Colors.put("accent", Pal.accent)
	Colors.put("unlaunched", Color.valueOf("8982ed"))
	Colors.put("highlight", Pal.accent:cpy():lerp(Color.white, f32(0.3)))
	Colors.put("stat", Pal.stat)
	Colors.put("negstat", Pal.negativeStat)
end

function UI.loadAsync(_self: UI) end

function UI.loadSync(self: UI)
	local fonts: any = Fonts
	fonts.outline:getData().markupEnabled = true
	fonts.def:getData().markupEnabled = true
	fonts.def:setOwnsTexture(false)

	for _, font in (Core.assets :: any):getAll(Font, Seq.new()) do
		font:setUseIntegerPositions(true)
	end
	local core: any = Core
	core.scene = Scene.new()
	core.input:addProcessor(core.scene)

	self:updateMargins()

	Tex.load()
	Threads.rest()
	Icon.load()
	Styles.load()
	Threads.rest()
	Tex.loadStyles()
	Threads.rest()
	Fonts.loadContentIcons()

	Dialog.setShowAction(function()
		if self.quick then
			-- The one after the other in the same frame.
			return Actions.parallel(Actions.alpha(0), Actions.fadeIn(f32(0.1)))
		end
		return Actions.sequence(Actions.alpha(0), Actions.fadeIn(f32(0.1)))
	end)
	Dialog.setHideAction(function()
		return Actions.sequence(Actions.fadeOut(f32(0.1)))
	end)

	local tooltips = (Tooltip :: any).Tooltips.getInstance()
	tooltips.animations = false
	tooltips.textProvider = function(text: string): any
		return (Tooltip :: any).later(function(t: any)
			t:background(Styles.black8):margin(4):add(text)
		end)
	end
	if Vars.mobile then
		tooltips.offsetY = f32(tooltips.offsetY + Scl.scl(60))
	end

	core.settings:setErrorHandler(function(e: any)
		Log.errThrowable(e)
		core.app:post(function()
			self:showErrorMessage("Failed to access local storage.\nSettings will not be saved.")
		end)
	end)

	ClickListener.clickedField = function()
		(require :: any)("../gen/Sounds").uiButton:play()
	end

	self.drillCursor = core.graphics:newCursorString("drill", Fonts.cursorScale())
	self.unloadCursor = core.graphics:newCursorString("unload", Fonts.cursorScale())
	self.targetCursor = core.graphics:newCursorString("target", Fonts.cursorScale())
	self.repairCursor = core.graphics:newCursorString("repair", Fonts.cursorScale())
end

function UI.update(_self: UI)
	local scene: any = Core.scene
	if Vars.disableUI or scene == nil then
		return
	end

	PerfCounter.ui:begin()

	Events.fire(EventType.Trigger.uiDrawBegin)

	scene:act()
	Threads.slice()
	scene:draw()

	if Core.input:keyTap(KeyCode.mouseLeft) and scene:hasField() then
		local e = scene:getHoverElement()
		if e == nil or not Obj.instanceOf(e, TextField) then
			scene:setKeyboardFocus(nil)
		end
	end

	Events.fire(EventType.Trigger.uiDrawEnd)

	PerfCounter.ui:end_()
end

function UI.init(self: UI)
	UI.loadUnits()

	self.menuGroup = WidgetGroup.new()
	self.hudGroup = WidgetGroup.new()

	self.menufrag = (require :: any)("../ui/fragments/MenuFragment").new()
	Threads.rest()
	self.hudfrag = (require :: any)("../ui/fragments/HudFragment").new()
	self.hudfrag.blocksWait = true
	Threads.rest()
	self.hints = (require :: any)("../ui/fragments/HintsFragment").new()
	Threads.rest()
	self.chatfrag = (require :: any)("../ui/fragments/ChatFragment").new()
	Threads.rest()
	self.minimapfrag = (require :: any)("../ui/fragments/MinimapFragment").new()
	Threads.rest()
	self.listfrag = (require :: any)("../ui/fragments/PlayerListFragment").new()
	Threads.rest()
	self.loadfrag = (require :: any)("../ui/fragments/LoadingFragment").new()
	Threads.rest()
	self.consolefrag = (require :: any)("../ui/fragments/ConsoleFragment").new()
	Threads.rest()
	self.perffrag = (require :: any)("../ui/fragments/PerformanceFragment").new()
	Threads.rest()

	self.picker = dialogOf(self, "picker")
	Threads.rest()
	self.effects = dialogOf(self, "effects")
	Threads.rest()
	self.editor = dialogOf(self, "editor")
	Threads.rest()
	self.controls = (require :: any)("../ui/dialogs/KeybindDialog").new()
	Threads.rest()
	self.restart = (require :: any)("../ui/dialogs/GameOverDialog").new()
	Threads.rest()
	self.join = (require :: any)("../ui/dialogs/JoinDialog").new()
	Threads.rest()
	self.discord = leftOut("DiscordDialog")
	self.load = (require :: any)("../ui/dialogs/LoadDialog").new()
	Threads.rest()
	self.custom = (require :: any)("../ui/dialogs/CustomGameDialog").new()
	Threads.rest()
	self.language = (require :: any)("../ui/dialogs/LanguageDialog").new()
	Threads.rest()
	self.database = (require :: any)("../ui/dialogs/DatabaseDialog").new()
	Threads.rest()
	local settingsClass = (require :: any)("../ui/dialogs/SettingsMenuDialog")
	Threads.rest()
	self.settings = settingsClass.new()
	Threads.rest()
	self.host = (require :: any)("../ui/dialogs/HostDialog").new()
	Threads.rest()
	self.paused = (require :: any)("../ui/dialogs/PausedDialog").new()
	Threads.rest()
	self.about = (require :: any)("../ui/dialogs/AboutDialog").new()
	Threads.rest()
	self.bans = dialogOf(self, "bans")
	Threads.rest()
	self.admins = dialogOf(self, "admins")
	Threads.rest()
	self.traces = dialogOf(self, "traces")
	Threads.rest()
	self.maps = (require :: any)("../ui/dialogs/EditorMapsDialog").new()
	Threads.rest()
	self.content = (require :: any)("../ui/dialogs/ContentInfoDialog").new()
	Threads.rest()
	self.planet = (require :: any)("../ui/dialogs/PlanetDialog").new()
	Threads.rest()
	self.research = (require :: any)("../ui/dialogs/ResearchDialog").new()
	Threads.rest()
	self.mods = (require :: any)("../ui/dialogs/ModsDialog").new()
	Threads.rest()
	self.schematics = (require :: any)("../ui/dialogs/SchematicsDialog").new()
	Threads.rest()
	self.logic = (require :: any)("../logic/LogicDialog").new()
	Threads.rest()
	self.fullText = dialogOf(self, "fullText")
	Threads.rest()
	self.campaignComplete = dialogOf(self, "campaignComplete")
	Threads.rest()
	self.campaignRules = (require :: any)("../ui/dialogs/CampaignRulesDialog").new()
	Threads.rest()

	local scene: any = Core.scene
	local group = scene.root

	self.menuGroup:setFillParent(true)
	self.menuGroup.touchableField = Touchable.childrenOnly
	self.menuGroup:visible(function(): boolean
		return Vars.state:isMenu()
	end)
	self.hudGroup:setFillParent(true)
	self.hudGroup.touchableField = Touchable.childrenOnly
	self.hudGroup:visible(function(): boolean
		return Vars.state:isGame()
	end)

	scene:add(self.menuGroup)
	scene:add(self.hudGroup)
	Threads.rest(true)

	self.hudfrag:build(self.hudGroup)
	Threads.rest()
	self.menufrag:build(self.menuGroup)
	Threads.rest()
	self.chatfrag:build(self.hudGroup)
	Threads.rest()
	self.minimapfrag:build(self.hudGroup)
	Threads.rest()
	self.listfrag:build(self.hudGroup)
	Threads.rest()
	self.consolefrag:build(self.hudGroup)
	Threads.rest()
	self.loadfrag:build(group)
	Threads.rest()
	self.perffrag:build(group);
	(require :: any)("../ui/fragments/FadeInFragment").new():build(group)
end

-- The part of upstream's init that formatAmount needs.
function UI.loadUnits()
	local bundle = Core.bundle :: any
	UI.billions = bundle:get("unit.billions")
	UI.millions = bundle:get("unit.millions")
	UI.thousands = bundle:get("unit.thousands")
end

-- Updates scene margins based on safe insets and custom edge padding setting.
function UI.updateMargins(_self: UI)
	local insets = Core.graphics:getSafeInsets()
	local customPadding = Num.toInt(Scl.scl((Core.settings :: any):getInt("uiEdgePadding", 0)))

	local scene: any = Core.scene
	scene.marginLeft = insets[1]
	scene.marginRight = insets[2]
	scene.marginTop = insets[3]
	scene.marginBottom = insets[4]

	if Core.graphics:getHeight() > Core.graphics:getWidth() then
		scene.marginTop = f32(scene.marginTop + customPadding)
		scene.marginBottom = f32(scene.marginBottom + customPadding)
	else
		scene.marginLeft = f32(scene.marginLeft + customPadding)
		scene.marginRight = f32(scene.marginRight + customPadding)
	end
end

function UI.resize(self: UI, width: number, height: number)
	if Core.scene == nil then
		return
	end

	self:updateMargins()

	Core.scene:resize(width, height)
	Events.fire(EventType.ResizeEvent.new())
end

-- def: the icon's name for when there's none by the first.
function UI.getIcon(self: UI, name: string, def: string?): any
	local icon = (Icon :: any).icons:get(name)
	if icon ~= nil then
		return icon
	elseif def ~= nil then
		return self:getIcon(def)
	end
	return (Core.atlas :: any):getDrawable("error")
end

-- loadAnd(call), or loadAnd(text, call).
function UI.loadAnd(self: UI, a: any, b: (() -> ())?)
	local text = if b == nil then "@loading" else a
	local call = b or a
	self.loadfrag:show(text)
	Time.runTask(7, function()
		call()
		self.loadfrag:hide()
	end)
end

-- By how many arguments it's given:
--   (titleText, text, def, confirmed)
--   (titleText, text, textLength, def, confirmed)
--   (titleText, text, textLength, def, numbers, confirmed)
--   (titleText, text, textLength, def, numbers, confirmed, closed)
--   (titleText, text, textLength, def, numbers, allowEmpty, confirmed, closed)
function UI.showTextInput(_self: UI, titleText: string, text: string, ...: any)
	local textLength, def, numbers, allowEmpty = 32, "", false, false
	local confirmed: (string) -> (), closed: () -> () = nil :: any, function() end
	local count = select("#", ...)
	if count == 2 then
		def, confirmed = ...
	elseif count == 3 then
		textLength, def, confirmed = ...
	elseif count == 4 then
		textLength, def, numbers, confirmed = ...
	elseif count == 5 then
		textLength, def, numbers, confirmed, closed = ...
	else
		textLength, def, numbers, allowEmpty, confirmed, closed = ...
	end

	if Vars.mobile then
		local input = (require :: any)("../arc/Input").TextInput.new()
		input.title = translated(titleText)
		input.text = def
		input.numeric = numbers
		input.maxLength = textLength
		input.accepted = confirmed
		input.canceled = closed
		input.allowEmpty = allowEmpty
		input.message = translated(text)
		Core.input:getTextInput(input)
		return
	end

	local dialog: any = Dialog.new(titleText)
	local cont, buttons = dialog.cont, dialog.buttons
	cont:image():width(400):pad(2):height(4):color(Pal.accent)
	cont:row()
	cont:add(text):row()
	local filter = if numbers
		then (TextField :: any).TextFieldFilter.digitsOnly
		else function(): boolean
			return true
		end
	local field = cont:field(def, function() end):size(400, 50):get()
	field:setMaxLength(textLength)
	field:setFilter(filter)
	buttons:defaults():size(120, 54):pad(4)
	buttons:button("@cancel", function()
		closed()
		dialog:hide()
	end)
	buttons
		:button("@ok", function()
			confirmed(field:getText())
			dialog:hide()
		end)
		:disabledBoolf(function(): boolean
			return not allowEmpty and field:getText() == ""
		end)

	dialog:keyDown(KeyCode.enter, function()
		local typed = field:getText()
		if allowEmpty or typed ~= "" then
			confirmed(typed)
			dialog:hide()
		end
	end)

	dialog:closeOnBack(closed)
	dialog:show()

	Core.scene:setKeyboardFocus(field)
	field:setCursorPosition(JavaString.length(def))
end

-- A table over the whole scene that nothing can touch, which makes room for the core's items.
local function overlay(): any
	local cinfo = (Core.scene :: any):find("coreinfo")
	local inner: any = Table.new()
	inner.touchableField = Touchable.disabled
	inner:setFillParent(true)
	if cinfo.visibleField and not Vars.state:isMenu() then
		inner:marginTop(f32(f32(cinfo:getPrefHeight() / Scl.scl()) / 2))
	end
	return inner
end

function UI.showInfoFade(_self: UI, info: string, duration: number?)
	local inner = overlay()
	inner:actions({ Actions.fadeOut(duration or 7, Interp.fade), Actions.remove() })
	inner:top():add(info):style(Styles.outlineLabel):padTop(10)
	Core.scene:add(inner)
end

local tmp = Vec2.new()

function UI.addDescTooltip(_self: UI, elem: any, description: string?)
	if description == nil then
		return
	end

	local tooltip = Tooltip.new(function(t: any)
		t:background(Styles.black8):margin(4):add(description):color(Color.lightGray)
	end)
	tooltip.allowMobile = true
	function tooltip.setContainerPosition(own: any, element: any, _x: number, _y: number)
		own.targetActor = element
		local pos = element:localToStageCoordinates(tmp:set(0, 0))
		local container = own.container
		container:pack()
		container:setPosition(pos.x, pos.y, Align.topLeft)
		container:setOrigin(0, element:getHeight())
	end
	elem:addListener(tooltip)
end

-- Shows a fading label at the top of the screen.
function UI.showInfoToast(self: UI, info: string, duration: number)
	local inner = overlay()
	inner:visible(function(): boolean
		if Vars.state:isMenu() then
			inner:remove()
		end
		return Vars.ui.hudfrag.shownField
	end)
	inner:actions({
		Actions.delay(f32(duration * f32(0.9))),
		Actions.fadeOut(f32(duration * f32(0.1)), Interp.fade),
		Actions.remove(),
	})
	inner
		:top()
		:table(Styles.black3, function(t: any)
			t:margin(4):add(info):style(Styles.outlineLabel)
		end)
		:padTop(10)
	Core.scene:add(inner)
	self.lastAnnouncement = inner
end

-- Shows a label at some position on the screen. Does not fade.
function UI.showInfoPopup(
	self: UI,
	info: string?,
	id: string?,
	duration: number,
	align: number,
	top: number,
	left: number,
	bottom: number,
	right: number
)
	local popups = self.popups
	if info == nil then -- null info allows deletion of old popups provided they have ids
		local old = popups:remove(id)
		if old ~= nil then
			old:remove()
		end
		return
	end
	local inner: any = Table.new()
	if id ~= nil then
		local old = popups:put(id, inner)
		if old ~= nil then
			old:remove()
		end
	end
	inner:setFillParent(true)
	inner.touchableField = Touchable.disabled
	inner:visible(function(): boolean
		if Vars.state:isMenu() then
			inner:remove()
			if id ~= nil then
				popups:remove(id)
			end
		end
		return Vars.ui.hudfrag.shownField
	end)
	inner:actions({
		Actions.delay(duration),
		Actions.remove(),
		Actions.run(function()
			if id ~= nil then
				popups:remove(id)
			end
		end),
	})
	inner
		:align(align)
		:table(Styles.black3, function(t: any)
			t:margin(4):add(info):style(Styles.outlineLabel)
		end)
		:pad(top, left, bottom, right)
	Core.scene:add(inner)
end

-- Shows a label in the world. This label is behind everything. Does not fade.
function UI.showLabel(
	self: UI,
	info: string?,
	id: number,
	duration: number,
	worldx: number,
	worldy: number,
	flags: number
)
	if info == nil then -- null info allows deletion of old labels provided they have ids
		local label = self.labels:remove(id)
		if label ~= nil then
			label:remove()
		end
		return
	end

	-- It requires the Vars this module is still loading for.
	local WorldLabel = (require :: any)("../entities/WorldLabel")
	local label = if id == -1 then WorldLabel.create() else self.labels:getProv(id, WorldLabel.create)
	label.id = -2147483648 --arbitrary value that won't be synced to, it's fine if IDs conflict
	label.x = worldx
	label.y = worldy
	label.text = info
	-- (byte)flags
	label.flags = (flags + 128) % 256 - 128
	-- prefer -1 to Float.MAX_VALUE so that the update() function isn't called every tick
	label.duration = if duration == FLOAT_MAX then -1 else duration
	if id ~= -1 and label.duration >= 0 and label.expired == nil then
		-- only set once to prevent extra garbage for updated labels
		label.expired = function()
			self.labels:remove(id)
		end
	end
	label:add()
end

-- A dialog with a text and an ok button, which showInfo and the like add to.
local function infoDialog(info: string, ...: number): any
	local dialog: any = Dialog.new("")
	dialog:getCell(dialog.cont):growX()
	dialog.cont:margin(15):add(info):width(400):wrap():get():setAlignment(...)
	dialog.buttons
		:button("@ok", function()
			dialog:hide()
		end)
		:size(110, 50)
		:pad(4)
	return dialog
end

function UI.showInfo(_self: UI, info: string)
	local dialog = infoDialog(info, Align.center, Align.center)
	dialog:keyDown(KeyCode.enter, function()
		dialog:hide()
	end)
	dialog:closeOnBack()
	dialog:show()
end

function UI.showInfoOnHidden(_self: UI, info: string, listener: () -> ())
	local dialog = infoDialog(info, Align.center, Align.center)
	dialog:hidden(listener)
	dialog:closeOnBack()
	dialog:show()
end

function UI.showStartupInfo(_self: UI, info: string)
	local dialog = infoDialog(info, Align.left)
	dialog:closeOnBack()
	dialog:show()
end

function UI.showErrorMessage(_self: UI, text: string)
	local dialog: any = Dialog.new("")
	local cont = dialog.cont
	dialog:setFillParent(true)
	cont:margin(15)
	cont:add("@error.title")
	cont:row()
	cont:image():width(300):pad(2):height(4):color(Color.scarlet)
	cont:row()
	cont:add(text):pad(2):growX():wrap():get():setAlignment(Align.center)
	cont:row()
	cont:button("@ok", function()
		dialog:hide()
	end)
		:size(120, 50)
		:pad(4)
	dialog:closeOnBack()
	dialog:show()
end

-- showException(t), or showException(text, exc).
function UI.showException(self: UI, a: any, b: any)
	local text, exc = "", a
	if b ~= nil then
		text, exc = a, b
	end
	if self.loadfrag == nil then
		return
	end

	self.loadfrag:hide()
	local dialog: any = Dialog.new("")
	local cont = dialog.cont
	local message = Strings.getFinalMessage(exc)

	dialog:setFillParent(true)
	cont:margin(15)
	cont:add("@error.title"):colspan(2)
	cont:row()
	cont:image():width(300):pad(2):colspan(2):height(4):color(Color.scarlet)
	cont:row()
	cont:add(translated(text) .. (if message == nil then "" else `\n[lightgray]({message})`))
		:colspan(2)
		:wrap()
		:growX()
		:center()
		:get()
		:setAlignment(Align.center)
	cont:row()

	local base: any = Table.new()
	base:paneCons(function(t: any)
		t:margin(14):add(Strings.neatError(exc)):color(Color.lightGray):left()
	end)
	local col = Collapser.new(base, true)

	cont:button("@details", Styles.togglet, function()
		col:toggle()
	end)
		:size(180, 50)
		:checkedBoolf(function(): boolean
			return not col:isCollapsed()
		end)
		:fillX()
		:right()
	cont:button("@ok", function()
		dialog:hide()
	end)
		:size(110, 50)
		:fillX()
		:left()
	cont:row()
	cont:add(col):colspan(2):pad(2)
	dialog:closeOnBack()
	dialog:show()
end

function UI.showText(_self: UI, titleText: string, text: string, align: number?)
	local dialog: any = Dialog.new(titleText)
	local cont, to = dialog.cont, align or Align.center
	cont:row()
	cont:image():width(400):pad(2):colspan(2):height(4):color(Pal.accent)
	cont:row()
	cont:add(text):width(400):wrap():get():setAlignment(to, to)
	cont:row()
	dialog.buttons
		:button("@ok", function()
			dialog:hide()
		end)
		:size(110, 50)
		:pad(4)
	dialog:closeOnBack()
	dialog:show()
end

function UI.showInfoText(_self: UI, titleText: string, text: string)
	local dialog: any = Dialog.new(titleText)
	dialog.cont:margin(15):add(text):width(400):wrap():left():get():setAlignment(Align.left, Align.left)
	dialog.buttons
		:button("@ok", function()
			dialog:hide()
		end)
		:size(110, 50)
		:pad(4)
	dialog:closeOnBack()
	dialog:show()
end

function UI.showSmall(_self: UI, titleText: string, text: string)
	local dialog: any = Dialog.new(titleText)
	dialog.cont:margin(10):add(text)
	dialog.titleTable:row()
	dialog.titleTable:image():color(Pal.accent):height(3):growX():pad(2)
	dialog.buttons
		:button("@ok", function()
			dialog:hide()
		end)
		:size(110, 50)
		:pad(4)
	dialog:closeOnBack()
	dialog:show()
end

-- A BaseDialog with a text, which showConfirm and the like add buttons to.
local function question(title: string, text: string, width: number): any
	local dialog: any = (require :: any)("../ui/dialogs/BaseDialog").new(title)
	dialog.cont:add(text):width(width):wrap():pad(4):get():setAlignment(Align.center, Align.center)
	dialog.buttons:defaults():size(200, 54):pad(2)
	dialog:setFillParent(false)
	return dialog
end

-- By how many arguments it's given: (text, confirmed), (title, text, confirmed) or (title, text, hide, confirmed).
function UI.showConfirm(_self: UI, ...: any)
	local title, text, hide, confirmed = "@confirm", "", nil :: (() -> boolean)?, nil :: any
	local count = select("#", ...)
	if count == 2 then
		text, confirmed = ...
	elseif count == 3 then
		title, text, confirmed = ...
	else
		title, text, hide, confirmed = ...
	end

	local dialog = question(title, text, if Vars.mobile then 400 else 500)
	local function hideDialog()
		dialog:hide()
	end
	local function confirm()
		dialog:hide()
		confirmed()
	end
	dialog.buttons:button("@cancel", Icon.cancel, hideDialog)
	dialog.buttons:button("@ok", Icon.ok, confirm)
	if hide ~= nil then
		dialog:update(function()
			if hide() then
				dialog:hide()
			end
		end)
	end
	dialog:keyDown(KeyCode.enter, confirm)
	dialog:keyDown(KeyCode.escape, hideDialog)
	dialog:keyDown(KeyCode.back, hideDialog)
	dialog:show()
end

function UI.showCustomConfirm(
	_self: UI,
	title: string,
	text: string,
	yes: string,
	no: string,
	confirmed: () -> (),
	denied: () -> ()
)
	local dialog = question(title, text, if Vars.mobile then 400 else 500)
	local function hideDialog()
		dialog:hide()
	end
	dialog.buttons:button(no, function()
		dialog:hide()
		denied()
	end)
	dialog.buttons:button(yes, function()
		dialog:hide()
		confirmed()
	end)
	dialog:keyDown(KeyCode.escape, hideDialog)
	dialog:keyDown(KeyCode.back, hideDialog)
	dialog:show()
end

function UI.hasAnnouncement(self: UI): boolean
	return self.lastAnnouncement ~= nil and self.lastAnnouncement.parent ~= nil
end

-- Display text in the middle of the screen, then fade out.
function UI.announce(self: UI, text: string, duration: number?)
	local t: any = Table.new(Styles.black3)
	t.touchableField = Touchable.disabled
	t:margin(8):add(text):style(Styles.outlineLabel):labelAlign(Align.center)
	t:update(function()
		t:setPosition(f32(Core.graphics:getWidth() / 2), f32(Core.graphics:getHeight() / 2), Align.center)
		t:toFront()

		if Vars.state:isMenu() or not Vars.ui.hudfrag.shownField then
			t:remove()
		end
	end)
	t:actions({ Actions.fadeOut(duration or 3, Interp.pow4In), Actions.remove() })
	t:pack()
	t:act(f32(0.1))
	Core.scene:add(t)
	self.lastAnnouncement = t
end

function UI.showOkText(_self: UI, title: string, text: string, confirmed: () -> ())
	local dialog = question(title, text, 500)
	dialog.buttons:button("@ok", function()
		dialog:hide()
		confirmed()
	end)
	dialog:show()
end

function UI.formatTime(ticks: number): string
	local seconds = Num.toInt(f32(ticks / 60))
	if seconds < 60 then
		return string.format("0:%s%d", if seconds < 10 then "0" else "", seconds)
	end

	local minutes = Num.idiv(seconds, 60)
	local modSec = seconds % 60
	if minutes < 60 then
		return string.format("%d:%02d", minutes, modSec)
	end

	return string.format("%d:%02d:%02d", Num.idiv(minutes, 60), minutes % 60, modSec)
end

-- number: a whole one. Java's is a long, whose least and greatest, 2^63 either way here, are the infinities.
function UI.formatAmount(number: number): string
	-- Prevent things like bars displaying erroneous representations of casted infinities.
	if number >= 0x8000000000000000 then
		return "∞"
	elseif number <= -0x8000000000000000 then
		return "-∞"
	end

	local mag = math.abs(number)
	local sign = if number < 0 then "-" else ""
	if mag >= 1000000000 then
		return `{sign}{Strings.fixed(f32(f32(mag) / 1000000000), 1)}[gray]{UI.billions or "null"}[]`
	elseif mag >= 1000000 then
		return `{sign}{Strings.fixed(f32(f32(mag) / 1000000), 1)}[gray]{UI.millions or "null"}[]`
	elseif mag >= 10000 then
		return string.format("%d[gray]%s[]", Num.idiv(number, 1000), UI.thousands or "null")
	elseif mag >= 1000 then
		return `{sign}{Strings.fixed(f32(f32(mag) / 1000), 1)}[gray]{UI.thousands or "null"}[]`
	else
		return string.format("%d", number)
	end
end

-- An int amount rounded down to a step that suits its size: 100 for 100 to 9,999, 1,000 for 10,000 up, and so on.
function UI.roundAmount(number: number): number
	if number >= 1000000000 then
		return Mathf.roundInt(number, 100000000)
	elseif number >= 1000000 then
		return Mathf.roundInt(number, 100000)
	elseif number >= 10000 then
		return Mathf.roundInt(number, 1000)
	elseif number >= 1000 then
		return Mathf.roundInt(number, 100)
	elseif number >= 100 then
		return Mathf.roundInt(number, 100)
	elseif number >= 10 then
		return Mathf.roundInt(number, 10)
	else
		return number
	end
end

-- A host's own: what this player may see of a text that a processor or another player wrote. It is asked each time the text
-- is drawn, and may say "" until it knows.
UI.printed = nil :: ((text: string) -> string)?

-- What this player sees of such a text.
function UI.shown(text: string): string
	local printed = UI.printed
	return if printed ~= nil then printed(text) else text
end

-- s with the icon font's character in place of each :name: that names one, or a content whose icon Fonts has loaded.
function UI.formatIcons(s: string): string
	if string.find(s, ":", 1, true) == nil then
		return s
	end

	local out: { string } = {}
	local changed = false

	local checkIcon = false
	-- Java's split drops the empty strings at the end.
	local tokens = string.split(s, ":")
	while tokens[#tokens] == "" do
		table.remove(tokens)
	end
	for _, token in tokens do
		if checkIcon then
			local code = Iconc.codes[token]
			if code ~= nil then
				table.insert(out, utf8.char(code))
				changed = true
				checkIcon = false
			elseif Fonts.hasUnicodeStr(token) then
				table.insert(out, Fonts.getUnicodeStr(token))
				changed = true
				checkIcon = false
			else
				table.insert(out, ":" .. token)
			end
		else
			table.insert(out, token)
			checkIcon = true
		end
	end

	return if changed then table.concat(out) else s
end

return UI
