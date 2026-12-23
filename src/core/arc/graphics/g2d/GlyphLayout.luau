--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/g2d/GlyphLayout.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a char is a number, and overloads dispatch on arguments.

-- Stores runs of glyphs (GlyphRun) for a piece of text. The text may contain newlines and color markup tags.
-- @author Nathan Sweet
-- @author davebaol
-- @author Alexander Dorokhov
--
-- A text is a string, or an object with a toString. Indices into it, from 0, count UTF-16 units, as Java's do.
local Align = require("../../util/Align")
local Class = require("../../../java/Class")
local Color = require("../Color")
local Colors = require("../Colors")
local FloatSeq = require("../../struct/FloatSeq")
local Font = require("./Font")
local JavaString = require("../../../java/JavaString")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Pool = require("../../util/pooling/Pool")
local Pools = require("../../util/pooling/Pools")
local Seq = require("../../struct/Seq")

local band, lshift, bor = bit32.band, bit32.lshift, bit32.bor
local f32 = Num.f32
local max = Num.max
local readu16 = buffer.readu16
local chars = Font.chars

local NEWLINE = 10
local LEFT_BRACKET, RIGHT_BRACKET, HASH = string.byte("["), string.byte("]"), string.byte("#")
local INT_MIN = -2147483648

-- Stores glyphs and positions for a piece of text which is a single color and does not span multiple lines.
-- @author Nathan Sweet
local GlyphRun = {}
GlyphRun.__index = GlyphRun
GlyphRun[Pool.Poolable] = true

export type GlyphRun = any

function GlyphRun.new(): GlyphRun
	return setmetatable({
		color = Color.new(),
		glyphs = Seq.new(),
		-- Contains glyphs.size+1 entries: First entry is X offset relative to the drawing position. Subsequent entries are
		-- the X advance relative to previous glyph position. Last entry is the width of the last glyph.
		xAdvances = FloatSeq.new(),
		x = 0,
		y = 0,
		width = 0,
	}, GlyphRun)
end

function GlyphRun.reset(self: GlyphRun)
	self.glyphs:clear()
	self.xAdvances:clear()
	self.width = 0
end

function GlyphRun.toString(self: GlyphRun): string
	local glyphs = self.glyphs
	local units = buffer.create(glyphs.size * 2)
	for i = 0, glyphs.size - 1 do
		buffer.writeu16(units, i * 2, band(glyphs:get(i).id, 0xffff))
	end
	local text = JavaString.fromChars(units, 0, glyphs.size)
	local x, y, width = Num.floatToString(self.x), Num.floatToString(self.y), Num.floatToString(self.width)
	return `{text}, #{self.color:toString()}, {x}, {y}, {width}`
end

local GlyphLayout = {}
GlyphLayout.__index = GlyphLayout
GlyphLayout.GlyphRun = GlyphRun
GlyphLayout[Pool.Poolable] = true

export type GlyphLayout = any

-- new(): empty. new(ignoreMarkup). new(font, ...): with the text setText(font, ...) sets.
function GlyphLayout.new(font: any, ...: any): GlyphLayout
	local self: any = setmetatable({
		runs = Seq.new(),
		colorStack = Seq.new(true, 4),
		ignoreMarkup = font == true,
		width = 0,
		height = 0,
	}, GlyphLayout)
	if font ~= nil and type(font) ~= "boolean" then
		self:setText(font, ...)
	end
	return self
end

function GlyphLayout.instanceOf(x: any): boolean
	return Obj.instanceOf(x, GlyphLayout)
end

function GlyphLayout.obtain(): GlyphLayout
	return Pools.obtain(GlyphLayout, GlyphLayout.new :: any)
end

function GlyphLayout.free(self: GlyphLayout)
	Pools.free(self)
end

-- Adjusts the xadvance of the last glyph to use its width instead of xadvance.
local function adjustLastGlyph(fontData: any, run: GlyphRun)
	local last = run.glyphs:peek()
	if last.fixedWidth then
		return
	end
	local width = f32(f32((last.width + last.xoffset) * fontData.scaleX) - fontData.padRight)
	-- Can cause the run width to be > targetWidth, but the problem is minimal.
	run.width = f32(run.width + f32(width - run.xAdvances:peek()))
	run.xAdvances:set(run.xAdvances.size - 1, width)
end

