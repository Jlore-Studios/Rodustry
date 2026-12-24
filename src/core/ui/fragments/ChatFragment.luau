--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/fragments/ChatFragment.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the fields shown and layout take a Field suffix; the messages are beside a phone's notch.
--
-- draw lays each message out twice in each frame in Java, once for its height and once to draw it. Here a line keeps what
-- it laid out until its text, its place, its width or the font is another. (tools/frame)

local Align = require("../../arc/util/Align")
local Call = require("../../gen/Call")
local Class = require("../../java/Class")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core") :: any
local Draw = require("../../arc/graphics/g2d/Draw")
local EventType = require("../../game/EventType")
local Events = require("../../arc/Events")
local Binding = require("../../input/Binding")
local Fonts = require("../Fonts") :: any
local GlyphLayout = require("../../arc/graphics/g2d/GlyphLayout")
local Iconc = require("../../gen/Iconc")
local Input = require("../../arc/Input") :: any
local JavaEnum = require("../../java/JavaEnum")
local JavaString = require("../../java/JavaString")
local Label = require("../../arc/scene/ui/Label") :: any
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Seq = require("../../arc/struct/Seq")
local Strings = require("../../arc/util/Strings")
local Table = require("../../arc/scene/ui/layout/Table") :: any
local TextField = require("../../arc/scene/ui/TextField") :: any
local Time = require("../../arc/util/Time")
local UI = require("../../core/UI") :: any
local Vars = require("../../Vars") :: any

local f32 = Num.f32

local messagesShown = 10

-- A mode: what its messages start with, and whether the player can use it.
local ChatMode = {
	normal = JavaEnum.value("normal", 0),
	team = JavaEnum.value("team", 1),
	admin = JavaEnum.value("admin", 2),
}
local modes = JavaEnum.values(ChatMode)
local prefixes = { [ChatMode.normal] = "", [ChatMode.team] = "/t", [ChatMode.admin] = "/a" } :: { [any]: string }

local function isValid(mode: any): boolean
	return mode ~= ChatMode.admin or Vars.player.admin
end

local function normalizedPrefix(mode: any): string
	local prefix = prefixes[mode]
	return if prefix == "" then "" else prefix .. " "
end

local ChatFragment: any = setmetatable({}, Table)
ChatFragment.__index = ChatFragment
ChatFragment.__newindex = Table.__newindex

export type ChatFragment = any

local setup: (self: any) -> ()

function ChatFragment.new(): ChatFragment
	local self: any = setmetatable({}, ChatFragment)
	Table.construct(self)
	-- Private.
	self.messages = Seq.new()
	self.fadetime = 0
	self.shownField = false
	self.chatfield = nil
	self.fieldlabel = Label.new(">")
	self.mode = ChatMode.normal
	self.layoutField = GlyphLayout.new()
	self.offsetx, self.offsety, self.fontoffsetx, self.chatspace = Scl.scl(4), Scl.scl(4), Scl.scl(2), Scl.scl(50)
	self.shadowColor = Color.new(0, 0, 0, 0.5)
	self.textspacing = Scl.scl(10)
	self.history = Seq.new()
	self.historyPos = 0
	self.scrollPos = 0
	self.lastFrameHadFocus = false
	-- The port's: what each line drew last, from the bottom.
	self.lines = {}

	self:setFillParent(true)
	self.font = Fonts.def

	self:visible(function(): boolean
		if not Vars.net:active() and self.messages.size > 0 then
			self:clearMessages()

			if self.shownField then
				self:hide()
			end
		end

		return Vars.net:active() and Vars.ui.hudfrag:shown()
	end)

	self:update(function()
		local scene, input, ui = Core.scene, Core.input, Vars.ui
		local focus = scene:getKeyboardFocus()
		local hasOtherFocus = (focus ~= nil and not self.chatfield:hasKeyboard())
			and not (ui.minimapfrag:shown() and not Obj.instanceOf(focus, TextField))

		if
			Vars.net:active()
			and input:keyTap(Binding.chat)
			and not hasOtherFocus
			and not self.lastFrameHadFocus
			and not ui.consolefrag:shown()
		then
			self:toggle()
		end

		if self.shownField then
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
			if input:keyTap(Binding.chatMode) then
				self:nextMode()
			end
			local most = math.max(0, self.messages.size - messagesShown)
			self.scrollPos = Num.toInt(Mathf.clamp(f32(self.scrollPos + input:axis(Binding.chatScroll)), 0, most))
		end

		self.lastFrameHadFocus = hasOtherFocus
	end)

	self.history:insert(0, "")
	setup(self)
	return self
