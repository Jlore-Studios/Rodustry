--!strict
-- Rodustry: original file (GPL-3.0).
-- Fonts whose letters the host draws, with a font of its own, in place of the ones upstream makes with FreeType from files
-- that aren't shipped (LICENSES.md). The host says how large each character is, so the game lays text out by that, and
-- draws the characters itself: they come in the draw list as quads, each on the font's page, and find(source, uv) says
-- which character or image a quad shows.
--
--   Fonts.generator = HostFonts.generator({ ["fonts/font.woff"] = face, ... })
--
-- A page has no pixels. It is a grid of cells: one for each character a font can have, by its number, and below them one
-- for each image of the interface that Fonts.mergeFontAtlas puts there, so that content icons can stand in a text.
--
-- What a quad covers is the character's box: from the font's ascender down to its descender, as wide as the character
-- moves the next one. The host draws the character in the box, in the quad's color, with the border and shadow that
-- page.font.parameter asks for around it (Fonts.FontParameter), which upstream's glyphs have in their images.
local Font = require("../core/arc/graphics/g2d/Font")
local Num = require("../core/java/Num")
local Texture = require("../core/arc/graphics/Texture")
local TextureRegion = require("../core/arc/graphics/g2d/TextureRegion")

local f32, toInt = Num.f32, Num.toInt
local FontData = Font.FontData

-- A font as the host has it. Every length is in pixels, for the font at the size asked.
export type Face = {
	-- From the baseline up to the top of a line, and down to its bottom, which is negative; from a line to the next; and
	-- how tall an x and an M are.
	metrics: (
		size: number
	) -> {
		ascender: number,
		descender: number,
		height: number,
		xHeight: number,
		capHeight: number,
	},
	-- How far a character moves the next one. Nil if the font doesn't have it. 0 asks for what stands in for those.
	advance: (code: number, size: number) -> number?,
	-- How much closer than that two characters stand (negative) or further apart.
	kerning: ((first: number, second: number, size: number) -> number)?,
}

local HostFonts = {}

-- The side of a cell, in pixels, and how many are in a row. The first ROWS rows are the characters', the next the images'.
local CELL = 128
local COLUMNS = 256
local ROWS = 256

-- The images on every page: the regions they are of, by cell from 1, and their cells.
local images: { any } = {}
local cells: { [any]: number } = {}

-- Where a cell shows something of a size: that part of it, or all of it for something larger.
local function part(width: number, height: number): (number, number)
	local scale = math.min(1, CELL / math.max(width, height, 1))
	return width * scale, height * scale
end

