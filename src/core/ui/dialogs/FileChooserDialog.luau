--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/FileChooserDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: homeDirectory and lastDirectory are found on first use.

-- Picks a file to open, or a name to save one under.
--
-- Java finds homeDirectory and lastDirectory, statics, as the class loads. Here a module may load before a host has made
-- Core.files and Core.settings, so they are found when first needed. Both are fields of this module, nil until then. The
-- fields pane and stack are paneField and stackField, as Table's methods have their names.
local Align = require("../../arc/util/Align")
local BaseDialog = require("./BaseDialog")
local ButtonGroup = require("../../arc/scene/ui/ButtonGroup")
local Class = require("../../java/Class")
local Core = require("../../arc/Core")
local Fonts = require("../Fonts")
local GlyphLayout = require("../../arc/graphics/g2d/GlyphLayout")
local Icon = require("../../gen/Icon")
local Image = require("../../arc/scene/ui/Image")
local ImageButton = require("../../arc/scene/ui/ImageButton")
local JavaString = require("../../java/JavaString")
local KeyCode = require("../../arc/input/KeyCode")
local Label = require("../../arc/scene/ui/Label")
local Pools = require("../../arc/util/pooling/Pools")
local ScrollPane = require("../../arc/scene/ui/ScrollPane")
local Seq = require("../../arc/struct/Seq")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local TextButton = require("../../arc/scene/ui/TextButton")
local TextField = require("../../arc/scene/ui/TextField")
local Touchable = require("../../arc/scene/event/Touchable")

local FileChooserDialog: any = setmetatable({}, BaseDialog)
FileChooserDialog.__index = FileChooserDialog
FileChooserDialog.__newindex = (BaseDialog :: any).__newindex

export type FileChooserDialog = any

FileChooserDialog.homeDirectory = nil :: any
FileChooserDialog.lastDirectory = nil :: any

-- What Java does as the class loads.
local function findDirectories()
	if FileChooserDialog.homeDirectory == nil then
		FileChooserDialog.homeDirectory = Core.files:absolute(Core.files:getExternalStoragePath())
	end
	if FileChooserDialog.lastDirectory == nil then
		FileChooserDialog.lastDirectory = Core.files:absolute(
			Core.settings:getString("lastDirectory", FileChooserDialog.homeDirectory:absolutePath())
		)
	end
end

-- An inner class: dialog is its outer object.
local FileHistory = {}
FileHistory.__index = FileHistory
FileChooserDialog.FileHistory = FileHistory

function FileHistory.new(dialog: any): any
	return setmetatable({ dialog = dialog, history = Seq.new(), index = 0 }, FileHistory)
end

function FileHistory.push(self: any, file: any)
	if self.index ~= self.history.size then
		self.history:truncate(self.index)
	end
	self.history:add(file)
	self.index += 1
end

function FileHistory.back(self: any)
	if not self:canBack() then
		return
	end
	self.index -= 1
	local dialog = self.dialog
	dialog.directory = self.history:get(self.index - 1)
	FileChooserDialog.setLastDirectory(dialog.directory)
	dialog:updateFiles(false)
end

function FileHistory.forward(self: any)
	if not self:canForward() then
		return
	end
	local dialog = self.dialog
	dialog.directory = self.history:get(self.index)
	FileChooserDialog.setLastDirectory(dialog.directory)
	self.index += 1
	dialog:updateFiles(false)
end

function FileHistory.canForward(self: any): boolean
	return not (self.index >= self.history.size)
end

function FileHistory.canBack(self: any): boolean
	return self.index ~= 1 and self.index > 0
end

-- Whether a text has nothing but spaces.
local function blank(text: string): boolean
	return string.find(text, "[^ ]") == nil
end

