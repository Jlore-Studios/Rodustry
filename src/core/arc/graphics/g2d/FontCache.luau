--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/g2d/FontCache.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads dispatch on arguments.

-- Caches glyph geometry for a Font, providing a fast way to render static text. This saves needing to compute the glyph
-- geometry each frame.
-- @author Nathan Sweet
-- @author davebaol
-- @author Alexander Dorokhov
--
-- A page's vertices are a Luau array, as Draw.vert takes them, whose length is Java's: a glyph is 24 numbers.
local Align = require("../../util/Align")
local Class = require("../../../java/Class")
local Color = require("../Color")
local Draw = require("./Draw")
local GlyphLayout = require("./GlyphLayout")
local IntSeq = require("../../struct/IntSeq")
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Pools = require("../../util/pooling/Pools")
local Seq = require("../../struct/Seq")

local band, bor, lshift = bit32.band, bit32.bor, bit32.lshift
local f32, toInt = Num.f32, Num.toInt

local tempColor = Color.new(1, 1, 1, 1)

local FontCache = {}
FontCache.__index = FontCache

export type FontCache = any

-- Sets the color of a vertex, whose place in the array counts from 1. Java's array has no room past its end, which a layout
-- that was changed since it was cached runs into.
local function setVertexColor(vertices: { number }, i: number, color: number)
	if i < 1 or i > #vertices then
		error(`ArrayIndexOutOfBoundsException: Index {i - 1} out of bounds for length {#vertices}`, 0)
	end
	vertices[i] = color
end

-- (float)Math.round(float).
local function round(x: number): number
	return f32(toInt(math.floor(x + 0.5)))
end

function FontCache.construct(self: any, font: any, integer: boolean?)
	self.font = font
	self.layouts = Seq.new()
	self.pooledLayouts = Seq.new()
	self.color = Color.new(1, 1, 1, 1)
	self.integer = if integer == nil then font:usesIntegerPositions() else integer
	self.glyphCount = 0
	self.x, self.y = 0, 0
	self.currentTint = 0

	local pageCount = font.regions.size
	if pageCount == 0 then
		error("IllegalArgumentException: The specified font must contain at least one texture page.", 0)
	end

	-- Vertex data per page, which are there once they have glyphs, so pageCount says how many there are.
	self.pageCount = pageCount
	self.pageVertices = {}
	-- Number of vertex data entries per page.
	self.idx = table.create(pageCount, 0)
	-- For each page, an array with a value for each glyph from that page, where the value is the index of the character in
	-- the full text being cached.
	self.pageGlyphIndices = nil
	if pageCount > 1 then
		-- Contains the indices of the glyph in the cache as they are added.
		self.pageGlyphIndices = {}
		for i = 1, pageCount do
			self.pageGlyphIndices[i] = IntSeq.new()
		end
	end
	-- Used internally to ensure a correct capacity for multi-page font vertex data.
	self.tempGlyphCount = table.create(pageCount, 0)
end

-- integer: If true, rendering positions will be at integer values to avoid filtering artifacts. The font's own, if it is
-- left out.
function FontCache.new(font: any, integer: boolean?): FontCache
	local self = setmetatable({}, FontCache)
	FontCache.construct(self, font, integer)
	return self
end

function FontCache.instanceOf(x: any): boolean
	return Obj.instanceOf(x, FontCache)
end

-- Sets the position of the text, relative to the position when the cached text was created.
function FontCache.setPosition(self: FontCache, x: number, y: number)
	self:translate(f32(x - self.x), f32(y - self.y))
end

-- Sets the position of the text, relative to its current position: the amounts to move the text by.
function FontCache.translate(self: FontCache, xAmount: number, yAmount: number)
	if xAmount == 0 and yAmount == 0 then
		return
	end
	if self.integer then
		xAmount = round(xAmount)
		yAmount = round(yAmount)
	end
	self.x = f32(self.x + xAmount)
	self.y = f32(self.y + yAmount)

	for page = 1, self.pageCount do
		local vertices = self.pageVertices[page]
		for ii = 1, self.idx[page], 6 do
			vertices[ii] = f32(vertices[ii] + xAmount)
			vertices[ii + 1] = f32(vertices[ii + 1] + yAmount)
		end
	end
end

-- Sets the rotation of the text by an angle in degrees, relative to the anchor point given.
function FontCache.setRotation(self: FontCache, angleDeg: number, anchorX: number, anchorY: number)
	if angleDeg == 0 then
		return
	end
	local rad = f32(angleDeg * Mathf.degreesToRadians)
	local cos = f32(math.cos(rad))
	local sin = f32(math.sin(rad))

	for page = 1, self.pageCount do
		local vertices = self.pageVertices[page]
		for ii = 1, self.idx[page], 6 do
			local dx = f32(vertices[ii] - anchorX)
			local dy = f32(vertices[ii + 1] - anchorY)
			vertices[ii] = f32(f32(anchorX + f32(dx * cos)) - f32(dy * sin))
			vertices[ii + 1] = f32(f32(anchorY + f32(dx * sin)) + f32(dy * cos))
		end
	end
