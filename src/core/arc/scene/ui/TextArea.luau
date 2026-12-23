--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/TextArea.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- A multiple-line text input field, entirely based on TextField.
local Align = require("../../util/Align")
local Class = require("../../../java/Class")
local Core = require("../../Core")
local Element = require("../Element")
local GlyphLayout = require("../../graphics/g2d/GlyphLayout")
local IntSeq = require("../../struct/IntSeq")
local JavaString = require("../../../java/JavaString")
local KeyCode = require("../../input/KeyCode")
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")
local Pools = require("../../util/pooling/Pools")
local TextField = require("./TextField")

local f32, int32, toInt = Num.f32, Num.int32, Num.toInt
local max = Num.max
local length = JavaString.length
local TextFieldClickListener = TextField.TextFieldClickListener

local NEWLINE, RETURN, TAB = 10, 13, 9
local INT_MIN = -2147483648

local TextArea: any = setmetatable({}, TextField)
TextArea.__index = TextArea
TextArea.__newindex = Element.__newindex

export type TextArea = any

-- (self, text), in the scene's style, and (self, text, style).
function TextArea.new(text: string?, style: any): TextArea
	local self = setmetatable({}, TextArea)
	TextField.construct(self, text, style)
	return self
end

function TextArea.initialize(self: TextArea)
	TextField.initialize(self)
	self.writeEnters = true
	-- Array storing starting and ending positions of each line.
	self.linesBreak = IntSeq.new()
	-- Current line for the cursor.
	self.cursorLine = 0
	-- Index of the first line showed by the text area.
	self.firstLineShowing = 0
	-- Variable to maintain the x offset of the cursor when moving up and down. If it's set to -1, the offset is reset.
	self.moveOffset = -1
	-- Number of lines showed by the text area.
	self.linesShowing = 0
	-- Last text processed. This attribute is used to avoid unnecessary computations while calculating offsets.
	self.lastText = nil
	self.prefRows = 0
end

function TextArea.letterUnderCursor(self: TextArea, x: number): number
	local linesBreak = self.linesBreak
	if linesBreak.size == 0 then
		return 0
	end
	local line = self.cursorLine * 2
	if line >= linesBreak.size then
		return length(self.text)
	end
	-- Java's glyphPositions[i] is glyphs[i + 1].
	local glyphs = self.glyphPositions.items
	local start, stop = linesBreak:get(line), linesBreak:get(line + 1)
	x = f32(x + glyphs[start + 1])
	local i = start
	while i < stop do
		if glyphs[i + 1] > x then
			break
		end
		i += 1
	end
	if i - 1 >= 0 and f32(glyphs[i + 1] - x) <= f32(x - glyphs[i]) then
		return i
	end
	return math.max(0, i - 1)
end

-- Sets the preferred number of rows (lines) for this text area. Used to calculate preferred height.
function TextArea.setPrefRows(self: TextArea, prefRows: number)
	self.prefRows = prefRows
end

function TextArea.getPrefHeight(self: TextArea): number
	if self.prefRows <= 0 then
		return TextField.getPrefHeight(self)
	end
	local prefHeight = f32(self.textHeight * self.prefRows)
	local background = self.style.background
	if background ~= nil then
		prefHeight = max(
			f32(f32(prefHeight + background:getBottomHeight()) + background:getTopHeight()),
			background:getMinHeight()
		)
	end
	return prefHeight
end

-- Returns if there's a new line at then end of the text.
function TextArea.newLineAtEnd(self: TextArea): boolean
	local last = string.byte(self.text, -1)
	return last == RETURN or last == NEWLINE
end

-- Returns total number of lines that the text occupies.
function TextArea.getLines(self: TextArea): number
	return self.linesBreak.size // 2 + (if self:newLineAtEnd() then 1 else 0)
end

-- Calculates the text area line for the given cursor position.
local function calculateCurrentLineIndex(self: any, cursor: number): number
	local linesBreak = self.linesBreak
	local index = 0
	while index < linesBreak.size and cursor > linesBreak:get(index) do
		index += 1
	end
	return index
end

