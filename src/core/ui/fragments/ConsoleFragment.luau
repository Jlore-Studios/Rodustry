--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/fragments/ConsoleFragment.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the fields open, shown and layout take a Field suffix; the messages are beside a phone's notch.

-- Its commands run through Vars.mods:getScripts():runConsole(text). The port has no scripts (port/status.json), so what
-- runs them is a host's.
local Align = require("../../arc/util/Align")
local Binding = require("../../input/Binding")
local Class = require("../../java/Class")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core") :: any
local Draw = require("../../arc/graphics/g2d/Draw")
local EventType = require("../../game/EventType")
local Events = require("../../arc/Events")
local Fonts = require("../Fonts") :: any
local GlyphLayout = require("../../arc/graphics/g2d/GlyphLayout")
local Icon = require("../../gen/Icon") :: any
local Input = require("../../arc/Input") :: any
local JavaString = require("../../java/JavaString")
local Label = require("../../arc/scene/ui/Label") :: any
local Log = require("../../arc/util/Log")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Seq = require("../../arc/struct/Seq")
local Styles = require("../Styles") :: any
local Throwable = require("../../java/Throwable")
local Table = require("../../arc/scene/ui/layout/Table") :: any
local TextField = require("../../arc/scene/ui/TextField") :: any
local Vars = require("../../Vars") :: any

local f32 = Num.f32

local messagesShown = 30

local ConsoleFragment: any = setmetatable({}, Table)
ConsoleFragment.__index = ConsoleFragment
ConsoleFragment.__newindex = Table.__newindex

export type ConsoleFragment = any

local setup: (self: any) -> ()

function ConsoleFragment.new(): ConsoleFragment
	local self: any = setmetatable({}, ConsoleFragment)
	Table.construct(self)
	-- Private.
	self.messages = Seq.new()
	self.openField, self.shownField = false, false
	self.chatfield = nil
	self.fieldlabel = Label.new(">")
	self.layoutField = GlyphLayout.new()
	self.offsetx, self.offsety, self.fontoffsetx = Scl.scl(4), Scl.scl(4), Scl.scl(2)
	self.chatspace = if Vars.mobile then Scl.scl(60) else Scl.scl(50)
	self.shadowColor = Color.new(0, 0, 0, f32(0.7))
	self.textspacing = Scl.scl(10)
	self.history = Seq.new()
	self.historyPos = 0
	self.scrollPos = 0

	self:setFillParent(true)
	self.font = Fonts.def

	-- Whether no other field is being typed in.
	local function free(): boolean
		local focus = Core.scene:getKeyboardFocus()
		return focus == self.chatfield or not Obj.instanceOf(focus, TextField)
	end

	self:visible(function(): boolean
		local scene = Core.scene
		if
			Core.input:keyTap(Binding.console)
			and (Core.settings:getBool("console") or self.shownField)
			and free()
			and not Vars.ui.chatfrag:shown()
		then
			self.shownField = not self.shownField
			if self.shownField and not self.openField and Core.settings:getBool("console") then
				self:toggle()
			end
			if self.shownField then
				self:toFront()
				self.chatfield:requestKeyboard()
			elseif scene:getKeyboardFocus() == self.chatfield then
				scene:setKeyboardFocus(nil)
				scene:setScrollFocus(nil)
			end
			self:clearChatInput()
		end

		if Vars.mobile then
			self.openField = false
		end

		return self.shownField
	end)

	self:update(function()
		local input = Core.input
		if input:keyTap(Binding.chat) and Core.settings:getBool("console") and free() then
			self:toggle()
		end

		if self.openField then
			local history = self.history
			if input:keyTap(Binding.chatHistoryPrev) and self.historyPos < history.size - 1 then
				if self.historyPos == 0 then
					history:set(0, self.chatfield:getText())
				end
				self.historyPos += 1
				self:updateChat()
			end
			if input:keyTap(Binding.chatHistoryNext) and self.historyPos > 0 then
				self.historyPos -= 1
				self:updateChat()
			end
		end

		local to = f32(self.scrollPos + input:axis(Binding.chatScroll))
		self.scrollPos = Num.toInt(Mathf.clamp(to, 0, math.max(0, self.messages.size)))
	end)

	self.history:insert(0, "")
	setup(self)
	return self
