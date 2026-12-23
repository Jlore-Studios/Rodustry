--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/MapLocalesDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a search of the icons doesn't throw.

-- Edits a map's own texts, in each language: a card for each property of the language that's selected, whose color says
-- whether the others lack it (accent), have the same text (blue) or another (gray).
--
-- show(MapLocales) is showLocales, as Dialog's show also takes arguments.
local BaseDialog: any = require("../ui/dialogs/BaseDialog")
local Class = require("../java/Class")
local Color = require("../arc/graphics/Color")
local ContentType = require("../ctype/ContentType")
local Core = require("../arc/Core")
local Elem: any = require("../arc/scene/utils/Elem")
local Fonts = require("../ui/Fonts")
local Icon = require("../gen/Icon")
local Iconc = require("../gen/Iconc")
local Image = require("../arc/scene/ui/Image")
local JavaEnum = require("../java/JavaEnum")
local JavaString = require("../java/JavaString")
local JsonIO = require("../io/JsonIO")
local MapLocales = require("../type/MapLocales")
local Num = require("../java/Num")
local ObjectIntMap = require("../arc/struct/ObjectIntMap")
local Pal = require("../graphics/Pal")
local Scl = require("../arc/scene/ui/layout/Scl")
local Seq = require("../arc/struct/Seq")
local StringMap = require("../arc/struct/StringMap")
local Styles = require("../ui/Styles")
local Table: any = require("../arc/scene/ui/layout/Table")
local Team = require("../game/Team")
local Tex = require("../gen/Tex")
local TextButton = require("../arc/scene/ui/TextButton")
local TextureRegionDrawable = require("../arc/scene/style/TextureRegionDrawable")
local Vars = require("../Vars")

local f32 = Num.f32
local lower = JavaString.toLowerCase

local MapLocalesDialog: any = setmetatable({}, BaseDialog)
MapLocalesDialog.__index = MapLocalesDialog
MapLocalesDialog.__newindex = BaseDialog.__newindex

export type MapLocalesDialog = any

type PropertyStatus = JavaEnum.Value
local PropertyStatus = table.freeze({
	correct = JavaEnum.value("correct", 0),
	missing = JavaEnum.value("missing", 1),
	same = JavaEnum.value("same", 2),
})

-- Width of UI property card.
local CARD_WIDTH = 400

-- Style for filter options buttons. Made on first use, as Styles has none until it's loaded.
local filterStyleMade: any
local filterStyleOf: any
local function filterStyle(): any
	-- another load of the textures makes another
	if filterStyleMade == nil or filterStyleOf ~= Tex.whitePane then
		local style = TextButton.TextButtonStyle.new() :: any
		style.up, style.down, style.checked, style.over = Tex.whitePane, Tex.whitePane, Tex.whitePane, Tex.whitePane
		style.font = (Fonts :: any).outline
		style.fontColor = Color.lightGray
		style.overFontColor = Pal.accent
		style.disabledFontColor = Color.gray
		style.disabled = Styles.black
		filterStyleMade, filterStyleOf = style, Tex.whitePane
	end
	return filterStyleMade
end

-- Icons for use in map locales dialog.
local CONTENT_ICONS = { ContentType.item, ContentType.block, ContentType.liquid, ContentType.status, ContentType.unit }

local function contains(text: string, part: string): boolean
	return string.find(text, part, 1, true) ~= nil
end

-- String.replace(CharSequence, CharSequence).
local function replace(text: string, target: string, by: string): string
	return table.concat(string.split(text, target), by)
end

-- text.replace(" ", "").toLowerCase()
local function searched(text: string): string
	return lower(replace(text, " ", ""))
end

local function getDisplayName(loc: any): string
	return loc:getDisplayName(Core.bundle:getLocale())
end

local function apply(self: any)
	Vars.editor.tags:put("locales", JsonIO.write(self.locales))
	Vars.state.mapLocales = self.locales