-- Updates the current line, checking the cursor position in the text.
local function updateCurrentLine(self: any)
	local linesBreak = self.linesBreak
	local index = calculateCurrentLineIndex(self, self.cursor)
	local line = index // 2
	-- Special case when cursor moves to the beginning of the line from the end of another and a word wider than the box
	if
		index % 2 == 0
		or index + 1 >= linesBreak.size
		or self.cursor ~= linesBreak:get(index)
		or linesBreak:get(index + 1) ~= linesBreak:get(index)
	then
		if line < linesBreak.size // 2 or self.text == "" or self:newLineAtEnd() then
			self.cursorLine = line
		end
	end
end

-- Scroll the text area to show the line of the cursor. Upstream goes a line at a time until the cursor's shows. In an area
-- lower than a line none does: its int goes on until it wraps, two billion lines later, so this says where that ends.
local function showCursor(self: any)
	updateCurrentLine(self)
	local cursorLine, first, lines = self.cursorLine, self.firstLineShowing, self.linesShowing
	if first > cursorLine then
		self.firstLineShowing = if lines > 0 then cursorLine else INT_MIN - lines
	elseif first < cursorLine and int32(first + lines - 1) < cursorLine then
		self.firstLineShowing = if lines > 0 then cursorLine - lines + 1 else INT_MIN
	end
end

-- Moves the cursor to the given number line.
function TextArea.moveCursorLine(self: TextArea, line: number)
	local linesBreak, glyphPositions = self.linesBreak, self.glyphPositions
	if line < 0 then
		self.cursorLine = 0
		self.cursor = 0
		self.moveOffset = -1
	elseif line >= self:getLines() then
		local newLine = self:getLines() - 1
		self.cursor = length(self.text)
		if line > self:getLines() or newLine == self.cursorLine then
			self.moveOffset = -1
		end
		self.cursorLine = newLine
	elseif line ~= self.cursorLine then
		if self.moveOffset < 0 then
			self.moveOffset = if linesBreak.size <= self.cursorLine * 2
				then 0
				else f32(glyphPositions:get(self.cursor) - glyphPositions:get(linesBreak:get(self.cursorLine * 2)))
		end
		self.cursorLine = line
		local n = length(self.text)
		local cursor = if line * 2 >= linesBreak.size then n else linesBreak:get(line * 2)
		while
			cursor < n
			and cursor <= linesBreak:get(line * 2 + 1) - 1
			and f32(glyphPositions:get(cursor) - glyphPositions:get(linesBreak:get(line * 2))) < self.moveOffset
		do
			cursor += 1
		end
		self.cursor = cursor
		showCursor(self)
	end
end

function TextArea.sizeChanged(self: TextArea)
	self.lastText = nil -- Cause calculateOffsets to recalculate the line breaks.

	-- The number of lines showed must be updated whenever the height is updated
	local background = self.style.background
	local availableHeight = f32(
		self:getHeight()
			- (if background == nil then 0 else f32(background:getBottomHeight() + background:getTopHeight()))
	)
	self.linesShowing = toInt(math.floor(f32(availableHeight / self.style.font:getLineHeight())))
end

function TextArea.getTextY(self: TextArea, _font: any, background: any): number
	local textY = self:getHeight()
	if background ~= nil then
		textY = f32(toInt(f32(textY - background:getTopHeight())))
	end
	return textY
end

function TextArea.drawSelection(self: TextArea, selection: any, font: any, x: number, y: number)
	local linesBreak, glyphPositions = self.linesBreak, self.glyphPositions
	local i = int32(self.firstLineShowing * 2)
	local last = int32(int32(self.firstLineShowing + self.linesShowing) * 2)
	local offsetY = 0
	local minIndex = math.min(self.cursor, self.selectionStart)
	local maxIndex = math.max(self.cursor, self.selectionStart)
	while i + 1 < linesBreak.size and i < last do
		local lineStart, lineEnd = linesBreak:get(i), linesBreak:get(i + 1)

		if
			not (
				(minIndex < lineStart and minIndex < lineEnd and maxIndex < lineStart and maxIndex < lineEnd)
				or (minIndex > lineStart and minIndex > lineEnd and maxIndex > lineStart and maxIndex > lineEnd)
			)
		then
			local start = math.min(math.max(lineStart, minIndex), glyphPositions.size - 1)
			local stop = math.min(math.min(lineEnd, maxIndex), glyphPositions.size - 1)

			local first = glyphPositions:get(start)
			local selectionX = f32(first - glyphPositions:get(math.min(lineStart, glyphPositions.size)))
			local selectionWidth = f32(glyphPositions:get(stop) - first)

			selection:draw(
				f32(f32(x + selectionX) + self.fontOffset),
				f32(f32(f32(y - self.textHeight) - font:getDescent()) - offsetY),
				selectionWidth,
				font:getLineHeight()
			)
		end

		offsetY = f32(offsetY + font:getLineHeight())
		i += 2
	end
