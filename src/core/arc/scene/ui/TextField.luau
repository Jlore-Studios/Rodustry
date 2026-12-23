--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/TextField.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a char is a number, and the interfaces are functions.

-- A single-line text input field.
--
-- The preferred height of a text field is the height of the TextFieldStyle's font and background. The preferred width of a
-- text field is 150, a relatively arbitrary size.
-- @author mzechner
-- @author Nathan Sweet
--
-- The translation:
-- - A text is a string, and a place in it (the cursor, a selection's start) counts UTF-16 units from 0, as Java's does. A
--   char is one of those units, a number: typed(string.byte("a"), run).
-- - The field layout is layoutField, as layout() has its name.
-- - A TextFieldListener is a function (field, char), a TextFieldFilter one (field, char) that returns whether the field
--   takes the char, and a TextFieldValidator one (text) that returns whether it's valid.
-- - The time of the last change is the simulation's (Time.millis).
--
-- The class itself isn't frozen, since upstream's statics keyRepeatInitialTime and keyRepeatTime are the game's to set.
local Align = require("../../util/Align")
local ChangeListener = require("../event/ChangeListener")
local Character = require("../../../java/Character")
local Class = require("../../../java/Class")
local ClickListener = require("../event/ClickListener")
local Color = require("../../graphics/Color")
local Core = require("../../Core")
local Draw = require("../../graphics/g2d/Draw")
local Element = require("../Element")
local FloatSeq = require("../../struct/FloatSeq")
local GlyphLayout = require("../../graphics/g2d/GlyphLayout")
local Group = require("../Group")
local IbeamCursorListener = require("../event/IbeamCursorListener")
local Input = require("../../Input")
local JavaString = require("../../../java/JavaString")
local KeyCode = require("../../input/KeyCode")
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")
local OS = require("../../util/OS")
local Obj = require("../../../java/Obj")
local Pools = require("../../util/pooling/Pools")
local Style = require("../style/Style")
local Time = require("../../util/Time")
local Timer = require("../../util/Timer")
local Tmp = require("../../util/Tmp")
local Vec2 = require("../../math/geom/Vec2")

local band = bit32.band
local f32, toInt = Num.f32, Num.toInt
local max, min = Num.max, Num.min
local ChangeEvent = ChangeListener.ChangeEvent

local BACKSPACE, TAB, DELETE, BULLET = 8, 9, 127, 149
local NEWLINE, RETURN, SPACE = 10, 13, 32
local FLOAT_MIN, FLOAT_MAX = 2 ^ -149, f32(3.4028235e38)

local tmp1, tmp2, tmp3 = Vec2.new(), Vec2.new(), Vec2.new()

local TextField: any = setmetatable({}, Element)
TextField.__index = TextField
TextField.__newindex = Element.__newindex

export type TextField = any

TextField.keyRepeatInitialTime = f32(0.4)
TextField.keyRepeatTime = f32(0.1)

local function raise(message: string): never
	error(`IllegalArgumentException: {message}`, 0)
end

-- (float)Math.round(float).
local function round(x: number): number
	return f32(toInt(math.floor(x + 0.5)))
end

local length = JavaString.length

-- Java's text.charAt(index).
local function charAt(text: string, index: number): number
	local units, n = JavaString.toChars(text)
	if index < 0 or index >= n then
		error(`StringIndexOutOfBoundsException: Index {index} out of bounds for length {n}`, 0)
	end
	return buffer.readu16(units, index * 2)
end

-- Java's text.substring(from, to), to its end without a to.
local function substring(text: string, from: number, to: number?): string
	local units, n = JavaString.toChars(text)
	local stop = to or n
	if from < 0 or stop > n or from > stop then
		error(`StringIndexOutOfBoundsException: begin {from}, end {stop}, length {n}`, 0)
	end
	return JavaString.fromChars(units, from, stop - from)
end

local function charString(char: number): string
	local units = buffer.create(2)
	buffer.writeu16(units, 0, char)
	return JavaString.fromChars(units, 0, 1)
end

-- What joins a string's halves: two halves of a surrogate pair become one code point, as Java's string of them reads.
local function joined(a: string, b: string): string
	local last, first = string.byte(a, -3), string.byte(b, 1)
	if last ~= 0xed or first ~= 0xed then
		return a .. b
	end
	local left, m = JavaString.toChars(a)
	local right, n = JavaString.toChars(b)
	local units = buffer.create((m + n) * 2)
	buffer.copy(units, 0, left, 0, m * 2)
	buffer.copy(units, m * 2, right, 0, n * 2)
	return JavaString.fromChars(units, 0, m + n)
end

-- The style for a text field, see TextField.
-- @author mzechner
-- @author Nathan Sweet
--
-- It has a font and a fontColor. These may be nil: the colors focusedFontColor and disabledFontColor, the drawables
-- background, focusedBackground, disabledBackground, invalidBackground, cursor and selection, the font messageFont, and
-- messageFontColor.
local TextFieldStyle: any = setmetatable({}, Style)
TextFieldStyle.__index = TextFieldStyle
TextField.TextFieldStyle = TextFieldStyle

local function copied(color: any): any
	return if color == nil then nil else Color.new(color)
end

-- new(), and new(style), which copies all of it but the invalidBackground, as upstream's does.
function TextFieldStyle.new(style: any): any
	local self: any = setmetatable({}, TextFieldStyle)
	if style ~= nil then
		self.messageFont = style.messageFont
		self.messageFontColor = copied(style.messageFontColor)
		self.background = style.background
		self.focusedBackground = style.focusedBackground
		self.disabledBackground = style.disabledBackground
		self.cursor = style.cursor
		self.font = style.font
		self.fontColor = copied(style.fontColor)
		self.focusedFontColor = copied(style.focusedFontColor)
		self.disabledFontColor = copied(style.disabledFontColor)
		self.selection = style.selection
	end
	return self
end
Class.define(TextFieldStyle, {
	name = "arc.scene.ui.TextField$TextFieldStyle",
	kind = "class",
	super = "arc.scene.style.Style",
	make = "0",
	opaque = true,
})
table.freeze(TextFieldStyle)

-- Filters for the characters entered into the text field.
TextField.TextFieldFilter = table.freeze({
	digitsOnly = function(_field: any, c: number): boolean
		return Character.isDigit(c)
	end,
	floatsOnly = function(field: any, c: number): boolean
		return Character.isDigit(c) or (c == 46 and string.find(field:getText(), ".", 1, true) == nil)
	end,
})

-- (self), (self, text), in the scene's style, and (self, text, style).
function TextField.construct(self: any, text: string?, style: any)
	Element.construct(self)
	-- Special field containing implementation-specific data for IME support.
	self.imeData = nil

	self.layoutField = GlyphLayout.new(true)
	self.glyphPositions = FloatSeq.new()
	self.text = nil
	self.cursor, self.selectionStart = 0, 0
	self.hasSelection = false
	self.writeEnters = false
	self.displayText = nil
	self.fontOffset, self.textHeight, self.textOffset = 0, 0, 0
	self.inputDialogListener = nil
	self.style = nil
	self.inputListener = nil
	self.listener = nil
	self.validator = nil
	self.filter = nil
	self.focusTraversal, self.onlyFontChars, self.disabled = true, true, false
	self.undoText = ""
	self.lastChangeTime = 0
	self.passwordMode = false
	self.renderOffset = 0
	self.cursorOn = true
	self.hasInputDialog = false
	self.lastBlink = 0
	local keyRepeatTask: any
	keyRepeatTask = Timer.Task.new(function()
		self.inputListener:keyDown(nil, keyRepeatTask.keycode)
	end)
	self.keyRepeatTask = keyRepeatTask
	self.programmaticChangeEvents = false
	self.messageText = nil
	self.textHAlign = Align.left
	self.selectionX, self.selectionWidth = 0, 0
	self.passwordBuffer = nil
	self.passwordCharacter = BULLET
	self.visibleTextStart, self.visibleTextEnd = 0, 0
	self.maxLength = 0
	self.blinkTime = f32(0.32)

	self:setStyle(if style == nil then Core.scene:getStyle(TextFieldStyle) else style)
	self:initialize()
	self:setText(text)
	self:setSize(self:getPrefWidth(), self:getPrefHeight())
end

function TextField.new(text: string?, style: any): TextField
	local self = setmetatable({}, TextField)
	TextField.construct(self, text, style)
	return self
end

function TextField.initialize(self: TextField)
	self.inputListener = self:createInputListener()
	self:addListener(self.inputListener)
	self:addListener(IbeamCursorListener.new())
	self:addInputDialog()
end

-- Protected.
function TextField.createInputListener(self: TextField): any
	return TextField.TextFieldClickListener.new(self)
end

-- The background drawn, for the field's state.
local function getBackgroundDrawable(self: any): any
	local style = self.style
	local stage = self:getScene()
	local focused = stage ~= nil and stage:getKeyboardFocus() == self
	if self.disabled and style.disabledBackground ~= nil then
		return style.disabledBackground
	elseif style.invalidBackground ~= nil and not self:isValid() then
		return style.invalidBackground
	elseif focused and style.focusedBackground ~= nil then
		return style.focusedBackground
	end
	return style.background
end

-- Protected.
function TextField.letterUnderCursor(self: TextField, x: number): number
	local style = self.style
	local glyphPositions = self.glyphPositions
	x = f32(
		x
			- f32(
				f32(f32(self.textOffset + self.fontOffset) - style.font:getData().cursorX)
					- glyphPositions:get(self.visibleTextStart)
			)
	)
	if getBackgroundDrawable(self) ~= nil then
		x = f32(x - style.background:getLeftWidth())
	end
	local n = glyphPositions.size
	local items = glyphPositions.items
	for i = 1, n - 1 do
		if items[i + 1] > x then
			return if f32(items[i + 1] - x) <= f32(x - items[i]) then i else i - 1
		end
	end

	return n - 1
end

-- Protected.
function TextField.isWordCharacter(_self: TextField, c: number): boolean
	return Character.isLetterOrDigit(c)
end

-- The start and the end of the word at a place in the text. Protected.
function TextField.wordUnderCursor(self: TextField, at: number): (number, number)
	local units, n = JavaString.toChars(self.text)
	if at >= n then
		return n, 0
	end
	local left, right = 0, n
	for index = at, n - 1 do
		if not self:isWordCharacter(buffer.readu16(units, index * 2)) then
			right = index
			break
		end
	end
	for index = at - 1, 0, -1 do
		if not self:isWordCharacter(buffer.readu16(units, index * 2)) then
			left = index + 1
			break
		end
	end
	return left, right
end

local function withinMaxLength(self: any, size: number): boolean
	return self.maxLength <= 0 or size < self.maxLength
end

function TextField.removeInputDialog(self: TextField)
	if self.hasInputDialog and self.inputDialogListener ~= nil then
		self:removeListener(self.inputDialogListener)
		self.hasInputDialog = false
	end
end

function TextField.addInputDialog(self: TextField)
	-- mobile only
	if not Core.app:isMobile() or self.hasInputDialog then
		return
	end

	self.hasInputDialog = true

	self.inputDialogListener = self:tapped(function()
		if Core.input:useKeyboard() then
			return
		end

		local input = Input.TextInput.new()
		input.text = self:getText()
		if self.maxLength > 0 then
			input.maxLength = self.maxLength
		end
		-- Required here, since TextArea's module needs this one's to be there first.
		input.multiline = Obj.instanceOf(self, (require :: any)("./TextArea"))
		input.accepted = function(text: string)
			self:clearText()
			self:appendText(text)
			self:change()
			Core.input:setOnscreenKeyboardVisible(false)
		end
		input.canceled = function()
			if self:hasKeyboard() then
				Core.scene:setKeyboardFocus(nil)
			end
			Core.input:setOnscreenKeyboardVisible(false)
		end
		Core.input:getTextInput(input)
	end)
end

function TextField.getMaxLength(self: TextField): number
	return self.maxLength
end

function TextField.setMaxLength(self: TextField, maxLength: number)
	self.maxLength = maxLength
end

function TextField.clearText(self: TextField)
	self:setText("")
end

-- When false, text set by setText may contain characters not in the font, a space will be displayed instead. When true (the
-- default), characters not in the font are stripped by setText. Characters not in the font are always stripped when typed
-- or pasted.
function TextField.setOnlyFontChars(self: TextField, onlyFontChars: boolean)
	self.onlyFontChars = onlyFontChars
end

-- Returns the text field's style. Modifying the returned style may not have an effect until setStyle(TextFieldStyle) is
-- called.
function TextField.getStyle(self: TextField): any
	return self.style
end

function TextField.setStyle(self: TextField, style: any)
	if style == nil then
		raise("style cannot be null.")
	end
	self.style = style
	self.textHeight = f32(style.font:getCapHeight() - f32(style.font:getDescent() * 2))
	self:invalidateHierarchy()
end

-- Java's array[index].
local function at(items: { number }, index: number): number
	local value = items[index + 1]
	if value == nil then
		error(`ArrayIndexOutOfBoundsException: Index {index} out of bounds for length {#items}`, 0)
	end
	return value
end

-- Protected.
function TextField.calculateOffsets(self: TextField)
	local visibleWidth = self:getWidth()
	local background = getBackgroundDrawable(self)
	if background ~= nil then
		visibleWidth = f32(visibleWidth - f32(background:getLeftWidth() + background:getRightWidth()))
	end

	local glyphCount = self.glyphPositions.size
	-- As long as Java's: what's past the glyphs is what longer texts left there.
	local glyphPositions = self.glyphPositions.items
	local capacity = #glyphPositions

	-- Check if the cursor has gone out the left or right side of the visible area and adjust renderOffset.
	self.cursor = Mathf.clampInt(self.cursor, 0, capacity - 1)
	local cursor = self.cursor
	local renderOffset = self.renderOffset
	local distance = f32(at(glyphPositions, math.max(0, cursor - 1)) + renderOffset)
	if distance <= 0 then
		renderOffset = f32(renderOffset - distance)
	else
		local index = math.min(glyphCount - 1, cursor + 1)
		local minX = f32(at(glyphPositions, index) - visibleWidth)
		if -renderOffset < minX then
			renderOffset = -minX
		end
	end

	-- Prevent renderOffset from starting too close to the end, eg after text was deleted.
	local maxOffset = 0
	local width = at(glyphPositions, Mathf.clampInt(glyphCount - 1, 0, capacity - 1))
	for i = glyphCount - 2, 0, -1 do
		local x = at(glyphPositions, i)
		if f32(width - x) > visibleWidth then
			break
		end
		maxOffset = x
	end
	if -renderOffset > maxOffset then
		renderOffset = -maxOffset
	end
	self.renderOffset = renderOffset

	-- calculate first visible char based on render offset
	self.visibleTextStart = 0
	local startX = 0
	for i = 0, glyphCount - 1 do
		if at(glyphPositions, i) >= -renderOffset then
			self.visibleTextStart = math.max(0, i)
			startX = at(glyphPositions, i)
			break
		end
	end

	-- calculate last visible char based on visible width and render offset
	local shown = math.min(length(self.displayText), capacity - 1)
	local visibleTextEnd = math.min(shown, cursor + 1)
	while visibleTextEnd <= shown do
		if at(glyphPositions, visibleTextEnd) > f32(startX + visibleWidth) then
			break
		end
		visibleTextEnd += 1
	end
	visibleTextEnd = math.max(0, visibleTextEnd - 1)
	self.visibleTextEnd = visibleTextEnd

	local textOffset
	if band(self.textHAlign, Align.left) == 0 then
		textOffset = f32(visibleWidth - f32(at(glyphPositions, visibleTextEnd) - startX))
		if band(self.textHAlign, Align.center) ~= 0 then
			textOffset = round(f32(textOffset * 0.5))
		end
	else
		textOffset = f32(startX + renderOffset)
	end
	self.textOffset = textOffset

	-- calculate selection x position and width
	if self.hasSelection then
		local minIndex = math.min(cursor, self.selectionStart)
		local maxIndex = math.max(cursor, self.selectionStart)
		local first = at(glyphPositions, self.visibleTextStart)
		local minX = max(f32(at(glyphPositions, minIndex) - first), -textOffset)
		local maxX = min(f32(at(glyphPositions, maxIndex) - first), f32(visibleWidth - textOffset))
		self.selectionX = minX
		self.selectionWidth = f32(f32(maxX - minX) - self.style.font:getData().cursorX)
	end
end

local function blink(self: any)
	if not Core.graphics:isContinuousRendering() then
		self.cursorOn = true
		return
	end
	local now = Time.nanos()
	if f32(f32(now - self.lastBlink) / 1000000000) > self.blinkTime then
		self.cursorOn = not self.cursorOn
		self.lastBlink = now
	end
end

function TextField.draw(self: TextField)
	local stage = self:getScene()
	local focused = stage ~= nil and stage:getKeyboardFocus() == self
	if not focused then
		self.keyRepeatTask:cancel()
	end

	local style = self.style
	local font = style.font
	local fontColor = style.fontColor
	if self.disabled and style.disabledFontColor ~= nil then
		fontColor = style.disabledFontColor
	elseif focused and style.focusedFontColor ~= nil then
		fontColor = style.focusedFontColor
	end
	local selection = style.selection
	local cursorPatch = style.cursor
	local background = getBackgroundDrawable(self)

	local color = self.color
	local parentAlpha = self.parentAlpha
	local x, y = self.x, self.y
	local width, height = self:getWidth(), self:getHeight()

	Draw.color(color.r, color.g, color.b, f32(color.a * parentAlpha))
	local bgLeftWidth, bgRightWidth = 0, 0
	if background ~= nil then
		background:draw(x, y, width, height)
		bgLeftWidth = background:getLeftWidth()
		bgRightWidth = background:getRightWidth()
	end

	local textY = self:getTextY(font, background)
	self:calculateOffsets()

	if focused and self.hasSelection and selection ~= nil then
		self:drawSelection(selection, font, f32(x + bgLeftWidth), f32(y + textY))
	end

	local yOffset = if font:isFlipped() then -self.textHeight else 0
	if self.displayText == "" then
		local messageText = self.messageText
		if not focused and messageText ~= nil then
			local messageFont = if style.messageFont ~= nil then style.messageFont else font
			messageFont:getColor():write(Tmp.c1)

			local messageColor = style.messageFontColor
			if messageColor ~= nil then
				local alpha = f32(f32(messageColor.a * color.a) * parentAlpha)
				messageFont:setColor(messageColor.r, messageColor.g, messageColor.b, alpha)
			else
				messageFont:setColor(f32(0.7), f32(0.7), f32(0.7), f32(color.a * parentAlpha))
			end

			local data = messageFont:getData()
			local had = data.markupEnabled
			data.markupEnabled = false
			messageFont:draw(
				messageText,
				f32(x + bgLeftWidth),
				f32(f32(y + textY) + yOffset),
				0,
				length(messageText),
				f32(f32(width - bgLeftWidth) - bgRightWidth),
				self.textHAlign,
				false,
				"..."
			)
			data.markupEnabled = had
			messageFont:setColor(Tmp.c1)
		end
	else
		font:setColor(fontColor.r, fontColor.g, fontColor.b, f32(f32(fontColor.a * color.a) * parentAlpha))
		self:drawText(font, f32(x + bgLeftWidth), f32(f32(y + textY) + yOffset))
	end
	if focused and not self.disabled then
		blink(self)
		if self.cursorOn and cursorPatch ~= nil then
			self:drawCursor(cursorPatch, font, f32(x + bgLeftWidth), f32(y + textY))
		end
	end
end

function TextField.isValid(self: TextField): boolean
	return self.validator == nil or self.validator(self.text)
end

-- Protected.
function TextField.getTextY(self: TextField, font: any, background: any): number
	local height = self:getHeight()
	local textY = f32(f32(self.textHeight / 2) + font:getDescent())
	if background ~= nil then
		local bottom = background:getBottomHeight()
		textY = f32(f32(textY + f32(f32(f32(height - background:getTopHeight()) - bottom) / 2)) + bottom)
	else
		textY = f32(textY + f32(height / 2))
	end
	if font:usesIntegerPositions() then
		textY = f32(toInt(textY))
	end
	return textY
end

-- Draws selection rectangle. Protected.
function TextField.drawSelection(self: TextField, selection: any, font: any, x: number, y: number)
	selection:draw(
		f32(f32(f32(x + self.textOffset) + self.selectionX) + self.fontOffset),
		f32(f32(y - self.textHeight) - font:getDescent()),
		self.selectionWidth,
		self.textHeight
	)
end

-- Protected.
function TextField.drawText(self: TextField, font: any, x: number, y: number)
	local data = font:getData()
	local had = data.markupEnabled
	data.markupEnabled = false
	font:draw(
		self.displayText,
		f32(x + self.textOffset),
		y,
		self.visibleTextStart,
		self.visibleTextEnd,
		0,
		Align.left,
		false
	)
	data.markupEnabled = had
end

-- Protected.
function TextField.drawCursor(self: TextField, cursorPatch: any, font: any, x: number, y: number)
	local glyphPositions = self.glyphPositions
	local left = f32(f32(x + self.textOffset) + glyphPositions:get(self.cursor))
	left = f32(left - glyphPositions:get(self.visibleTextStart))
	cursorPatch:draw(
		f32(f32(left + self.fontOffset) + font:getData().cursorX),
		f32(f32(y - self.textHeight) - font:getDescent()),
		cursorPatch:getMinWidth(),
		self.textHeight
	)
end

-- The text with a space for each char the font hasn't.
local function displayed(text: string, data: any): string
	local units, n = JavaString.toChars(text)
	for i = 0, n - 1 do
		if not data:hasGlyph(buffer.readu16(units, i * 2)) then
			buffer.writeu16(units, i * 2, SPACE)
		end
	end
	return JavaString.fromChars(units, 0, n)
end

-- Protected.
function TextField.updateDisplayText(self: TextField)
	local font = self.style.font
	local data = font:getData()
	local textLength = length(self.text)
	local newDisplayText = displayed(self.text, data)

	if self.passwordMode and data:hasGlyph(self.passwordCharacter) then
		local hidden = self.passwordBuffer or ""
		local had = length(hidden)
		if had > textLength then
			hidden = substring(hidden, 0, textLength)
		else
			hidden ..= string.rep(charString(self.passwordCharacter), textLength - had)
		end
		self.passwordBuffer = hidden
		self.displayText = hidden
	else
		self.displayText = newDisplayText
	end

	local layout, glyphPositions = self.layoutField, self.glyphPositions
	layout:setText(font, (string.gsub(self.displayText, "[\n\r]", " ")))
	glyphPositions:clear()
	local x = 0
	if layout.runs.size > 0 then
		local xAdvances = layout.runs:first().xAdvances
		self.fontOffset = xAdvances:first()
		for i = 1, xAdvances.size - 1 do
			glyphPositions:add(x)
			x = f32(x + xAdvances:get(i))
		end
	else
		self.fontOffset = 0
	end
	glyphPositions:add(x)

	self.visibleTextStart = math.min(self.visibleTextStart, glyphPositions.size)
	self.visibleTextEnd = Mathf.clampInt(self.visibleTextEnd, self.visibleTextStart, glyphPositions.size)

	if self.selectionStart > length(newDisplayText) then
		self.selectionStart = textLength
	end
end

-- Copies the contents of this TextField to the clipboard.
function TextField.copy(self: TextField)
	if self.hasSelection and not self.passwordMode then
		Core.app:setClipboardText(self:getSelection())
	end
end

-- Java's to with text put in at a place.
local function insert(position: number, text: string, to: string): string
	if to == "" then
		return text
	end
	return joined(joined(substring(to, 0, position), text), substring(to, position))
end

-- text is what it now is. Returns whether the text was changed, which a listener can cancel. oldText may be nil.
local function changeText(self: any, oldText: string?, newText: string): boolean
	if newText == oldText then
		return false
	end
	self.text = newText
	local changeEvent = Pools.obtain(ChangeEvent, ChangeEvent.new)
	local cancelled = self:fire(changeEvent)
	self.text = if cancelled then oldText else newText
	Pools.free(changeEvent)
	return not cancelled
end

-- Deletes the selection. Returns where it started.
local function delete(self: any, fireChangeEvent: boolean): number
	local text = self.text
	local minIndex = math.min(self.selectionStart, self.cursor)
	local maxIndex = math.max(self.selectionStart, self.cursor)
	local newText = joined(
		if minIndex > 0 then substring(text, 0, minIndex) else "",
		if maxIndex < length(text) then substring(text, maxIndex) else ""
	)
	if fireChangeEvent then
		changeText(self, text, newText)
	else
		self.text = newText
	end
	self:clearSelection()
	return minIndex
end

-- Copies the selected contents of this TextField to the clipboard, then removes it. fireChangeEvent is
-- programmaticChangeEvents if left out.
function TextField.cut(self: TextField, fireChangeEvent: boolean?)
	if fireChangeEvent == nil then
		fireChangeEvent = self.programmaticChangeEvents
	end
	if self.hasSelection and not self.passwordMode then
		self:copy()
		self.cursor = delete(self, fireChangeEvent :: boolean)
		self:updateDisplayText()
	end
end

function TextField.paste(self: TextField, content: string?, fireChangeEvent: boolean)
	if content == nil then
		return
	end
	local textLength = length(self.text)
	if self.hasSelection then
		textLength -= math.abs(self.cursor - self.selectionStart)
	end
	local data = self.style.font:getData()
	local filter = self.filter
	local units, n = JavaString.toChars(content)
	local count = 0
	for i = 0, n - 1 do
		if not withinMaxLength(self, textLength + count) then
			break
		end
		local c = buffer.readu16(units, i * 2)
		if c == RETURN then
			continue
		end
		if not (self.writeEnters and c == NEWLINE) then
			if c == NEWLINE then
				continue
			end
			if self.onlyFontChars and not data:hasGlyph(c) then
				continue
			end
			if filter ~= nil and not filter(self, c) then
				continue
			end
		end
		buffer.writeu16(units, count * 2, c)
		count += 1
	end
	local kept = JavaString.fromChars(units, 0, count)

	if self.hasSelection then
		self.cursor = delete(self, fireChangeEvent)
	end
	if fireChangeEvent then
		changeText(self, self.text, insert(self.cursor, kept, self.text))
	else
		self.text = insert(self.cursor, kept, self.text)
	end
	self:updateDisplayText()
	self.cursor += count
end

-- best, or the field in elements that's nearer the current one than it. bestCoords: where best is.
local function findNextTextField(
	self: any,
	elements: any,
	best: any,
	bestCoords: any,
	currentCoords: any,
	up: boolean
): any
	for i = 0, elements.size - 1 do
		local element = elements:get(i)
		if element == self or not element.visibleField then
			continue
		end
		if Obj.instanceOf(element, TextField) then
			if element:isDisabled() or not element.focusTraversal then
				continue
			end
			local coords = element.parent:localToStageCoordinates(tmp3:set(element.x, element.y))
			local after = coords.y < currentCoords.y or (coords.y == currentCoords.y and coords.x > currentCoords.x)
			if after ~= up then
				local nearer = best ~= nil
					and (coords.y > bestCoords.y or (coords.y == bestCoords.y and coords.x < bestCoords.x))
				if best == nil or nearer ~= up then
					best = element
					bestCoords:set(coords)
				end
			end
		elseif Obj.instanceOf(element, Group) then
			best = findNextTextField(self, element:getChildren(), best, bestCoords, currentCoords, up)
		end
	end
	return best
end

-- Focuses the next TextField. If none is found, the keyboard is hidden. Does nothing if the text field is not in a stage.
-- up: If true, the TextField with the same or next smallest y coordinate is found, else the next highest.
function TextField.next(self: TextField, up: boolean)
	local stage = self:getScene()
	if stage == nil then
		return
	end
	local current = self
	while true do
		current.parent:localToStageCoordinates(tmp1:set(self.x, self.y))
		local textField = findNextTextField(current, stage:getElements(), nil, tmp2, tmp1, up)
		if textField == nil then -- Try to wrap around.
			if up then
				tmp1:set(FLOAT_MIN, FLOAT_MIN)
			else
				tmp1:set(FLOAT_MAX, FLOAT_MAX)
			end
			textField = findNextTextField(current, self:getScene():getElements(), nil, tmp2, tmp1, up)
		end
		if textField == nil then
			Core.input:setOnscreenKeyboardVisible(false)
			break
		end
		if stage:setKeyboardFocus(textField) then
			break
		end
		current = textField
	end
end

function TextField.getDefaultInputListener(self: TextField): any
	return self.inputListener
end

-- listener: May be nil.
function TextField.setTextFieldListener(self: TextField, listener: ((any, number) -> ())?)
	self.listener = listener
end

-- typed(ch, run): runs when that char is typed. typed(cons): with every char typed.
function TextField.typed(self: TextField, a: any, run: (() -> ())?)
	if run == nil then
		self:setTextFieldListener(function(_field: any, c: number)
			a(c)
		end)
		return
	end
	self:setTextFieldListener(function(_field: any, c: number)
		if c == a then
			run()
		end
	end)
end

function TextField.getFilter(self: TextField): ((any, number) -> boolean)?
	return self.filter
end

-- filter: May be nil.
function TextField.setFilter(self: TextField, filter: ((any, number) -> boolean)?)
	self.filter = filter
end

function TextField.setValidator(self: TextField, validator: ((string) -> boolean)?)
	self.validator = validator
end

function TextField.getValidator(self: TextField): ((string) -> boolean)?
	return self.validator
end

-- If true (the default), tab/shift+tab will move to the next text field.
function TextField.setFocusTraversal(self: TextField, focusTraversal: boolean)
	self.focusTraversal = focusTraversal
end

-- May be nil.
function TextField.getMessageText(self: TextField): string?
	return self.messageText
end

-- Sets the text that will be drawn in the text field if no text has been entered. messageText: may be nil.
function TextField.setMessageText(self: TextField, messageText: string?)
	local bundle: any = Core.bundle
	if messageText ~= nil and string.find(messageText, "^[$@]") ~= nil and bundle ~= nil then
		local key = string.sub(messageText, 2)
		if bundle:has(key) then
			messageText = bundle:get(key)
		end
	end
	self.messageText = messageText
end

-- str: If nil, "" is used.
function TextField.appendText(self: TextField, str: string?)
	self:clearSelection()
	self.cursor = length(self.text)
	self:paste(str or "", self.programmaticChangeEvents)
end

-- Never nil, might be an empty string.
function TextField.getText(self: TextField): string
	return self.text
end

-- str: If nil, "" is used.
function TextField.setText(self: TextField, str: string?)
	local text = str or ""
	if text == self.text then
		return
	end

	self:clearSelection()
	local oldText = self.text
	self.text = ""
	self:paste(text, false)
	if self.programmaticChangeEvents then
		changeText(self, oldText, self.text)
	end
	self.cursor = 0
end

function TextField.getProgrammaticChangeEvents(self: TextField): boolean
	return self.programmaticChangeEvents
end

-- If false, methods that change the text will not fire ChangeEvent, the event will be fired only when user changes the text.
function TextField.setProgrammaticChangeEvents(self: TextField, programmaticChangeEvents: boolean)
	self.programmaticChangeEvents = programmaticChangeEvents
end

function TextField.getSelectionStart(self: TextField): number
	return self.selectionStart
end

function TextField.getSelection(self: TextField): string
	if not self.hasSelection then
		return ""
	end
	local from, to = self.selectionStart, self.cursor
	return substring(self.text, math.min(from, to), math.max(from, to))
end

-- Sets the selected text.
function TextField.setSelection(self: TextField, selectionStart: number, selectionEnd: number)
	if selectionStart < 0 then
		raise("selectionStart must be >= 0")
	elseif selectionEnd < 0 then
		raise("selectionEnd must be >= 0")
	end
	local n = length(self.text)
	selectionStart = math.min(n, selectionStart)
	selectionEnd = math.min(n, selectionEnd)
	if selectionEnd == selectionStart then
		self:clearSelection()
		return
	end

	self.hasSelection = true
	self.selectionStart = math.min(selectionStart, selectionEnd)
	self.cursor = math.max(selectionStart, selectionEnd)
end

function TextField.selectAll(self: TextField)
	self:setSelection(0, length(self.text))
end

function TextField.clearSelection(self: TextField)
	self.hasSelection = false
end

function TextField.getCursorPosition(self: TextField): number
	return self.cursor
end

-- Sets the cursor position and clears any selection.
function TextField.setCursorPosition(self: TextField, cursorPosition: number)
	if cursorPosition < 0 then
		raise("cursorPosition must be >= 0")
	end
	self:clearSelection()
	self.cursor = math.min(cursorPosition, length(self.text))
end

function TextField.getPrefWidth(_self: TextField): number
	return 150
end

function TextField.getPrefHeight(self: TextField): number
	local style = self.style
	local topAndBottom, minHeight = 0, 0
	local function fit(background: any)
		if background ~= nil then
			topAndBottom = max(topAndBottom, f32(background:getBottomHeight() + background:getTopHeight()))
			minHeight = max(minHeight, background:getMinHeight())
		end
	end
	fit(style.background)
	fit(style.focusedBackground)
	fit(style.disabledBackground)
	return max(f32(topAndBottom + self.textHeight), minHeight)
end

-- Sets text horizontal alignment (left, center or right). See Align.
function TextField.setAlignment(self: TextField, alignment: number)
	self.textHAlign = alignment
end

function TextField.isPasswordMode(self: TextField): boolean
	return self.passwordMode
end

-- If true, the text in this text field will be shown as bullet characters. See setPasswordCharacter.
function TextField.setPasswordMode(self: TextField, passwordMode: boolean)
	self.passwordMode = passwordMode
	self:updateDisplayText()
end

-- Sets the password character for the text field. The character must be present in the Font. Default is 149 (bullet).
function TextField.setPasswordCharacter(self: TextField, passwordCharacter: number)
	self.passwordCharacter = passwordCharacter
	if self.passwordMode then
		self:updateDisplayText()
	end
end

function TextField.setBlinkTime(self: TextField, blinkTime: number)
	self.blinkTime = blinkTime
end

function TextField.isDisabled(self: TextField): boolean
	return self.disabled
end

function TextField.setDisabled(self: TextField, disabled: boolean)
	self.disabled = disabled
end

-- Protected.
function TextField.moveCursor(self: TextField, forward: boolean, jump: boolean)
	local limit = if forward then length(self.text) else 0
	local charOffset = if forward then 0 else -1
	while true do
		self.cursor += if forward then 1 else -1
		local within = if forward then self.cursor < limit else self.cursor > limit
		if not (within and jump) or not self:continueCursor(self.cursor, charOffset) then
			break
		end
	end
end

-- Protected.
function TextField.continueCursor(self: TextField, index: number, offset: number): boolean
	return self:isWordCharacter(charAt(self.text, index + offset))
end

-- Basic input listener for the text field.
local TextFieldClickListener: any = setmetatable({}, ClickListener)
TextFieldClickListener.__index = TextFieldClickListener
TextField.TextFieldClickListener = TextFieldClickListener

function TextFieldClickListener.construct(self: any, field: any)
	ClickListener.construct(self)
	self.field = field
end

function TextFieldClickListener.new(field: any): any
	local self = setmetatable({}, TextFieldClickListener)
	TextFieldClickListener.construct(self, field)
	return self
end

function TextFieldClickListener.clicked(self: any, _event: any, x: number, _y: number)
	local field = self.field
	if field.imeData ~= nil then
		return
	end
	local count = self:getTapCount() % 4
	if count == 0 then
		field:clearSelection()
	elseif count == 2 then
		field:setSelection(field:wordUnderCursor(field:letterUnderCursor(x)))
	elseif count == 3 then
		field:selectAll()
	end
end

function TextFieldClickListener.touchDown(
	self: any,
	event: any,
	x: number,
	y: number,
	pointer: number,
	button: any
): boolean
	local field = self.field
	if not ClickListener.touchDown(self, event, x, y, pointer, button) then
		return false
	end
	if pointer == 0 and button ~= KeyCode.mouseLeft then
		return false
	end
	if field.disabled or field.imeData ~= nil then
		return true
	end
	self:setCursorPosition(x, y)
	field.selectionStart = field.cursor
	local stage = field:getScene()
	if stage ~= nil then
		stage:setKeyboardFocus(field)
	end
	if not field.hasInputDialog then
		Core.input:setOnscreenKeyboardVisible(true)
	end
	field.hasSelection = true
	return true
end

function TextFieldClickListener.touchDragged(self: any, event: any, x: number, y: number, pointer: number)
	ClickListener.touchDragged(self, event, x, y, pointer)
	self:setCursorPosition(x, y)
end

function TextFieldClickListener.touchUp(self: any, event: any, x: number, y: number, pointer: number, button: any)
	local field = self.field
	if field.selectionStart == field.cursor then
		field.hasSelection = false
	end
	ClickListener.touchUp(self, event, x, y, pointer, button)
end

-- Protected, as are goHome, goEnd, scheduleKeyRepeatTask and checkFocusTraverse.
function TextFieldClickListener.setCursorPosition(self: any, x: number, _y: number)
	local field = self.field
	field.lastBlink = 0
	field.cursorOn = false
	field.cursor = field:letterUnderCursor(x)
end

function TextFieldClickListener.goHome(self: any, _jump: boolean)
	self.field.cursor = 0
end

function TextFieldClickListener.goEnd(self: any, _jump: boolean)
	self.field.cursor = length(self.field.text)
end

-- Moves the cursor for a key that does. Returns whether it is one, and whether it repeats while held.
local function moveFor(self: any, keycode: any, jump: boolean): (boolean, boolean)
	if keycode == KeyCode.left then
		self.field:moveCursor(false, jump)
		return true, true
	elseif keycode == KeyCode.right then
		self.field:moveCursor(true, jump)
		return true, true
	elseif keycode == KeyCode.home then
		self:goHome(jump)
		return true, false
	elseif keycode == KeyCode["end"] then
		self:goEnd(jump)
		return true, false
	end
	return false, false
end

function TextFieldClickListener.keyDown(self: any, _event: any, keycode: any): boolean
	local field = self.field
	if field.disabled then
		return false
	end
	if field.imeData ~= nil then
		return true
	end

	field.lastBlink = 0
	field.cursorOn = false

	local stage = field:getScene()
	if stage == nil or stage:getKeyboardFocus() ~= field then
		return false
	end

	local input = Core.input
	local isRepeat = false
	local ctrl = input:ctrl() and not input:alt()
	local jump = ctrl and not field.passwordMode

	if ctrl then
		if keycode == KeyCode.v then
			field:paste(Core.app:getClipboardText(), true)
			isRepeat = true
		elseif keycode == KeyCode.c or keycode == KeyCode.insert then
			field:copy()
			return true
		elseif keycode == KeyCode.x then
			field:cut(true)
			return true
		elseif keycode == KeyCode.a then
			field:selectAll()
			return true
		elseif keycode == KeyCode.z then
			local oldText = field.text
			field:setText(field.undoText)
			field.undoText = oldText
			field:updateDisplayText()
			return true
		end
	end

	if input:shift() then
		if keycode == KeyCode.insert then
			field:paste(Core.app:getClipboardText(), true)
		elseif keycode == KeyCode.forwardDel then
			field:cut(true)
		end
		local temp = field.cursor
		local moved, held = moveFor(self, keycode, jump)
		isRepeat = isRepeat or held
		if moved and not field.hasSelection then
			field.selectionStart = temp
			field.hasSelection = true
		end
	else
		-- Cursor movement or other keys (kills selection).
		local moved, held = moveFor(self, keycode, jump)
		isRepeat = isRepeat or held
		if moved then
			field:clearSelection()
		end
	end
	field.cursor = Mathf.clampInt(field.cursor, 0, length(field.text))

	if isRepeat then
		self:scheduleKeyRepeatTask(keycode)
	end
	return true
end

function TextFieldClickListener.scheduleKeyRepeatTask(self: any, keycode: any)
	local keyRepeatTask = self.field.keyRepeatTask
	if not keyRepeatTask:isScheduled() or keyRepeatTask.keycode ~= keycode then
		keyRepeatTask.keycode = keycode
		keyRepeatTask:cancel()
		Timer.schedule(keyRepeatTask, TextField.keyRepeatInitialTime, TextField.keyRepeatTime)
	end
end

function TextFieldClickListener.keyUp(self: any, _event: any, _keycode: any): boolean
	local field = self.field
	if field.disabled then
		return false
	end
	if field.imeData ~= nil then
		return true
	end
	field.keyRepeatTask:cancel()
	return true
end

function TextFieldClickListener.checkFocusTraverse(self: any, character: number): boolean
	return self.field.focusTraversal
		and (character == TAB or ((character == RETURN or character == NEWLINE) and Core.app:isMobile()))
end

function TextFieldClickListener.keyTyped(self: any, _event: any, character: number): boolean
	local field = self.field
	if field.disabled then
		return false
	end

	-- Disallow "typing" most ASCII control characters, which would show up as a space when onlyFontChars is true.
	if
		character == DELETE
		or character == BACKSPACE
		or character == TAB
		or character == RETURN
		or character == NEWLINE
	then
		if field.imeData ~= nil then
			return true
		end
	elseif character < 32 then
		return false
	end

	local stage = field:getScene()
	if stage == nil or stage:getKeyboardFocus() ~= field then
		return false
	end

	if OS.isMac and Core.input:keyDown(KeyCode.sym) then
		return true
	end

	if self:checkFocusTraverse(character) then
		field:next(Core.input:shift())
	else
		local isDelete = character == DELETE
		local isBackspace = character == BACKSPACE
		local enter = character == NEWLINE or character == RETURN
		local remove = isBackspace or isDelete
		local add
		if enter then
			add = field.writeEnters
		else
			add = not field.onlyFontChars or field.style.font:getData():hasGlyph(character)
		end
		if add or remove then
			local oldText = field.text
			local oldCursor = field.cursor
			if field.hasSelection then
				field.cursor = delete(field, false)
			else
				local cursor = field.cursor
				if isBackspace and cursor > 0 then
					field.text = joined(substring(field.text, 0, cursor - 1), substring(field.text, cursor))
					field.cursor = cursor - 1
					field.renderOffset = 0
				end
				if isDelete and cursor < length(field.text) then
					field.text = joined(substring(field.text, 0, cursor), substring(field.text, cursor + 1))
				end
			end
			if add and not remove then
				-- Character may be added to the text.
				if field.filter ~= nil and not field.filter(field, character) then
					return true
				end
				if not withinMaxLength(field, length(field.text)) then
					return true
				end
				local cursor = field.cursor
				field.cursor = cursor + 1
				field.text = insert(cursor, if enter then "\n" else charString(character), field.text)
			end
			if changeText(field, oldText, field.text) then
				local now = Time.millis()
				if now - 750 > field.lastChangeTime then
					field.undoText = oldText
				end
				field.lastChangeTime = now
			else
				field.cursor = oldCursor
			end
			field:updateDisplayText()
		end
	end
	if field.listener ~= nil then
		field.listener(field, character)
	end
	return true
end
table.freeze(TextFieldClickListener)

Class.define(TextField, {
	name = "arc.scene.ui.TextField",
	kind = "class",
	super = "arc.scene.Element",
	interfaces = { "arc.scene.utils.Disableable" },
	opaque = true,
})
return TextField
