--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/SettingsMenuDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: visible(int) and back() are local functions; a host can rest (Threads.rest) between settings, and have each page made once; a campaign on a server isn't cleared (OwnedCampaign).

-- The game's settings, by category, and what clears, exports and imports a player's data.
--
-- The translation:
-- - The private visible(int) and back() are local functions: an element has a field `visible`.
-- - sliderPref's step is the fifth argument if that's a number. Settings are numbers, so an int is put with putInt and a
--   float with putFloat.
-- - addCategory(name, icon, builder)'s icon is a region's name or a Drawable. addCategory(name, builder) has none.
local BaseDialog = require("./BaseDialog")
local Class = require("../../java/Class")
local Core = require("../../arc/Core") :: any
local Elems = require("../Elems")
local EventType = require("../../game/EventType")
local Events = require("../../arc/Events")
local FileChooser = require("../FileChooser")
local GameState = require("../../core/GameState")
local Icon = require("../../gen/Icon")
local JavaString = require("../../java/JavaString")
local KeyCode = require("../../arc/input/KeyCode")
local Label = require("../../arc/scene/ui/Label")
local Log = require("../../arc/util/Log")
local Num = require("../../java/Num")
local OS = require("../../arc/util/OS")
local Obj = require("../../java/Obj")
local ObjectMap = require("../../arc/struct/ObjectMap")
local Planets = require("../../content/Planets")
local Scaling = require("../../arc/util/Scaling")
local OwnedCampaign = require("../../net/OwnedCampaign")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Seq = require("../../arc/struct/Seq")
local Slider = require("../../arc/scene/ui/Slider")
local Streams = require("../../arc/util/io/Streams")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local TechTree = require("../../content/TechTree")
local Tex = require("../../gen/Tex")
local TextArea = require("../../arc/scene/ui/TextArea")
local TextField = require("../../arc/scene/ui/TextField")
local Texture = require("../../arc/graphics/Texture")
local TextureRegionDrawable = require("../../arc/scene/style/TextureRegionDrawable")
local Threads = require("../../arc/util/Threads")
local Throwable = require("../../java/Throwable")
local Touchable = require("../../arc/scene/event/Touchable")
local UnlockableContent = require("../../ctype/UnlockableContent")
local Vars = require("../../Vars") :: any
local ZipFi = require("../../arc/files/ZipFi")
local ZipFile = require("../../java/ZipFile")
local ZipOutputStream = require("../../java/ZipOutputStream")

local f32 = Num.f32
local TextureFilter = Texture.TextureFilter

-- How wide a setting may be: Math.min(500f, Core.graphics.getWidth() / 1.2f / Scl.scl(1f)).
local function maxWidth(): number
	return Num.min(500, f32(f32(Core.graphics:getWidth() / f32(1.2)) / Scl.scl(1)))
end

---- Setting: abstract. A subclass has add(table).

local Setting: any = {}
Setting.__index = Setting

function Setting.construct(self: any, name: string)
	self.name = name
	local bundle = Core.bundle
	local winkey = `setting.{name}.name.windows`
	self.title = if OS.isWindows and bundle:has(winkey)
		then bundle:get(winkey)
		else bundle:get(`setting.{name}.name`, name)
	self.description = bundle:getOrNull(`setting.{name}.description`)
end

function Setting.addDesc(self: any, elem: any)
	Vars.ui:addDescTooltip(elem, self.description)
end

local CheckSetting: any = setmetatable({}, Setting)
CheckSetting.__index = CheckSetting

function CheckSetting.new(name: string, def: boolean, changed: ((boolean) -> ())?): any
	local self: any = setmetatable({}, CheckSetting)
	Setting.construct(self, name)
	self.def = def
	self.changed = changed
	return self
end

function CheckSetting.add(self: any, table_: any)
	local box = Elems.check(self.title, function(): boolean
		return Core.settings:getBool(self.name)
	end, function(value: boolean)
		Core.settings:put(self.name, value)
		if self.changed ~= nil then
			self.changed(value)
		end
	end)

	self:addDesc(table_:add(box):minWidth(maxWidth()):fillX():height(45):left():padTop(7):get())
	table_:row()
end

local SliderSetting: any = setmetatable({}, Setting)
SliderSetting.__index = SliderSetting