end

local function confirmSave(self: any)
	if not self.saved then
		Vars.ui:showConfirm("@editor.locales", "@editor.savechanges", function()
			apply(self)
		end)
	end
end

local buildMain, buildTables, addLocaleDialog, localeEditDialog, propEditDialog, editDialog, filterDialog

local setup

function MapLocalesDialog.construct(self: any)
	BaseDialog.construct(self, "@editor.locales")
	self.saved = true
	self.applytoall = true
	self.collapsed = false
	self.searchString = ""
	self.searchByValue = false
	self.showCorrect = true
	self.showMissing = true
	self.showSame = true

	self.selectedLocale = MapLocales.currentLocale()

	self.langs = Table.new(Tex.button)
	self.main = Table.new()
	self.propView = Table.new()

	local buttons = self.buttons
	buttons:add(""):uniform()

	buttons
		:tableCons(function(t: any)
			t:defaults():pad(3):center()

			t:button("@back", Icon.left, function()
				confirmSave(self)
				self:hide()
			end):size(210, 64)
			self:closeOnBack(function()
				confirmSave(self)
			end)

			t:button("@editor.apply", Icon.ok, function()
				apply(self)
				self.lastSaved = self.locales:copy()
				self.saved = true
			end)
				:size(210, 64)
				:disabledBoolf(function(_b): boolean
					return self.saved
				end)

			t:button("@edit", Icon.edit, function()
				editDialog(self)
			end):size(210, 64)
		end)
		:growX()

	self:resized(function()
		buildMain(self)
	end)

	buttons
		:button("?", function()
			Vars.ui:showInfo("@locales.info")
		end)
		:size(60, 64)
		:uniform()

	self:shown(function()
		setup(self)
	end)
end

function MapLocalesDialog.new(): MapLocalesDialog
	local self = setmetatable({}, MapLocalesDialog)
	MapLocalesDialog.construct(self)
	return self
end

function MapLocalesDialog.showLocales(self: MapLocalesDialog, locales: any)
	self.locales = locales
	self.lastSaved = locales:copy()
	self.saved = true
	self:show()
end

-- The field that searches, with the filter's button before it and the one that clears it after.
local function searchMessage(self: any, byName: string): (any) -> ()
	return function(f)
		f:setMessageText(if self.searchByValue then "@locales.searchvalue" else byName)
	end
end

function setup(self: any)
	self.cont:clear()

	buildTables(self)

	self.cont:add(self.langs):left()

	self.cont
		:tableCons(function(t: any)
			-- search/collapse all/filter
			t:tableCons(function(a: any)
				a:button(Icon.downOpen, Styles.emptyTogglei, function()
					self.collapsed = not self.collapsed
					buildMain(self)
				end)
					:update(function(b)
						b:replaceImage(Image.new(if self.collapsed then Icon.upOpen else Icon.downOpen))
						b:setChecked(self.collapsed)
					end)
					:size(35)

				a:button(Icon.filter, Styles.emptyi, function()
					filterDialog(self, function()
						buildMain(self)
					end)
				end)
					:padLeft(10)
					:size(35)

				local field = a
					:field("", function(v)
						self.searchString = v
						buildMain(self)
					end)
					-- upstream sets this update, then replaces it with the message's
					:update(function(f)
						f:setText(self.searchString)
					end)
					:maxTextLength(64)
					:padLeft(10)
					:width(250)
					:update(searchMessage(self, "@locales.searchname"))
					:get()

				a:button(Icon.cancel, Styles.emptyi, function()
					self.searchString = ""
					field:setText("")
					buildMain(self)
				end)
					:padLeft(10)
					:size(35)
			end):row()

			t:check("@locales.applytoall", self.applytoall, function(b: boolean)
				self.applytoall = b
			end)
				:pad(10)
				:row()

			t:add(self.main):center():grow():row()
		end)
		:pad(10)
		:grow()

	-- property addition
	self.cont
		:table(Tex.button, function(t: any)
			local name = t:field(Core.bundle:get("locales.property.name"), function(_s) end)
				:maxTextLength(64)
				:fillX()
				:padTop(10)
				:get()
			t:row()
			local value = t:area(Core.bundle:get("locales.property.text"), function(_s) end)
				:maxTextLength(1000)
				:fillX()
				:height(140)
				:get()
			t:row()

			t:button("@add", Icon.add, function()
				if self.applytoall then
					for _, locale in self.locales:values() do
						locale:put(name:getText(), value:getText())
					end
				else
					self.locales:get(self.selectedLocale):put(name:getText(), value:getText())
				end

				self.saved = false
				buildMain(self)
			end)
				:padTop(10)
				:size(CARD_WIDTH, 50)
				:fillX()
				:row()
		end)
		:right()
