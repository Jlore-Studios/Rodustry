--!strict
-- Rodustry: original file (GPL-3.0).
-- The fonts of the interface: a Roblox font for each of upstream's files, measured by TextService, as src/view/HostFonts
-- asks for them. The icon font has no letters: each of its characters is a sprite, "icon-font/<name>", which an asset pack
-- may hold (LICENSES.md says which of upstream's icons it may).
--
--   Fonts.generator = HostFonts.generator(Faces.all(names))
--
-- Upstream's sizes are in ems. A Roblox TextSize is a line's height, so a face says how many ems its line is.
local TextService = game:GetService("TextService")

local Letters = require("./render/Letters")
local TextSize = require("./TextSize")

local Faces = {}

-- The size letters are measured at, the largest TextSize there is, and how many of one are measured together.
local MEASURED = 100
local REPEATED = 8

-- How a font's lines are made, in ems: the height of one, the part of it above and below the baseline, and how tall an x
-- and an M are.
export type Shape = {
	line: number,
	ascender: number,
	descender: number,
	xHeight: number,
	capHeight: number,
}

local LETTERS: Shape = { line = 1.2, ascender = 0.95, descender = -0.25, xHeight = 0.52, capHeight = 0.7 }
-- fontello's.
local ICONS: Shape = { line = 1, ascender = 0.85, descender = -0.15, xHeight = 0.5, capHeight = 0.7 }

-- The characters that Unicode leaves to each font: upstream's icons are among them, and a Roblox font has none.
local function isPrivate(code: number): boolean
	return code >= 0xE000 and code <= 0xF8FF
end

-- Half of a character past 0xFFFF, as Java's strings have those: an emoji is two. Neither is text on its own.
local function isHalf(code: number): boolean
	return code >= 0xD800 and code <= 0xDFFF
end

local function widthOf(text: string, font: Enum.Font): number
	return TextService:GetTextSize(text, MEASURED, font, Vector2.new(1e5, 1e5)).X
end

local function metrics(shape: Shape): (size: number) -> any
	return function(size: number)
		return {
			ascender = shape.ascender * size,
			descender = shape.descender * size,
			height = shape.line * size,
			xHeight = shape.xHeight * size,
			capHeight = shape.capHeight * size,
		}
	end
end

-- The height of a character's box: HostFonts.new rounds the ascender and the descender outward.
local function boxHeight(shape: Shape): (size: number) -> number
	return function(size: number): number
		return math.ceil(shape.ascender * size) - math.floor(shape.descender * size)
	end
end

-- The sprite of an icon's character.
local function nameOf(icons: { [number]: string }): (code: number) -> string?
	return function(code: number): string?
		local name = icons[code]
		return if name ~= nil then `icon-font/{name}` else nil
	end
end

-- A face of a Roblox font. icons: the names of the icons among its characters, by their codes.
function Faces.text(font: Enum.Font, icons: { [number]: string }?): any
	local shape = LETTERS
	local ems: { [number]: number } = {}
	-- Bars around the letters, so that a space counts like any other.
	local bars, measured = widthOf("||", font), TextSize.shown(MEASURED)
	-- How far it is from the middle of a letter to that of the next, by both.
	local steps: { [number]: number } = {}

	local function wide(text: string): number
		local now = TextSize.shown(MEASURED)
		return (widthOf(`|{text}|`, font) - bars * (now / measured)) / now * shape.line
	end

	local function advance(code: number, size: number): number?
		if icons ~= nil and icons[code] ~= nil then
			return size
		end
		if (code ~= 0 and code < 32) or (code >= 0x7F and code < 0xA0) or isPrivate(code) or isHalf(code) then
			return nil
		end
		local em = ems[code]
		if em == nil then
			local letter = Letters.of(code)
			-- The player may have chosen another size of texts since the bars.
			local now = TextSize.shown(MEASURED)
			local width = widthOf(`|{string.rep(letter, REPEATED)}|`, font) - bars * (now / measured)
			em = width / REPEATED / now * shape.line
			ems[code] = em
		end
		return em * size
	end

	return {
		font = font,
		line = shape.line,
		boxHeight = boxHeight(shape),
		metrics = metrics(shape),
		images = if icons ~= nil then nameOf(icons) else nil,
		advance = advance,
		-- How wide Roblox sets a text of the characters from one to another, in ems, and where in it the middle of each is. It may move two of them
		-- closer than each is wide. It is asked for the text and for each two letters, once.
		middles = function(codes: { number }, from: number, to: number): (number, { number })
			local all = wide(utf8.char(table.unpack(codes, from, to)))
			local at = (advance(codes[from], 1) or 0) / 2
			local out = { at }
			for i = from, to - 1 do
				local one, two = codes[i], codes[i + 1]
				local key = one * 0x110000 + two
				local step = steps[key]
				if step == nil then
					step = wide(utf8.char(one, two)) - ((advance(one, 1) or 0) + (advance(two, 1) or 0)) / 2
					steps[key] = step
				end
				at += step
				table.insert(out, at)
			end
			-- What Roblox rounds in each of them is in the text only once.
			local whole = at + (advance(codes[to], 1) or 0) / 2
			for i, middle in out do
				out[i] = middle * (all / whole)
			end
			return all, out
		end,
	}
end

-- A face of images. names: a character's name by its code.
function Faces.icons(names: { [number]: string }): any
	local shape = ICONS
	return {
		font = Enum.Font.SourceSans,
		line = shape.line,
		boxHeight = boxHeight(shape),
		metrics = metrics(shape),
		advance = function(code: number, size: number): number?
			return if code == 0 or names[code] ~= nil then size else nil
		end,
		images = nameOf(names),
	}
end

-- A face for each font file of upstream's (Fonts.loadFonts, loadDefaultFont and loadExtraFonts).
function Faces.all(iconNames: { [number]: string }): { [string]: any }
	-- Upstream's build puts the icons in this font too: the small ones (Icon.leftSmall), and those in texts.
	local main, mono = Faces.text(Enum.Font.BuilderSansMedium, iconNames), Faces.text(Enum.Font.RobotoMono)
	return {
		["fonts/font.woff"] = main,
		["fonts/font_jp.woff"] = main,
		["fonts/tech.ttf"] = Faces.text(Enum.Font.Michroma),
		["fonts/monospace.woff"] = mono,
		["fonts/logic.ttf"] = mono,
		["fonts/icon.ttf"] = Faces.icons(iconNames),
	}
end

return Faces
