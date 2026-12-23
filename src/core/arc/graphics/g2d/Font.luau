--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/g2d/Font.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: loading an image from its file waits for Pixmap.
-- Copyright (c) 2008-2010, Matthias Mann
--
-- All rights reserved.
--
-- Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following
-- conditions are met:
--
-- * Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.
-- * Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following
-- disclaimer in the documentation and/or other materials provided with the distribution. * Neither the name of Matthias Mann nor
-- the names of its contributors may be used to endorse or promote products derived from this software without specific prior
-- written permission.
--
-- THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING,
-- BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT
-- SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
-- DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
-- INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING
-- NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

-- Renders bitmap fonts. The font consists of 2 files: an image file or TextureRegion containing the glyphs and a file in
-- the AngleCode BMFont text format that describes where each glyph is on the image.
--
-- Text is drawn using a Batch. Text can be cached in a FontCache for faster rendering of static text, which saves needing
-- to compute the location of each glyph each frame.
--
-- The texture for a Font loaded from a file is managed. dispose() must be called to free the texture when no longer needed.
-- A Font loaded using a TextureRegion is managed if the region's texture is managed. Disposing the Font disposes the
-- region's texture, which may not be desirable if the texture is still being used elsewhere.
--
-- The code was originally based on Matthias Mann's TWL BitmapFont class. Thanks for sharing, Matthias! :)
-- @author Nathan Sweet
-- @author Matthias Mann
--
-- The translation:
-- - A char is a number, the UTF-16 unit it is in Java: getGlyph(string.byte("x")). A text is a string, or an object with a
--   toString (a StringBuilder). Its indices, from 0, count UTF-16 units, as Java's do.
-- - ownsTexture(), the method, keeps its name, and the field is ownsTextureField.
-- - Glyph.kerning is a table of buffers by page, one signed byte a char.
-- - Not yet ported: a font that reads its images itself, new(file), new(file, flip), new(file, nil, flip) and
--   new(file, imageFile, flip, integer). Give it the regions.
local BufferedReader = require("../../../java/BufferedReader")
local Class = require("../../../java/Class")
local Color = require("../Color")
local Core = require("../../Core")
local InputStreamReader = require("../../../java/InputStreamReader")
local Integer = require("../../../java/Integer")
local JavaString = require("../../../java/JavaString")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Seq = require("../../struct/Seq")
local Streams = require("../../util/io/Streams")
local TextureAtlas = require("./TextureAtlas")
local TextureRegion = require("./TextureRegion")

local f32 = Num.f32
local band, rshift = bit32.band, bit32.rshift

local LOG2_PAGE_SIZE = 9
local PAGE_SIZE = 512
local PAGES = 0x10000 / PAGE_SIZE
local CHAR_MAX = 0xffff
local LEFT_BRACKET = string.byte("[")
local SPACE = string.byte(" ")

local function notPorted(what: string): never
	error(`Font: not yet ported ({what})`, 0)
end

-- A CharSequence's UTF-16 units, and how many there are. A buffer of units is taken as it is, all of it.
local function chars(text: any): (buffer, number)
	if type(text) == "buffer" then
		return text, buffer.len(text) // 2
	end
	return JavaString.toChars(if type(text) == "string" then text else Obj.toString(text))
end

-- Represents a single character in a font page.
local Glyph = {}
Glyph.__index = Glyph

export type Glyph = any

function Glyph.new(): Glyph
	return setmetatable({
		id = 0,
		srcX = 0,
		srcY = 0,
		width = 0,
		height = 0,
		u = 0,
		v = 0,
		u2 = 0,
		v2 = 0,
		xoffset = 0,
		yoffset = 0,
		xadvance = 0,
		kerning = nil :: any,
		fixedWidth = false,
		-- The index to the texture page that holds this glyph.
		page = 0,
	}, Glyph)
end

function Glyph.getKerning(self: Glyph, ch: number): number
	local kerning = self.kerning
	if kerning ~= nil then
		local page = kerning[rshift(ch, LOG2_PAGE_SIZE)]
		if page ~= nil then
			return buffer.readi8(page, band(ch, PAGE_SIZE - 1))
		end
	end
	return 0
end

function Glyph.setKerning(self: Glyph, ch: number, value: number)
	if self.kerning == nil then
		self.kerning = {}
	end
	local index = rshift(ch, LOG2_PAGE_SIZE)
	local page = self.kerning[index]
	if page == nil then
		page = buffer.create(PAGE_SIZE)
		self.kerning[index] = page
	end
	buffer.writei8(page, band(ch, PAGE_SIZE - 1), value)
end