end

local function buildLocalesTable(self: any)
	local langs = self.langs
	langs:clear()

	langs
		:paneCons(function(p: any)
			for _, loc in Vars.locales do
				local name = loc:toString()

				if self.locales:containsKey(name) then
					p:button(getDisplayName(loc), Styles.flatTogglet, function()
						if name == self.selectedLocale then
							return
						end

						self.selectedLocale = name
						buildTables(self)
					end)
						:update(function(b)
							b:setChecked(self.selectedLocale == name)
						end)
						:width(200)
						:minHeight(50)
					p:button(Icon.edit, Styles.flati, function()
						localeEditDialog(self, name)
					end):size(50)
					p:button(Icon.trash, Styles.flati, function()
						Vars.ui:showConfirm("@confirm", "@locales.deletelocale", function()
							self.locales:remove(name)

							self.selectedLocale = if self.locales.size ~= 0
								then self.locales:keys():next()
								else Core.settings:getString("locale")
							self.saved = false
							buildTables(self)
						end)
					end)
						:size(50)
						:row()
				end
			end
		end)
		:row()
	langs
		:button("@add", Icon.add, function()
			addLocaleDialog(self)
		end)
		:padTop(10)
		:width(250)
end

function buildTables(self: any)
	if not self.locales:containsKey(self.selectedLocale) then
		self.locales:put(self.selectedLocale, StringMap.new())
	end

	buildLocalesTable(self)
	buildMain(self)
end

-- Property statuses for main dialog and property view dialog are a bit different
local function getPropertyStatus(
	self: any,
	propKey: string,
	propValue: string?,
	locale: string,
	forView: boolean
): PropertyStatus
	if forView and propValue == nil then
		return PropertyStatus.missing
	end

	for _, bundle in self.locales:entries() do
		if not forView and bundle.key == self.selectedLocale then
			continue
		end
		if forView and bundle.key == locale then
			continue
		end

		local props = bundle.value

		if not props:containsKey(propKey) then
			if not forView then
				return PropertyStatus.missing
			end
		elseif props:get(propKey) == propValue then
			return PropertyStatus.same
		end
	end

	return PropertyStatus.correct
end

local function updateCardIn(
	self: any,
	card: any,
	propKey: string,
	propValue: string?,
	locale: string,
	viewCard: boolean
)
	local status = getPropertyStatus(self, propKey, propValue, locale, viewCard)
	if status == PropertyStatus.missing then
		card:setColor(Pal.accent)
	elseif status == PropertyStatus.same then
		card:setColor(Pal.techBlue)
	else
		card:setColor(Pal.gray)
	end
end

local function updateCard(self: any, card: any, propKey: string, propValue: string)
	updateCardIn(self, card, propKey, propValue, self.selectedLocale, false)
end

-- Whether the filter hides what has this status.
local function isHiddenStatus(self: any, status: PropertyStatus): boolean
	return (status == PropertyStatus.correct and not self.showCorrect)
		or (status == PropertyStatus.missing and not self.showMissing)
		or (status == PropertyStatus.same and not self.showSame)