end

-- Tints all text currently in the cache. Does not affect subsequently added text.
function FontCache.tint(self: FontCache, tint: any)
	local newTint = tint:toFloatBits()
	if self.currentTint == newTint then
		return
	end
	self.currentTint = newTint

	local tempGlyphCount = self.tempGlyphCount
	for i = 1, #tempGlyphCount do
		tempGlyphCount[i] = 0
	end

	for _, layout in self.layouts do
		for _, run in layout.runs do
			local colorFloat = tempColor:set(run.color):mul(tint):toFloatBits()
			for _, glyph in run.glyphs do
				local page = glyph.page + 1
				local offset = tempGlyphCount[page] * 24 + 3
				tempGlyphCount[page] += 1
				local vertices = self.pageVertices[page]
				for v = 0, 23, 6 do
					setVertexColor(vertices, offset + v, colorFloat)
				end
			end
		end
	end
end

-- Sets the alpha component of all text currently in the cache. Does not affect subsequently added text.
function FontCache.setAlphas(self: FontCache, alpha: number)
	local alphaBits = lshift(toInt(f32(254 * alpha)), 24)
	local prev, newColor = 0, 0
	for page = 1, self.pageCount do
		local vertices = self.pageVertices[page]
		for i = 3, self.idx[page], 6 do
			local c = vertices[i]
			if c == prev and i ~= 3 then
				vertices[i] = newColor
			else
				prev = c
				local rgba = Color.floatToIntColor(c)
				rgba = bor(band(rgba, 0x00FFFFFF), alphaBits)
				newColor = Color.intToFloatColor(rgba)
				vertices[i] = newColor
			end
		end
	end
end

-- setColors(color), a color or its float bits, or setColors(r, g, b, a): sets the color of all text currently in the cache.
-- Does not affect subsequently added text.
-- setColors(color, start, end): sets the color of the specified characters. This may only be called after setText and is
-- reset every time setText is called.
function FontCache.setColors(self: FontCache, color: any, g: number?, b: number?, a: number?)
	if type(color) ~= "number" then
		color = color:toFloatBits()
	elseif a ~= nil then
		color = Color.intToFloatColor(
			bor(
				lshift(toInt(f32(255 * a)), 24),
				lshift(toInt(f32(255 * (b :: number))), 16),
				lshift(toInt(f32(255 * (g :: number))), 8),
				toInt(f32(255 * color))
			)
		)
		g, b = nil, nil
	end
	if g == nil then
		for page = 1, self.pageCount do
			local vertices = self.pageVertices[page]
			for i = 3, self.idx[page], 6 do
				vertices[i] = color
			end
		end
		return
	end

	local start, stop = g, b :: number
	if self.pageCount == 1 then -- One page.
		local vertices = self.pageVertices[1]
		for i = start * 24 + 3, stop * 24, 6 do
			setVertexColor(vertices, i, color)
		end
		return
	end

	for page = 1, self.pageCount do
		local vertices = self.pageVertices[page]
		local glyphIndices = self.pageGlyphIndices[page]
		-- Loop through the indices and determine whether the glyph is inside begin/end.
		for j = 0, glyphIndices.size - 1 do
			local glyphIndex = glyphIndices:get(j)

			-- Break early if the glyph is out of bounds.
			if glyphIndex >= stop then
				break
			end

			-- If inside start and end, change its colour.
			if glyphIndex >= start then
				for off = 0, 23, 6 do
					vertices[off + (j * 24 + 3)] = color
				end
			end
		end
	end
end

-- Returns the color used for subsequently added text. Modifying the color affects text subsequently added to the cache, but
-- does not affect existing text currently in the cache.
function FontCache.getColor(self: FontCache): any
	return self.color
end

-- setColor(color), setColor(r, g, b, a): a convenience method for setting the cache color. The color can also be set by
-- modifying getColor().
function FontCache.setColor(self: FontCache, r: any, g: number?, b: number?, a: number?)
	if g == nil then
		self.color:set(r)
	else
		self.color:set(r, g, b, a)
	end
end

