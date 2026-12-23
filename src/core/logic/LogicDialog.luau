--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LogicDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a view-model: what the dialog and its popups hold and do, without their layout.

-- The logic editor: the canvas, and what its buttons do.
--
-- The translation. What upstream lays out in setup() is here as methods for whatever shows the dialog:
-- - show(code, executor, privileged, modified) opens it, and hide() closes it, which gives modified the program if it
--   changed.
-- - The edit button's choices are canEditName and editName, canvas:clearStatements(), copyClipboard, loadClipboard and
--   restart.
-- - The game is paused while the dialog is open, but for the list of variables (setVariablesShown).
-- - The variables button shows variables(), or globalsDialog's rows if there are none to show (shouldShowVariables).
-- - showAddDialog(position) sets addDialog, an AddDialog: its search box, and the statements to add, by category. It is
--   nil once one is picked.
local Color = require("../arc/graphics/Color")
local Content = require("../ctype/Content")
local Core = require("../arc/Core")
local GameState = require("../core/GameState")
local GlobalVarsDialog = require("./GlobalVarsDialog")
local LCanvas = require("./LCanvas")
local LCategory = require("./LCategory")
local LExecutor = require("./LExecutor")
local LStatements = require("./LStatements")
local LVar = require("./LVar")
local Log = require("../arc/util/Log")
local LogicBlock = require("../world/blocks/logic/LogicBlock")
local LogicIO = require("./LogicIO")
local Obj = require("../java/Obj")
local Pal = require("../graphics/Pal")
local Team = require("../game/Team")
local Throwable = require("../java/Throwable")
local Vars = require("../Vars")

local LogicDialog: any = {}
LogicDialog.__index = LogicDialog

local AddDialog: any = {}
AddDialog.__index = AddDialog
LogicDialog.AddDialog = AddDialog

function LogicDialog.new(): any
	local self: any = setmetatable({}, LogicDialog)
	self.canvas = LCanvas.new()
	self.consumer = function(_result: string) end
	self.privileged = false
	self.executor = nil
	self.globalsDialog = GlobalVarsDialog.new()
	self.wasRows = false
	self.wasPortrait = false
	self.forceRestart = false
	self.wasPaused = false
	self.shown = false
	self.addDialog = nil
	return self
end

function LogicDialog.isShown(self: any): boolean
	return self.shown
end

local function isEnum(value: any): boolean
	return type(value) == "table"
		and getmetatable(value) == nil
		and type(value.name) == "string"
		and type(value.ordinal) == "number"
end

-- What kind of value a variable holds: typeName's names, by typeColor's rules.
local function kindOf(s: any): string
	local value = s.objval
	return if not s.isobj
		then "number"
		elseif value == nil then "null"
		elseif type(value) == "string" then "string"
		elseif Obj.instanceOf(value, Content) then "content"
		elseif LVar.isBuilding(value) then "building"
		elseif Obj.instanceOf(value, Team) then "team"
		elseif LExecutor.isUnit(value) then "unit"
		elseif isEnum(value) then "enum"
		else "unknown"
end

local TYPE_COLORS: { [string]: any } = {
	number = Pal.place,
	null = Color.darkGray,
	string = Pal.ammo,
	content = Pal.logicOperations,
	building = Pal.logicBlocks,
	unit = Pal.logicUnits,
	team = Pal.logicUnits,
	enum = Pal.logicIo,
	unknown = Color.white,
}

function LogicDialog.typeColor(s: any, color: any): any
	return color:set(TYPE_COLORS[kindOf(s)])
end

function LogicDialog.typeName(s: any): string
	return kindOf(s)
end

-- A variable's value as the list of variables shows it.
function LogicDialog.valueText(s: any): string
	return if s.isobj then LExecutor.PrintI.toString(s.objval) else LExecutor.PrintI.numberText(s.numval)
end

-- Called when the window's size changes.
function LogicDialog.resize(self: any)
	local portrait = Core.graphics:isPortrait()
	if self.wasRows ~= LCanvas.isCompact() or self.wasPortrait ~= portrait then
		self.canvas:rebuild()
		self.wasPortrait = portrait
		self.wasRows = LCanvas.isCompact()
	end
end

function LogicDialog.canEditName(self: any): boolean
	return self.privileged
		and self.executor ~= nil
		and self.executor.build ~= nil
		and not (Vars.ui ~= nil and Vars.ui.editor ~= nil and Vars.ui.editor:isShown())
end

LogicDialog.maxNameLength = LogicBlock.maxNameLength

function LogicDialog.editName(self: any, tag: string)
	if self.privileged and self.executor ~= nil and self.executor.build ~= nil then
		self.executor.build:configure(tag)
		--just in case of privilege shenanigans...
		self.executor.build.tag = tag
	end
end

function LogicDialog.copyClipboard(self: any)
	Core.app:setClipboardText(self.canvas:save())
end

-- Loads the clipboard's program. An error is the caller's to show.
function LogicDialog.loadClipboard(self: any)
	self.canvas:load(Core.app:getClipboardText())