-- Java's Character.toString((char)id).
function Glyph.toString(self: Glyph): string
	local unit = buffer.create(2)
	buffer.writeu16(unit, 0, band(self.id, CHAR_MAX))
	return JavaString.fromChars(unit, 0, 1)
end

-- Backing data for a Font.
local FontData = {}
FontData.__index = FontData

export type FontData = any

local X_CHARS = { string.byte("xeaonsrcumvwz", 1, -1) }
table.insert(X_CHARS, 0xF15C)
local CAP_CHARS = { string.byte("MNBDCEFKAGHIJLOPQRSTUVWXYZ", 1, -1) }

-- construct(): empty data for configuration before calling load(fontFile, flip), to subclass, or to populate yourself,
-- e.g. using stb-truetype or FreeType. construct(fontFile, flip) loads it.
function FontData.construct(self: any, fontFile: any, flip: boolean?)
	-- By page, from 1. Each is a table of glyphs by their place in the page, from 1.
	self.glyphs = {}
	-- An array of the image paths, for multiple texture pages.
	self.imagePaths = nil
	self.fontFile = fontFile
	self.flipped = flip == true
	self.padTop, self.padRight, self.padBottom, self.padLeft = 0, 0, 0, 0
	-- The distance from one line of text to the next. To set this value, use setLineHeight(height).
	self.lineHeight = 0
	-- The distance from the top of most uppercase characters to the baseline. Since the drawing position is the cap height
	-- of the first line, the cap height can be used to get the location of the baseline.
	self.capHeight = 1
	-- The distance from the cap height to the top of the tallest glyph.
	self.ascent = 0
	-- The distance from the bottom of the glyph that extends the lowest to the baseline. This number is negative.
	self.descent = 0
	-- The distance to move down when \n is encountered.
	self.down = 0
	-- Multiplier for the line height of blank lines. down * blankLineHeight is used as the distance to move down for a blank
	-- line.
	self.blankLineScale = 1
	self.scaleX, self.scaleY = 1, 1
	self.markupEnabled = false
	-- The amount to add to the glyph X position when drawing a cursor between glyphs. This field is not set by the BMFont
	-- file, it needs to be set manually depending on how the glyphs are rendered on the backing textures.
	self.cursorX = 0
	-- The glyph to display for characters not in the font. May be nil.
	self.missingGlyph = nil
	-- The width of the space character.
	self.spaceXadvance = 0
	-- The x-height, which is the distance from the top of most lowercase characters to the baseline.
	self.xHeight = 1
	-- Additional characters besides whitespace where text is wrapped. Eg, a hypen (-).
	self.breakChars = nil
	self.xChars = X_CHARS
	self.capChars = CAP_CHARS
	if fontFile ~= nil then
		self:load(fontFile, flip == true)
	end
end

function FontData.new(fontFile: any, flip: boolean?): FontData
	local self = setmetatable({}, FontData)
	FontData.construct(self, fontFile, flip)
	return self
end

function FontData.instanceOf(x: any): boolean
	return Obj.instanceOf(x, FontData)
end

-- Not implemented for non-freetype fonts.
function FontData.setOverride(_self: FontData, _override: FontData) end
function FontData.addFallback(_self: FontData, _data: FontData) end

-- Java's StringTokenizer(line, " ="): what's between runs of spaces and equals signs, one at a time.
local function tokenizer(line: string): (() -> string, () -> boolean)
	local from = 1
	local function start(): number?
		return (string.find(line, "[^ =]", from))
	end
	return function(): string
		local at = start()
		if at == nil then
			error("NoSuchElementException", 0)
		end
		local stop = string.find(line, "[ =]", at) or #line + 1
		from = stop
		return string.sub(line, at, stop - 1)
	end, function(): boolean
		return start() ~= nil
	end
end

-- Java's text.split(separator, limit), where separator is one plain character.
local function split(text: string, separator: string, limit: number): { string }
	local parts = {}
	local from = 1
	while #parts < limit - 1 do
		local at = string.find(text, separator, from, true)
		if at == nil then
			break
		end
		table.insert(parts, string.sub(text, from, at - 1))
		from = at + 1
	end
	table.insert(parts, string.sub(text, from))
	return parts
end