end

function ChatFragment.build(self: ChatFragment, _parent: any)
	Core.scene:add(self)
end

function ChatFragment.clearMessages(self: ChatFragment)
	self.messages:clear()
	self.history:clear()
	self.history:insert(0, "")
end

--no mobile support.
local function handleType(self: any, c: number)
	local chatfield = self.chatfield
	local cursor = chatfield:getCursorPosition()
	-- A colon typed at the start has none before it.
	if c ~= 58 or cursor < 2 then
		return
	end
	-- Up to the colon that was typed. Bytes will do in it, since no other char has a colon's.
	local text = chatfield:getText()
	local head = JavaString.substring(text, 0, cursor - 1)
	local before, name = string.match(head, "^(.*):([^:]*)$")
	if name == nil then
		return
	end
	local uni = Fonts.getUnicodeStr(name)
	if (uni == nil or uni == "") and Iconc.codes[name] ~= nil then
		uni = utf8.char(Iconc.codes[name])
	end
	if uni ~= nil and uni ~= "" then
		chatfield:setText(before :: string .. uni .. JavaString.substring(text, cursor))
		chatfield:setCursorPosition(JavaString.length(before :: string) + JavaString.length(uni))
	end
end

function setup(self: any)
	local fieldlabel = self.fieldlabel
	fieldlabel:setStyle(Label.LabelStyle.new(fieldlabel:getStyle()))
	fieldlabel:getStyle().font = self.font
	fieldlabel:setStyle(fieldlabel:getStyle())

	local style = TextField.TextFieldStyle.new(Core.scene:getStyle(TextField.TextFieldStyle))
	local chatfield = TextField.new("", style)
	self.chatfield = chatfield
	chatfield:setMaxLength(Vars.maxTextLength)
	chatfield:getStyle().background = nil
	chatfield:getStyle().fontColor = Color.white
	chatfield:setStyle(chatfield:getStyle())

	chatfield:typed(function(c: number)
		handleType(self, c)
	end)

	local offsetx, offsety = self.offsetx, self.offsety
	self:bottom():left():marginBottom(offsety):marginLeft(offsetx * 2):add(fieldlabel):padBottom(6)

	self:add(chatfield):padBottom(offsety):padLeft(offsetx):growX():padRight(offsetx):height(28)

	if Vars.mobile then
		self:marginBottom(105)
		self:marginRight(240)
	end
end

local function rect(x: number, y: number, w: number, h: number)
	--prevents texture bindings; the string lookup is irrelevant as it is only called <10 times per frame, and maps are
	--very fast anyway
	Draw.rect("whiteui", x + w / 2, y + h / 2, w, h)
end

-- What a line of the chat drew last: the message, all that its layout depends on, and the layout's height. The cache has its
-- glyphs at x, y with alpha, or none yet if x isn't a number.
type Line = {
	font: any,
	cache: any,
	message: string,
	width: number,
	scaleX: number,
	scaleY: number,
	markup: boolean,
	integer: boolean,
	height: number,
	x: number,
	y: number,
	alpha: number,
}

