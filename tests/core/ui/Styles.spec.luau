--!strict
-- Rodustry: original file (GPL-3.0).
-- The interface's styles, icons and fonts against data/upstream/vectors/styles.json (tools/extract/VectorsUiStyles.java):
-- what each style is made of, what each icon draws, and what the content's icons become. And what a host is asked for.

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local scenes = require("../../scenes")
local screens = require("../../screens")
local AssetManager = require("../../../src/core/arc/assets/AssetManager")
local Class = require("../../../src/core/java/Class")
local Color = require("../../../src/core/arc/graphics/Color")
local Core = require("../../../src/core/arc/Core")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw")
local Fonts = require("../../../src/core/ui/Fonts")
local Graphics = require("../../../src/core/arc/Graphics")
local Icon = require("../../../src/core/gen/Icon")
local Iconc = require("../../../src/core/gen/Iconc")
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local Styles = require("../../../src/core/ui/Styles")
local Team = require("../../../src/core/game/Team")
local Tex = require("../../../src/core/gen/Tex")
local TextureRegionDrawable = require("../../../src/core/arc/scene/style/TextureRegionDrawable")
local UI = require("../../../src/core/core/UI")
local UnlockableContent = require("../../../src/core/ctype/UnlockableContent")

local vectors = json.decode(fs.readFile("data/upstream/vectors/styles.json"))
local bits = screens.bits

-- What a drawable drew, as the recorder's batch writes it.
local log: { string } = {}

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