-- What group 1 of ".*" .. key .. pattern finds: .* takes the last match there is.
local function last(line: string, key: string, pattern: string): string?
	for at = #line - #key + 1, 1, -1 do
		if string.sub(line, at, at + #key - 1) == key then
			local found = string.match(line, "^" .. pattern, at + #key)
			if found ~= nil then
				return found
			end
		end
	end
	return nil
end

local parseInt = Integer.parseInt

local function read(self: FontData, reader: any, fontFile: any, flip: boolean)
	local line: string? = reader:readLine() -- info
	if line == nil then
		error("File is empty.", 0)
	end

	-- What Java's substring calls take, or refuse.
	local at = string.find(line, "padding=", 1, true)
	local from = (if at == nil then -1 else at - 1) + 8
	if from > #line then
		error("StringIndexOutOfBoundsException", 0)
	end
	line = string.sub(line, from + 1)
	local space = string.find(line, " ", 1, true)
	if space == nil then
		error("StringIndexOutOfBoundsException", 0)
	end
	local padding = split(string.sub(line, 1, space - 1), ",", 4)
	if #padding ~= 4 then
		error("Invalid padding.", 0)
	end
	self.padTop = f32(parseInt(padding[1]))
	self.padRight = f32(parseInt(padding[2]))
	self.padBottom = f32(parseInt(padding[3]))
	self.padLeft = f32(parseInt(padding[4]))
	local padY = f32(self.padTop + self.padBottom)

	line = reader:readLine()
	if line == nil then
		error("Missing common header.", 0)
	end
	local common = split(line, " ", 7) -- At most we want the 6th element; i.e. "page=N"

	-- At least lineHeight and base are required.
	if #common < 3 then
		error("Invalid common header.", 0)
	end

	if string.sub(common[2], 1, 11) ~= "lineHeight=" then
		error("Missing: lineHeight", 0)
	end
	self.lineHeight = f32(parseInt(string.sub(common[2], 12)))

	if string.sub(common[3], 1, 5) ~= "base=" then
		error("Missing: base", 0)
	end
	local baseLine = f32(parseInt(string.sub(common[3], 6)))

	local pageCount = 1
	if #common >= 6 and string.sub(common[6], 1, 6) == "pages=" then
		local ok, count = pcall(parseInt, string.sub(common[6], 7))
		if ok then -- Otherwise use one page.
			pageCount = math.max(1, count)
		end
	end

	self.imagePaths = {}

	-- Read each page definition.
	for p = 0, pageCount - 1 do
		-- Read each "page" info line.
		line = reader:readLine()
		if line == nil then
			error("Missing additional page definitions.", 0)
		end

		-- Expect ID to mean "index".
		local id = last(line, "id=", "(%d+)")
		if id ~= nil then
			local ok, pageID = pcall(parseInt, id)
			if not ok then
				error("Invalid page id: " .. id, 0)
			elseif pageID ~= p then
				error("Page IDs must be indices starting at 0: " .. id, 0)
			end
		end

		-- .*file="?([^"]+)"?
		local fileName = last(line, "file=", '"?([^"]+)')
		if fileName == nil then
			error("Missing: file", 0)
		end

		self.imagePaths[p + 1] = (string.gsub(fontFile:parent():child(fileName):path(), "\\", "/"))
	end
	self.descent = 0

	while true do
		line = reader:readLine()
		if line == nil then
			break -- EOF
		end
		if string.sub(line, 1, 9) == "kernings " then
			break -- Starting kernings block.
		end
		if string.sub(line, 1, 5) ~= "char " then
			continue
		end

		local glyph = Glyph.new()

		local nextToken, hasMoreTokens = tokenizer(line)
		nextToken()
		nextToken()
		local ch = parseInt(nextToken())
		if ch <= 0 then
			self.missingGlyph = glyph
		elseif ch <= CHAR_MAX then
			self:setGlyph(ch, glyph)
		else
			continue
		end
		glyph.id = ch
		nextToken()
		glyph.srcX = parseInt(nextToken())
		nextToken()
		glyph.srcY = parseInt(nextToken())
		nextToken()
		glyph.width = parseInt(nextToken())
		nextToken()
		glyph.height = parseInt(nextToken())
		nextToken()
		glyph.xoffset = parseInt(nextToken())
		nextToken()
		if flip then
			glyph.yoffset = parseInt(nextToken())
		else
			glyph.yoffset = 0 - (glyph.height + parseInt(nextToken()))
		end
		nextToken()
		glyph.xadvance = parseInt(nextToken())

		-- Check for page safely, it could be omitted or invalid.
		if hasMoreTokens() then
			nextToken()
		end
		if hasMoreTokens() then
			local ok, page = pcall(parseInt, nextToken())
			if ok then
				glyph.page = page
			end
		end

		if glyph.width > 0 and glyph.height > 0 then
			self.descent = Num.min(f32(baseLine + glyph.yoffset), self.descent)
		end
	end
	self.descent = f32(self.descent + self.padBottom)

	while true do
		line = reader:readLine()
		if line == nil or string.sub(line, 1, 8) ~= "kerning " then
			break
		end

		local nextToken = tokenizer(line)
		nextToken()
		nextToken()
		local first = parseInt(nextToken())
		nextToken()
		local second = parseInt(nextToken())
		if first < 0 or first > CHAR_MAX or second < 0 or second > CHAR_MAX then
			continue
		end
		local glyph = self:getGlyph(first)
		nextToken()
		local amount = parseInt(nextToken())
		if glyph ~= nil then -- Kernings may exist for glyph pairs not contained in the font.
			glyph:setKerning(second, amount)
		end
	end

	local spaceGlyph = self:getGlyph(SPACE)
	if spaceGlyph == nil then
		spaceGlyph = Glyph.new()
		spaceGlyph.id = SPACE
		local xadvanceGlyph = self:getGlyph(string.byte("l"))
		if xadvanceGlyph == nil then
			xadvanceGlyph = self:getFirstGlyph()
		end
		spaceGlyph.xadvance = xadvanceGlyph.xadvance
		self:setGlyph(SPACE, spaceGlyph)
	end
	if spaceGlyph.width == 0 then
		spaceGlyph.width = Num.toInt(f32(f32(self.padLeft + spaceGlyph.xadvance) + self.padRight))
		spaceGlyph.xoffset = 0 - Num.toInt(self.padLeft)
	end
	self.spaceXadvance = f32(spaceGlyph.xadvance)

	local xGlyph = nil
	for _, xChar in self.xChars do
		xGlyph = self:getGlyph(xChar)
		if xGlyph ~= nil then
			break
		end
	end
	if xGlyph == nil then
		xGlyph = self:getFirstGlyph()
	end
	self.xHeight = f32(xGlyph.height - padY)

	local capGlyph = nil
	for _, capChar in self.capChars do
		capGlyph = self:getGlyph(capChar)
		if capGlyph ~= nil then
			break
		end
	end
	if capGlyph == nil then
		for page = 1, PAGES do
			for i = 1, if self.glyphs[page] ~= nil then PAGE_SIZE else 0 do
				local glyph = self.glyphs[page][i]
				if glyph == nil or glyph.height == 0 or glyph.width == 0 then
					continue
				end
				self.capHeight = Num.max(self.capHeight, glyph.height)
			end
		end
	else
		self.capHeight = f32(capGlyph.height)
	end
	self.capHeight = f32(self.capHeight - padY)

	self.ascent = f32(baseLine - self.capHeight)
	self.down = -self.lineHeight
	if flip then
		self.ascent = -self.ascent
		self.down = -self.down
	end