-- page:pack(region): a place on the page for a region of an atlas, as large as it.
local function pack(page: any, region: any): any
	local cell = cells[region]
	if cell == nil then
		table.insert(images, region)
		cell = #images - 1
		cells[region] = cell
	end
	local width, height = part(region.width, region.height)
	local x, y = cell % COLUMNS * CELL, (ROWS + cell // COLUMNS) * CELL
	local packed = TextureRegion.new(page)
	packed:set(
		f32(x / page.width),
		f32(y / page.height),
		f32((x + width) / page.width),
		f32((y + height) / page.height)
	)
	packed.width, packed.height = region.width, region.height
	return packed
end

local HostFontData: any = setmetatable({}, FontData :: any)
HostFontData.__index = HostFontData

-- FreeTypeFontData.setOverride: a font whose glyphs come before this one's, where it has them.
function HostFontData.setOverride(self: any, override: any)
	self.override = override
	override.capHeight = self.capHeight
end

function HostFontData.addFallback(self: any, data: any)
	if data ~= self then
		table.insert(self.fallback, data)
	end
end

-- FreeTypeFontGenerator.createGlyph.
local function create(self: any, ch: number): any
	local parameter = self.parameter
	local advance = self.face.advance(ch, parameter.size)
	if advance == nil then
		return nil
	end
	local glyph: any = Font.Glyph.new()
	glyph.id = ch
	glyph.width = toInt(math.ceil(advance))
	glyph.height = self.boxHeight
	glyph.xoffset = 0
	glyph.yoffset = -self.boxHeight
	glyph.xadvance = toInt(math.floor(advance + 0.5)) + toInt(parameter.borderWidth) + parameter.spaceX
	glyph.page = 0
	glyph.srcX = ch % COLUMNS * CELL
	glyph.srcY = ch // COLUMNS * CELL
	local page = self.page
	local width, height = part(glyph.width, glyph.height)
	glyph.u = f32(glyph.srcX / page.width)
	glyph.u2 = f32((glyph.srcX + width) / page.width)
	glyph.v2 = f32(glyph.srcY / page.height)
	glyph.v = f32((glyph.srcY + height) / page.height)
	return glyph
end

-- FreeTypeFontData.getGlyph: a glyph is made when it is first asked for.
function HostFontData.getGlyph(self: any, ch: number): any
	local override = self.override
	if override ~= nil then
		local result = override:getGlyph(ch)
		if result ~= override.missingGlyph then
			self:setGlyph(ch, result)
			return result
		end
	end

	local glyph = FontData.getGlyph(self, ch)
	if glyph ~= nil then
		return glyph
	end
	glyph = create(self, ch)
	if glyph == nil then
		for _, other in self.fallback do
			local result = other:getGlyph(ch)
			if result ~= other.missingGlyph then
				self:setGlyph(ch, result)
				return result
			end
		end
		return self.missingGlyph
	end
	self:setGlyph(ch, glyph)
	table.insert(self.made, glyph)

	local kerning, size = self.face.kerning, self.parameter.size
	if kerning ~= nil then
		for _, other in self.made do
			local after = toInt(kerning(ch, other.id, size))
			if after ~= 0 then
				glyph:setKerning(other.id, after)
			end
			local before = toInt(kerning(other.id, ch, size))
			if before ~= 0 then
				other:setKerning(ch, before)
			end
		end
	end
	return glyph
end

-- FreeTypeFontGenerator.generateFont and generateData. file: the name upstream's font file has, which the page notes.
function HostFonts.new(file: string, face: Face, parameter: any): any
	local metrics = face.metrics(parameter.size)
	local page: any = Texture.new(file, COLUMNS * CELL, 2 * ROWS * CELL)
	page:setFilter(parameter.minFilter, parameter.magFilter)
	page.font = { file = file, face = face, parameter = parameter }
	page.pack = pack

	local ascender = toInt(math.ceil(metrics.ascender))
	local descender = toInt(math.floor(metrics.descender))
	local data: any = setmetatable({}, HostFontData)
	FontData.construct(data, nil)
	data.face = face
	data.parameter = parameter
	data.page = page
	data.fallback = {}
	data.made = {}
	data.boxHeight = ascender - descender
	data.descent = descender
	data.lineHeight = toInt(math.ceil(metrics.height))
	local space = face.advance(32, parameter.size) or face.advance(string.byte("l"), parameter.size)
	data.spaceXadvance = if space == nil then parameter.size else toInt(math.floor(space + 0.5))
	data.xHeight = toInt(math.ceil(metrics.xHeight))
	data.capHeight = toInt(math.ceil(metrics.capHeight)) + math.abs(parameter.shadowOffsetY)
	data.ascent = ascender - data.capHeight
	data.down = -data.lineHeight
	if string.find(parameter.characters, "\0", 1, true) ~= nil then
		data.missingGlyph = create(data, 0)
		if data.missingGlyph ~= nil then
			data:setGlyph(0, data.missingGlyph)
		end
	end

	local font = Font.new(data, TextureRegion.new(page), true)
	for _, provider in parameter.fallback do
		local fallback = provider()
		if fallback ~= nil then
			font:addFallback(fallback)
		end
	end
	return font
end

-- What Fonts.generator is: a font of the face the host gives for each of upstream's files.
function HostFonts.generator(faces: { [string]: Face }): (file: string, parameter: any) -> any
	return function(file: string, parameter: any): any
		local face = faces[file]
		if face == nil then
			error(`HostFonts: there is no face for {file}`, 0)
		end
		return HostFonts.new(file, face, parameter)
	end
end

-- What a quad on a font's page shows, by the corners of what it takes from the page: a character's code, or the region of
-- an image. Nil, nil if the texture isn't a font's page.
function HostFonts.find(texture: any, u: number, v: number, u2: number, v2: number): (number?, any)
	if type(texture) ~= "table" or rawget(texture, "font") == nil then
		return nil, nil
	end
	local column = math.floor((u + u2) / 2 * COLUMNS)
	local row = math.floor((v + v2) / 2 * 2 * ROWS)
	if row < ROWS then
		return row * COLUMNS + column, nil
	end
	return nil, images[(row - ROWS) * COLUMNS + column + 1]
end

return HostFonts