function SliderSetting.new(
	name: string,
	def: number,
	min: number,
	max: number,
	step: number,
	s: (number) -> string,
	changed: ((number) -> ())?
): any
	local self: any = setmetatable({}, SliderSetting)
	Setting.construct(self, name)
	self.def = def
	self.min = min
	self.max = max
	self.step = step
	self.sp = s
	self.changed = changed
	return self
end

function SliderSetting.add(self: any, table_: any)
	local slider: any = Slider.new(self.min, self.max, self.step, false)

	slider:setValue(Core.settings:getInt(self.name))

	local value = Label.new("", Styles.outlineLabel)
	local content: any = Table.new()
	content:add(self.title, Styles.outlineLabel):left():growX():wrap()
	content:add(value):padLeft(10):right()
	content:margin(3, 33, 3, 33)
	content.touchableField = Touchable.disabled

	slider:changed(function()
		Core.settings:putInt(self.name, Num.toInt(slider:getValue()))
		value:setText(self.sp(Num.toInt(slider:getValue())))
		if self.changed ~= nil then
			self.changed(Num.toInt(slider:getValue()))
		end
	end)

	slider:change()

	self:addDesc(table_:stack({ slider, content }):width(maxWidth()):left():padTop(4):get())
	table_:row()
end

local TextSetting: any = setmetatable({}, Setting)
TextSetting.__index = TextSetting

function TextSetting.construct(self: any, name: string, def: string, changed: ((string) -> ())?)
	Setting.construct(self, name)
	self.def = def
	self.changed = changed
end

function TextSetting.new(name: string, def: string, changed: ((string) -> ())?): any
	local self = setmetatable({}, TextSetting)
	TextSetting.construct(self, name, def, changed)
	return self
end

-- Keeps what is written in a text field.
local function keeps(self: any, field: any)
	field:changed(function()
		Core.settings:put(self.name, field:getText())
		if self.changed ~= nil then
			self.changed(field:getText())
		end
	end)
end

function TextSetting.add(self: any, table_: any)
	local field: any = TextField.new()

	field:update(function()
		field:setText(Core.settings:getString(self.name))
	end)

	keeps(self, field)

	local prefTable = table_:table():left():padTop(3):get()
	prefTable:add(field)
	prefTable:label(function(): string
		return self.title
	end)
	self:addDesc(prefTable)
	table_:row()
end

local AreaTextSetting: any = setmetatable({}, TextSetting)
AreaTextSetting.__index = AreaTextSetting

function AreaTextSetting.new(name: string, def: string, changed: ((string) -> ())?): any
	local self = setmetatable({}, AreaTextSetting)
	TextSetting.construct(self, name, def, changed)
	return self
end

function AreaTextSetting.add(self: any, table_: any)
	local area: any = TextArea.new("")
	area:setPrefRows(5)

	area:update(function()
		area:setText(Core.settings:getString(self.name))
		area:setWidth(table_:getWidth())
	end)

	keeps(self, area)

	self:addDesc(table_
		:label(function(): string
			return self.title
		end)
		:left()
		:padTop(3)
		:get())
	table_:row():add(area):left()
	table_:row()
end

---- SettingsTable

local SettingsTable: any = setmetatable({}, Table)
SettingsTable.__index = SettingsTable
SettingsTable.__newindex = (Table :: any).__newindex

SettingsTable.Setting = Setting
SettingsTable.CheckSetting = CheckSetting
SettingsTable.SliderSetting = SliderSetting
SettingsTable.TextSetting = TextSetting
SettingsTable.AreaTextSetting = AreaTextSetting

function SettingsTable.new(): any
	local self: any = setmetatable({}, SettingsTable);
	(Table :: any).construct(self)
	self.list = Seq.new()
	self:left()
	return self
end

function SettingsTable.getSettings(self: any): any
	return self.list
end

function SettingsTable.pref(self: any, setting: any)
	self.list:add(setting)
	self:rebuild()
end

-- Adds a setting of the table's own, and the value it has until a player sets it.
local function pref(self: any, setting: any, name: string, def: any)
	self.list:add(setting)
	Core.settings:defaults({ name, def })
	-- The dialog makes the page once all of them are in it.
	if self.filling then
		return
	end
	self:rebuild()
	-- Each setting makes its whole page again.
	Threads.rest()
end

-- sliderPref(name, def, min, max, [step, ] s, [changed])
function SettingsTable.sliderPref(
	self: any,
	name: string,
	def: number,
	min: number,
	max: number,
	a: any,
	b: any,
	c: any
): any
	local step, s, changed = 1, a, b
	if type(a) == "number" then
		step, s, changed = a, b, c
	end
	local res = SliderSetting.new(name, def, min, max, step, s, changed)
	pref(self, res, name, def)
	return res