end

function ConsoleFragment.build(self: ConsoleFragment, _parent: any)
	Core.scene:add(self)
end

function ConsoleFragment.clearMessages(self: ConsoleFragment)
	self.messages:clear()
	self.history:clear()
	self.history:insert(0, "")
end

local function injectAndRun(self: any, message: string): string
	return Vars.mods:getScripts():runConsole(self:injectConsoleVariables() .. message)
end

-- s.replace("[", "[[")
local function escape(s: string): string
	return (string.gsub(s, "%[", "[["))
end

local function sendMessage(self: any)
	local message = self.chatfield:getText()
	self:clearChatInput()

	if not string.find(message, "[^ ]") then
		return
	end

	--special case for 'clear' command
	if message == "clear" then
		self:clearMessages()
		return
	end

	local history = self.history
	if history.size < 2 or history:get(1) ~= message then
		history:insert(1, message)
	end

	self:addMessage("[lightgray]> " .. escape(message))
	self:addMessage(escape(injectAndRun(self, message)))
end

function setup(self: any)
	local fieldlabel = self.fieldlabel
	fieldlabel:setStyle(Label.LabelStyle.new(fieldlabel:getStyle()))
	fieldlabel:getStyle().font = self.font
	fieldlabel:setStyle(fieldlabel:getStyle())

	local style = TextField.TextFieldStyle.new(Core.scene:getStyle(TextField.TextFieldStyle))
	local chatfield = TextField.new("", style)
	self.chatfield = chatfield
	chatfield:getStyle().background = nil
	chatfield:getStyle().fontColor = Color.white
	chatfield:setStyle(chatfield:getStyle())

	local offsetx, offsety = self.offsetx, self.offsety
	self:bottom():left():marginBottom(offsety):marginLeft(offsetx * 2):add(fieldlabel):padBottom(6)

	if Vars.mobile then
		local s = 58
		local function scroll(by: number)
			self.scrollPos = Mathf.clamp(self.scrollPos + by, 0, math.max(0, self.messages.size))
		end

		self:button(Icon.chat, Styles.cleari, function()
			local input = Input.TextInput.new()
			input.accepted = function(text: string)
				chatfield:setText(text)
				sendMessage(self)
				self:clearChatInput()
				Core.input:setOnscreenKeyboardVisible(false)
			end
			Core.input:getTextInput(input)
		end)
			:left()
			:padLeft(f32(-offsetx * 2 - 5))
			:size(s)

		self:button(Icon.upOpen, Styles.cleari, function()
			scroll(1)
		end)
			:disabledBoolf(function(): boolean
				return self.scrollPos >= self.messages.size
			end)
			:size(s)
			:padLeft(4)

		self:button(Icon.downOpen, Styles.cleari, function()
			scroll(-1)
		end)
			:disabledBoolf(function(): boolean
				return self.scrollPos <= 0
			end)
			:size(s)
			:padLeft(4)

		self:button(Icon.fileText, Styles.cleari, function()
			(require :: any)("../FileChooser").open({ "js" }):submit(function(file: any)
				local ok, e = pcall(function()
					Vars.mods:getScripts():runConsole(file:readString())
				end)
				if not ok then
					Log.errThrowable(Throwable.of(e))
				end
			end)
		end)
			:size(s)
			:padLeft(4)

		self:button(Icon.cancel, Styles.cleari, function()
			self.shownField = false
		end)
			:size(s)
			:padLeft(4)
	else
		self:add(chatfield):padBottom(offsety):padLeft(offsetx):growX():padRight(offsetx):height(28)
	end
end

local function rect(x: number, y: number, w: number, h: number)
	Draw.rect("whiteui", x + w / 2, y + h / 2, w, h)
end

