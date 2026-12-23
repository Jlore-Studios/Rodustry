--!strict
-- Rodustry: original file (GPL-3.0).
-- The interface's styles, icons and fonts against data/upstream/vectors/styles.json (tools/extract/VectorsUiStyles.java):
-- what each style is made of, what each icon draws, and what the content's icons become. And what a host is asked for.

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local scenes = require("../../scenes")
local Class = require("../../../src/core/java/Class")
local Color = require("../../../src/core/arc/graphics/Color")
local Core = require("../../../src/core/arc/Core")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw")
local Font = require("../../../src/core/arc/graphics/g2d/Font")
local Fonts = require("../../../src/core/ui/Fonts")
local Graphics = require("../../../src/core/arc/Graphics")
local Icon = require("../../../src/core/gen/Icon")
local Iconc = require("../../../src/core/gen/Iconc")
local Log = require("../../../src/core/arc/util/Log")
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local Scene = require("../../../src/core/arc/scene/Scene")
local Scl = require("../../../src/core/arc/scene/ui/layout/Scl")
local Styles = require("../../../src/core/ui/Styles")
local Team = require("../../../src/core/game/Team")
local Tex = require("../../../src/core/gen/Tex")
local Texture = require("../../../src/core/arc/graphics/Texture")
local TextureAtlas = require("../../../src/core/arc/graphics/g2d/TextureAtlas")
local TextureRegion = require("../../../src/core/arc/graphics/g2d/TextureRegion")
local TextureRegionDrawable = require("../../../src/core/arc/scene/style/TextureRegionDrawable")
local UI = require("../../../src/core/core/UI")
local UnlockableContent = require("../../../src/core/ctype/UnlockableContent")

local vectors = json.decode(fs.readFile("data/upstream/vectors/styles.json"))
local f32 = Num.f32

-- What a drawable drew, as the recorder's batch writes it.
local log: { string } = {}
-- How many warnings loading gave.
local warned = 0

local function bits(...: number): string
	local out = {}
	for i = 1, select("#", ...) do
		out[i] = string.format("%d", Num.floatToIntBits(f32((select(i, ...)))) % 4294967296)
	end
	return table.concat(out, " ")
end

local function record(batch: any)
	function batch.draw(_self: any, region: any, ...: number)
		local color = Draw.getColor()
		table.insert(
			log,
			`region {region.texture.page} {bits(region.u, region.v, region.u2, region.v2)} {bits(...)} {bits(
				color.r,
				color.g,
				color.b,
				color.a
			)}`
		)
	end
	function batch.drawVertices(_self: any, texture: any, vertices: { number }, offset: number, count: number)
		table.insert(log, `vertices {texture.page} {bits(table.unpack(vertices, offset + 1, offset + count))}`)
	end
end

local function atlas(pages: { any }): any
	local made = TextureAtlas.new()
	for _, region in vectors.regions do
		local name, page, x, y, w, h, splits = table.unpack(region, 1, 7)
		local added = made:addRegion(name, TextureRegion.newInt(pages[page + 1], x, y, w, h))
		if type(splits) == "table" then
			added.splits = splits
		end
	end
	made.error = made:find("error")
	return made
end

-- Fonts' maps of the content's icons, empty again. They outlive a spec.
local function clearIcons()
	for _, map in { Fonts.unicodeIcons, Fonts.unicodeToNameField, Fonts.stringIcons, Fonts.largeIcons } do
		table.clear(map)
	end
end