end

function SettingsTable.checkPref(self: any, name: string, def: boolean, changed: ((boolean) -> ())?)
	pref(self, CheckSetting.new(name, def, changed), name, def)
end

function SettingsTable.textPref(self: any, name: string, def: string, changed: ((string) -> ())?)
	pref(self, TextSetting.new(name, def, changed), name, def)
end

function SettingsTable.areaTextPref(self: any, name: string, def: string, changed: ((string) -> ())?)
	pref(self, AreaTextSetting.new(name, def, changed), name, def)
end

function SettingsTable.rebuild(self: any)
	self:clearChildren()

	for _, setting in self.list do
		setting:add(self)
		if self.filling then
			Threads.rest()
		end
	end

	self:button(Core.bundle:get("settings.reset", "Reset to Defaults"), function()
		for _, setting in self.list do
			if setting.name == nil or setting.title == nil then
				continue
			end
			Core.settings:remove(setting.name)
		end
		self:rebuild()
	end)
		:margin(14)
		:width(240)
		:pad(6)
end

Class.define(SettingsTable, {
	name = "mindustry.ui.dialogs.SettingsMenuDialog$SettingsTable",
	kind = "class",
	super = "arc.scene.ui.layout.Table",
	opaque = true,
})

---- SettingsCategory

local SettingsCategory: any = {}
SettingsCategory.__index = SettingsCategory

function SettingsCategory.new(name: string, icon: any, builder: (any) -> ()): any
	local self: any = setmetatable({ name = name, icon = icon, builder = builder }, SettingsCategory)
	self.table = SettingsTable.new()
	builder(self.table)
	return self
end

---- The dialog

local SettingsMenuDialog: any = setmetatable({}, BaseDialog)
-- Not upstream's, and a host's to set: a page is made when all of its settings are in it, and not again for each of them.
SettingsMenuDialog.once = false
SettingsMenuDialog.__index = SettingsMenuDialog
SettingsMenuDialog.__newindex = (BaseDialog :: any).__newindex

SettingsMenuDialog.SettingsCategory = SettingsCategory
SettingsMenuDialog.SettingsTable = SettingsTable

export type SettingsMenuDialog = any

local function back(self: any)
	self:rebuildMenu()
	self.prefs:clearChildren()
	self.prefs:add(self.menu)
end

-- Shows the nth category's settings.
local function visible(self: any, index: number)
	self.prefs:clearChildren()

	local tables = Seq.new()
	tables:addAll({ self.game, self.graphics, self.sound, self.dev })
	for _, custom in self.categories do
		tables:add(custom.table)
	end

	self.prefs:add(tables:get(index))
end

-- What the button that picks a planet says.
local function planetText(self: any): string
	local planet = self.planet
	return Core.bundle:format("settings.planetselect", { `[#{planet.iconColor:toString()}]{planet.localizedName}` })
end

-- Forgets what a planet's sectors were, and deletes their saves.
local function clearSectors(planet: any)
	planet:clearStats()
	local any = false
	for _, sec in planet.sectors do
		sec:clearInfo()
		if sec.save ~= nil then
			any = true
			sec.save:delete()
			sec.save = nil
		end
	end
	if any then
		planet:reloadMeshAsync()
	end
end

-- The campaign that the content has is then the server's.
local function onServer(_button: any): boolean
	return OwnedCampaign.ask ~= nil
end