end

function FontData.load(self: FontData, fontFile: any, flip: boolean)
	if self.imagePaths ~= nil then
		error("IllegalStateException: Already loaded.", 0)
	end

	local reader = BufferedReader.new(InputStreamReader.new(fontFile:read()), 512)
	local ok, _e = pcall(read, self, reader, fontFile, flip)
	Streams.close(reader)
	if not ok then
		error(`ArcRuntimeException: Error loading font file: {fontFile:toString()}`, 0)
	end
end

function FontData.setGlyphRegion(self: FontData, glyph: Glyph, region: any)
	local texture = region.texture
	local invTexWidth = f32(1 / texture.width)
	local invTexHeight = f32(1 / texture.height)

	local offsetX, offsetY = 0, 0
	local u, v = region.u, region.v
	local regionWidth, regionHeight = f32(region.width), f32(region.height)
	if TextureAtlas.AtlasRegion.instanceOf(region) then
		-- Compensate for whitespace stripped from left and top edges.
		offsetX = region.offsetX
		offsetY = f32(f32(region.originalHeight - region.packedHeight) - region.offsetY)
	end

	local x = f32(glyph.srcX)
	local x2 = f32(glyph.srcX + glyph.width)
	local y = f32(glyph.srcY)
	local y2 = f32(glyph.srcY + glyph.height)

	-- Shift glyph for left and top edge stripped whitespace. Clip glyph for right and bottom edge stripped whitespace.
	-- Note if the font region has padding, whitespace stripping must not be used.
	if offsetX > 0 then
		x = f32(x - offsetX)
		if x < 0 then
			glyph.width = Num.toInt(f32(glyph.width + x))
			glyph.xoffset = Num.toInt(f32(glyph.xoffset - x))
			x = 0
		end
		x2 = f32(x2 - offsetX)
		if x2 > regionWidth then
			glyph.width = Num.toInt(f32(glyph.width - f32(x2 - regionWidth)))
			x2 = regionWidth
		end
	end
	if offsetY > 0 then
		y = f32(y - offsetY)
		if y < 0 then
			glyph.height = Num.toInt(f32(glyph.height + y))
			if glyph.height < 0 then
				glyph.height = 0
			end
			y = 0
		end
		y2 = f32(y2 - offsetY)
		if y2 > regionHeight then
			local amount = f32(y2 - regionHeight)
			glyph.height = Num.toInt(f32(glyph.height - amount))
			glyph.yoffset = Num.toInt(f32(glyph.yoffset + amount))
			y2 = regionHeight
		end
	end

	glyph.u = f32(u + f32(x * invTexWidth))
	glyph.u2 = f32(u + f32(x2 * invTexWidth))
	if self.flipped then
		glyph.v = f32(v + f32(y * invTexHeight))
		glyph.v2 = f32(v + f32(y2 * invTexHeight))
	else
		glyph.v2 = f32(v + f32(y * invTexHeight))
		glyph.v = f32(v + f32(y2 * invTexHeight))
	end