end

local function columns(cols: number): { any }
	local colTables = table.create(cols)
	for i = 1, cols do
		colTables[i] = Table.new()
	end
	return colTables
end

-- The card of a property of the selected language.
local function buildCard(self: any, t: any, props: any, key: string)
	local shown = not self.collapsed
	local propKey = key
	local propValue = props:get(key)

	-- collapse button
	t:button(Icon.downOpen, Styles.emptyTogglei, function()
		shown = not shown
	end)
		:update(function(b)
			b:replaceImage(Image.new(if shown then Icon.upOpen else Icon.downOpen))
			b:setChecked(shown)
		end)
		:size(35)

	-- property name field
	t:fieldFilter(propKey, function(_f, c: number): boolean
		return c ~= string.byte("=") and c ~= string.byte(":")
	end, function(v)
		if props:containsKey(v) then
			t:setColor(Color.valueOf("f25555"))
			return
		end

		if self.applytoall then
			for _, bundle in self.locales:values() do
				if not bundle:containsKey(v) then
					local value = bundle:get(propKey)
					if value == nil then
						continue
					end

					bundle:remove(propKey)
					bundle:put(v, value)
				end
			end
		else
			if not props:containsKey(v) then
				props:remove(propKey)
				props:put(v, propValue)
			end
		end

		propKey = v
		updateCard(self, t, v, propValue)
		self.saved = false
	end)
		:maxTextLength(64)
		:width(CARD_WIDTH - 125)

	-- remove button
	t:button(Icon.trash, Styles.emptyi, function()
		if self.applytoall then
			for _, bundle in self.locales:values() do
				bundle:remove(propKey)
			end
		else
			props:remove(propKey)
		end
		self.saved = false
		buildMain(self)
	end):size(35)

	-- more actions
	t:button(Icon.edit, Styles.emptyi, function()
		propEditDialog(self, t, propKey, propValue)
	end)
		:size(35)
		:row()

	-- property value area
	t:collapserCons(function(c: any)
		c:area(propValue, function(v)
			props:put(propKey, v)
			updateCard(self, t, propKey, v)
			self.saved = false
		end)
			:maxTextLength(1000)
			:height(140)
			:update(function(a)
				propValue = props:get(propKey)
				a:setText(props:get(propKey))
			end)
			:growX()
	end, function(): boolean
		return shown
	end)
		:colspan(4)
		:growX()

	updateCard(self, t, propKey, propValue)
end

function buildMain(self: any)
	local main = self.main
	main:clear()

	local props = self.locales:get(self.selectedLocale)

	main:image():color(Pal.gray):height(3):growX():expandY():top():row()
	main:paneCons(function(p: any)
		local width = f32(f32(Core.graphics:getWidth() / Scl.scl()) - 410)
		local cols = math.max(1, Num.toInt(f32(width / CARD_WIDTH)) - 1)
		if props.size == 0 then
			main:add("@empty"):center():row()
			return
		end
		p:defaults():top()

		local colTables = columns(cols)
		local i = 0

		-- To sort properties in alphabetic order
		local keys = props:keys():toSeq():sort()

		for _, key in keys do
			local comparsionString = if self.searchByValue then lower(props:get(key)) else lower(key)
			if self.searchString ~= "" and not contains(comparsionString, lower(self.searchString)) then
				continue
			end

			if isHiddenStatus(self, getPropertyStatus(self, key, props:get(key), self.selectedLocale, false)) then
				continue
			end

			colTables[i + 1]
				:table(Tex.whitePane, function(t: any)
					buildCard(self, t, props, key)
				end)
				:top()
				:width(CARD_WIDTH)
				:pad(5)
				:row()

			i = (i + 1) % cols
		end

		if not colTables[1]:hasChildren() then
			main:add("@empty"):center():row()
		else
			p:addElements(colTables)
		end
	end)
		:growX()
		:row()
	main:image():color(Pal.gray):height(3):growX():expandY():bottom():row()