local function buildPlanetData(self: any, t: any)
	t:defaults():size(280, 60):left()
	local style = Styles.flatt

	t:button(planetText(self), Icon.planet, style, function()
		local dialog: any = BaseDialog.new("")
		dialog.cont:paneCons(function(p: any)
			p:background(Tex.button)
			local i = 0

			for _, plan in Vars.content:planets() do
				if plan.generator == nil or plan.sectors.size == 0 or not plan.accessible then
					continue
				end

				p:button(plan.localizedName, Styles.flatTogglet, function()
					self.planet = plan
					dialog:hide()
				end)
					:size(110, 45)
					:checked(self.planet == plan)

				i += 1
				if i % 4 == 0 then
					p:row()
				end
			end
		end)
		dialog:setFillParent(false)
		dialog:addCloseButton()
		dialog:show()
	end)
		:marginLeft(4)
		:get()
		:getLabel()
		:setTextProv(function(): string
			return planetText(self)
		end)

	t:row()

	t:button("@settings.clearplanetresearch", Icon.trash, style, function()
		Vars.ui:showConfirm(
			"@confirm",
			Core.bundle:format("settings.clearplanetresearch.confirm", { self.planet.localizedName }),
			function()
				local planet = self.planet
				Vars.universe:clearLoadoutInfo()
				for _, node in TechTree.all do
					if node.rootNode == planet.techTree then
						node:reset()
					end
				end
				Vars.content:each(function(c: any)
					if Obj.instanceOf(c, UnlockableContent) and c.databaseTabs:contains(planet) then
						c:clearUnlock()
					end
				end)
				Core.settings:remove("unlocks")
			end
		)
	end)
		:marginLeft(4)
		:disabledBoolf(onServer)

	t:row()

	t:button("@settings.clearplanetcampaignsaves", Icon.trash, style, function()
		Vars.ui:showConfirm(
			"@confirm",
			Core.bundle:format("settings.clearplanetcampaignsaves.confirm", { self.planet.localizedName }),
			function()
				local planet = self.planet
				clearSectors(planet)

				for _, slot in Vars.control.saves:getSaveSlots():copy() do
					if slot:isSector() and slot:getSector().planet == planet then
						slot:delete()
					end
				end
			end
		)
	end)
		:marginLeft(4)
		:disabledBoolf(onServer)

	t:row()
end

local function clearData()
	local map = ObjectMap.new()
	for _, value in Core.settings:keys() do
		if string.find(value, "usid", 1, true) or string.find(value, "uuid", 1, true) then
			map:put(value, Core.settings:get(value, nil))
		end
	end
	Core.settings:clear()
	Core.settings:putAll(map)

	for _, file in Vars.dataDirectory:list() do
		file:deleteDirectory()
	end

	Core.app:exit()
end

local function import(self: any, file: any)
	local ok, thrown = pcall(function()
		self:importData(file)
		Vars.mapPreviewDirectory:deleteDirectory()
		Vars.control.saves:resetSave()
		Vars.state = GameState.new()
		Core.app:exit()
	end)
	if ok then
		return
	end
	local e = Throwable.of(thrown)
	if e.className == "java.lang.IllegalArgumentException" then
		Vars.ui:showErrorMessage("@data.invalid")
		return
	end
	Log.errThrowable(e)
	local message = e:getMessage()
	if message == nil or not string.find(message, "too short", 1, true) then
		Vars.ui:showException(e)
	else
		Vars.ui:showErrorMessage("@data.invalid")
	end
end

local function buildData(self: any, t: any)
	t:defaults():size(280, 60):left()
	local style = Styles.flatt

	t:button("@settings.cleardata", Icon.trash, style, function()
		Vars.ui:showConfirm("@confirm", "@settings.clearall.confirm", clearData)
	end):marginLeft(4)

	t:row()

	t:button("@settings.clearplanetdata", Icon.trash, style, function()
		self.planetDataDialog:show()
	end)
		:marginLeft(4)
		:row()

	t:button("@settings.clearsaves", Icon.trash, style, function()
		Vars.ui:showConfirm("@confirm", "@settings.clearsaves.confirm", function()
			Vars.control.saves:deleteAll()
		end)
	end):marginLeft(4)

	t:row()

	t:button("@settings.clearresearch", Icon.trash, style, function()
		Vars.ui:showConfirm("@confirm", "@settings.clearresearch.confirm", function()
			Vars.universe:clearLoadoutInfo()
			for _, node in TechTree.all do
				node:reset()
			end
			Vars.content:each(function(c: any)
				if Obj.instanceOf(c, UnlockableContent) then
					c:clearUnlock()
				end
			end)
			Core.settings:remove("unlocks")
		end)
	end):marginLeft(4)

	t:row()

	t:button("@settings.clearcampaignsaves", Icon.trash, style, function()
		Vars.ui:showConfirm("@confirm", "@settings.clearcampaignsaves.confirm", function()
			for _, planet in Vars.content:planets() do
				clearSectors(planet)
			end

			for _, slot in Vars.control.saves:getSaveSlots():copy() do
				if slot:isSector() then
					slot:delete()
				end
			end
		end)
	end):marginLeft(4)

	t:row()

	t:button("@data.export", Icon.upload, style, function()
		FileChooser.export("mindustry-data-export", "zip", function(file: any)
			self:exportData(file)
		end)
	end):marginLeft(4)

	t:row()

	t:button("@data.import", Icon.download, style, function()
		Vars.ui:showConfirm("@confirm", "@data.import.confirm", function()
			FileChooser.open({ "zip" }):submit(function(file: any)
				import(self, file)
			end)
		end)
	end):marginLeft(4)

	if not Vars.mobile then
		t:row()
		t:button("@data.openfolder", Icon.folder, style, function()
			Core.app:openFolder(Core.settings:getDataDirectory():absolutePath())
		end):marginLeft(4)
	end

	t:row()

	t:button("@crash.export", Icon.upload, style, function()
		local directory = Core.settings:getDataDirectory()
		if #directory:child("crashes"):list() == 0 and not directory:child("last_log.txt"):exists() then
			Vars.ui:showInfo("@crash.none")
		else
			FileChooser.export("logs", "txt", function(file: any)
				file:writeString(self:getLogs())
			end)
		end
	end):marginLeft(4)