end

-- Sets the line height, which is the distance from one line of text to the next.
function FontData.setLineHeight(self: FontData, height: number)
	self.lineHeight = f32(height * self.scaleY)
	self.down = if self.flipped then self.lineHeight else -self.lineHeight
end

function FontData.setGlyph(self: FontData, ch: number, glyph: Glyph)
	local index = rshift(ch, LOG2_PAGE_SIZE) + 1
	if index > PAGES then
		error(`ArrayIndexOutOfBoundsException: {index - 1}`, 0)
	end
	local page = self.glyphs[index]
	if page == nil then
		page = {}
		self.glyphs[index] = page
	end
	page[band(ch, PAGE_SIZE - 1) + 1] = glyph
end

function FontData.getFirstGlyph(self: FontData): Glyph
	for page = 1, PAGES do
		for i = 1, if self.glyphs[page] ~= nil then PAGE_SIZE else 0 do
			local glyph = self.glyphs[page][i]
			if glyph == nil or glyph.height == 0 or glyph.width == 0 then
				continue
			end
			return glyph
		end
	end
	return error("ArcRuntimeException: No glyphs found.", 0)
end

-- Returns true if the font has the glyph, or if the font has a missingGlyph.
function FontData.hasGlyph(self: FontData, ch: number): boolean
	if self.missingGlyph ~= nil then
		return true
	end
	return self:getGlyph(ch) ~= nil
end

-- Returns the glyph for the specified character, or nil if no such glyph exists. Note that getGlyphs should be be used to
-- shape a string of characters into a list of glyphs.
function FontData.getGlyph(self: FontData, ch: number): Glyph?
	local page = self.glyphs[rshift(ch, LOG2_PAGE_SIZE) + 1]
	if page ~= nil then
		return page[band(ch, PAGE_SIZE - 1) + 1]
	end
	return nil
end

-- Using the specified string, populates the glyphs and positions of the specified glyph run.
-- str: Characters to convert to glyphs. Will not contain newline or color tags. May contain "[[" for an escaped left square
-- bracket. A GlyphLayout passes a buffer of UTF-16 units.
-- lastGlyph: The glyph immediately before this run, or nil if this is run is the first on a line of text.
function FontData.getGlyphs(self: FontData, run: any, str: any, start: number, stop: number, lastGlyph: Glyph?)
	local units = chars(str)
	local markupEnabled = self.markupEnabled
	local scaleX = self.scaleX
	local missingGlyph = self.missingGlyph
	local glyphs = run.glyphs
	local xAdvances = run.xAdvances

	-- Guess at number of glyphs needed.
	glyphs:ensureCapacity(stop - start)
	xAdvances:ensureCapacity(stop - start + 1)

	while start < stop do
		local ch = buffer.readu16(units, start * 2)
		start += 1
		local glyph = self:getGlyph(ch)
		if glyph == nil then
			if missingGlyph == nil then
				continue
			end
			glyph = missingGlyph
		end

		glyphs:add(glyph)

		if lastGlyph == nil then -- First glyph on line, adjust the position so it isn't drawn left of 0.
			xAdvances:add(
				if (glyph :: any).fixedWidth then 0 else f32(f32((0 - (glyph :: any).xoffset) * scaleX) - self.padLeft)
			)
		else
			xAdvances:add(f32((lastGlyph.xadvance + lastGlyph:getKerning(ch)) * scaleX))
		end
		lastGlyph = glyph

		-- "[[" is an escaped left square bracket, skip second character.
		if
			markupEnabled
			and ch == LEFT_BRACKET
			and start < stop
			and buffer.readu16(units, start * 2) == LEFT_BRACKET
		then
			start += 1
		end
	end
	if lastGlyph ~= nil then
		local lastGlyphWidth = if lastGlyph.fixedWidth
			then f32(lastGlyph.xadvance * scaleX)
			else f32(f32((lastGlyph.width + lastGlyph.xoffset) * scaleX) - self.padRight)
		xAdvances:add(lastGlyphWidth)
	end