local function setupWidgets(self: any)
	self.cont:margin(-10)

	local content = Table.new()

	local filefield = TextField.new()
	self.filefield = filefield
	filefield:setOnlyFontChars(false)
	if not self.open then
		filefield:addInputDialog()
	end
	filefield:setDisabled(self.open)

	local ok = TextButton.new(if self.open then "@load" else "@save")
	self.ok = ok

	ok:clicked(function()
		if self.ok:isDisabled() then
			return
		end
		if self.selectListener ~= nil then
			self.selectListener(self.directory:child(self.filefield:getText()))
		end
		self:hide()
	end)

	filefield:changed(function()
		self.ok:setDisabled(blank(self.filefield:getText()))
	end)

	filefield:change()

	local cancel = TextButton.new("@cancel")
	cancel:clicked(function()
		self:hide()
	end)

	self.navigation = TextField.new("")
	self.navigation.touchableField = Touchable.disabled

	self.files = Table.new()
	self.files:marginRight(10)
	self.files:marginLeft(3)

	self.paneField = ScrollPane.new(self.files)
	self.paneField:setOverscroll(false, false)
	self.paneField:setFadeScrollBars(false)

	self:updateFiles(true)

	local icontable = Table.new()

	local up = ImageButton.new(Icon.upOpen)
	up:clicked(function()
		self.directory = self.directory:parent()
		self:updateFiles(true)
	end)

	local back = ImageButton.new(Icon.left)
	local forward = ImageButton.new(Icon.right)

	forward:clicked(function()
		self.stackField:forward()
	end)
	back:clicked(function()
		self.stackField:back()
	end)
	forward:setDisabledBoolp(function(): boolean
		return not self.stackField:canForward()
	end)
	back:setDisabledBoolp(function(): boolean
		return not self.stackField:canBack()
	end)

	local home = ImageButton.new(Icon.home)
	home:clicked(function()
		self.directory = FileChooserDialog.homeDirectory
		FileChooserDialog.setLastDirectory(self.directory)
		self:updateFiles(true)
	end)

	icontable:defaults():height(60):growX():padTop(5):uniform()
	icontable:add(home)
	icontable:add(back)
	icontable:add(forward)
	icontable:add(up)

	local fieldcontent = Table.new()
	fieldcontent:bottom():left():add(Label.new("@filename"))
	fieldcontent:add(filefield):height(40):fillX():expandX():padLeft(10)

	local buttons = Table.new()
	buttons:defaults():growX():height(60)
	buttons:add(cancel)
	buttons:add(ok)

	content:top():left()
	content:add(icontable):expandX():fillX()
	content:row()

	content:center():add(self.paneField):colspan(3):grow()
	content:row()

	if not self.open then
		content:bottom():left():add(fieldcontent):colspan(3):grow():padTop(-2):padBottom(2)
		content:row()
	end

	content:add(buttons):growX()

	self.cont:add(content):grow()
end

-- open: whether it opens a file, or else saves one. result is given the file.
function FileChooserDialog.construct(
	self: any,
	title: string,
	filter: (any) -> boolean,
	open: boolean,
	result: ((any) -> ())?
)
	findDirectories()
	BaseDialog.construct(self, title)
	self.stackField = FileHistory.new(self)
	self:setFillParent(true)
	self.open = open
	self.filter = filter
	self.selectListener = result

	self.directory = FileChooserDialog.getLastDirectory()

	local function rebuild()
		self.cont:clear()
		setupWidgets(self)
	end
	self:onResize(rebuild)

	self:shown(rebuild)

	self:keyDown(KeyCode.enter, function()
		self.ok:fireClick()
	end)

	self:addCloseListener()
end

function FileChooserDialog.new(
	title: string,
	filter: (any) -> boolean,
	open: boolean,
	result: ((any) -> ())?
): FileChooserDialog
	local self = setmetatable({}, FileChooserDialog)
	FileChooserDialog.construct(self, title, filter, open, result)
	return self
end

local function updateFileFieldStatus(self: any)
	local text = self.filefield:getText()
	if not self.open then
		self.ok:setDisabled(blank(text))
	else
		self.ok:setDisabled(not self.directory:child(text):exists() or self.directory:child(text):isDirectory())
	end