-- Runs with upstream's fonts, atlas and icons as the recorder has them, then puts back what that set.
local function loaded(run: () -> ())
	local core = Core :: any
	local atlasBefore, logger = core.atlas, Log.logger
	warned = 0
	Log.logger = function()
		warned += 1
	end
	local statics = {}
	for _, module in { Fonts, Icon, Styles, Tex } :: { any } do
		statics[module] = table.clone(module)
	end
	local emojis = {}
	for i, team in Team.baseTeams do
		emojis[i] = team.emoji
	end
	Scl.setProduct(1.25)
	local ok, e = xpcall(function()
		scenes.hosted(function()
			local pages = {}
			for page = 0, 2 do
				local texture: any = Texture.new(`page{page}`, 1024, 512)
				texture.page = page
				pages[page + 1] = texture
			end
			core.atlas = atlas(pages)
			core.scene = Scene.new()
			record(core.batch)
			local function font(text: string, page: number): any
				return Font.new(
					Font.FontData.new(scenes.fontFile(text), false),
					TextureRegion.newInt(pages[page + 1], 16, 32, 256, 256),
					true
				)
			end
			Fonts.def, Fonts.outline = font(vectors.small, 0), font(vectors.small, 0)
			Fonts.icon, Fonts.iconLarge = font(vectors.large, 2), font(vectors.large, 2)
			Fonts.tech = font(vectors.large, 0)
			Fonts.logic, Fonts.monospace = font(vectors.small, 0), font(vectors.small, 0)
			Tex.load()
			Icon.load()
			Styles.load()
			run()
		end)
	end, function(raised: any): any
		return `{raised}\n{debug.traceback()}`
	end)
	Scl.setProduct(1)
	clearIcons()
	core.atlas, Log.logger = atlasBefore, logger
	for module, fields in statics do
		table.clear(module)
		for name, value in fields do
			(module :: any)[name] = value
		end
	end
	for i, team in Team.baseTeams do
		team.emoji = emojis[i]
	end
	if not ok then
		error(e, 0)
	end
end

local FONTS = { "def", "outline", "icon", "iconLarge", "tech", "logic", "monospace" }

-- What each thing is called.
local function called(): { [any]: string }
	local names = {}
	for _, name in FONTS do
		names[Fonts[name]] = "Fonts." .. name
	end
	for name in vectors.icons do
		names[Icon[name]] = "Icon." .. name
	end
	for name, value in Tex do
		if type(value) == "table" then
			names[value] = "Tex." .. name
		end
	end
	for name in vectors.drawables do
		names[Styles[name]] = "Styles." .. name
	end
	for name in vectors.styles do
		names[Styles[name]] = "Styles." .. name
	end
	return names
end

local function value(names: { [any]: string }, x: any): string
	if x == nil then
		return "-"
	elseif names[x] ~= nil then
		return names[x]
	elseif type(x) == "number" then
		return "f" .. bits(x)
	elseif getmetatable(x) == Color then
		return "k" .. bits(x.r, x.g, x.b, x.a)
	end
	return "?"
end

local function drawable(d: any): string
	local image = Obj.instanceOf(d, TextureRegionDrawable)
	local s = `{if image then "TextureRegionDrawable" else "ScaledNinePatchDrawable"} {bits(
		d:getLeftWidth(),
		d:getRightWidth(),
		d:getTopHeight(),
		d:getBottomHeight(),
		d:getMinWidth(),
		d:getMinHeight()
	)}`
	if image then
		s ..= ` {value({}, d.tintField)} {bits(d:imageSize())}`
	end
	log = {}
	Draw.color(1, 0.5, 0.25, 0.75)
	d:draw(10.5, 20.25, 100, 60.5)
	d:draw(10.5, 20.25, 50, 30, 100, 60.5, 0.75, 1.25, 30)
	return s .. ";" .. table.concat(log, ";")
end