function ConsoleFragment.draw(self: ConsoleFragment)
	local scene = Core.scene
	local open, chatfield, shadowColor = self.openField, self.chatfield, self.shadowColor
	-- Upstream leaves marginLeft and marginRight out, and so draws the first letters under a phone's notch.
	local offsetx, offsety = f32(self.offsetx + scene.marginLeft), self.offsety
	local font, layout = self.font, self.layoutField
	local opacity = 1
	local textWidth = f32(f32(Core.graphics:getWidth() - scene.marginLeft) - scene.marginRight)
	textWidth = f32(textWidth - self.offsetx * 2)

	Draw.color(shadowColor)

	if open then
		rect(offsetx, chatfield.y + scene.marginBottom, chatfield:getWidth() + 15, chatfield:getHeight() - 1)
	end

	Table.draw(self)

	local spacing = self.chatspace

	chatfield.visibleField = open
	self.fieldlabel.visibleField = open

	Draw.color(shadowColor)
	Draw.alpha(shadowColor.a * opacity)

	local messages, scrollPos = self.messages, self.scrollPos
	local theight = f32(f32(f32(offsety + spacing) + self:getMarginBottom()) + scene.marginBottom)
	local cache = font:getCache()
	for i = scrollPos, math.min(messages.size, messagesShown + scrollPos) - 1 do
		local message = messages:get(i)

		layout:setText(font, message, Color.white, textWidth, Align.bottomLeft, true)
		theight = f32(theight + f32(layout.height + self.textspacing))
		if i - scrollPos == 0 then
			theight = f32(theight - f32(self.textspacing + 1))
		end

		cache:clear()
		cache:setColor(Color.white)
		local x, y = f32(self.fontoffsetx + offsetx), f32(offsety + theight)
		cache:addText(message, x, y, textWidth, Align.bottomLeft, true)

		cache:setAlphas(opacity)
		if not open then
			Draw.color(0, 0, 0, shadowColor.a * opacity)
		end

		rect(offsetx, theight - layout.height - 2, textWidth + Scl.scl(4), layout.height + self.textspacing)
		Draw.color(shadowColor)
		Draw.alpha(opacity * shadowColor.a)

		cache:draw()
	end

	Draw.color()
end

function ConsoleFragment.injectConsoleVariables(_self: ConsoleFragment): string
	return "var unit = Vars.player.unit();"
		.. "var player = Vars.player;"
		.. "var team = Vars.player.team();"
		.. "var core = Vars.player.core();"
		.. "var items = Vars.player.team().items();"
		.. "var build = Vars.world.buildWorld(Core.input.mouseWorldX(), Core.input.mouseWorldY());"
		.. "var cursor = Vars.world.tileWorld(Core.input.mouseWorldX(), Core.input.mouseWorldY());"
		.. "var cursorUnit = Units.closestEnemy(null, Core.input.mouseWorldX(), Core.input.mouseWorldY(), 70, u => true);"
		.. "\n"
end

function ConsoleFragment.toggleMobile(self: ConsoleFragment)
	self.shownField = not self.shownField
	self.openField = false --never true on mobile
end

function ConsoleFragment.close(self: ConsoleFragment)
	self.shownField = false
	self.openField = false
end

function ConsoleFragment.toggle(self: ConsoleFragment)
	if not self.openField then
		Events.fire(EventType.Trigger.openConsole)
		Core.scene:setKeyboardFocus(self.chatfield)
		self.openField = not self.openField
		self.chatfield:fireClick()
	else
		Core.scene:setKeyboardFocus(nil)
		self.openField = not self.openField
		self.scrollPos = 0
		sendMessage(self)
	end
end

function ConsoleFragment.hide(self: ConsoleFragment)
	Core.scene:setKeyboardFocus(nil)
	self.openField = false
	self:clearChatInput()
end

function ConsoleFragment.updateChat(self: ConsoleFragment)
	self.chatfield:setText(self.history:get(self.historyPos))
	self.chatfield:setCursorPosition(JavaString.length(self.chatfield:getText()))
end

function ConsoleFragment.clearChatInput(self: ConsoleFragment)
	self.historyPos = 0
	self.history:set(0, "")
	self.chatfield:setText("")
end

function ConsoleFragment.open(self: ConsoleFragment): boolean
	return self.openField
end

function ConsoleFragment.shown(self: ConsoleFragment): boolean
	return self.shownField
end

function ConsoleFragment.addMessage(self: ConsoleFragment, message: string)
	self.messages:insert(0, message)
end

Class.define(ConsoleFragment, {
	name = "mindustry.ui.fragments.ConsoleFragment",
	kind = "class",
	super = "arc.scene.ui.layout.Table",
	make = "0",
	opaque = true,
})

return table.freeze(ConsoleFragment) :: any