end

function TextArea.drawText(self: TextArea, font: any, x: number, y: number)
	local data = font:getData()
	local had = data.markupEnabled
	data.markupEnabled = false
	local linesBreak = self.linesBreak
	local offsetY = 0
	local first = self.firstLineShowing
	for i = int32(first * 2), math.min(int32(int32(first + self.linesShowing) * 2), linesBreak.size) - 1, 2 do
		local start, stop = linesBreak:get(i), linesBreak:get(i + 1)
		font:draw(self.displayText, x, f32(y + offsetY), start, stop, 0, Align.left, false)
		offsetY = f32(offsetY - font:getLineHeight())
	end
	data.markupEnabled = had
end

function TextArea.drawCursor(self: TextArea, cursorPatch: any, font: any, x: number, y: number)
	local linesBreak, glyphPositions = self.linesBreak, self.glyphPositions
	local cursor, cursorLine = self.cursor, self.cursorLine
	local textOffset = 0
	if cursor < glyphPositions.size and cursorLine * 2 < linesBreak.size then
		textOffset = f32(glyphPositions:get(cursor) - glyphPositions:get(linesBreak:get(cursorLine * 2)))
	end
	cursorPatch:draw(
		f32(f32(f32(x + textOffset) + self.fontOffset) + font:getData().cursorX),
		f32(
			f32(y - f32(font:getDescent() / 2))
				- f32(int32(cursorLine - self.firstLineShowing + 1) * font:getLineHeight())
		),
		cursorPatch:getMinWidth(),
		font:getLineHeight()
	)
end

function TextArea.calculateOffsets(self: TextArea)
	TextField.calculateOffsets(self)
	if self.text == self.lastText then
		return
	end
	self.lastText = self.text
	local style, linesBreak = self.style, self.linesBreak
	local font, background = style.font, style.background
	local maxWidthLine = f32(
		self:getWidth() - (if background ~= nil then f32(background:getLeftWidth() + background:getRightWidth()) else 0)
	)
	linesBreak:clear()
	local lineStart, lastSpace = 0, 0
	local units, n = JavaString.toChars(self.text)
	local layout = Pools.obtain(GlyphLayout, GlyphLayout.new :: any)
	layout.ignoreMarkup = true
	for i = 0, n - 1 do
		local lastCharacter = buffer.readu16(units, i * 2)
		if lastCharacter == NEWLINE or lastCharacter == RETURN then
			linesBreak:add(lineStart)
			linesBreak:add(i)
			lineStart = i + 1
		else
			lastSpace = if self:continueCursor(i, 0) then lastSpace else i
			local line = buffer.create((i + 1 - lineStart) * 2)
			buffer.copy(line, 0, units, lineStart * 2, buffer.len(line))
			layout:setText(font, line)
			if layout.width > maxWidthLine then
				if lineStart >= lastSpace then
					lastSpace = i - 1
				end
				linesBreak:add(lineStart)
				linesBreak:add(lastSpace + 1)
				lineStart = lastSpace + 1
				lastSpace = lineStart
			end
		end
	end
	Pools.free(layout)
	-- Add last line
	if lineStart < n then
		linesBreak:add(lineStart)
		linesBreak:add(n)
	end
	showCursor(self)
end

function TextArea.createInputListener(self: TextArea): any
	return TextArea.TextAreaListener.new(self)
end

function TextArea.setSelection(self: TextArea, selectionStart: number, selectionEnd: number)
	TextField.setSelection(self, selectionStart, selectionEnd)
	updateCurrentLine(self)
end

function TextArea.moveCursor(self: TextArea, forward: boolean, jump: boolean)
	local linesBreak = self.linesBreak
	local count = if forward then 1 else -1
	local index = self.cursorLine * 2 + count
	if
		index >= 0
		and index + 1 < linesBreak.size
		and linesBreak:get(index) == self.cursor
		and linesBreak:get(index + 1) == self.cursor
	then
		self.cursorLine += count
		if jump then
			TextField.moveCursor(self, forward, jump)
		end
		showCursor(self)
	else
		TextField.moveCursor(self, forward, jump)
	end
	updateCurrentLine(self)
end