-- draw(). draw(alphaModulation): with the cache's color, its alpha times that. draw(start, end): the characters between.
function FontCache.draw(self: FontCache, a: number?, stop: number?)
	if stop == nil then
		if a ~= nil and a ~= 1 then
			local color = self:getColor()
			local oldAlpha = color.a
			color.a = f32(color.a * a)
			self:setColors(color)
			self:draw()
			color.a = oldAlpha
			self:setColors(color)
			return
		end
		local regions = self.font:getRegions()
		for page = 1, self.pageCount do
			if self.idx[page] > 0 then -- ignore if this texture has no glyphs
				Draw.vert(regions:get(page - 1).texture, self.pageVertices[page], 0, self.idx[page])
			end
		end
		return
	end

	local start = a :: number
	if self.pageCount == 1 then -- 1 page.
		Draw.vert(self.font:getRegion().texture, self.pageVertices[1], start * 24, (stop - start) * 24)
		return
	end

	-- Determine vertex offset and count to render for each page. Some pages might not need to be rendered at all.
	local regions = self.font:getRegions()
	for page = 1, self.pageCount do
		local offset, count = -1, 0

		-- For each set of glyph indices, determine where to begin within the start/end bounds.
		local glyphIndices = self.pageGlyphIndices[page]
		for ii = 0, glyphIndices.size - 1 do
			local glyphIndex = glyphIndices:get(ii)

			-- Break early if the glyph is out of bounds.
			if glyphIndex >= stop then
				break
			end

			-- Determine if this glyph is within bounds. Use the first match of that for the offset.
			if offset == -1 and glyphIndex >= start then
				offset = ii
			end

			-- Determine the vertex count by counting glyphs within bounds.
			if glyphIndex >= start then
				count += 1
			end
		end

		-- Page doesn't need to be rendered.
		if offset == -1 or count == 0 then
			continue
		end

		-- Render the page vertex data with the offset and count.
		Draw.vert(regions:get(page - 1).texture, self.pageVertices[page], offset * 24, count * 24)
	end
end

-- Removes all glyphs in the cache.
function FontCache.clear(self: FontCache)
	self.x = 0
	self.y = 0
	Pools.freeAll(self.pooledLayouts, true)
	self.pooledLayouts:clear()
	self.layouts:clear()
	for page = 1, #self.idx do
		if self.pageGlyphIndices ~= nil then
			self.pageGlyphIndices[page]:clear()
		end
		self.idx[page] = 0
	end
end

local function requirePageGlyphs(self: FontCache, page: number, glyphCount: number)
	-- An IntSeq here grows as it's added to, so pageGlyphIndices needs no room made.
	local vertexCount = self.idx[page] + glyphCount * 24
	local vertices = self.pageVertices[page]
	if vertices == nil then
		self.pageVertices[page] = table.create(vertexCount, 0)
	elseif #vertices < vertexCount then
		self.pageVertices[page] = table.move(vertices, 1, self.idx[page], 1, table.create(vertexCount, 0))
	end
end

local function requireGlyphs(self: FontCache, layout: any)
	if self.pageCount == 1 then
		-- Simpler counting if we just have one page.
		local newGlyphCount = 0
		for _, run in layout.runs do
			newGlyphCount += run.glyphs.size
		end
		requirePageGlyphs(self, 1, newGlyphCount)
	else
		local tempGlyphCount = self.tempGlyphCount
		for i = 1, #tempGlyphCount do
			tempGlyphCount[i] = 0
		end
		-- Determine # of glyphs in each page.
		for _, run in layout.runs do
			for _, glyph in run.glyphs do
				tempGlyphCount[glyph.page + 1] += 1
			end
		end
		-- Require that many for each page.
		for i = 1, #tempGlyphCount do
			requirePageGlyphs(self, i, tempGlyphCount[i])
		end
	end
end

local function addGlyph(self: FontCache, glyph: any, x: number, y: number, color: number)
	local data = self.font.data
	local scaleX, scaleY = data.scaleX, data.scaleY
	x = f32(x + f32(glyph.xoffset * scaleX))
	y = f32(y + f32(glyph.yoffset * scaleY))
	local width, height = f32(glyph.width * scaleX), f32(glyph.height * scaleY)
	local u, u2, v, v2 = glyph.u, glyph.u2, glyph.v, glyph.v2

	if self.integer then
		x = round(x)
		y = round(y)
		width = round(width)
		height = round(height)
	end
	local x2, y2 = f32(x + width), f32(y + height)

	local page = glyph.page + 1
	local idx = self.idx[page]
	self.idx[page] += 24

	if self.pageGlyphIndices ~= nil then
		self.pageGlyphIndices[page]:add(self.glyphCount)
		self.glyphCount += 1
	end

	-- The sixth of each corner, its mix color, stays 0.
	local vertices = self.pageVertices[page]
	vertices[idx + 1] = x
	vertices[idx + 2] = y
	vertices[idx + 3] = color
	vertices[idx + 4] = u
	vertices[idx + 5] = v

	vertices[idx + 7] = x
	vertices[idx + 8] = y2
	vertices[idx + 9] = color
	vertices[idx + 10] = u
	vertices[idx + 11] = v2

	vertices[idx + 13] = x2
	vertices[idx + 14] = y2
	vertices[idx + 15] = color
	vertices[idx + 16] = u2
	vertices[idx + 17] = v2

	vertices[idx + 19] = x2
	vertices[idx + 20] = y
	vertices[idx + 21] = color
	vertices[idx + 22] = u2
	vertices[idx + 23] = v
