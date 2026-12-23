--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/Fonts.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a host makes the fonts, where upstream's come from FreeType.

-- The game's fonts, and the content's icons as characters of them.
--
-- The translation:
--   - Upstream makes its fonts from files with FreeType. Those files aren't shipped (LICENSES.md), so a host sets
--     Fonts.generator, which makes a Font of a file's name and a FontParameter (src/view/HostFonts makes one of what the
--     host's own font measures). A FontParameter has the fields of FreeType's that the game sets.
--   - UI.packer, the page the fonts and the interface's images share, is the host's too. So mergeFontAtlas asks the
--     default font's page for a place for each image of the interface, if it has a pack(region), and leaves the atlas as
--     it is: only the icons are drawn from there.
--   - "On the page of the logo" is of the logo's texture if the atlas has one, or of a texture whose page is "ui"
--     (Texture's page): Rodustry's sprites leave the logo out (LICENSES.md).
--   - icons.properties is Iconc.ICONS.
--   - A char is a number, as in Font, and a string of one is UTF-8.
local AssetLoader = require("../arc/assets/loaders/AssetLoader")
local AssetLoaderParameters = require("../arc/assets/AssetLoaderParameters")
local AsynchronousAssetLoader = require("../arc/assets/loaders/AsynchronousAssetLoader")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Font = require("../arc/graphics/g2d/Font")
local Graphics = require("../arc/Graphics")
local Iconc = require("../gen/Iconc")
local IntMap = require("../arc/struct/IntMap")
local Locale = require("../java/Locale")
local Log = require("../arc/util/Log")
local Num = require("../java/Num")
local ObjectIntMap = require("../arc/struct/ObjectIntMap")
local ObjectMap = require("../arc/struct/ObjectMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local Scaling = require("../arc/util/Scaling")
local Scl = require("../arc/scene/ui/layout/Scl")
local Texture = require("../arc/graphics/Texture")
local TextureRegion = require("../arc/graphics/g2d/TextureRegion")
local TextureRegionDrawable = require("../arc/scene/style/TextureRegionDrawable")
local Tmp = require("../arc/util/Tmp")

local Glyph = Font.Glyph
local SystemCursor = Graphics.Cursor.SystemCursor
local f32, toInt = Num.f32, Num.toInt

-- How a font is made of a file: FreeTypeFontParameter's fields.
export type FontParameter = {
	-- The size in pixels.
	size: number,
	-- The characters it is to have from the start. If "\0" is not included, it has no missingGlyph.
	characters: string,
	-- Whether other characters are made as they are needed.
	incremental: boolean,
	-- Border width in pixels, 0 to disable.
	borderWidth: number,
	borderColor: any,
	-- Offset of text shadow on Y axis in pixels, 0 to disable.
	shadowOffsetY: number,
	shadowColor: any,
	-- Pixels to add to glyph spacing when text is rendered. Can be negative.
	spaceX: number,
	-- Fallback fonts to use. Since these fonts may only be loaded at a future time, they are providers.
	fallback: { () -> any },
	magFilter: any,
	minFilter: any,
}

local mainFont = "fonts/font.woff"
local unscaled = ObjectSet.with("iconLarge", "logic")
local unicodeIcons = ObjectIntMap.new()
local unicodeToName = IntMap.new()
local stringIcons = ObjectMap.new()
local largeIcons = ObjectMap.new()
-- Where the font's page has the interface's images, by region.
local merged: { [any]: any } = {}

local Fonts = {
	-- Private upstream: the icon of a content or an interface sprite, as text, by its name. For the specs.
	stringIcons = stringIcons,

	def = nil :: any,
	outline = nil :: any,
	icon = nil :: any,
	iconLarge = nil :: any,
	tech = nil :: any,
	logic = nil :: any,
	monospace = nil :: any,

	-- The port's: how a host makes a font.
	generator = nil :: ((fontFileName: string, parameter: FontParameter) -> any)?,
}

function Fonts.getUnicode(content: string): number
	return unicodeIcons:get(content, 0)
end

function Fonts.getUnicodeStr(content: string): string
	return stringIcons:get(content, "")
end

function Fonts.hasUnicodeStr(content: string): boolean
	return stringIcons:containsKey(content)
end

-- Called from a static context to make the cursor appear immediately upon startup.
function Fonts.loadSystemCursors()
	SystemCursor.arrow:set(Core.graphics:newCursorString("cursor", Fonts.cursorScale()))
	SystemCursor.hand:set(Core.graphics:newCursorString("hand", Fonts.cursorScale()))
	SystemCursor.ibeam:set(Core.graphics:newCursorString("ibeam", Fonts.cursorScale()))

	Core.graphics:restoreCursor()
end

function Fonts.cursorScale(): number
	return 1
end

local ASCII = "\0ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz1234567890\"!`?'.,;:()[]{}<>|/@\\^$€-%+=#_&~*"

-- FreeTypeFontGenerator's: those, and U+007F to U+00FF.
local DEFAULT_CHARS = ASCII
for code = 0x7F, 0xFF do
	DEFAULT_CHARS ..= utf8.char(code)
end

-- FreeTypeFontParameter's defaults, and the fields given.
local function parameters(fields: { [string]: any }): FontParameter
	local self: any = {
		size = 16,
		characters = DEFAULT_CHARS,
		incremental = false,
		borderWidth = 0,
		borderColor = Color.black,
		shadowOffsetY = 0,
		shadowColor = Color.new(0, 0, 0, 0.75),
		spaceX = 0,
		fallback = {},
		magFilter = Texture.TextureFilter.nearest,
		minFilter = Texture.TextureFilter.nearest,
	}
	for name, value in fields do
		self[name] = value
	end
	return self
end

-- FreeTypeFontLoaderParameter, as Core.assets takes it.
local function load(fileName: string, fontFileName: string, parameter: FontParameter, loaded: (font: any) -> ())
	local loaderParameter: any = setmetatable({}, AssetLoaderParameters :: any)
	AssetLoaderParameters.construct(loaderParameter)
	loaderParameter.fontFileName = fontFileName
	loaderParameter.fontParameters = parameter
	Core.assets:load(fileName, Font, loaderParameter).loaded = loaded
end

local function fontParameter(): FontParameter
	return parameters({
		size = 18,
		shadowColor = Color.darkGray,
		shadowOffsetY = 2,
		incremental = true,
	})
end

function Fonts.loadFonts()
	largeIcons:clear()
	local param = fontParameter()

	load("default", mainFont, param, function(f)
		Fonts.def = f
	end)

	load(
		"monospace",
		"fonts/monospace.woff",
		parameters({
			size = 16,
			incremental = true,
			-- most people will never see the monospace font, so don't pre-bake anything
			characters = "\0 ",
			fallback = {
				function(): any
					return Fonts.def
				end,
			},
		}),
		function(f)
			Fonts.monospace = f
		end
	)

	load(
		"icon",
		"fonts/icon.ttf",
		parameters({
			size = 30,
			incremental = true,
			characters = "\0",
		}),
		function(f)
			Fonts.icon = f
		end
	)

	load(
		"iconLarge",
		"fonts/icon.ttf",
		parameters({
			size = 48,
			incremental = false,
			characters = "\0" .. Iconc.all,
			borderWidth = 5,
			borderColor = Color.darkGray,
		}),
		function(f)
			Fonts.iconLarge = f
		end
	)

	load(
		"logic",
		"fonts/logic.ttf",
		parameters({
			size = 16,
			-- generated all at once, it's fast enough anyway
			incremental = false,
			-- ASCII only
			characters = ASCII,
		}),
		function(f)
			Fonts.logic = f
		end
	)
end

function Fonts.loadExtraFonts()
	-- Japanese needs to override the default font with its own characters - see
	-- https://heistak.github.io/your-code-displays-japanese-wrong/
	if Locale.getDefault():getLanguage() == "ja" then
		load(
			"font_jp",
			"fonts/font_jp.woff",
			parameters({
				size = 18,
				incremental = true,
				shadowColor = Color.darkGray,
				shadowOffsetY = 2,
				characters = "\0 ",
			}),
			function(f)
				Fonts.def.data:setOverride(f.data)
			end
		)

		load(
			"font_jp_outline",
			"fonts/font_jp.woff",
			parameters({
				size = 18,
				incremental = true,
				borderColor = Color.darkGray,
				characters = "\0 ",
			}),
			function(f)
				Fonts.outline.data:setOverride(f.data)
			end
		)
	end
end

function Fonts.unicodeToName(unicode: number): string?
	return unicodeToName:getProv(unicode, function(): string?
		return Iconc.codeToName[unicode]
	end)
end

function Fonts.getLargeIcon(name: string): any
	local cached = largeIcons:get(name)
	if cached ~= nil then
		return cached
	end
	local region = TextureRegion.new()
	local code = Iconc.codes[name] or 0xF8D4
	local glyph = Fonts.iconLarge:getData():getGlyph(code)
	if glyph == nil then
		region = Core.atlas:find(name)
	else
		region:set(Fonts.iconLarge:getRegion().texture)
		region:set(glyph.u, glyph.v2, glyph.u2, glyph.v)
	end
	largeIcons:put(name, region)
	return region
end

function Fonts.registerIcon(name: string, regionName: string, ch: number, region: any)
	local data = Fonts.def:getData()
	local size = toInt(f32(data.lineHeight / data.scaleY))

	unicodeIcons:put(name, ch)
	stringIcons:put(name, utf8.char(ch))
	unicodeToName:put(ch, regionName)

	local out = Scaling.fit:apply(region.width, region.height, size, size)

	local glyph: any = Glyph.new()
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
	data:setGlyph(ch, glyph)
	Fonts.outline:getData():setGlyph(ch, glyph)
end

-- Whether a region is on the texture that has the interface's images.
local function onLogosPage(atlas: any): (region: any) -> boolean
	local uitex = if atlas:has("logo") then atlas:find("logo").texture else nil
	return function(region: any): boolean
		local texture = region.texture
		return texture ~= nil and (texture == uitex or texture.page == "ui")
	end
end

local function loadTeamIcons()
	stringIcons:put("alphachan", stringIcons:get("alphaaaa"))

	-- On first use: a team's colors draw.
	local Team = (require :: any)("../game/Team")
	for _, team in Team.baseTeams do
		team.emoji = stringIcons:get(team.name, "")
	end
end

function Fonts.loadContentIcons()
	local isUi = onLogosPage(Core.atlas)

	for _, icon in Iconc.ICONS do
		local region = Core.atlas:find(icon.region)
		if isUi(region) then
			Fonts.registerIcon(icon.name, icon.region, icon.code, merged[region] or region)
		end
	end

	loadTeamIcons()
end

function Fonts.loadContentIconsHeadless()
	for _, icon in Iconc.ICONS do
		unicodeIcons:put(icon.name, icon.code)
		stringIcons:put(icon.name, utf8.char(icon.code))
	end

	loadTeamIcons()
end

-- The port's: the maps of the icons it knows, for tests/globals.luau to watch and put back.
function Fonts.maps(): { [string]: any }
	return {
		unicodeIcons = unicodeIcons,
		unicodeToName = unicodeToName,
		stringIcons = stringIcons,
		largeIcons = largeIcons,
	}
end

-- The port's: forgets every icon, as a new run of the game has none. A test puts things back with it.
function Fonts.clearIcons()
	unicodeIcons:clear()
	stringIcons:clear()
	unicodeToName:clear()
	largeIcons:clear()
	table.clear(merged)
	local Team = (require :: any)("../game/Team")
	for _, team in Team.baseTeams do
		team.emoji = ""
	end
end

-- Called from a static context for use in the loading screen.
function Fonts.loadDefaultFont()
	local Loader: any = setmetatable({}, AsynchronousAssetLoader)
	Loader.__index = Loader
	local scaled = ObjectSet.new()

	function Loader.getDependencies(): any
		return nil
	end

	function Loader.loadAsync() end

	function Loader.loadSync(_self: any, _manager: any, fileName: string, _file: any, parameter: any): any
		local fontParameters = parameter.fontParameters
		if string.sub(fileName, -7) == "outline" then
			fontParameters.borderWidth = Scl.scl(2)
			fontParameters.spaceX = toInt(f32(fontParameters.spaceX - fontParameters.borderWidth))
		end

		if not scaled:contains(fontParameters) and not unscaled:contains(fileName) then
			fontParameters.size = toInt(Scl.scl(fontParameters.size))
			scaled:add(fontParameters)
		end

		fontParameters.magFilter = Texture.TextureFilter.linear
		fontParameters.minFilter = Texture.TextureFilter.linear
		if Fonts.generator == nil then
			error("Fonts: a host has to set Fonts.generator, which makes the fonts", 0)
		end
		return Fonts.generator(parameter.fontFileName, fontParameters)
	end

	local loader: any = setmetatable({}, Loader)
	AssetLoader.construct(loader, function(fileName: string): any
		return Core.files:internal(fileName)
	end)
	Core.assets:setLoader(Font, nil, loader)

	local param = parameters({
		borderColor = Color.darkGray,
		incremental = true,
		size = 18,
	})

	load("outline", mainFont, param, function(t)
		Fonts.outline = t
	end)

	load("tech", "fonts/tech.ttf", parameters({ size = 18 }), function(f)
		Fonts.tech = f
		local data = f:getData()
		data.down = f32(data.down * 1.5)
	end)
end

-- Merges the UI and font atlas together for better performance (the header says what is left of it here).
function Fonts.mergeFontAtlas(atlas: any)
	local page: any = Fonts.def:getRegion().texture
	if page.pack == nil then
		return
	end
	local isUi = onLogosPage(atlas)
	for _, region in atlas:getRegions() do
		if isUi(region) then
			merged[region] = page:pack(region)
		end
	end
end

-- A drawable of a glyph, at its own size in the middle of where it is drawn.
local GlyphDrawable: any = setmetatable({}, TextureRegionDrawable)
GlyphDrawable.__index = GlyphDrawable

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
	local w, h = a, b
	if width ~= nil then
		w = f32(width * (scaleX :: number))
		h = f32((height :: number) * (scaleY :: number))
	end
	Draw.color(Tmp.c1:set(self.tintField):mul(Draw.getColor()):toFloatBits())
	local cx = toInt(f32(f32(x + f32(w / 2)) - halfWidth))
	local cy = toInt(f32(f32(y + f32(h / 2)) - halfHeight))
	if width == nil then
		Draw.rect(self.region, f32(cx + halfWidth), f32(cy + halfHeight), g.width, g.height)
		return
	end
	Draw.rect(
		self.region,
		f32(cx + halfWidth),
		f32(cy + halfHeight),
		f32(g.width * (scaleX :: number)),
		f32(g.height * (scaleY :: number)),
		halfWidth,
		halfHeight,
		rotation
	)
end

function GlyphDrawable.imageSize(self: any): number
	return f32(math.max(self.glyph.width, self.glyph.height) / Scl.scl(1))
end

function Fonts.getGlyph(font: any, glyph: number): any
	local g = font:getData():getGlyph(glyph)
	if g == nil then
		Log.warn("No icon found for glyph: @ (@)", { utf8.char(glyph), glyph } :: { any })
		g = font:getData():getGlyph(string.byte("F"))
	end

	local size = math.max(g.width, g.height)
	local region = TextureRegion.new(font:getRegion().texture, g.u, g.v2, g.u2, g.v)
	local draw: any = setmetatable({ glyph = g }, GlyphDrawable)
	TextureRegionDrawable.construct(draw, region)
	draw:setMinWidth(size)
	draw:setMinHeight(size)
	return draw
end

return Fonts