end

function addLocaleDialog(self: any)
	local dialog = BaseDialog.new("@add")

	dialog.cont:paneCons(function(t: any)
		for _, loc in Vars.locales do
			local name = loc:toString()

			if not self.locales:containsKey(name) then
				t:button(getDisplayName(loc), Styles.flatTogglet, function()
					if name == self.selectedLocale then
						return
					end

					self.locales:put(name, StringMap.new())

					self.selectedLocale = name
					self.saved = false
					buildTables(self)
					dialog:hide()
				end)
					:update(function(b)
						b:setChecked(self.selectedLocale == name)
					end)
					:size(400, 50)
					:row()
			end
		end
	end)

	dialog:addCloseButton()
	dialog:show()
end

local viewPropertyDialog, addIconDialog

-- A dialog with a list of buttons, width wide.
local function editMenu(width: number, build: (any, any) -> ())
	local dialog = BaseDialog.new("@edit")

	dialog.cont:paneCons(function(p: any)
		p:margin(10)
		p:table(Tex.button, function(t: any)
			t:defaults():size(width, 60):left()

			build(t, dialog)
		end)
	end)

	dialog:addCloseButton()
	dialog:show()
end

function propEditDialog(self: any, card: any, key: string, value: string)
	editMenu(450, function(t, dialog)
		t:button("@locales.addtoother", Icon.add, Styles.flatt, function()
			for _, bundle in self.locales:values() do
				if not bundle:containsKey(key) then
					bundle:put(key, value)
				end
			end

			self.saved = false
			updateCard(self, card, key, value)
			dialog:hide()
		end)
			:marginLeft(12)
			:row()

		t:button("@locales.viewproperty", Icon.zoom, Styles.flatt, function()
			viewPropertyDialog(self, key)
			dialog:hide()
		end)
			:marginLeft(12)
			:row()

		t:button("@locales.addicon", Icon.image, Styles.flatt, function()
			addIconDialog(self, function(res)
				self.locales:get(self.selectedLocale):put(key, value .. res)
				self.saved = false
			end)
			dialog:hide()
		end)
			:marginLeft(12)
			:row()

		t:button("@locales.rollback", Icon.undo, Styles.flatt, function()
			self.locales:get(self.selectedLocale):put(key, self.lastSaved:get(self.selectedLocale):get(key))
			buildTables(self)
			dialog:hide()
		end)
			:disabledBoolf(function(_b): boolean
				if not self.lastSaved:containsKey(self.selectedLocale) then
					return true
				end
				local savedMap = self.lastSaved:get(self.selectedLocale)
				return not savedMap:containsKey(key)
					or savedMap:get(key) == self.locales:get(self.selectedLocale):get(key)
			end)
			:marginLeft(12)
			:row()
	end)
end

local function writeLocale(self: any, key: string): string
	local data = {}

	if not self.locales:containsKey(key) then
		return ""
	end

	for _, prop in self.locales:get(key):entries() do
		-- Convert \n in plain text to \\n, then convert newlines to \n
		table.insert(data, `{prop.key} = {replace(replace(prop.value, "\\n", "\\\\n"), "\n", "\\n")}\n`)
	end

	return table.concat(data)
end

local function writeBundles(self: any): string
	local data = {}

	for _, locale in self.locales:keys():toSeq() do
		table.insert(data, `{locale}:\n{writeLocale(self, locale)}`)
	end

	return table.concat(data)
end

-- data.split("\\r?\\n|\\r"). The empty lines at the end, which Java drops, say nothing to either reader.
local function lines(data: string): { string }
	return string.split((string.gsub(data, "\r\n?", "\n")), "\n")
end