end

-- Returns the first valid glyph index to use to wrap to the next line, starting at the specified start index and
-- (typically) moving toward the beginning of the glyphs array.
function FontData.getWrapIndex(self: FontData, glyphs: any, start: number): number
	local i = start - 1
	if self:isWhitespace(band(glyphs:get(i).id, CHAR_MAX)) then
		return i
	end
	while i > 0 do
		if not self:isWhitespace(band(glyphs:get(i).id, CHAR_MAX)) then
			break
		end
		i -= 1
	end
	while i > 0 do
		local ch = band(glyphs:get(i).id, CHAR_MAX)
		if self:isWhitespace(ch) or self:isBreakChar(ch) then
			return i + 1
		end
		i -= 1
	end
	return 0
end

function FontData.isBreakChar(self: FontData, c: number): boolean
	if self.breakChars == nil then
		return false
	end
	for _, br in self.breakChars do
		if c == br then
			return true
		end
	end
	return false
end

-- \n, \r, \t or a space.
function FontData.isWhitespace(_self: FontData, c: number): boolean
	return c == 10 or c == 13 or c == 9 or c == SPACE
end

-- Returns the image path for the texture page at the given index (the "id" in the BMFont file).
function FontData.getImagePath(self: FontData, index: number): string
	return self.imagePaths[index + 1]
end

function FontData.getImagePaths(self: FontData): { string }
	return self.imagePaths
end

function FontData.getFontFile(self: FontData): any
	return self.fontFile
end

-- setScale(scaleX, scaleY): scales the font by the specified amounts on both axes. setScale(scaleXY): by the same.
--
-- Note that smoother scaling can be achieved if the texture backing the Font is using TextureFilter.linear. The default is
-- nearest, so use a Font constructor that takes a TextureRegion.
function FontData.setScale(self: FontData, scaleX: number, scaleXY: number?)
	local scaleY = scaleXY or scaleX
	if scaleX == 0 then
		error("IllegalArgumentException: scaleX cannot be 0.", 0)
	end
	if scaleY == 0 then
		error("IllegalArgumentException: scaleY cannot be 0.", 0)
	end
	local x = f32(scaleX / self.scaleX)
	local y = f32(scaleY / self.scaleY)
	self.lineHeight = f32(self.lineHeight * y)
	self.spaceXadvance = f32(self.spaceXadvance * x)
	self.xHeight = f32(self.xHeight * y)
	self.capHeight = f32(self.capHeight * y)
	self.ascent = f32(self.ascent * y)
	self.descent = f32(self.descent * y)
	self.down = f32(self.down * y)
	self.padLeft = f32(self.padLeft * x)
	self.padRight = f32(self.padRight * x)
	self.padTop = f32(self.padTop * y)
	self.padBottom = f32(self.padBottom * y)
	self.scaleX = scaleX
	self.scaleY = scaleY
end

-- Sets the font's scale relative to the current scale.
function FontData.scale(self: FontData, amount: number)
	self:setScale(f32(self.scaleX + amount), f32(self.scaleY + amount))
end

local Font = {}
Font.__index = Font
Font.Glyph = Glyph
Font.FontData = FontData

export type Font = any

-- Loads a page's image.
local function loadRegion(file: any): any
	return notPorted(`the image {file:toString()}, which needs Pixmap`)
end