-- fontData.getGlyphs, without markup if the layout ignores it.
local function getGlyphs(
	self: GlyphLayout,
	fontData: any,
	run: GlyphRun,
	units: buffer,
	start: number,
	stop: number,
	lastGlyph: any
)
	local had = fontData.markupEnabled
	if self.ignoreMarkup then
		fontData.markupEnabled = false
	end
	fontData:getGlyphs(run, units, start, stop, lastGlyph)
	fontData.markupEnabled = had
end

-- What a run's first glyph is moved by, so that it isn't drawn left of 0.
local function firstAdvance(fontData: any, run: GlyphRun): number
	return f32(f32((0 - run.glyphs:first().xoffset) * fontData.scaleX) - fontData.padLeft)
end

-- text: may be an empty string.
local function truncate(
	self: GlyphLayout,
	fontData: any,
	run: GlyphRun,
	targetWidth: number,
	text: string,
	glyphRunPool: any
)
	-- Determine truncate string size.
	local truncateRun = glyphRunPool:obtain()
	local units, length = chars(text)
	getGlyphs(self, fontData, truncateRun, units, 0, length, nil)
	local truncateWidth = 0
	if truncateRun.xAdvances.size > 0 then
		adjustLastGlyph(fontData, truncateRun)
		for i = 1, truncateRun.xAdvances.size - 1 do -- Skip first for tight bounds.
			truncateWidth = f32(truncateWidth + truncateRun.xAdvances:get(i))
		end
	end
	targetWidth = f32(targetWidth - truncateWidth)

	-- Determine visible glyphs.
	local count = 0
	local width = run.x
	while count < run.xAdvances.size do
		local xAdvance = run.xAdvances:get(count)
		width = f32(width + xAdvance)
		if width > targetWidth then
			run.width = f32(f32(width - run.x) - xAdvance)
			break
		end
		count += 1
	end

	if count > 1 then
		-- Some run glyphs fit, append truncate glyphs.
		run.glyphs:truncate(count - 1)
		run.xAdvances:truncate(count)
		adjustLastGlyph(fontData, run)
		if truncateRun.xAdvances.size > 0 then
			run.xAdvances:addAll(truncateRun.xAdvances, 1, truncateRun.xAdvances.size - 1)
		end
	else
		-- No run glyphs fit, use only truncate glyphs.
		run.glyphs:clear()
		run.xAdvances:clear()
		run.xAdvances:addAll(truncateRun.xAdvances)
		if truncateRun.xAdvances.size > 0 then
			run.width = f32(run.width + truncateRun.xAdvances:get(0))
		end
	end
	run.glyphs:addAll(truncateRun.glyphs)
	run.width = f32(run.width + truncateWidth)

	glyphRunPool:free(truncateRun)
end

-- Breaks a run into two runs at the specified wrapIndex. The second may be nil if it is all whitespace.
local function wrapRun(
	self: GlyphLayout,
	fontData: any,
	first: GlyphRun,
	glyphRunPool: any,
	wrapIndex: number,
	widthIndex: number
): GlyphRun?
	local glyphs2 = first.glyphs -- Starts with all the glyphs.
	local glyphCount = first.glyphs.size
	local xAdvances2 = first.xAdvances -- Starts with all the xAdvances.

	-- Skip whitespace before the wrap index.
	local firstEnd = wrapIndex
	while firstEnd > 0 do
		if not fontData:isWhitespace(band(glyphs2:get(firstEnd - 1).id, 0xffff)) then
			break
		end
		firstEnd -= 1
	end

	-- Skip whitespace after the wrap index.
	local secondStart = wrapIndex
	while secondStart < glyphCount do
		if not fontData:isWhitespace(band(glyphs2:get(secondStart).id, 0xffff)) then
			break
		end
		secondStart += 1
	end

	-- Increase first run width up to the end index.
	while widthIndex < firstEnd do
		first.width = f32(first.width + xAdvances2:get(widthIndex))
		widthIndex += 1
	end

	-- Reduce first run width by the wrapped glyphs that have contributed to the width.
	while widthIndex > firstEnd + 1 do
		widthIndex -= 1
		first.width = f32(first.width - xAdvances2:get(widthIndex))
	end

	-- Copy wrapped glyphs and xAdvances to second run.
	-- The second run will contain the remaining glyph data, so swap instances rather than copying.
	local second: GlyphRun? = nil
	if secondStart < glyphCount then
		local made = glyphRunPool:obtain()
		second = made
		made.color:set(first.color)

		local glyphs1 = made.glyphs -- Starts empty.
		glyphs1:addAll(glyphs2, 0, firstEnd)
		glyphs2:removeRange(0, secondStart - 1)
		first.glyphs = glyphs1
		made.glyphs = glyphs2

		local xAdvances1 = made.xAdvances -- Starts empty.
		xAdvances1:addAll(xAdvances2, 0, firstEnd + 1)
		xAdvances2:removeRange(1, secondStart) -- Leave first entry to be overwritten by next line.
		xAdvances2:set(0, firstAdvance(fontData, made))
		first.xAdvances = xAdvances1
		made.xAdvances = xAdvances2
	else
		-- Second run is empty, just trim whitespace glyphs from end of first run.
		glyphs2:truncate(firstEnd)
		xAdvances2:truncate(firstEnd + 1)
	end

	if firstEnd == 0 then
		-- If the first run is now empty, remove it.
		glyphRunPool:free(first)
		self.runs:pop()
	else
		adjustLastGlyph(fontData, first)
	end

	return second