end

function SettingsMenuDialog.construct(self: any)
	BaseDialog.construct(self, Core.bundle:get("settings", "Settings"))
	self.planet = Planets.serpulo
	self.categories = Seq.new()
	self:addCloseButton()

	self.main = SettingsTable.new()
	self.cont:add(self.main)
	self.shouldPause = true

	self:shown(function()
		back(self)
		self:rebuildMenu()
	end)

	local lastWidth, lastHeight = Core.graphics:getWidth(), Core.graphics:getHeight()
	self:onResize(function()
		if lastWidth ~= Core.graphics:getWidth() or lastHeight ~= Core.graphics:getHeight() then
			self.graphics:rebuild()
			self.sound:rebuild()
			self.game:rebuild()
			self.dev:rebuild()
			self:updateScrollFocus()
			lastWidth = Core.graphics:getWidth()
			lastHeight = Core.graphics:getHeight()
		end
	end)

	self.cont:clearChildren()
	self.cont:remove()
	self.buttons:remove()

	self.menu = Table.new(Tex.button)

	self.game = SettingsTable.new()
	self.graphics = SettingsTable.new()
	self.sound = SettingsTable.new()
	self.dev = SettingsTable.new()

	self.prefs = Table.new()
	self.prefs:top()
	self.prefs:margin(14)

	self:rebuildMenu()

	self.prefs:clearChildren()
	self.prefs:add(self.menu)

	self.planetDataDialog = BaseDialog.new("@settings.data")
	self.planetDataDialog:addCloseButton()

	self.planetDataDialog.cont:table(Tex.button, function(t: any)
		buildPlanetData(self, t)
	end)

	self.dataDialog = BaseDialog.new("@settings.data")
	self.dataDialog:addCloseButton()

	self.dataDialog.cont:table(Tex.button, function(t: any)
		buildData(self, t)
	end)

	self:row()
	self:pane(self.prefs):grow():top()
	self:row()
	self:add(self.buttons):fillX()

	local pages: { any } = {}
	if SettingsMenuDialog.once then
		pages = { self.sound, self.game, self.graphics, self.dev }
	end
	for _, page in pages do
		page.filling = true
	end
	self:addSettings()
	for _, page in pages do
		page:rebuild()
		page.filling = nil
	end
end

function SettingsMenuDialog.new(): SettingsMenuDialog
	local self = setmetatable({}, SettingsMenuDialog)
	SettingsMenuDialog.construct(self)
	return self
end

function SettingsMenuDialog.getLogs(_self: SettingsMenuDialog): string
	local directory = Core.settings:getDataDirectory()
	local log = directory:child("last_log.txt")

	local out: { string } = {}
	for _, fi in directory:child("crashes"):list() do
		table.insert(out, `{fi:name()}\n\n{fi:readString()}\n`)
	end

	if log:exists() then
		table.insert(out, `\nlast log:\n{log:readString()}`)
	end

	return table.concat(out)
end

-- Adds a custom settings category, for use in mods, with the icon, if there is one, being a Drawable or the specified
-- region. The specified consumer should add all relevant mod settings to the table.
function SettingsMenuDialog.addCategory(self: SettingsMenuDialog, name: string, a: any, b: any)
	local icon, builder = a, b
	if type(a) == "function" then
		icon, builder = nil, a
	elseif type(a) == "string" then
		icon = TextureRegionDrawable.new(Core.atlas:find(a))
	end
	self.categories:add(SettingsCategory.new(name, icon, builder))