-- From data and a Seq of regions, a region or nil. If there are no regions, the image path(s) will be read from the
-- FontData. The dispose() method will not dispose the texture of the region(s) if they are given.
local function build(self: any, data: FontData, pageRegions: any, integer: boolean)
	self.flipped = data.flipped
	self.data = data
	self.integer = integer

	if pageRegions ~= nil and not Seq.instanceOf(pageRegions) then
		pageRegions = Seq.with(pageRegions)
	end
	if pageRegions == nil or pageRegions.size == 0 then
		if data.imagePaths == nil then
			error("IllegalArgumentException: If no regions are specified, the font data must have an images path.", 0)
		end

		-- Load each path.
		self.regions = Seq.new(#data.imagePaths)
		for _, path in data.imagePaths do
			local file = if data.fontFile == nil
				then Core.files:internal(path)
				else Core.files:get(path, data.fontFile:type())
			self.regions:add(loadRegion(file))
		end
		self.ownsTextureField = true
	else
		self.regions = pageRegions
		self.ownsTextureField = false
	end

	self.cache = self:newFontCache()

	self:load(data)
end

-- By data:
-- - (data, regions, integer): a Font of a FontData and a Seq of regions, one a page, or one region.
-- By a BMFont file:
-- - (fontFile), (fontFile, flip): its image file name is read from it, and loaded from the same directory. If flip is true,
--   the glyphs will be flipped for use with a perspective where 0,0 is the upper left corner.
-- - (fontFile, region, flip): glyphs relative to the region, its lower left corner (ie, the region should not be flipped).
-- - (fontFile, imageFile, flip, integer): the specified image, whatever the font file says.
-- integer: If true, rendering positions will be at integer values to avoid filtering artifacts. A file's Font is so unless
-- it says otherwise.
function Font.construct(self: any, from: any, a: any, b: boolean?, c: boolean?)
	if FontData.instanceOf(from) then
		build(self, from, a, b == true)
	elseif type(a) == "boolean" then
		build(self, FontData.new(from, a), nil, true)
	elseif a == nil or TextureRegion.instanceOf(a) then
		build(self, FontData.new(from, b == true), a, true)
	else
		local data = FontData.new(from, b == true)
		build(self, data, loadRegion(a), c ~= false)
		self.ownsTextureField = true
	end
end

function Font.new(from: any, a: any, b: boolean?, c: boolean?): Font
	local self = setmetatable({}, Font)
	Font.construct(self, from, a, b, c)
	return self
end

function Font.instanceOf(x: any): boolean
	return Obj.instanceOf(x, Font)
end

-- The first place of the char ch in text, from start, or its length.
function Font.indexOf(text: any, ch: number, start: number): number
	local units, n = chars(text)
	while start < n do
		if buffer.readu16(units, start * 2) == ch then
			return start
		end
		start += 1
	end
	return n
end

function Font.load(self: Font, data: FontData)
	local regions = self.regions
	for page = 1, PAGES do
		local glyphs = data.glyphs[page]
		if glyphs == nil then
			continue
		end
		for i = 1, PAGE_SIZE do
			local glyph = glyphs[i]
			if glyph ~= nil then
				data:setGlyphRegion(glyph, regions:get(glyph.page))
			end
		end
	end
	if data.missingGlyph ~= nil then
		data:setGlyphRegion(data.missingGlyph, regions:get(data.missingGlyph.page))
	end
end

-- Draws text at the specified position, as FontCache.addText takes it: draw(str, x, y), draw(str, x, y, targetWidth,
-- halign, wrap), draw(str, x, y, start, end, targetWidth, halign, wrap, truncate), and draw(layout, x, y), which returns
-- nothing. The font's own: draw(str, x, y, halign), and draw(str, x, y, color, scale, integer, halign).
function Font.draw(
	self: Font,
	str: any,
	x: number,
	y: number,
	a: any,
	b: any,
	c: any,
	halign: number?,
	wrap: boolean?,
	truncate: string?
): any
	if type(a) == "table" then
		local data = self:getData()
		local pscale = data.scaleX
		local pint = self:usesIntegerPositions()
		self:setColor(a)
		data:setScale(b)
		self:setUseIntegerPositions(c)
		local result = self:draw(str, x, y, 0, halign, false)
		data:setScale(pscale)
		self:setUseIntegerPositions(pint)
		self:setColor(Color.white)
		return result
	elseif a ~= nil and b == nil then
		return self:draw(str, x, y, 0, a, false)
	end
	local cache = self.cache
	cache:clear()
	local layout = cache:addText(str, x, y, a, b, c, halign, wrap, truncate)
	cache:draw()
	return layout
end

-- Returns the color of text drawn with this font.
function Font.getColor(self: Font): any
	return self.cache:getColor()
end

-- setColor(color), setColor(r, g, b, a): a convenience method for setting the font color. The color can also be set by
-- modifying getColor().
function Font.setColor(self: Font, r: any, g: number?, b: number?, a: number?)
	if g == nil then
		self.cache:getColor():set(r)
	else
		self.cache:getColor():set(r, g, b, a)
	end
end

function Font.getScaleX(self: Font): number
	return self.data.scaleX
end

function Font.getScaleY(self: Font): number
	return self.data.scaleY
end

-- getRegion(): the first texture region. This is included for backwards compatibility, and for convenience since most fonts
-- only use one texture page. For multi-page fonts, use getRegions(). getRegion(index): the texture page at the given index.
function Font.getRegion(self: Font, index: number?): any
	return if index == nil then self.regions:first() else self.regions:get(index)
end

-- Returns the Seq of TextureRegions that represents each texture page of glyphs. Modifying it may produce undesirable
-- results.
function Font.getRegions(self: Font): any
	return self.regions
end

-- Returns the line height, which is the distance from one line of text to the next.
function Font.getLineHeight(self: Font): number
	return self.data.lineHeight
end

-- Returns the x-advance of the space character.
function Font.getSpaceXadvance(self: Font): number
	return self.data.spaceXadvance
end

-- Returns the x-height, which is the distance from the top of most lowercase characters to the baseline.
function Font.getXHeight(self: Font): number
	return self.data.xHeight
end

-- Returns the cap height, which is the distance from the top of most uppercase characters to the baseline. Since the
-- drawing position is the cap height of the first line, the cap height can be used to get the location of the baseline.
function Font.getCapHeight(self: Font): number
	return self.data.capHeight
end

-- Returns the ascent, which is the distance from the cap height to the top of the tallest glyph.
function Font.getAscent(self: Font): number
	return self.data.ascent
end

-- Returns the descent, which is the distance from the bottom of the glyph that extends the lowest to the baseline. This
-- number is negative.
function Font.getDescent(self: Font): number
	return self.data.descent
end

-- Returns true if this Font has been flipped for use with a y-down coordinate system.
function Font.isFlipped(self: Font): boolean
	return self.flipped
end

-- Disposes the texture used by this Font's region IF this Font created the texture.
function Font.dispose(self: Font)
	if self.ownsTextureField then
		for _, region in self.regions do
			region.texture:dispose()
		end
	end
end

function Font.isDisposed(self: Font): boolean
	if self.ownsTextureField then
		-- It's a fair assumption to say that if one region is disposed, the whole font is disposed.
		return self.regions:containsBoolf(function(t: any): boolean
			return t.texture:isDisposed()
		end)
	end
	return false
end

-- Makes the specified glyphs fixed width. This can be useful to make the numbers in a font fixed width. Eg, when
-- horizontally centering a score or loading percentage text, it will not jump around as different numbers are shown.
function Font.setFixedWidthGlyphs(self: Font, glyphs: any)
	local data = self.data
	local units, n = chars(glyphs)
	local maxAdvance = 0
	for index = 0, n - 1 do
		local g = data:getGlyph(buffer.readu16(units, index * 2))
		if g ~= nil and g.xadvance > maxAdvance then
			maxAdvance = g.xadvance
		end
	end
	for index = 0, n - 1 do
		local g = data:getGlyph(buffer.readu16(units, index * 2))
		if g == nil then
			continue
		end
		g.xoffset += Num.idiv(maxAdvance - g.xadvance, 2)
		g.xadvance = maxAdvance
		g.kerning = nil
		g.fixedWidth = true
	end
end

-- Specifies whether to use integer positions. Default is to use them so filtering doesn't kick in as badly.
function Font.setUseIntegerPositions(self: Font, integer: boolean)
	self.integer = integer
	self.cache:setUseIntegerPositions(integer)
end

-- Checks whether this font uses integer positions for drawing.
function Font.usesIntegerPositions(self: Font): boolean
	return self.integer
end

-- For expert usage -- returns the FontCache used by this font, for rendering to a sprite batch. This can be used, for
-- example, to manipulate glyph colors within a specific index.
function Font.getCache(self: Font): any
	return self.cache
end

-- Gets the underlying FontData for this Font.
function Font.getData(self: Font): FontData
	return self.data
end

-- Whether the texture is owned by the font, font disposes the texture itself if true.
function Font.ownsTexture(self: Font): boolean
	return self.ownsTextureField
end

-- Sets whether the font owns the texture. In case it does, the font will also dispose of the texture when dispose() is
-- called. Use with care!
function Font.setOwnsTexture(self: Font, ownsTexture: boolean)
	self.ownsTextureField = ownsTexture
end

-- Creates a new FontCache for this font. Using this method allows the font to provide the FontCache implementation to
-- customize rendering.
--
-- Note this method is called by the Font constructors. If a subclass overrides this method, it will be called before the
-- subclass constructors.
function Font.newFontCache(self: Font): any
	-- Required here, since FontCache's module needs GlyphLayout's, which needs this one's.
	return (require :: any)("./FontCache").new(self, self.integer)
end

function Font.toString(self: Font): string
	if self.data.fontFile ~= nil then
		return self.data.fontFile:nameWithoutExtension()
	end
	return string.format("arc.graphics.g2d.Font@%x", Obj.identityHashCode(self) % 4294967296)
end

-- Adds a fallback font. If this font is missing characters, the fallback will be used instead.
-- This is experimental, and only tested and functional for freetype fonts using a single shared page. Expect immediate
-- crashes in other scenarios!
function Font.addFallback(self: Font, other: Font)
	self.data:addFallback(other.data)
end

-- Not upstream's: a text's UTF-16 units, for GlyphLayout.
Font.chars = chars

Class.define(Font, {
	name = "arc.graphics.g2d.Font",
	kind = "class",
	interfaces = { "arc.util.Disposable" },
	opaque = true,
})

return table.freeze(Font) :: any
