--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LogicDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: show is one method for both of upstream's, and typeColor and typeName share their rules.

-- The logic editor: the canvas, and the buttons under it.
--
-- The translation: show(code, executor, privileged, modified) opens the editor on a program, and gives modified the new
-- one once the dialog closes, if it changed. show() with none of these is Dialog's.
local Actions = require("../arc/scene/actions/Actions")
local BaseDialog = require("../ui/dialogs/BaseDialog")
local Color = require("../arc/graphics/Color")
local Content = require("../ctype/Content")
local Core = require("../arc/Core") :: any
local Element = require("../arc/scene/Element")
local Fonts = require("../ui/Fonts") :: any
local GameState = require("../core/GameState")
local GlobalVarsDialog = require("./GlobalVarsDialog")
local Icon = require("../gen/Icon") :: any
local Image = require("../arc/scene/ui/Image")
local JavaString = require("../java/JavaString")
local KeyCode = require("../arc/input/KeyCode")
local LCanvas = require("./LCanvas")
local LCategory = require("./LCategory")
local LExecutor = require("./LExecutor")
local LStatements = require("./LStatements")
local LVar = require("./LVar")
local Label = require("../arc/scene/ui/Label")
local Log = require("../arc/util/Log")
local LogicBlock = require("../world/blocks/logic/LogicBlock")
local LogicIO = require("./LogicIO")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local Pal = require("../graphics/Pal")
local Styles = require("../ui/Styles") :: any
local Team = require("../game/Team")
local Tex = require("../gen/Tex") :: any
local TextButton = require("../arc/scene/ui/TextButton")
local Throwable = require("../java/Throwable")
local Time = require("../arc/util/Time")
local Vars = require("../Vars")

local f32 = Num.f32
local lower = JavaString.toLowerCase

local LogicDialog: any = setmetatable({}, BaseDialog)
LogicDialog.__index = LogicDialog
LogicDialog.__newindex = (Element :: any).__newindex

export type LogicDialog = any

function LogicDialog.new(): LogicDialog
	local self: any = setmetatable({}, LogicDialog)
	BaseDialog.construct(self, "logic")
	self.consumer = function(_s: string) end
	self.privileged = false
	self.executor = nil
	self.globalsDialog = GlobalVarsDialog.new()
	self.wasRows, self.wasPortrait, self.forceRestart = false, false, false

	self:clearChildren()

	self.canvas = LCanvas.new()
	self.shouldPause = true

	self:addCloseListener()

	self:shown(function()
		self:setup()
	end)
	self:shown(function()
		self.wasRows = LCanvas.isCompact()
		self.wasPortrait = Core.graphics:isPortrait()
	end)
	self:hidden(function()
		self.consumer(self.canvas:save())
	end)
	self:onResize(function()
		if self.wasRows ~= LCanvas.isCompact() or self.wasPortrait ~= Core.graphics:isPortrait() then
			self:setup()
			self.canvas:rebuild()
			self.wasPortrait = Core.graphics:isPortrait()
			self.wasRows = LCanvas.isCompact()
		end
	end)

	--show add instruction on shift+enter
	self:keyDown(KeyCode.enter, function()
		if Core.input:shift() then
			self:showAddDialog()
		end
	end)

	self:add(self.canvas):grow():name("canvas")

	self:row()

	self:add(self.buttons):growX():name("canvas")
	return self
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

-- The edit button's dialog.
local function showEdit(self: LogicDialog)
	local dialog = BaseDialog.new("@editor.export")
	dialog.cont:paneCons(function(p)
		p:margin(10)
		p:table(Tex.button, function(t)
			local style = Styles.flatt
			t:defaults():size(280, 60):left()

			if
				self.privileged
				and self.executor ~= nil
				and self.executor.build ~= nil
				and not Vars.ui.editor:isShown()
			then
				t:button("@editor.worldprocessors.editname", Icon.edit, style, function()
					local tag = self.executor.build.tag
					Vars.ui:showTextInput(
						"",
						"@editor.name",
						LogicBlock.maxNameLength,
						if tag == nil then "" else tag,
						function(name: string)
							if self.privileged and self.executor ~= nil and self.executor.build ~= nil then
								self.executor.build:configure(name)
								--just in case of privilege shenanigans...
								self.executor.build.tag = name
							end
						end
					)
					dialog:hide()
				end)
					:marginLeft(12)
					:row()
			end

			t:button("@clear", Icon.cancel, style, function()
				Vars.ui:showConfirm("@logic.clear.confirm", function()
					self.canvas:clearStatements()
				end)
				dialog:hide()
			end)
				:marginLeft(12)
				:row()

			t:button("@copy.clipboard", Icon.copy, style, function()
				dialog:hide()
				Core.app:setClipboardText(self.canvas:save())
			end)
				:marginLeft(12)
				:row()

			t:button("@load.clipboard", Icon.download, style, function()
				dialog:hide()
				local ok, thrown = pcall(function()
					self.canvas:load(Core.app:getClipboardText())
				end)
				if not ok then
					Vars.ui:showException(Throwable.of(thrown))
				end
			end)
				:marginLeft(12)
				:disabledBoolf(function(): boolean
					return Core.app:getClipboardText() == nil
				end)
				:row()

			t:button("@logic.restart", Icon.refresh, style, function()
				self.forceRestart = true
				dialog:hide()
				self:hide()
			end):marginLeft(12)
		end)
	end)

	dialog:addCloseButton()
	dialog:show()