end

-- The length of the color tag at start, which it puts on the stack, -1 if there is none, or -2 for an escaped bracket.
local function parseColorMarkup(self: GlyphLayout, units: buffer, start: number, stop: number, colorPool: any): number
	if start == stop then
		return -1 -- String ended with "[".
	end
	local colorStack = self.colorStack
	local c = readu16(units, start * 2)
	if c == HASH then
		-- Parse hex color RRGGBBAA where AA is optional and defaults to 0xFF if less than 6 chars are used.
		local colorInt = 0
		for i = start + 1, stop - 1 do
			local ch = readu16(units, i * 2)
			if ch == RIGHT_BRACKET then
				if i < start + 2 or i > start + 9 or i == start + 8 then
					break -- Illegal number of hex digits.
				end
				if i - start <= 7 then -- RRGGBB or fewer chars.
					for _ = 1, 9 - (i - start) do
						colorInt = lshift(colorInt, 4)
					end
					colorInt = bor(colorInt, 0xff)
				end
				local color = colorPool:obtain()
				colorStack:add(color)
				color:rgba8888(colorInt)
				return i - start
			end
			local digit: number
			if ch >= 48 and ch <= 57 then -- 0 to 9
				digit = ch - 48
			elseif ch >= 97 and ch <= 102 then -- a to f
				digit = ch - 87
			elseif ch >= 65 and ch <= 70 then -- A to F
				digit = ch - 55
			else
				break -- Unexpected character in hex color.
			end
			colorInt = bor(lshift(colorInt, 4), digit)
		end
		return -1
	elseif c == LEFT_BRACKET then -- "[[" is an escaped left square bracket.
		return -2
	elseif c == RIGHT_BRACKET then -- "[]" is a "pop" color tag.
		if colorStack.size > 1 then
			colorPool:free(colorStack:pop())
		end
		return 0
	end
	-- Parse named color.
	for i = start + 1, stop - 1 do
		if readu16(units, i * 2) ~= RIGHT_BRACKET then
			continue
		end
		local namedColor = Colors.get(JavaString.fromChars(units, start, i - start))
		if namedColor == nil then
			return -1 -- Unknown color name.
		end
		local color = colorPool:obtain()
		colorStack:add(color)
		color:set(namedColor)
		return i - start
	end
	return -1 -- Unclosed color tag.
end