-- The line at index, from the bottom, with a message laid out in a width.
local function lineOf(self: any, index: number, message: string, width: number): Line
	local font = self.font
	local data = font:getData()
	local scaleX, scaleY = data.scaleX, data.scaleY
	local markup, integer = data.markupEnabled, font.integer
	local line: Line? = self.lines[index]
	if
		line ~= nil
		and line.message == message
		and line.width == width
		and line.font == font
		and line.scaleX == scaleX
		and line.scaleY == scaleY
		and line.markup == markup
		and line.integer == integer
	then
		return line
	end
	local layout = self.layoutField
	layout:setText(font, message, Color.white, width, Align.bottomLeft, true)
	local made: Line = {
		font = font,
		cache = if line ~= nil
				and line.font == font
				and line.integer == integer
			then line.cache
			else font:newFontCache(),
		message = message,
		width = width,
		scaleX = scaleX,
		scaleY = scaleY,
		markup = markup,
		integer = integer,
		height = layout.height,
		x = 0 / 0,
		y = 0,
		alpha = 1,
	}
	self.lines[index] = made
	return made
end

function ChatFragment.draw(self: ChatFragment)
	local scene = Core.scene
	local shown, chatfield, shadowColor = self.shownField, self.chatfield, self.shadowColor
	-- Upstream leaves marginLeft out, and so draws the first letters under a phone's notch.
	local offsetx, offsety = f32(self.offsetx + scene.marginLeft), self.offsety
	local opacity = f32(Core.settings:getInt("chatopacity") / 100)
	local textWidth = Num.min(f32(Core.graphics:getWidth() / 1.5), Scl.scl(700))

	Draw.color(shadowColor)

	if shown then
		rect(offsetx, chatfield.y + scene.marginBottom, chatfield:getWidth() + 15, chatfield:getHeight() - 1)
	end

	Table.draw(self)

	local spacing = self.chatspace

	chatfield.visibleField = shown
	self.fieldlabel.visibleField = shown

	Draw.color(shadowColor)
	Draw.alpha(f32(shadowColor.a * opacity))

	local messages, scrollPos, fadetime = self.messages, self.scrollPos, self.fadetime
	local theight = f32(f32(f32(offsety + spacing) + self:getMarginBottom()) + scene.marginBottom)
	local i = scrollPos
	while i < messages.size and i < messagesShown + scrollPos and (i < fadetime or shown) do
		local message = messages:get(i)

		local line = lineOf(self, i - scrollPos, message, textWidth)
		local cache, height = line.cache, line.height
		theight = f32(theight + f32(height + self.textspacing))
		if i - scrollPos == 0 then
			theight = f32(theight - f32(self.textspacing + 1))
		end

		local x, y = f32(self.fontoffsetx + offsetx), f32(offsety + theight)
		local alphas = line.alpha
		if line.x ~= x or line.y ~= y then
			cache:clear()
			cache:setColor(Color.white)
			cache:addText(message, x, y, textWidth, Align.bottomLeft, true)
			line.x, line.y = x, y
			alphas = -1
		end

		local left = f32(fadetime - i)
		if not shown and left < 1 and left >= 0 then
			line.alpha = f32(left * opacity)
			Draw.color(0, 0, 0, f32(f32(shadowColor.a * left) * opacity))
		else
			line.alpha = opacity
		end
		if line.alpha ~= alphas then
			cache:setAlphas(line.alpha)
		end

		rect(offsetx, theight - height - 2, textWidth + Scl.scl(4), height + self.textspacing)
		Draw.color(shadowColor)
		Draw.alpha(f32(opacity * shadowColor.a))

		cache:draw()
		i += 1
	end

	Draw.color()

	if fadetime > 0 and not shown then
		self.fadetime = f32(fadetime - f32(Time.delta / 180))
	end
end