local function loaded(run: () -> ())
	screens.loaded(vectors, record, run)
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
		s ..= ` {screens.value({}, d.tintField)} {bits(d:imageSize())}`
	end
	log = {}
	Draw.color(1, 0.5, 0.25, 0.75)
	d:draw(10.5, 20.25, 100, 60.5)
	d:draw(10.5, 20.25, 50, 30, 100, 60.5, 0.75, 1.25, 30)
	return s .. ";" .. table.concat(log, ";")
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
				screens.same(drawable(Icon[name]), want[1], name)
				assert.equal(Icon.icons:get(name) == Icon[name], want[2], name)
			end
			assert.equal(Icon.icons.size, vectors.count)
			-- Each character the small font lacks is an F, and said.
			local _, has = string.gsub(vectors.small, "\nchar id=%d%d%d%d+ ", "")
			assert.equal(screens.warned, #Iconc.NAMES - has)
			assert.equal(screens.warned > 0, true)
		end)
	end,

	["each style has what Java's has"] = function()
		loaded(function()
			local names = screens.names()
			for name, want in vectors.drawables do
				screens.same(drawable(Styles[name]), want, name)
			end
			for name, want in vectors.styles do
				local style = Styles[name]
				assert.equal(Class.of(style) ~= nil, true, name)
				assert.equal(string.match(Class.of(style):getName(), "[^.$]+$"), want[1], name)
				for field, has in want[2] do
					assert.equal(screens.value(names, style[field]), has, `{name}.{field}`)
				end
			end
		end)
	end,

	["a scene gets the default styles"] = function()
		loaded(function()
			local names = screens.names()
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
			Fonts.clearIcons()
			Fonts.loadContentIcons()
			check(vectors.content[4], vectors.content[5])
			for _, want in vectors.format do
				assert.equal(UI.formatIcons(want[1]), want[2], want[1])
			end
			for _, want in vectors.glyphs do
				local g, o = Fonts.def:getData():getGlyph(want[1]), Fonts.outline:getData():getGlyph(want[1])
				screens.same(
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
			Fonts.clearIcons()
			Fonts.loadContentIconsHeadless()
			check(vectors.content[2], vectors.content[3])
			assert.equal(content:emoji(), utf8.char(Iconc.blockRouter))
			assert.equal(content:emojiChar(), Iconc.blockRouter)
			assert.equal(content:hasEmoji(), true)
		end)
	end,

	["a host is asked for the fonts Java asks FreeType for"] = function()
		local core: any = Core
		local assets, files, generator = core.assets, core.files, Fonts.generator
		local ok, e = pcall(loaded, function()
			-- Fonts that share no page with the images leave them where they are.
			Fonts.mergeFontAtlas(Core.atlas)

			core.files = {
				internal = function(_self: any, name: string): any
					return { name = name }
				end,
			}
			core.assets = AssetManager.new(function(name: string): any
				return { name = name }
			end)
			-- Each font by what the game calls it, in the order it asks for them.
			local asked: { any } = {}
			local ask = core.assets.load
			function core.assets.load(self: any, name: string, type: any, parameter: any): any
				table.insert(
					asked,
					{ name = name, path = parameter.fontFileName, parameters = parameter.fontParameters }
				)
				return ask(self, name, type, parameter)
			end
			local made: any = { data = { down = -20.5 } }
			function made.getData(self: any): any
				return self.data
			end

			Fonts.loadDefaultFont()
			local outline, tech = asked[1], asked[2]
			assert.equal(#asked, 2)
			Fonts.generator = nil
			assert.errors(function()
				core.assets:finishLoading()
			end, "Fonts: a host has to set Fonts.generator")

			local paths: { [any]: string } = {}
			function Fonts.generator(path: string, parameters: any): any
				paths[parameters] = path
				return made
			end
			table.clear(asked)
			core.assets = AssetManager.new(function(name: string): any
				return { name = name }
			end)
			core.assets.load = function(self: any, name: string, type: any, parameter: any): any
				table.insert(
					asked,
					{ name = name, path = parameter.fontFileName, parameters = parameter.fontParameters }
				)
				return ask(self, name, type, parameter)
			end
			Fonts.loadDefaultFont()
			outline, tech = asked[1], asked[2]
			assert.equal(#asked, 2)
			core.assets:finishLoading()
			assert.equal(outline.name .. " " .. outline.path, "outline fonts/font.woff")
			assert.equal(paths[outline.parameters], outline.path)
			assert.equal(outline.parameters.size, 22)
			assert.equal(outline.parameters.incremental, true)
			assert.equal(outline.parameters.borderColor, Color.darkGray)
			assert.equal(outline.parameters.borderWidth, 2.5)
			-- 0 - 2.5 as an int
			assert.equal(outline.parameters.spaceX, -2)
			assert.equal(tech.name .. " " .. tech.path, "tech fonts/tech.ttf")
			assert.equal(paths[tech.parameters], tech.path)
			assert.equal(tech.parameters.size, 22)
			assert.equal(tech.parameters.borderWidth, 0)
			assert.equal(Fonts.outline, made)
			assert.equal(Fonts.tech, made)
			assert.equal(made.data.down, -30.75)

			table.clear(asked)
			local old = Fonts.getLargeIcon("power")
			assert.equal(Fonts.getLargeIcon("power"), old)
			local large = Fonts.iconLarge
			Fonts.loadFonts()
			assert.equal(Fonts.getLargeIcon("power") ~= old, true)
			assert.equal(#asked, #vectors.asked)
			for i, want in vectors.asked do
				local got = asked[i]
				local p = got.parameters
				-- The recorder's are what's asked before the loader scales the size.
				assert.equal(got.name, want[1])
				assert.equal(got.path, want[2])
				assert.equal(p.size, want[3], got.name)
				assert.equal(p.incremental, want[4], got.name)
				assert.equal(p.characters, want[5], got.name)
				assert.equal(bits(p.borderWidth), want[6], got.name)
				assert.equal(p.shadowOffsetY, want[7], got.name)
				assert.equal(screens.value({}, p.borderColor), want[8], got.name)
				assert.equal(screens.value({}, p.shadowColor), want[9], got.name)
				assert.equal(p.spaceX, 0)
			end
			assert.equal(Fonts.iconLarge, large)
			core.assets:finishLoading()
			for i, want in vectors.asked do
				local got = asked[i]
				local unscaled = got.name == "iconLarge" or got.name == "logic"
				assert.equal(paths[got.parameters], want[2])
				assert.equal(got.parameters.size, if unscaled then want[3] else Num.toInt(want[3] * 1.25), got.name)
				assert.equal((Fonts :: any)[if got.name == "default" then "def" else got.name], made)
			end
			assert.equal(asked[2].parameters.fallback[1](), Fonts.def)
			Fonts.loadExtraFonts()
			assert.equal(#asked, #vectors.asked)
		end)
		core.assets, core.files, Fonts.generator = assets, files, generator
		if not ok then
			error(e, 0)
		end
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