function TextArea.continueCursor(self: TextArea, index: number, offset: number): boolean
	local linesBreak = self.linesBreak
	local pos = calculateCurrentLineIndex(self, index + offset)
	return TextField.continueCursor(self, index, offset)
		and (
			pos >= linesBreak.size - 2
			or linesBreak:get(pos + 1) ~= index
			or linesBreak:get(pos + 1) == linesBreak:get(pos + 2)
		)
end

function TextArea.getCursorLine(self: TextArea): number
	return self.cursorLine
end

function TextArea.getFirstLineShowing(self: TextArea): number
	return self.firstLineShowing
end

function TextArea.getLinesShowing(self: TextArea): number
	return self.linesShowing
end

function TextArea.getCursorX(self: TextArea): number
	return f32(f32(self.textOffset + self.fontOffset) + self.style.font:getData().cursorX)
end

function TextArea.getCursorY(self: TextArea): number
	local font = self.style.font
	local line = int32(self.cursorLine - self.firstLineShowing + 1)
	return -f32(f32(-font:getDescent() / 2) - f32(line * font:getLineHeight()))
end

-- Input listener for the text area.
local TextAreaListener: any = setmetatable({}, TextFieldClickListener)
TextAreaListener.__index = TextAreaListener
TextArea.TextAreaListener = TextAreaListener

function TextAreaListener.new(field: any): any
	local self = setmetatable({}, TextAreaListener)
	TextFieldClickListener.construct(self, field)
	return self
end

function TextAreaListener.setCursorPosition(self: any, x: number, y: number)
	local field = self.field
	field.moveOffset = -1

	local background, font = field.style.background, field.style.font

	local height = field:getHeight()

	if background ~= nil then
		height = f32(height - background:getTopHeight())
		x = f32(x - background:getLeftWidth())
	end
	x = max(0, x)
	if background ~= nil then
		y = f32(y - background:getTopHeight())
	end

	local first = field.firstLineShowing
	local line = toInt(math.floor(f32(f32(height - y) / font:getLineHeight()))) + first
	line = math.max(0, math.min(int32(line), field:getLines() - 1))
	field.cursorLine = Mathf.clampInt(line, first, int32(first + field.linesShowing - 1))

	TextFieldClickListener.setCursorPosition(self, x, y)
	updateCurrentLine(field)
end

function TextAreaListener.checkFocusTraverse(self: any, character: number): boolean
	return self.field.focusTraversal and character == TAB
end

function TextAreaListener.keyDown(self: any, event: any, keycode: any): boolean
	local field = self.field
	local result = TextFieldClickListener.keyDown(self, event, keycode)
	local stage = field:getScene()
	if stage ~= nil and stage:getKeyboardFocus() == field then
		local shift = Core.input:keyDown(KeyCode.shiftLeft) or Core.input:keyDown(KeyCode.shiftRight)
		if keycode == KeyCode.down or keycode == KeyCode.up then
			if shift then
				if not field.hasSelection then
					field.selectionStart = field.cursor
					field.hasSelection = true
				end
			else
				field:clearSelection()
			end
			field:moveCursorLine(field.cursorLine + (if keycode == KeyCode.down then 1 else -1))
			self:scheduleKeyRepeatTask(keycode)
		else
			field.moveOffset = -1
		end
		showCursor(field)
		return true
	end
	return result
end

function TextAreaListener.keyTyped(self: any, event: any, character: number): boolean
	local result = TextFieldClickListener.keyTyped(self, event, character)
	showCursor(self.field)
	return result
end

function TextAreaListener.goHome(self: any, jump: boolean)
	local field = self.field
	if jump then
		field.cursor = 0
	elseif field.cursorLine * 2 < field.linesBreak.size then
		field.cursor = field.linesBreak:get(field.cursorLine * 2)
	end
end

function TextAreaListener.goEnd(self: any, jump: boolean)
	local field = self.field
	if jump or field.cursorLine >= field:getLines() then
		field.cursor = length(field.text)
	elseif field.cursorLine * 2 + 1 < field.linesBreak.size then
		field.cursor = field.linesBreak:get(field.cursorLine * 2 + 1)
	end
end
table.freeze(TextAreaListener)

Class.define(TextArea, {
	name = "arc.scene.ui.TextArea",
	kind = "class",
	super = "arc.scene.ui.TextField",
	opaque = true,
})
return table.freeze(TextArea) :: any