--ping format: "x,y [text]"
local function checkPing(message: string)
	-- Bytes will do, since commas, spaces and digits have no other char's.
	local comma = string.find(message, ",", 1, true)
	if comma == nil then
		return
	end
	local space = string.find(message, " ", comma + 1, true)
	--handle a space after the comma
	local first = comma + 1
	if space == comma + 1 then
		first += 1
		space = string.find(message, " ", comma + 2, true)
	end
	if space ~= nil then
		local x = Strings.parseInt(string.sub(message, 1, comma - 1), 10, -1)
		local y = Strings.parseInt(string.sub(message, first, space - 1), 10, -1)
		if Vars.world.tiles:inInt(x, y) then
			local text = JavaString.trim(string.sub(message, space))
			Call.pingLocation(Vars.player, x * Vars.tilesize, y * Vars.tilesize, text)
		end
	end
end

local function sendMessage(self: any)
	local message = JavaString.trim(self.chatfield:getText())
	self:clearChatInput()

	--avoid sending prefix-empty messages
	if message == "" or message == prefixes[self.mode] then
		return
	end

	local history = self.history
	if history.size < 2 or history:get(1) ~= message then
		history:insert(1, message)
	end

	message = UI.formatIcons(message)

	checkPing(message)

	Events.fire(EventType.ClientChatEvent.new(message))

	Call.sendChatMessage(message)
end

function ChatFragment.toggle(self: ChatFragment)
	if not self.shownField then
		Core.scene:setKeyboardFocus(self.chatfield)
		self.shownField = true
		if Vars.mobile then
			local input = Input.TextInput.new()
			input.maxLength = Vars.maxTextLength
			input.accepted = function(text: string)
				self.chatfield:setText(text)
				sendMessage(self)
				self:hide()
				Core.input:setOnscreenKeyboardVisible(false)
			end
			input.canceled = function()
				self:hide()
			end
			Core.input:getTextInput(input)
		else
			self.chatfield:fireClick()
		end
	else
		--sending chat has a delay; workaround for issue #1943
		Time.runTask(2, function()
			Core.scene:setKeyboardFocus(nil)
			self.shownField = false
			self.scrollPos = 0
			sendMessage(self)
		end)
	end
end

function ChatFragment.hide(self: ChatFragment)
	Core.scene:setKeyboardFocus(nil)
	self.shownField = false
	self:clearChatInput()
end

function ChatFragment.updateChat(self: ChatFragment)
	self.chatfield:setText(normalizedPrefix(self.mode) .. self.history:get(self.historyPos))
	self:updateCursor()
end

function ChatFragment.nextMode(self: ChatFragment)
	local prev = normalizedPrefix(self.mode)

	repeat
		self.mode = modes[(self.mode.ordinal + 1) % #modes + 1]
	until isValid(self.mode)

	local text = self.chatfield:getText()
	if string.sub(text, 1, #prev) == prev then
		self.chatfield:setText(normalizedPrefix(self.mode) .. string.sub(text, #prev + 1))
	else
		self.chatfield:setText(normalizedPrefix(self.mode))
	end

	self:updateCursor()
end

function ChatFragment.clearChatInput(self: ChatFragment)
	self.historyPos = 0
	self.history:set(0, "")
	self.chatfield:setText(normalizedPrefix(self.mode))
	self:updateCursor()
end

function ChatFragment.updateCursor(self: ChatFragment)
	self.chatfield:setCursorPosition(JavaString.length(self.chatfield:getText()))
end

function ChatFragment.shown(self: ChatFragment): boolean
	return self.shownField
end

function ChatFragment.addMessage(self: ChatFragment, message: string?)
	if message == nil then
		return
	end
	self.messages:insert(0, message)

	self.fadetime = f32(Num.min(f32(self.fadetime + 1), messagesShown) + 1)

	if self.scrollPos > 0 then
		self.scrollPos += 1
	end
end

Class.define(ChatFragment, {
	name = "mindustry.ui.fragments.ChatFragment",
	kind = "class",
	super = "arc.scene.ui.layout.Table",
	make = "0",
	opaque = true,
})

return table.freeze(ChatFragment) :: any