-- Puts a line's property, "key = value", in a map: what a file has as \n is a newline in the text, and as \\n it's \n.
local function readProperty(line: string, sepIndex: number, map: any)
	map:put(
		string.sub(line, 1, sepIndex - 1),
		replace(replace(string.sub(line, sepIndex + 3), "\\n", "\n"), "\\\n", "\\n")
	)
end

local function readBundles(data: string): any
	local bundles = MapLocales.new()

	local currentLocale = ""

	for _, line in lines(data) do
		if string.sub(line, -1) == ":" and not contains(line, "=") then
			currentLocale = string.sub(line, 1, -2)
			bundles:put(currentLocale, StringMap.new())
		else
			local sepIndex = string.find(line, " = ", 1, true)
			if sepIndex ~= nil and currentLocale ~= "" then
				readProperty(line, sepIndex, bundles:get(currentLocale))
			end
		end
	end

	return bundles
end

local function readLocale(data: string): any
	local map = StringMap.new()

	for _, line in lines(data) do
		local sepIndex = string.find(line, " = ", 1, true)
		if sepIndex ~= nil then
			readProperty(line, sepIndex, map)
		end
	end

	return map
end

function localeEditDialog(self: any, locale: string)
	editMenu(350, function(t, dialog)
		t:button("@copy.clipboard", Icon.copy, Styles.flatt, function()
			Core.app:setClipboardText(writeLocale(self, locale))
			Vars.ui:showInfoFade("@copied")
			dialog:hide()
		end)
			:marginLeft(12)
			:row()
		t:button("@load.clipboard", Icon.download, Styles.flatt, function()
			self.locales:put(locale, readLocale(Core.app:getClipboardText()))
			buildTables(self)
			self.saved = false
			dialog:hide()
		end)
			:disabled(Core.app:getClipboardText() == nil)
			:marginLeft(12)
			:row()
	end)
end

function editDialog(self: any)
	editMenu(450, function(t, dialog)
		t:button("@copy.clipboard", Icon.copy, Styles.flatt, function()
			Core.app:setClipboardText(writeBundles(self))
			Vars.ui:showInfoFade("@copied")
			dialog:hide()
		end)
			:marginLeft(12)
			:row()
		t:button("@load.clipboard", Icon.download, Styles.flatt, function()
			self.locales = readBundles(Core.app:getClipboardText())
			buildTables(self)
			self.saved = false
			dialog:hide()
		end)
			:disabled(Core.app:getClipboardText() == nil)
			:marginLeft(12)
			:row()
		t:button("@locales.rollback", Icon.undo, Styles.flatt, function()
			self.locales = self.lastSaved:copy()
			self.saved = true
			buildTables(self)
			dialog:hide()
		end)
			:disabledBoolf(function(_b): boolean
				return self.saved
			end)
			:marginLeft(12)
			:row()
	end)
end

-- The card of a property in a language, name.
local function buildViewCard(self: any, t: any, key: string, loc: any, name: string, status: PropertyStatus)
	local function area()
		t:area(self.locales:get(name):get(key), function(v)
			self.locales:get(name):put(key, v)
			self.saved = false
		end)
			:maxTextLength(1000)
			:height(140)
			:growX()
			:row()
	end

	t:add(getDisplayName(loc)):left():color(Pal.accent):row()
	t:image():color(Pal.accent):fillX():row()

	if status == PropertyStatus.missing then
		t:tableCons(function(b: any)
			b:button("@add", Icon.add, function()
				self.locales:get(name):put(key, "moai")

				t:getCells():get(2):clearElement()
				t:getCells():removeInt(2)

				area()
			end):size(160, 50)
		end)
			:height(140)
			:growX()
			:row()
	else
		area()
	end
end