end

-- A variable's row in the variables' dialog.
local function variableRow(t: any, s: any)
	local varColor = Pal.gray
	local stub, mul, pad = 8, 0.5, 4

	t:add(Image.new(Tex.whiteui, varColor:cpy():mul(mul))):width(stub)
	local name = Label.new(" " .. s.name .. " ", Styles.outlineLabel)
	name:setColor(Pal.accent)
	t:stack({ Image.new(Tex.whiteui, varColor), name }):padRight(pad)

	t:add(Image.new(Tex.whiteui, Pal.gray:cpy():mul(mul))):width(stub)
	t:table(Tex.pane, function(out)
		local period = 15
		local counter = -1
		local label = out:add(""):style(Styles.outlineLabel):padLeft(4):padRight(4):width(140):wrap():get()
		label:update(function()
			local due = counter < 0
			if not due then
				counter = f32(counter + Time.delta)
				due = counter >= period
			end
			if due then
				local text = if s.isobj
					then LExecutor.PrintI.toString(s.objval)
					else LExecutor.PrintI.numberText(s.numval)
				if not label:textEquals(text) then
					label:setText(text)
					if counter >= 0 then
						label:actions({ Actions.color(Pal.accent), Actions.color(Color.white, f32(0.2)) })
					end
				end
				counter = 0
			end
		end)
		label:act(1)
	end):padRight(pad)

	t:add(Image.new(Tex.whiteui, LogicDialog.typeColor(s, Color.new()):mul(mul)))
		:update(function(i)
			i:setColor(LogicDialog.typeColor(s, i.color):mul(mul))
		end)
		:width(stub)

	local kind = Image.new(Tex.whiteui, LogicDialog.typeColor(s, Color.new()))
	kind:update(function()
		kind:setColor(LogicDialog.typeColor(s, kind.color))
	end)
	local kindName = Label.new(function(): string
		return " " .. LogicDialog.typeName(s) .. " "
	end)
	kindName:setStyle(Styles.outlineLabel)
	t:stack({ kind, kindName }):minWidth(120)

	t:row()

	t:add():growX():colspan(6):height(4):row()
end

-- The variables button's dialog.
local function showVariables(self: LogicDialog)
	--in the editor, it should display the global variables only (the button text is different)
	if not self:shouldShowVariables() then
		self.globalsDialog:show()
		return
	end

	local function setState(to: any)
		if not self.wasPaused and not Vars.net:active() and not Vars.state:isMenu() then
			Vars.state:set(to)
		end
	end

	local dialog = BaseDialog.new("@variables")
	dialog:hidden(function()
		setState(GameState.State.paused)
	end)

	dialog:shown(function()
		setState(GameState.State.playing)
	end)

	dialog.cont:paneCons(function(p)
		p:margin(10):marginRight(16)
		p:table(Tex.button, function(t)
			t:defaults():fillX():height(45)
			for _, s in self.executor.vars do
				if not s.constant then
					variableRow(t, s)
				end
			end
		end)
	end)

	dialog:addCloseButton()
	dialog.buttons
		:button("@logic.globals", Icon.list, function()
			self.globalsDialog:show()
		end)
		:size(210, 64)

	dialog:show()
end

-- Private.
function LogicDialog.setup(self: LogicDialog)
	local buttons = self.buttons
	buttons:clearChildren()
	buttons:defaults():size(160, 64)
	buttons
		:button("@back", Icon.left, function()
			self:hide()
		end)
		:name("back")

	buttons
		:button("@edit", Icon.edit, function()
			showEdit(self)
		end)
		:name("edit")

	if Core.graphics:isPortrait() then
		buttons:row()
	end

	buttons
		:button("@variables", Icon.menu, function()
			showVariables(self)
		end)
		:name("variables")
		:update(function(b)
			if self:shouldShowVariables() then
				b:setText("@variables")
			else
				b:setText("@logic.globals")
			end
		end)

	buttons
		:button("@add", Icon.add, function()
			self:showAddDialog()
		end)
		:disabledBoolf(function(): boolean
			return self.canvas.statements:getChildren().size >= LExecutor.maxInstructions
		end)

	Core.app:post(function()
		self.canvas:rebuild()
	end)