end

local function addToCache(self: FontCache, layout: any, x: number, y: number)
	-- Check if the number of font pages has changed.
	local pageCount = self.font.regions.size
	if self.pageCount < pageCount then
		self.pageCount = pageCount
		if self.pageGlyphIndices == nil then
			self.pageGlyphIndices = {}
		end
		for i = 1, pageCount do
			self.idx[i] = self.idx[i] or 0
			self.pageGlyphIndices[i] = self.pageGlyphIndices[i] or IntSeq.new()
		end
		self.tempGlyphCount = table.create(pageCount, 0)
	end

	self.layouts:add(layout)
	requireGlyphs(self, layout)
	for _, run in layout.runs do
		local xAdvances = run.xAdvances
		local color = run.color:toFloatBits()
		local gx, gy = f32(x + run.x), f32(y + run.y)
		for ii, glyph in run.glyphs do
			gx = f32(gx + xAdvances:get(ii))
			addGlyph(self, glyph, gx, gy, color)
		end
	end

	self.currentTint = Color.whiteFloatBits -- Cached glyphs have changed, reset the current tint.
end

-- Clears any cached glyphs and adds glyphs for the specified text: what addText takes, and returns.
function FontCache.setText(self: FontCache, str: any, x: number, y: number, ...: any): any
	self:clear()
	return self:addText(str, x, y, ...)
end

-- Adds glyphs for the the specified text: addText(str, x, y), addText(str, x, y, targetWidth, halign, wrap) and
-- addText(str, x, y, start, end, targetWidth, halign, wrap, truncate). addText(layout, x, y) adds the specified glyphs.
--
-- x: The x position for the left most character.
-- y: The y position for the top of most capital letters in the font (its FontData's capHeight).
-- start: The first character of the string to draw.
-- end: The last character of the string to draw (exclusive).
-- targetWidth: The width of the area the text will be drawn, for wrapping or truncation.
-- halign: Horizontal alignment of the text, see Align.
-- wrap: If true, the text will be wrapped within targetWidth.
-- truncate: If not nil, the text will be truncated within targetWidth with this string appended. May be an empty string.
-- Returns the glyph layout for the cached string (the layout's height is the distance from y to the baseline).
function FontCache.addText(
	self: FontCache,
	str: any,
	x: number,
	y: number,
	a: number?,
	b: number?,
	c: any,
	halign: number?,
	wrap: boolean?,
	truncate: string?
): any
	if GlyphLayout.instanceOf(str) then
		addToCache(self, str, x, f32(y + self.font.data.ascent))
		return nil
	end
	local font = self.font
	local layout = Pools.obtain(GlyphLayout, GlyphLayout.new :: any)
	self.pooledLayouts:add(layout)
	if a == nil then
		layout:setText(font, str, self.color, 0, Align.left, false)
	elseif halign == nil then
		layout:setText(font, str, self.color, a, b, c)
	else
		layout:setText(font, str, a, b, self.color, c, halign, wrap, truncate)
	end
	self:addText(layout, x, y)
	return layout
end

-- Returns the x position of the cached string, relative to the position when the string was cached.
function FontCache.getX(self: FontCache): number
	return self.x
end

-- Returns the y position of the cached string, relative to the position when the string was cached.
function FontCache.getY(self: FontCache): number
	return self.y
end

function FontCache.getFont(self: FontCache): any
	return self.font
end

-- Specifies whether to use integer positions or not. Default is to use them so filtering doesn't kick in as badly.
function FontCache.setUseIntegerPositions(self: FontCache, use: boolean)
	self.integer = use
end

-- Whether this font uses integer positions for drawing.
function FontCache.usesIntegerPositions(self: FontCache): boolean
	return self.integer
end

-- A page's vertices, the first's if page is left out. nil if it never had a glyph.
function FontCache.getVertices(self: FontCache, page: number?): { number }?
	return self.pageVertices[(page or 0) + 1]
end

function FontCache.getVertexCount(self: FontCache, page: number): number
	return self.idx[page + 1]
end

function FontCache.getLayouts(self: FontCache): any
	return self.layouts
end

Class.define(FontCache, { name = "arc.graphics.g2d.FontCache", kind = "class", opaque = true })

return table.freeze(FontCache) :: any