local function buildPropView(self: any, key: string)
	local propView = self.propView
	propView:clear()

	propView:image():color(Pal.gray):height(3):fillX():top():row()
	propView
		:paneCons(function(p: any)
			-- upstream has "@empty" for no columns, which can't be
			local width = f32(f32(Core.graphics:getWidth() / Scl.scl()) - 100)
			local cols = math.max(1, Num.toInt(f32(width / CARD_WIDTH)))
			p:defaults():top()

			local colTables = columns(cols)
			local i = 0

			for _, loc in Vars.locales do
				local name = loc:toString()
				if not self.locales:containsKey(name) then
					continue
				end

				local status = getPropertyStatus(self, key, self.locales:get(name):get(key), name, true)
				if isHiddenStatus(self, status) then
					continue
				end

				if status ~= PropertyStatus.missing then
					local comparsionString =
						lower(if self.searchByValue then self.locales:get(name):get(key) else getDisplayName(loc))
					if self.searchString ~= "" and not contains(comparsionString, lower(self.searchString)) then
						continue
					end
				end

				colTables[i + 1]
					:table(Tex.whitePane, function(t: any)
						buildViewCard(self, t, key, loc, name, status)
					end)
					:update(function(t)
						updateCardIn(self, t, key, self.locales:get(name):get(key), name, true)
					end)
					:top()
					:width(CARD_WIDTH)
					:pad(5)
					:row()

				i = (i + 1) % cols
			end

			if not colTables[1]:hasChildren() then
				propView:add("@empty"):center():row()
			else
				p:addElements(colTables)
			end
		end)
		:grow()
		:row()
	propView:image():color(Pal.gray):height(3):fillX():bottom():row()
end

function viewPropertyDialog(self: any, key: string)
	local dialog = BaseDialog.new(Core.bundle:format("locales.viewing", { key }))

	dialog.cont
		:tableCons(function(t: any)
			t:button(Icon.filter, Styles.emptyi, function()
				filterDialog(self, function()
					buildPropView(self, key)
				end)
			end):size(35)

			local field = t
				:field(self.searchString, function(v)
					self.searchString = v
					buildPropView(self, key)
				end)
				-- upstream sets this update, then replaces it with the message's
				:update(function(f)
					f:setText(self.searchString)
				end)
				:maxTextLength(64)
				:padLeft(10)
				:width(250)
				:update(searchMessage(self, "@locales.searchlocale"))
				:get()

			t:button(Icon.cancel, Styles.emptyi, function()
				self.searchString = ""
				field:setText("")
				buildPropView(self, key)
			end)
				:padLeft(10)
				:size(35)
		end)
		:row()

	buildPropView(self, key)
	dialog.cont:add(self.propView):grow():center():row()

	dialog:addCloseButton()
	dialog:closeOnBack()
	dialog:hidden(function()
		buildMain(self)
	end)

	dialog:show()
end

function filterDialog(self: any, hidden: () -> ())
	local dialog = BaseDialog.new("@locales.filter")
	local cont = dialog.cont

	cont:tableCons(function(t: any)
		t:add("@search"):row()
		t:tableCons(function(b: any)
			b:button("@locales.byname", Styles.togglet, function()
				self.searchByValue = false
			end)
				:size(300, 50)
				:checkedBoolf(function(_v): boolean
					return not self.searchByValue
				end)
			b:button("@locales.byvalue", Styles.togglet, function()
				self.searchByValue = true
			end)
				:padLeft(10)
				:size(300, 50)
				:checkedBoolf(function(_v): boolean
					return self.searchByValue
				end)
		end):padTop(5)
	end):row()

	-- field: which of showCorrect, showMissing and showSame the button sets
	local function toggle(text: string, field: string, color: any)
		cont:button(text, Icon.ok, filterStyle(), function()
			self[field] = not self[field]
		end)
			:update(function(b)
				b:getChildren():get(1):setDrawable(if self[field] then Icon.ok else Icon.cancel)
				b:setChecked(self[field])
			end)
			:size(450, 100)
			:color(color)
			:padTop(65)
	end

	toggle("@locales.showcorrect", "showCorrect", Pal.gray)
	cont:row()
	toggle("@locales.showmissing", "showMissing", Pal.accent)
	cont:row()
	toggle("@locales.showsame", "showSame", Pal.techBlue)

	dialog.buttons
		:button("@back", Icon.left, function()
			hidden()
			dialog:hide()
		end)
		:size(210, 64)
	dialog:closeOnBack(hidden)

	dialog:show()