end

-- Closes the dialog, and starts the program again even if it is the same.
function LogicDialog.restart(self: any)
	self.forceRestart = true
	self:hide()
end

function LogicDialog.shouldShowVariables(self: any): boolean
	return self.executor ~= nil and #self.executor.vars > 0 and not Vars.state:isMenu()
end

-- The variables the list shows, in order. A row's value and type change as the program runs: read them with valueText,
-- typeName and typeColor.
function LogicDialog.variables(self: any): { any }
	local out = {}
	for _, s in self.executor.vars do
		if not s.constant then
			table.insert(out, s)
		end
	end
	return out
end

-- Opening the list of variables lets a single player's game run, which the dialog paused, and closing it pauses it again.
function LogicDialog.setVariablesShown(self: any, shown: boolean)
	if not self.wasPaused and not Vars.net:active() and not Vars.state:isMenu() then
		Vars.state:set(if shown then GameState.State.playing else GameState.State.paused)
	end
end

-- Whether the program can take another statement.
function LogicDialog.canAdd(self: any): boolean
	return self.canvas.statements:getChildren().size < LExecutor.maxInstructions
end

function LogicDialog.showAddDialog(self: any, position: number?): any
	self.addDialog = AddDialog.new(self, position or -1)
	return self.addDialog
end

function LogicDialog.show(self: any, code: string, executor: any, privileged: boolean, modified: (string) -> ())
	self.executor = executor
	self.privileged = privileged
	self.forceRestart = false
	self.canvas.statements:clearChildren()
	self.canvas.pane.scrollY = 0
	self.canvas:rebuild()
	self.canvas.privileged = privileged
	local ok, thrown = pcall(function()
		self.canvas:load(code)
	end)
	if not ok then
		Log.errThrowable(Throwable.of(thrown))
		self.canvas:load("")
	end
	self.consumer = function(result: string)
		if self.forceRestart or result ~= code then
			modified(result)
		end
	end

	self.shown = true
	-- BaseDialog's shouldPause: the game is paused while the dialog is open.
	if Vars.state:isGame() and not Vars.net:active() then
		self.wasPaused = Vars.state:is(GameState.State.paused)
		Vars.state:set(GameState.State.paused)
	end
	self.wasRows = LCanvas.isCompact()
	self.wasPortrait = Core.graphics:isPortrait()
	self.canvas:rebuild()
end

function LogicDialog.hide(self: any)
	if self.shown then
		self.shown = false
		self.addDialog = nil
		if Vars.state:isGame() and not Vars.net:active() and not self.wasPaused then
			Vars.state:set(GameState.State.playing)
		end
		self.consumer(self.canvas:save())
	end
end

-- AddDialog

function AddDialog.new(dialog: any, position: number): any
	local self: any = setmetatable({}, AddDialog)
	self.dialog = dialog
	self.position = position
	-- The first statement the search finds, which enter() adds.
	self.matched = nil
	self.searchText = ""
	-- { category, statements = { { prov, name, tip, category } } }, in the order they show.
	self.categories = {}
	self:rebuild()
	return self
end

function AddDialog.search(self: any, text: string)
	self.searchText = text
	self:rebuild()
end

function AddDialog.rebuild(self: any)
	local text = string.lower(self.searchText)
	local privileged = self.dialog.privileged

	self.matched = nil
	self.categories = {}
	local byCategory: { [any]: any } = {}

	for _, prov in LogicIO.allStatements do
		local example = prov()
		if
			getmetatable(example) == LStatements.InvalidStatement
			or example:hidden()
			or (example:privileged() and not privileged)
			or (example:nonPrivileged() and privileged)
			or (text ~= "" and string.find(string.lower(example:localizedName()), text, 1, true) == nil and string.find(
				string.lower(example:typeName()),
				text,
				1,
				true
			) == nil)
			or (not privileged and not Vars.state.rules.logicUnitControl and example:category() == LCategory.unit)
		then
			continue
		end

		if self.matched == nil then
			self.matched = prov
		end

		local category = example:category()
		local cat = byCategory[category]
		if cat == nil then
			cat = { category = category, statements = {} }
			byCategory[category] = cat
			table.insert(self.categories, cat)
		end

		local key = "lst." .. example:statementKey()
		table.insert(cat.statements, {
			prov = prov,
			name = example:localizedName(),
			color = category.color,
			tip = if Core.bundle:has(key) then "[lightgray]" .. Core.bundle:get(key) else nil,
		})
	end
end

-- Adds a new statement where the dialog was asked to, and closes it.
function AddDialog.add(self: any, prov: () -> any)
	local canvas = self.dialog.canvas
	canvas:addAt(if self.position == -1 then canvas.statements:getChildren().size else self.position, prov())
	self.dialog.addDialog = nil
end

-- The enter key: adds the first statement the search found. An empty search adds nothing.
function AddDialog.enter(self: any)
	if self.searchText ~= "" and self.matched ~= nil then
		self:add(self.matched)
	end
end

return LogicDialog