-- setText(font, str), setText(font, str, color, targetWidth, halign, wrap) and setText(font, str, start, end, color,
-- targetWidth, halign, wrap, truncate).
--
-- color: The default color to use for the text (the Font's color is not used). If FontData.markupEnabled is true, color
-- markup tags in the specified string may change the color for portions of the text.
-- halign: Horizontal alignment of the text, see Align.
-- targetWidth: The width used for alignment, line wrapping, and truncation. May be zero if those features are not used.
-- truncate: If not nil and the width of the glyphs exceed targetWidth, the glyphs are truncated and the glyphs for the
-- specified truncate string are placed at the end. Empty string can be used to truncate without adding glyphs. Truncate
-- should not be used with text that contains multiple lines. Wrap is ignored if truncate is not nil.
function GlyphLayout.setText(
	self: GlyphLayout,
	font: any,
	str: any,
	a: any,
	b: any,
	c: any,
	d: any,
	halign: number?,
	wrap: boolean?,
	truncated: string?
)
	local units, length = chars(str)
	if a == nil then
		self:setText(font, units, 0, length, font:getColor(), 0, Align.left, false)
		return
	elseif type(a) ~= "number" then
		self:setText(font, units, 0, length, a, b, c, d)
		return
	end
	local start: number, stop: number, color: any, targetWidth: number = a, b, c, d
	local fontData = font.data

	if truncated ~= nil then
		wrap = true -- Causes truncate code to run, doesn't actually cause wrapping.
	elseif targetWidth <= f32(fontData.spaceXadvance * 3) then
		wrap = false -- Avoid one line per character, which is very inefficient.
	end

	local markupEnabled = fontData.markupEnabled and not self.ignoreMarkup

	local glyphRunPool: any = Pools.get(GlyphRun, GlyphRun.new)
	local runs = self.runs
	glyphRunPool:freeAll(runs)
	runs:clear()

	local x, y, width = 0, 0, 0
	local lines, blankLines = 0, 0
	local lastGlyph: any = nil

	local colorStack = self.colorStack
	local nextColor = color
	colorStack:add(color)
	local colorPool: any = Pools.get(Color, Color.new :: any)

	-- Stores the run that has ended, from runStart to runEnd. Returns whether a truncation ends the text.
	local function endRun(runStart: number, runEnd: number, newline: boolean): boolean
		local run = glyphRunPool:obtain()
		run.color:set(color)
		getGlyphs(self, fontData, run, units, runStart, runEnd, lastGlyph)

		if run.glyphs.size == 0 then
			glyphRunPool:free(run)
			return false
		end
		if lastGlyph ~= nil then -- Move back the width of the last glyph from the previous run.
			x = f32(
				x
					- (
						if lastGlyph.fixedWidth
							then f32(lastGlyph.xadvance * fontData.scaleX)
							else f32(
								f32((lastGlyph.width + lastGlyph.xoffset) * fontData.scaleX) - fontData.padRight
							)
					)
			)
		end
		lastGlyph = run.glyphs:peek()
		run.x = x
		run.y = y
		if newline or runEnd == stop then
			adjustLastGlyph(fontData, run)
		end
		runs:add(run)

		local xAdvances = run.xAdvances.items
		local n = run.xAdvances.size
		if not wrap then -- No wrap or truncate.
			local runWidth = 0
			for i = 1, n do
				runWidth = f32(runWidth + xAdvances[i])
			end
			x = f32(x + runWidth)
			run.width = runWidth
			return false
		end

		-- Wrap or truncate. A run with a glyph has two xAdvances at least.
		x = f32(x + xAdvances[1])
		run.width = xAdvances[1]
		x = f32(x + xAdvances[2])
		run.width = f32(run.width + xAdvances[2])
		local i = 2
		while i < n do
			local glyph = run.glyphs:get(i - 1)
			local glyphWidth = f32(f32((glyph.width + glyph.xoffset) * fontData.scaleX) - fontData.padRight)
			if f32(x + glyphWidth) <= targetWidth then
				-- Glyph fits.
				x = f32(x + xAdvances[i + 1])
				run.width = f32(run.width + xAdvances[i + 1])
				i += 1
				continue
			end

			if truncated ~= nil then
				-- Truncate.
				truncate(self, fontData, run, targetWidth, truncated, glyphRunPool)
				x = f32(run.x + run.width)
				return true
			end

			-- Wrap.
			local wrapIndex = fontData:getWrapIndex(run.glyphs, i)
			if
				(run.x == 0 and wrapIndex == 0) -- Require at least one glyph per line.
				or wrapIndex >= run.glyphs.size -- Wrap at least the glyph that didn't fit.
			then
				wrapIndex = i - 1
			end
			local following: GlyphRun
			if wrapIndex == 0 then -- Move entire run to next line.
				following = run
				run.width = 0

				-- Remove leading whitespace.
				while wrapIndex < run.glyphs.size do
					if not fontData:isWhitespace(band(run.glyphs:get(wrapIndex).id, 0xffff)) then
						break
					end
					wrapIndex += 1
				end
				if wrapIndex > 0 then
					run.glyphs:removeRange(0, wrapIndex - 1)
					run.xAdvances:removeRange(1, wrapIndex)
				end
				run.xAdvances:set(0, firstAdvance(fontData, run))

				if runs.size > 1 then -- Previous run is now at the end of a line.
					-- Remove trailing whitespace and adjust last glyph.
					local previous = runs:get(runs.size - 2)
					local lastIndex = previous.glyphs.size - 1
					while lastIndex > 0 do
						local g = previous.glyphs:get(lastIndex)
						if not fontData:isWhitespace(band(g.id, 0xffff)) then
							break
						end
						previous.width = f32(previous.width - previous.xAdvances:get(lastIndex + 1))
						lastIndex -= 1
					end
					previous.glyphs:truncate(lastIndex + 1)
					previous.xAdvances:truncate(lastIndex + 2)
					adjustLastGlyph(fontData, previous)
					width = max(width, f32(previous.x + previous.width))
				end
			else
				local second = wrapRun(self, fontData, run, glyphRunPool, wrapIndex, i)
				width = max(width, f32(run.x + run.width))
				if second == nil then -- All wrapped glyphs were whitespace.
					x = 0
					y = f32(y + fontData.down)
					lines += 1
					lastGlyph = nil
					break
				end
				following = second
				runs:add(following)
			end

			-- Start the loop over with the new run on the next line.
			n = following.xAdvances.size
			xAdvances = following.xAdvances.items
			x = xAdvances[1]
			if n > 1 then
				x = f32(x + xAdvances[2])
			end
			following.width = f32(following.width + x)
			y = f32(y + fontData.down)
			lines += 1
			following.x = 0
			following.y = y
			run = following
			lastGlyph = nil
			i = 2
		end
		return false
	end

	local runStart = start
	while true do
		-- Each run is delimited by newline or left square bracket.
		local runEnd = -1
		local newline = false
		if start == stop then
			if runStart == stop then
				break -- End of string with no run to process, we're done.
			end
			runEnd = stop -- End of string, process last run.
		else
			if start >= length then
				error(`StringIndexOutOfBoundsException: Index {start} out of bounds for length {length}`, 0)
			end
			local ch = readu16(units, start * 2)
			start += 1
			if ch == NEWLINE then
				-- End of line.
				runEnd = start - 1
				newline = true
			elseif ch == LEFT_BRACKET and markupEnabled then
				-- Possible color tag.
				local tag = parseColorMarkup(self, units, start, stop, colorPool)
				if tag >= 0 then
					runEnd = start - 1
					start += tag + 1
					nextColor = colorStack:peek()
				elseif tag == -2 then
					start += 1 -- Skip first of "[[" escape sequence.
					continue
				end
			end
		end

		if runEnd ~= -1 then
			-- They're the same when a color tag is at text start or a line is "\n".
			if runEnd ~= runStart and endRun(runStart, runEnd, newline) then
				break
			end

			if newline then
				-- Next run will be on the next line.
				width = max(width, x)
				x = 0
				local down = fontData.down
				if runEnd == runStart then -- Blank line.
					down = f32(down * fontData.blankLineScale)
					blankLines += 1
				else
					lines += 1
				end
				y = f32(y + down)
				lastGlyph = nil
			end

			runStart = start
			color = nextColor
		end
	end
	width = max(width, x)

	for i = 1, colorStack.size - 1 do
		colorPool:free(colorStack:get(i))
	end
	colorStack:clear()

	-- Align runs to center or right of targetWidth.
	if band(halign :: number, Align.left) == 0 then -- Not left aligned, so must be center or right aligned.
		local center = band(halign :: number, Align.center) ~= 0
		local lineWidth, lineY = 0, INT_MIN
		local lineStart = 0
		local function shiftLine(stopAt: number)
			local shift = f32(targetWidth - lineWidth)
			if center then
				shift = f32(shift / 2)
			end
			while lineStart < stopAt do
				local run = runs:get(lineStart)
				run.x = f32(run.x + shift)
				lineStart += 1
			end
		end
		for i = 0, runs.size - 1 do
			local run = runs:get(i)
			if run.y ~= lineY then
				lineY = run.y
				shiftLine(i)
				lineWidth = 0
			end
			lineWidth = max(lineWidth, f32(run.x + run.width))
		end
		shiftLine(runs.size)
	end

	self.width = width
	self.height = f32(
		f32(fontData.capHeight - f32(lines * fontData.down))
			- f32(f32(blankLines * fontData.down) * fontData.blankLineScale)
	)
end

function GlyphLayout.reset(self: GlyphLayout)
	local pool: any = Pools.get(GlyphRun, GlyphRun.new)
	pool:freeAll(self.runs)
	self.runs:clear()

	self.ignoreMarkup = false
	self.width = 0
	self.height = 0
end

function GlyphLayout.toString(self: GlyphLayout): string
	if self.runs.size == 0 then
		return ""
	end
	local lines = { `{Num.floatToString(self.width)}x{Num.floatToString(self.height)}` }
	for _, run in self.runs do
		table.insert(lines, run:toString())
	end
	return table.concat(lines, "\n")
end

Class.define(GlyphLayout, {
	name = "arc.graphics.g2d.GlyphLayout",
	kind = "class",
	interfaces = { "arc.util.pooling.Pool$Poolable" },
	make = "0",
	opaque = true,
})

return table.freeze(GlyphLayout) :: any