end

-- Iconc.codes as upstream's map, which says what order the icons are in.
local function iconCodes(): any
	local codes = ObjectIntMap.new()
	for _, name in Iconc.NAMES do
		codes:put(name, Iconc.codes[name])
	end
	return codes
end

local function iconsTable(root: any, search: string, dialog: any, cons: (string) -> ())
	root:clear()

	root:marginRight(19):marginLeft(12)
	root:defaults():size(48)

	local cols = Num.toInt(math.min(20, f32(Core.graphics:getWidth() / Scl.scl(52))))

	local i = 0

	local function line()
		root:image():colspan(cols):growX():width(-1):height(3):color(Pal.accent):row()
	end

	local function icon(drawable: any, res: () -> string, tooltip: string)
		root:button(drawable, Styles.flati, Vars.iconMed, function()
			cons(res())
			dialog:hide()
		end):tooltip(tooltip)

		i += 1
		if i % cols == 0 then
			root:row()
		end
	end

	local codes = ObjectIntMap.new(iconCodes()) :: any

	-- upstream goes through codes.keys() itself, and what it removes moves the next name, so that it throws at null
	for _, name in codes:keys():toSeq() do
		if not contains(lower(name), search) then
			codes:remove(name)
		end
	end

	if codes.size > 0 then
		line()
	end

	for _, entry in codes do
		local code = entry.value
		icon((Icon :: any).icons:get(entry.key), function()
			return utf8.char(code)
		end, entry.key)
	end

	for _, ctype in CONTENT_ICONS do
		local all = (Vars.content:getBy(ctype) :: any):select(function(u): boolean
			return contains(searched(u.localizedName), search) and u.uiIcon:found()
		end)

		root:row()
		if all.size > 0 then
			line()
		end

		i = 0
		for _, u in all do
			icon(TextureRegionDrawable.new(u.uiIcon), function()
				return u:emoji()
			end, u.localizedName)
		end
	end

	local atlas = Core.atlas :: any
	local teams = Seq.new()
	for _, team in Team.baseTeams do
		if contains(lower(team:localized()), search) and atlas:has("team-" .. team.name) then
			teams:add(team)
		end
	end

	root:row()
	if teams.size > 0 then
		line()
	end

	-- upstream goes on from the last content's count
	for _, team in teams do
		icon(TextureRegionDrawable.new(atlas:find("team-" .. team.name)), function()
			return team.emoji
		end, team:localized())
	end
end

function addIconDialog(_self: any, cons: (string) -> ())
	local dialog = BaseDialog.new("@locales.addicon")

	local icons = Table.new()
	local search = Elem.newField("", function(v)
		iconsTable(icons, searched(v), dialog, cons)
	end)
	search:setMessageText("@search")

	dialog.cont
		:tableCons(function(t: any)
			t:add(search):maxTextLength(64):padLeft(10):width(250)

			t:button(Icon.cancel, Styles.emptyi, function()
				search:setText("")
				iconsTable(icons, "", dialog, cons)
			end)
				:padLeft(10)
				:size(35)
		end)
		:row()

	dialog.cont:pane(icons):scrollX(false)
	dialog:resized(true, function()
		iconsTable(icons, searched(search:getText()), dialog, cons)
	end)

	dialog:addCloseButton()
	dialog:closeOnBack()
	dialog:setFillParent(true)
	dialog:show()
end

Class.define(MapLocalesDialog, {
	name = "mindustry.editor.MapLocalesDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(MapLocalesDialog) :: any
