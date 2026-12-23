--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/Fonts.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: everything but mergeFontAtlas; a host makes the fonts.

-- The interface's fonts, and the icons that are characters of them.
--
-- FreeType draws upstream's fonts from files. Here a host makes them: Fonts.loader(name, file, parameters) returns a Font
-- at once, for upstream's name, its file and what upstream asks of FreeType. The parameters are a table: size, which is
-- scaled already, incremental, characters, borderWidth, borderColor, shadowColor, shadowOffsetY, spaceX, and fallback, the
-- names of the fonts that have what this one lacks. The asset manager's part of loadDefaultFont, its loaders, isn't here.
--
-- The icons' list, icons.properties, is Iconc.ICONS.
--
-- Not yet ported: mergeFontAtlas, which packs the interface's images into the fonts' texture.
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Font = require("../arc/graphics/g2d/Font")
local Graphics = require("../arc/Graphics")
local Iconc = require("../gen/Iconc")
local Log = require("../arc/util/Log")
local Num = require("../java/Num")
local Scaling = require("../arc/util/Scaling")
local Scl = require("../arc/scene/ui/layout/Scl")
local Team = require("../game/Team")
local TextureRegion = require("../arc/graphics/g2d/TextureRegion")
local TextureRegionDrawable = require("../arc/scene/style/TextureRegionDrawable")
local Tmp = require("../arc/util/Tmp")

local f32, toInt = Num.f32, Num.toInt
local SystemCursor = (Graphics :: any).Cursor.SystemCursor

local MAIN_FONT = "fonts/font.woff"
local UNSCALED = { iconLarge = true, logic = true } :: { [string]: boolean }
-- What getLargeIcon shows for a name that is no icon's.
local UNKNOWN = 0xF8D4

local Fonts = {} :: any

-- Upstream's are private. unicodeToName is the method, so its map is unicodeToNameField.
Fonts.unicodeIcons = {} :: { [string]: number }
Fonts.unicodeToNameField = {} :: { [number]: string }
Fonts.stringIcons = {} :: { [string]: string }
Fonts.largeIcons = {} :: { [string]: any }

-- Each is a Font, once loaded.
Fonts.def, Fonts.outline, Fonts.icon, Fonts.iconLarge = nil, nil, nil, nil
Fonts.tech, Fonts.logic, Fonts.monospace = nil, nil, nil

-- The host's: (name: string, file: string, parameters: any) -> Font.
Fonts.loader = nil :: any

function Fonts.getUnicode(content: string): number
	return Fonts.unicodeIcons[content] or 0
end

function Fonts.getUnicodeStr(content: string): string
	return Fonts.stringIcons[content] or ""
end

function Fonts.hasUnicodeStr(content: string): boolean
	return Fonts.stringIcons[content] ~= nil
end

-- Called from a static context to make the cursor appear immediately upon startup.
function Fonts.loadSystemCursors()
	local graphics = Core.graphics :: any
	SystemCursor.arrow:set(graphics:newCursorString("cursor", Fonts.cursorScale()))
	SystemCursor.hand:set(graphics:newCursorString("hand", Fonts.cursorScale()))
	SystemCursor.ibeam:set(graphics:newCursorString("ibeam", Fonts.cursorScale()))

	graphics:restoreCursor()
end

function Fonts.cursorScale(): number
	return 1
end

-- Core.assets.load, with what upstream's own loader does to the parameters first.
local function load(name: string, file: string, parameters: any): any
	if Fonts.loader == nil then
		error("Fonts: no host has set Fonts.loader", 3)
	end
	for key, default in { size = 16, borderWidth = 0, shadowOffsetY = 0, spaceX = 0 } do
		if parameters[key] == nil then
			parameters[key] = default
		end
	end
	if string.sub(name, -7) == "outline" then
		parameters.borderWidth = Scl.scl(2)
		parameters.spaceX = toInt(f32(parameters.spaceX - parameters.borderWidth))
	end
	if not UNSCALED[name] then
		parameters.size = toInt(Scl.scl(parameters.size))
	end
	return Fonts.loader(name, file, parameters)
end

function Fonts.loadFonts()
	table.clear(Fonts.largeIcons)

	Fonts.def = load("default", MAIN_FONT, {
		size = 18,
		shadowColor = Color.darkGray,
		shadowOffsetY = 2,
		incremental = true,
	})
	Fonts.monospace = load("monospace", "fonts/monospace.woff", {
		size = 16,
		incremental = true,
		characters = "\0 ",
		fallback = { "default" },
	})
	Fonts.icon = load("icon", "fonts/icon.ttf", { size = 30, incremental = true, characters = "\0" })
	Fonts.iconLarge = load("iconLarge", "fonts/icon.ttf", {
		size = 48,
		incremental = false,
		characters = "\0" .. Iconc.all,
		borderWidth = 5,
		borderColor = Color.darkGray,
	})
	Fonts.logic = load("logic", "fonts/logic.ttf", {
		size = 16,
		incremental = false,
		-- ASCII only
		characters = "\0ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz1234567890\"!`?'.,;:()[]{}<>|/@\\^$€-%+=#_&~*",
	})
end

-- Upstream's Japanese font, whose characters come before the default font's. A host's fonts have each language's own.
function Fonts.loadExtraFonts() end

function Fonts.unicodeToName(unicode: number): string?
	return Fonts.unicodeToNameField[unicode] or Iconc.codeToName[unicode]
end