end

function SettingsMenuDialog.getCategories(self: SettingsMenuDialog): any
	return self.categories
end

function SettingsMenuDialog.rebuildMenu(self: SettingsMenuDialog)
	local menu = self.menu
	menu:clearChildren()

	local style = Styles.flatt

	local marg, isize = 8, Vars.iconMed

	local function shows(index: number): () -> ()
		return function()
			visible(self, index)
		end
	end

	menu:defaults():size(300, 60)
	menu:button("@settings.game", Icon.settings, style, isize, shows(0)):marginLeft(marg):row()
	menu:button("@settings.graphics", Icon.image, style, isize, shows(1)):marginLeft(marg):row()
	menu:button("@settings.sound", Icon.volumeUp, style, isize, shows(2)):marginLeft(marg):row()
	local language = Vars.ui.language
	menu:button("@settings.language", Icon.chat, style, isize, function()
		language:show()
	end)
		:marginLeft(marg)
		:row()
	if not Vars.mobile or Core.settings:getBool("keyboard") then
		local controls = Vars.ui.controls
		menu:button("@settings.controls", Icon.move, style, isize, function()
			controls:show()
		end)
			:marginLeft(marg)
			:row()
	end

	menu:button("@settings.data", Icon.save, style, isize, function()
		self.dataDialog:show()
	end)
		:marginLeft(marg)
		:row()
	menu:button("@settings.dev", Icon.fileCode, style, isize, shows(3)):marginLeft(marg):row()

	local i = 4
	for _, cat in self.categories do
		if cat.icon == nil then
			menu:button(cat.name, style, shows(i)):marginLeft(marg):row()
		else
			menu:button(cat.name, cat.icon, style, isize, shows(i))
				:with(function(b: any)
					b:getChildren():get(1):setScaling(Scaling.fit)
				end)
				:marginLeft(marg)
				:row()
		end
		i += 1
	end
end

local function percent(i: number): string
	return `{i}%`
end

local function times(i: number): string
	return `{i}x`
end

-- Whether a phone is played with a keyboard. A host's own inputs are Control's.
local function setKeyboard(keyboard: boolean)
	local Control = (require :: any)("../../core/Control")
	local input: any
	if keyboard then
		input = Control.DesktopInput or (require :: any)("../../input/DesktopInput")
	else
		input = Control.MobileInput or (require :: any)("../../input/MobileInput")
	end
	Vars.control:setInput(input.new())
	Core.input:setUseKeyboard(keyboard)
end

local function filterTextures(filter: any)
	for _, tex in Core.atlas:getTextures() do
		tex:setFilter(filter, filter)
	end
end