end

function LogicDialog.shouldShowVariables(self: LogicDialog): boolean
	return self.executor ~= nil and #self.executor.vars > 0 and not Vars.state:isMenu()
end

-- Whether the dialog to add a statement leaves this one out, when text, in lower case, is searched for.
local function leftOut(self: LogicDialog, example: any, text: string): boolean
	local privileged = self.privileged
	return getmetatable(example) == LStatements.InvalidStatement
		or example:hidden()
		or (example:privileged() and not privileged)
		or (example:nonPrivileged() and privileged)
		or (text ~= "" and string.find(lower(example:localizedName()), text, 1, true) == nil and string.find(
			lower(example:typeName()),
			text,
			1,
			true
		) == nil)
		or (not privileged and not Vars.state.rules.logicUnitControl and example:category() == LCategory.unit)
end

-- position: -1, or none given, to add at the end.
function LogicDialog.showAddDialog(self: LogicDialog, at: number?)
	local position = at or -1
	local canvas = self.canvas
	local dialog = BaseDialog.new("@add")

	local function add(prov: () -> any)
		canvas:addAt(if position == -1 then canvas.statements:getChildren().size else position, prov())
		dialog:hide()
	end

	dialog.cont
		:tableCons(function(outer)
			local searchText = ""
			local matched: (() -> any)? = nil
			local rebuild = function() end

			outer:background(Tex.button)

			outer
				:tableCons(function(s)
					s:image(Icon.zoom):padRight(8)
					local search = s:field(nil, function(text: string)
						searchText = text
						rebuild()
					end)
						:growX()
						:get()
					search:setMessageText("@players.search")

					--auto add first match on enter key
					if not Vars.mobile then
						--don't focus on mobile (it may cause issues with a popup keyboard)
						Core.app:post(function()
							search:requestKeyboard()
						end)

						search:keyDown(KeyCode.enter, function()
							if searchText ~= "" and matched ~= nil then
								add(matched)
							end
						end)
					end
				end)
				:growX()
				:padBottom(4)
				:row()

			outer
				:paneCons(function(t)
					rebuild = function()
						t:clear()

						local text = lower(searchText)

						matched = nil

						for _, prov in LogicIO.allStatements do
							local example = prov()
							if leftOut(self, example, text) then
								continue
							end

							if matched == nil then
								matched = prov
							end

							local category = example:category()
							local cat: any = t:find(category.name)
							if cat == nil then
								t
									:tableCons(function(s)
										if category.icon ~= nil then
											s:image(Icon[category.icon], Pal.darkishGray):left():size(15):padRight(10)
										end
										s:add(category:localized())
											:color(Pal.darkishGray)
											:left()
											:tooltip(category:description())
										s:image(Tex.whiteui, Pal.darkishGray):left():height(5):growX():padLeft(10)
									end)
									:growX()
									:pad(5)
									:padTop(10)

								t:row()

								cat = t:tableCons(function(c)
									c:top():left()
								end)
									:name(category.name)
									:top()
									:left()
									:growX()
									:fillY()
									:get()
								t:row()
							end

							local style = TextButton.TextButtonStyle.new(Styles.flatt)
							style.fontColor = category.color
							style.font = Fonts.outline

							cat:button(example:localizedName(), style, function()
								add(prov)
							end)
								:size(130, 50)
								:self(function(c)
									LCanvas.tooltip(c, "lst." .. example:statementKey())
								end)
								:top()
								:left()

							if cat:getChildren().size % 3 == 0 then
								cat:row()
							end
						end
					end

					rebuild()
				end)
				:grow()
		end)
		:fill()
		:maxHeight(f32(Core.graphics:getHeight() * f32(0.8)))
	dialog:addCloseButton()
	dialog:show()
end

function LogicDialog.show(self: LogicDialog, code: any, executor: any, privileged: any, modified: any): any
	if type(code) ~= "string" then
		return if code == nil then BaseDialog.show(self) else BaseDialog.show(self, code, executor)
	end
	self.executor = executor
	self.privileged = privileged
	self.forceRestart = false
	local canvas = self.canvas
	canvas.statements:clearChildren()
	canvas.paneField:setScrollYForce(0)
	canvas:rebuild()
	canvas.privileged = privileged
	local ok, thrown = pcall(function()
		canvas:load(code)
	end)
	if not ok then
		Log.errThrowable(Throwable.of(thrown))
		canvas:load("")
	end
	self.consumer = function(result: string)
		if self.forceRestart or result ~= code then
			modified(result)
		end
	end

	return self:show()
end

return LogicDialog