function Fonts.getLargeIcon(name: string): any
	local region = Fonts.largeIcons[name]
	if region == nil then
		local glyph = Fonts.iconLarge:getData():getGlyph(Iconc.codes[name] or UNKNOWN)
		if glyph == nil then
			region = (Core.atlas :: any):find(name)
		else
			region = TextureRegion.new()
			region:set(Fonts.iconLarge:getRegion().texture)
			region:set(glyph.u, glyph.v2, glyph.u2, glyph.v)
		end
		Fonts.largeIcons[name] = region
	end
	return region
end

function Fonts.registerIcon(name: string, regionName: string, ch: number, region: any)
	local data = Fonts.def:getData()
	local size = toInt(f32(data.lineHeight / data.scaleY))

	Fonts.unicodeIcons[name] = ch
	Fonts.stringIcons[name] = utf8.char(ch)
	Fonts.unicodeToNameField[ch] = regionName

	local out = Scaling.fit:apply(region.width, region.height, size, size)

	local glyph = Font.Glyph.new()
	glyph.id = ch
	glyph.srcX = 0
	glyph.srcY = 0
	glyph.width = toInt(out.x)
	glyph.height = toInt(out.y)
	glyph.u = region.u
	glyph.v = region.v2
	glyph.u2 = region.u2
	glyph.v2 = region.v
	glyph.xoffset = Num.idiv(size - glyph.width, 2)
	glyph.yoffset = Num.idiv(size - glyph.height, 2) - size
	glyph.xadvance = size
	glyph.kerning = nil
	glyph.fixedWidth = true
	glyph.page = 0
	Fonts.def:getData():setGlyph(ch, glyph)
	Fonts.outline:getData():setGlyph(ch, glyph)
end

local function nameTeams()
	Fonts.stringIcons.alphachan = Fonts.stringIcons.alphaaaa

	for _, team in Team.baseTeams do
		team.emoji = Fonts.stringIcons[team.name] or ""
	end
end

function Fonts.loadContentIcons()
	local atlas = Core.atlas :: any
	local uitex = atlas:find("logo").texture

	for _, icon in Iconc.ICONS do
		local region = atlas:find(icon.region)
		if region.texture == uitex then
			Fonts.registerIcon(icon.name, icon.region, icon.code, region)
		end
	end

	nameTeams()
end

function Fonts.loadContentIconsHeadless()
	for _, icon in Iconc.ICONS do
		Fonts.unicodeIcons[icon.name] = icon.code
		Fonts.stringIcons[icon.name] = utf8.char(icon.code)
	end

	nameTeams()
end

-- Called from a static context for use in the loading screen.
function Fonts.loadDefaultFont()
	Fonts.outline = load("outline", MAIN_FONT, { borderColor = Color.darkGray, incremental = true, size = 18 })
	Fonts.tech = load("tech", "fonts/tech.ttf", { size = 18 })
	local data = Fonts.tech:getData()
	data.down = f32(data.down * 1.5)
end

-- Merges the UI and font atlas together for better performance.
function Fonts.mergeFontAtlas(_atlas: any)
	error("Fonts: not yet ported (mergeFontAtlas, which needs PixmapPacker)", 2)
end

-- What getGlyph returns: a character as an image, in whole pixels and in its own size.
local GlyphDrawable: any = setmetatable({}, TextureRegionDrawable)
GlyphDrawable.__index = GlyphDrawable

-- draw(x, y, width, height), and draw(x, y, originX, originY, width, height, scaleX, scaleY, rotation).
function GlyphDrawable.draw(
	self: any,
	x: number,
	y: number,
	a: number,
	b: number,
	width: number?,
	height: number?,
	scaleX: number?,
	scaleY: number?,
	rotation: number?
)
	local g = self.glyph
	local halfWidth, halfHeight = f32(g.width / 2), f32(g.height / 2)
	Draw.color(Tmp.c1:set(self.tintField):mul(Draw.getColor()):toFloatBits())
	local w, h = a, b
	if width ~= nil then
		w, h = f32(width * scaleX :: number), f32(height :: number * scaleY :: number)
	end
	local cx = toInt(f32(f32(x + f32(w / 2)) - halfWidth))
	local cy = toInt(f32(f32(y + f32(h / 2)) - halfHeight))
	if width == nil then
		Draw.rect(self.region, f32(cx + halfWidth), f32(cy + halfHeight), g.width, g.height)
	else
		Draw.rect(
			self.region,
			f32(cx + halfWidth),
			f32(cy + halfHeight),
			f32(g.width * scaleX :: number),
			f32(g.height * scaleY :: number),
			halfWidth,
			halfHeight,
			rotation
		)
	end
end

function GlyphDrawable.imageSize(self: any): number
	return f32(self.size / Scl.scl(1))
end

-- A character of a font as a drawable. glyph: its code.
function Fonts.getGlyph(font: any, glyph: number): any
	local g = font:getData():getGlyph(glyph)
	if g == nil then
		Log.warn("No icon found for glyph: @ (@)", { utf8.char(glyph), glyph } :: { any })
		g = font:getData():getGlyph(string.byte("F"))
	end

	local size = math.max(g.width, g.height)
	local region = TextureRegion.new(font:getRegion().texture, g.u, g.v2, g.u2, g.v)
	local draw = setmetatable({}, GlyphDrawable)
	TextureRegionDrawable.construct(draw, region)
	draw.glyph, draw.size = g, size

	draw:setMinWidth(size)
	draw:setMinHeight(size)
	return draw
end

return Fonts