function SettingsMenuDialog.addSettings(self: SettingsMenuDialog)
	local mobile, ios = Vars.mobile, Vars.ios
	local sound, game_, graphics, dev = self.sound, self.game, self.graphics, self.dev

	sound:checkPref("alwaysmusic", false)
	sound:sliderPref("musicvol", 100, 0, 100, 1, percent)
	sound:sliderPref("sfxvol", 100, 0, 100, 1, percent)
	sound:sliderPref("ambientvol", 100, 0, 100, 1, percent)

	game_:sliderPref("saveinterval", 60, 10, 5 * 120, 10, function(i: number)
		return Core.bundle:format("setting.seconds", { i })
	end)

	if mobile then
		game_:checkPref("autotarget", true)
		game_:checkPref("keyboard", false, setKeyboard)
		if Core.settings:getBool("keyboard") then
			setKeyboard(true)
		end
	end

	game_:checkPref("communityservers", true, function(val)
		Vars.defaultServers:clear()
		if val then
			-- Required on first use, as it brings the network's modules with it.
			(require :: any)("./JoinDialog").fetchServers()
		end
	end)

	game_:checkPref("savecreate", true)
	game_:checkPref("blockreplace", true)
	game_:checkPref("conveyorpathfinding", true)
	game_:checkPref("hints", true)

	if not mobile then
		game_:checkPref("backgroundpause", true)
		game_:checkPref("buildautopause", false)
		game_:checkPref("distinctcontrolgroups", true)
	end

	game_:checkPref("doubletapmine", false)
	game_:checkPref("commandmodehold", true)

	if Vars.steam then
		game_:sliderPref("playerlimit", 16, 2, 32, function(i: number)
			Vars.platform:updateLobby()
			return tostring(i)
		end)
	end

	graphics:sliderPref("uiEdgePadding", 0, 0, 100, function(s: number)
		return `{s}px`
	end, function(_s: number)
		if Vars.ui ~= nil then
			Vars.ui:updateMargins()
			Core.scene:resize(Core.graphics:getWidth(), Core.graphics:getHeight())
		end
	end)

	local lastUiScale = Core.settings:getInt("uiscale", 100)

	graphics:sliderPref("uiscale", 100, 25, 300, 5, function(s: number)
		-- if the user changed their UI scale, but then put it back, don't consider it 'changed'
		Core.settings:put("uiscalechanged", s ~= lastUiScale)
		return percent(s)
	end)

	graphics:sliderPref("screenshake", 4, 0, 8, function(i: number)
		return Num.floatToString(f32(i / 4)) .. "x"
	end)

	graphics:sliderPref("bloomintensity", 6, 0, 16, function(i: number)
		return percent(Num.toInt(f32(f32(i / 4) * 100)))
	end)
	graphics:sliderPref("bloomblur", 2, 1, 16, times)

	graphics:sliderPref("fpscap", 240, 10, 245, 5, function(s: number)
		if Vars.ios then
			Core.graphics:setPreferredFPS(if s > 240 then 0 else s)
		end
		return if s > 240
			then Core.bundle:get("setting.fpscap.none")
			else Core.bundle:format("setting.fpscap.text", { s })
	end)

	if ios then
		local value = Core.settings:getInt("fpscap", 240)
		Core.graphics:setPreferredFPS(if value > 240 then 0 else value)
	end

	graphics:sliderPref("chatopacity", 100, 0, 100, 5, percent)
	graphics:sliderPref("lasersopacity", 100, 0, 100, 5, function(s: number)
		if Vars.ui.settings ~= nil then
			Core.settings:putInt("preferredlaseropacity", s)
		end
		return percent(s)
	end)

	graphics:sliderPref("unitlaseropacity", 100, 0, 100, 5, percent)
	graphics:sliderPref("bridgeopacity", 100, 0, 100, 5, percent)

	graphics:sliderPref("maxmagnificationmultiplierpercent", 100, 100, 200, 25, function(s: number)
		if Vars.ui.settings ~= nil then
			Core.settings:putFloat("maxzoomingamemultiplier", s / 100)
		end
		return percent(s)
	end)

	graphics:sliderPref("minmagnificationmultiplierpercent", 100, 100, 300, 25, function(s: number)
		if Vars.ui.settings ~= nil then
			Core.settings:putFloat("minzoomingamemultiplier", s / 100)
		end
		return percent(s)
	end)

	if not mobile then
		graphics:checkPref("vsync", true, function(b)
			Core.graphics:setVSync(b)
		end)
		graphics:checkPref("fullscreen", false, function(b)
			Core.graphics:setFullscreen(b)
		end)

		Core.graphics:setVSync(Core.settings:getBool("vsync"))

		if Core.settings:getBool("fullscreen") then
			Core.app:post(function()
				Core.graphics:setFullscreen(true)
			end)
		end
	elseif not ios then
		graphics:checkPref("landscape", false, function(b)
			if b then
				Vars.platform:beginForceLandscape()
			else
				Vars.platform:endForceLandscape()
			end
		end)

		if Core.settings:getBool("landscape") then
			Vars.platform:beginForceLandscape()
		end
	end

	graphics:checkPref("effects", true)
	graphics:checkPref("atmosphere", true)
	graphics:checkPref("drawlight", true)
	graphics:checkPref("destroyedblocks", true)
	graphics:checkPref("blockstatus", false)
	graphics:checkPref("playerchat", true)
	if not mobile then
		graphics:checkPref("coreitems", true)
	end
	graphics:checkPref("minimap", not mobile)
	graphics:checkPref("smoothcamera", true)
	if not mobile then
		graphics:checkPref("detach-camera", false)
	end
	graphics:checkPref("position", false)
	if not mobile then
		graphics:checkPref("mouseposition", false)
	end
	graphics:checkPref("fps", false)
	graphics:checkPref("playerindicators", true)
	graphics:checkPref("showpings", true)
	graphics:checkPref("showotherbuildplans", true)
	graphics:checkPref("indicators", true)
	graphics:checkPref("showweather", true)
	graphics:checkPref("animatedwater", true)

	graphics:checkPref("bloom", true, function(val)
		Vars.renderer:toggleBloom(val)
	end)

	graphics:checkPref("pixelate", false, function(val)
		if val then
			Events.fire(EventType.Trigger.enablePixelation)
		end
	end)

	-- iOS (and possibly Android) devices do not support linear filtering well, so disable it
	graphics:checkPref("linear", not mobile, function(b)
		filterTextures(if b then TextureFilter.linear else TextureFilter.nearest)
	end)

	if Core.settings:getBool("linear") then
		filterTextures(TextureFilter.linear)
	end

	graphics:checkPref("skipcoreanimation", false)
	graphics:checkPref("hidedisplays", false)
	graphics:checkPref("logiclocalization", true)

	if OS.isMac then
		graphics:checkPref("macnotch", false)
	end

	if not mobile then
		Core.settings:put("swapdiagonal", false)
	end

	dev:checkPref("console", false, function(val)
		if val == false and Vars.ui.consolefrag ~= nil then
			Vars.ui.consolefrag:close()
		end
	end)
	dev:checkPref("drawhitboxes", false)
	dev:checkPref("showperformance", false)

	if not ios then
		dev:checkPref("modcrashdisable", true)
	end