end

-- The directories, then the files, each by name.
local function getFileNames(self: any): any
	local handles = Seq.with(table.unpack(self.directory:list(function(file: any): boolean
		return string.sub(file:getName(), 1, 1) ~= "."
	end)))

	return handles:sort(function(a: any, b: any): number
		if a:isDirectory() and not b:isDirectory() then
			return -1
		end
		if not a:isDirectory() and b:isDirectory() then
			return 1
		end
		return JavaString.compareToIgnoreCase(a:name(), b:name())
	end)
end

function FileChooserDialog.updateFiles(self: FileChooserDialog, push: boolean)
	if push then
		self.stackField:push(self.directory)
	end
	local navigation, files, filefield = self.navigation, self.files, self.filefield
	navigation:setText(self.directory:toString())

	local layout = Pools.obtain(GlyphLayout, GlyphLayout.new)

	layout:setText(Fonts.def, navigation:getText())

	if layout.width < navigation:getWidth() then
		navigation:setCursorPosition(0)
	else
		navigation:setCursorPosition(JavaString.length(navigation:getText()))
	end

	Pools.free(layout)

	files:clearChildren()
	files:top():left()
	local names = getFileNames(self)

	local upimage = Image.new(Icon.upOpen)
	local upbutton = TextButton.new(".." .. self.directory:toString(), Styles.flatTogglet)
	upbutton:clicked(function()
		self.directory = self.directory:parent()
		FileChooserDialog.setLastDirectory(self.directory)
		self:updateFiles(true)
	end)

	upbutton:left():add(upimage):padRight(4):padLeft(4)
	upbutton:getLabel():setAlignment(Align.left)
	upbutton:getCells():reverse()

	files:add(upbutton):align(Align.topLeft):fillX():expandX():height(50):pad(2):colspan(2)
	files:row()

	local group = ButtonGroup.new()
	group:setMinCheckCount(0)

	for _, file in names do
		if not file:isDirectory() and not self.filter(file) then
			continue -- skip non-filtered files
		end

		local filename = file:name()

		local button = TextButton.new((string.gsub(filename, "%[", "[[")), Styles.flatTogglet)
		button:getLabel():setWrap(false)
		button:getLabel():setEllipsisBool(true)
		group:add(button)

		button:clicked(function()
			if not file:isDirectory() then
				self.filefield:setText(filename)
				updateFileFieldStatus(self)
			else
				self.directory = self.directory:child(filename)
				FileChooserDialog.setLastDirectory(self.directory)
				self:updateFiles(true)
			end
		end)

		filefield:changed(function()
			button:setChecked(filename == self.filefield:getText())
		end)

		local image = Image.new(if file:isDirectory() then Icon.folder else Icon.fileText)

		button:add(image):padRight(4):padLeft(4)
		button:getCells():reverse()
		files
			:top()
			:left()
			:add(button)
			:align(Align.topLeft)
			:fillX()
			:expandX()
			:height(50)
			:pad(2)
			:padTop(0)
			:padBottom(0)
			:colspan(2)
		button:getLabel():setAlignment(Align.left)
		files:row()
	end

	self.paneField:setScrollY(0)
	updateFileFieldStatus(self)

	if self.open then
		filefield:clearText()
	end
end

function FileChooserDialog.setLastDirectory(directory: any)
	FileChooserDialog.lastDirectory = directory
	Core.settings:put("lastDirectory", directory:absolutePath())
end

function FileChooserDialog.getLastDirectory(): any
	findDirectories()
	if not FileChooserDialog.lastDirectory:exists() then
		FileChooserDialog.lastDirectory = FileChooserDialog.homeDirectory
	end
	return FileChooserDialog.lastDirectory
end

Class.define(FileChooserDialog, {
	name = "mindustry.ui.dialogs.FileChooserDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return FileChooserDialog