-- The same words, a float within a hair of Java's where it isn't Java's.
local function same(got: string, want: string, where: string)
	if got == want then
		return
	end
	local a, b = string.split(string.gsub(got, ";", " "), " "), string.split(string.gsub(want, ";", " "), " ")
	assert.equal(#a, #b, `{where}: {got}`)
	for i, word in b do
		local x, y = tonumber(a[i]), tonumber(word)
		if a[i] ~= word then
			assert.equal(x ~= nil and y ~= nil, true, `{where}: {a[i]} for {word}`)
			local p, q = Num.intBitsToFloat(Num.int32(x :: number)), Num.intBitsToFloat(Num.int32(y :: number))
			assert.equal(math.abs(p - q) <= 1e-5 * math.max(1, math.abs(q)), true, `{where}: {p} for {q}`)
		end
	end
end

local function unicode(name: string): string
	return `{Fonts.getUnicode(name)} {utf8.len(Fonts.getUnicodeStr(name))} {Fonts.hasUnicodeStr(name)}`
end

return {
	["the icon font's characters are Java's"] = function()
		local count = 0
		for name, code in vectors.constants do
			assert.equal(Iconc[name], code, name)
			count += 1
		end
		local own = 0
		for _, x in Iconc do
			own += if type(x) == "number" then 1 else 0
		end
		assert.equal(own, count)
		assert.equal(Iconc.all, vectors.all)
		for name, codes in vectors.codes do
			assert.equal(Iconc.codeToName[codes[1]], name)
			assert.equal(Iconc.codes[name], codes[2])
		end
	end,

	["each icon draws what Java's does"] = function()
		loaded(function()
			for name, want in vectors.icons do
				same(drawable(Icon[name]), want[1], name)
				assert.equal(Icon.icons:get(name) == Icon[name], want[2], name)
			end
			assert.equal(Icon.icons.size, vectors.count)
			-- Each character the small font lacks is an F, and said.
			local _, has = string.gsub(vectors.small, "\nchar id=%d%d%d%d+ ", "")
			assert.equal(warned, #Iconc.NAMES - has)
			assert.equal(warned > 0, true)
		end)
	end,

	["each style has what Java's has"] = function()
		loaded(function()
			local names = called()
			for name, want in vectors.drawables do
				same(drawable(Styles[name]), want, name)
			end
			for name, want in vectors.styles do
				local style = Styles[name]
				assert.equal(Class.of(style) ~= nil, true, name)
				assert.equal(string.match(Class.of(style):getName(), "[^.$]+$"), want[1], name)
				for field, has in want[2] do
					assert.equal(value(names, style[field]), has, `{name}.{field}`)
				end
			end
		end)
	end,

	["a scene gets the default styles"] = function()
		loaded(function()
			local names = called()
			Tex.loadStyles()
			local wanted = 0
			for name, style in vectors.styles do
				local want = vectors.defaults[style[1]]
				local class = getmetatable(Styles[name])
				assert.equal(names[(Core.scene :: any):getStyle(class)], want, style[1])
				wanted += 1
			end
			assert.equal(wanted > 0, true)
		end)
	end,

	["the content's icons are characters of the font"] = function()
		loaded(function()
			local some = { "router", "copper", "alpha", "alphaaaa", "alphachan", "spawn", "sharded", "none", "power" }
			local function check(names: { string }, teams: { string }?)
				for i, name in some do
					assert.equal(unicode(name), names[i], name)
				end
				if teams ~= nil then
					for i, team in Team.baseTeams do
						assert.equal(team.emoji, teams[i], team.name)
					end
				end
			end
			check(vectors.content[1])
			local content: any = setmetatable({ name = "router" }, UnlockableContent)
			assert.equal(content:emoji(), "")
			assert.equal(content:emojiChar(), 0)
			assert.equal(content:hasEmoji(), false)
			clearIcons()
			Fonts.loadContentIcons()
			check(vectors.content[4], vectors.content[5])
			for _, want in vectors.format do
				assert.equal(UI.formatIcons(want[1]), want[2], want[1])
			end
			for _, want in vectors.glyphs do
				local g, o = Fonts.def:getData():getGlyph(want[1]), Fonts.outline:getData():getGlyph(want[1])
				same(
					`{g.id} {g.srcX} {g.srcY} {g.width} {g.height} {g.xoffset} {g.yoffset} {g.xadvance} {g.page} {g == o} {bits(
						g.u,
						g.v,
						g.u2,
						g.v2
					)}`,
					want[2],
					tostring(want[1])
				)
				assert.equal(g.fixedWidth, true)
				assert.equal(Fonts.unicodeToName(want[1]), want[3])
			end
			assert.equal(Fonts.unicodeToName(Iconc.power), vectors.unicodeToName[1])
			assert.equal(tostring(Fonts.unicodeToName(5)), "nil")
			for name, want in vectors.largeIcons do
				local region = Fonts.getLargeIcon(name)
				assert.equal(
					`{region.texture.page} {bits(region.u, region.v, region.u2, region.v2)} {region.width} {region.height} {region == Fonts.getLargeIcon(
						name
					)}`,
					want,
					name
				)
			end
			clearIcons()
			Fonts.loadContentIconsHeadless()
			check(vectors.content[2], vectors.content[3])
			assert.equal(content:emoji(), utf8.char(Iconc.blockRouter))
			assert.equal(content:emojiChar(), Iconc.blockRouter)
			assert.equal(content:hasEmoji(), true)
		end)
	end,

	["a host is asked for the fonts Java asks FreeType for"] = function()
		loaded(function()
			local asked: { any } = {}
			local made: any = { data = { down = -20.5 } }
			function made.getData(self: any): any
				return self.data
			end
			assert.errors(Fonts.loadFonts, "Fonts: no host has set Fonts.loader")
			function Fonts.loader(name: string, path: string, parameters: any): any
				table.insert(asked, { name = name, path = path, parameters = parameters })
				return made
			end
			Fonts.largeIcons.power = "old"
			Fonts.loadFonts()
			assert.equal(Fonts.largeIcons.power, nil)
			assert.equal(#asked, #vectors.asked)
			for i, want in vectors.asked do
				local got = asked[i]
				local p = got.parameters
				assert.equal(got.name, want[1])
				assert.equal(got.path, want[2])
				-- The recorder's are what's asked before the loader scales the size.
				local unscaled = got.name == "iconLarge" or got.name == "logic"
				assert.equal(p.size, if unscaled then want[3] else Num.toInt(want[3] * 1.25), got.name)
				assert.equal(p.incremental, want[4], got.name)
				-- Where none are given, they're the host's to choose. Java's are FreeType's own.
				if p.characters ~= nil or got.name ~= "default" then
					assert.equal(p.characters, want[5], got.name)
				end
				assert.equal(bits(p.borderWidth), want[6], got.name)
				assert.equal(p.shadowOffsetY, want[7], got.name)
				if p.borderWidth ~= 0 then
					assert.equal(value({}, p.borderColor), want[8], got.name)
				end
				if p.shadowOffsetY ~= 0 then
					assert.equal(value({}, p.shadowColor), want[9], got.name)
				end
				assert.equal(p.spaceX, 0)
				assert.equal(Fonts[if got.name == "default" then "def" else got.name], made)
			end
			assert.equal(asked[2].parameters.fallback[1], "default")

			table.clear(asked)
			Fonts.loadDefaultFont()
			local outline, tech = asked[1], asked[2]
			assert.equal(#asked, 2)
			assert.equal(outline.name .. " " .. outline.path, "outline fonts/font.woff")
			assert.equal(outline.parameters.size, 22)
			assert.equal(outline.parameters.incremental, true)
			assert.equal(outline.parameters.borderColor, Color.darkGray)
			assert.equal(outline.parameters.borderWidth, 2.5)
			-- 0 - 2.5 as an int
			assert.equal(outline.parameters.spaceX, -2)
			assert.equal(tech.name .. " " .. tech.path, "tech fonts/tech.ttf")
			assert.equal(tech.parameters.size, 22)
			assert.equal(tech.parameters.borderWidth, 0)
			assert.equal(Fonts.outline, made)
			assert.equal(Fonts.tech, made)
			assert.equal(made.data.down, -30.75)
			Fonts.loadExtraFonts()
			assert.errors(function()
				Fonts.mergeFontAtlas(Core.atlas)
			end, "Fonts: not yet ported (mergeFontAtlas, which needs PixmapPacker)")
		end)
	end,

	["the system's cursors are the interface's"] = function()
		local SystemCursor = (Graphics :: any).Cursor.SystemCursor
		loaded(function()
			local screen = scenes.screen
			function screen.newCursorString(_self: any, name: string, scale: number): any
				return { name = name, scale = scale }
			end
			local shown
			function screen.setCursor(_self: any, cursor: any)
				shown = cursor
			end
			screen:cursor(SystemCursor.hand)
			Fonts.loadSystemCursors()
			local names = {}
			for _, name in { "arrow", "hand", "ibeam" } do
				local cursor = SystemCursor[name].cursor
				table.insert(names, `{cursor.name} {cursor.scale}`)
			end
			local arrow = SystemCursor.arrow.cursor
			for _, name in { "arrow", "hand", "ibeam" } do
				SystemCursor[name]:set(nil)
			end
			assert.equal(table.concat(names, ","), "cursor 1,hand 1,ibeam 1")
			assert.equal(shown, arrow)
		end)
	end,
}