end

function SettingsMenuDialog.exportData(_self: SettingsMenuDialog, file: any)
	local files = Seq.new()
	files:add(Core.settings:getSettingsFile())
	files:addAll(Vars.customMapDirectory:list())
	files:addAll(Vars.saveDirectory:list())
	files:addAll(Vars.modDirectory:list())
	files:addAll(Vars.schematicDirectory:list())
	files:addAll(Vars.assetCacheDirectory:list()) -- important for saves
	local base = Core.settings:getDataDirectory():path()

	-- add directories
	for _, other in files:copy() do
		local parent = other:parent()
		while not files:contains(parent) and not parent:equals(Core.settings:getDataDirectory()) do
			files:add(parent)
		end
	end

	local fos = file:write(false, 2048)
	local zos = ZipOutputStream.new(fos)
	local ok, thrown = pcall(function()
		for _, add in files do
			local path = JavaString.substring(add:path(), JavaString.length(base))
			if add:isDirectory() then
				path ..= "/"
			end
			-- fix trailing / in path
			path = if string.sub(path, 1, 1) == "/" then string.sub(path, 2) else path
			zos:putNextEntry(ZipFile.ZipEntry.new(path))
			if not add:isDirectory() then
				local stream = add:read()
				local copied, err = pcall(Streams.copy :: any, stream, zos)
				stream:close()
				if not copied then
					error(err, 0)
				end
			end
			zos:closeEntry()
		end
	end)
	-- as Java's try closes them both, the zip first
	local closed, closeErr = pcall(zos.close, zos)
	local released, releaseErr = pcall(fos.close, fos)
	if not ok then
		error(thrown, 0)
	elseif not closed then
		error(closeErr, 0)
	elseif not released then
		error(releaseErr, 0)
	end
end

function SettingsMenuDialog.importData(_self: SettingsMenuDialog, file: any)
	local dest = Core.files:localString("zipdata.zip")
	file:copyTo(dest)
	local zipped: any = ZipFi.new(dest)

	local base = Core.settings:getDataDirectory()
	if not zipped:child("settings.bin"):exists() then
		error("IllegalArgumentException: Not valid save data.", 0)
	end

	-- delete old saves so they don't interfere
	Vars.saveDirectory:deleteDirectory()

	-- clear old assets cache
	Vars.assetCacheDirectory:deleteDirectory()

	-- purge existing tmp data, keep everything else
	Vars.tmpDirectory:deleteDirectory()

	zipped:walk(function(f: any)
		f:copyTo(base:child(f:path()))
	end)
	dest:delete()

	-- clear old data
	Core.settings:clear()
	-- load data so it's saved on exit
	Core.settings:load()
end

function SettingsMenuDialog.addCloseButton(self: SettingsMenuDialog)
	local function backOrHide()
		if self.prefs:getChildren():first() ~= self.menu then
			back(self)
		else
			self:hide()
		end
	end

	self.buttons:button("@back", Icon.left, backOrHide):size(210, 64)

	self:keyDown(function(key: any)
		if key == KeyCode.escape or key == KeyCode.back then
			backOrHide()
		end
	end)
end

Class.define(SettingsMenuDialog, {
	name = "mindustry.ui.dialogs.SettingsMenuDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return SettingsMenuDialog :: any
