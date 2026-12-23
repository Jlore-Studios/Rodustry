--!strict
-- Rodustry: original file (GPL-3.0).
-- Font, FontCache and GlyphLayout (src/core/arc/graphics/g2d) against Java's, by data/upstream/vectors/fonts.json
-- (tools/extract/VectorsArcFont.java, whose header says how it is written): font files, some broken, and scripts of random
-- calls on each font, its caches and a layout. The rest is what the port adds.
local fs = require("@lune/fs")
local assert = require("../../../../assert")
local json = require("../../../../../tools/json")
local scenes = require("../../../../scenes")
local Align = require("../../../../../src/core/arc/util/Align")
local ByteArrayInputStream = require("../../../../../src/core/java/ByteArrayInputStream")
local Class = require("../../../../../src/core/java/Class")
local Color = require("../../../../../src/core/arc/graphics/Color")
local Core = require("../../../../../src/core/arc/Core")
local Fi = require("../../../../../src/core/arc/files/Fi")
local Font = require("../../../../../src/core/arc/graphics/g2d/Font")
local FontCache = require("../../../../../src/core/arc/graphics/g2d/FontCache")
local GlyphLayout = require("../../../../../src/core/arc/graphics/g2d/GlyphLayout")
local JavaString = require("../../../../../src/core/java/JavaString")
local MockFiles = require("../../../../../src/core/arc/mock/MockFiles")
local Num = require("../../../../../src/core/java/Num")
local Obj = require("../../../../../src/core/java/Obj")
local Pools = require("../../../../../src/core/arc/util/pooling/Pools")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local StringBuilder = require("../../../../../src/core/java/StringBuilder")
local Texture = require("../../../../../src/core/arc/graphics/Texture")
local TextureAtlas = require("../../../../../src/core/arc/graphics/g2d/TextureAtlas")
local TextureRegion = require("../../../../../src/core/arc/graphics/g2d/TextureRegion")

local f32 = Num.f32
local bits, float = scenes.bits, scenes.float

local ALPHABET = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.,-[]#!"
	.. utf8.char(0xe9, 0x65e5, 0xf15c, 0x1f600)

local HALIGNS = {
	Align.left,
	Align.left,
	Align.center,
	Align.right,
	Align.topRight,
	Align.bottomLeft,
	bit32.bor(Align.center, Align.left),
}
local TRUNCATES: { [number]: string } = { [2] = "", [3] = ".", [4] = "...", [5] = "abc", [6] = "\n" }

local function file(text: string): any
	local Memory: any = setmetatable({}, Fi :: any)
	Memory.__index = Memory
	function Memory.read(_self: any): any
		return ByteArrayInputStream.new(buffer.fromstring(text))
	end
	return setmetatable(Fi.new("fonts/f.fnt") :: any, Memory)
end

local function hash(v: { number }, offset: number, count: number): number
	local h = 1
	for i = offset + 1, offset + count do
		if v[i] ~= f32(v[i]) then
			error(`{v[i]} isn't a float`)
		end
		h = Num.int32(31 * h + Num.floatToIntBits(v[i]))
	end
	return h
end

local function told(d: any): string
	return table.concat({
		bits(d.padTop, d.padRight, d.padBottom, d.padLeft, d.lineHeight, d.capHeight, d.ascent, d.descent, d.down),
		bits(d.blankLineScale, d.scaleX, d.scaleY, d.cursorX, d.spaceXadvance, d.xHeight),
		tostring(d.flipped),
		tostring(d.markupEnabled),
		if d.missingGlyph == nil then "none" else tostring(d.missingGlyph.id),
		if d:getImagePaths() == nil then "none" else table.concat(d:getImagePaths(), ","),
	}, " ")
end

local units, unitCount = JavaString.toChars(ALPHABET)
local function glyph(g: any): string
	local kerned = 1
	for i = 0, unitCount - 1 do
		kerned = Num.int32(31 * kerned + g:getKerning(buffer.readu16(units, i * 2)))
	end
	return `{g.id} {g.srcX} {g.srcY} {g.width} {g.height} {g.xoffset} {g.yoffset} {g.xadvance} {g.page} {g.fixedWidth} {kerned} {bits(
		g.u,
		g.v,
		g.u2,
		g.v2
	)}`
end

local function glyphs(d: any): { string }
	local out = {}
	for page = 1, 128 do
		if d.glyphs[page] ~= nil then
			for i = 1, 512 do
				local g = d.glyphs[page][i]
				if g ~= nil then
					table.insert(out, glyph(g))
				end
			end
		end
	end
	if d.missingGlyph ~= nil then
		table.insert(out, glyph(d.missingGlyph))
	end
	return out
end

local function quoted(list: { string }): string
	return if #list == 0 then "[]" else `["{table.concat(list, '", "')}"]`
end

local function layoutState(l: any): string
	local out = { `{bits(l.width, l.height)} {l.ignoreMarkup}` }
	for _, run in l.runs do
		local ids = 1
		for _, g in run.glyphs do
			ids = Num.int32(31 * ids + g.id)
		end
		local advances = run.xAdvances
		table.insert(
			out,
			`{bits(run.x, run.y, run.width)} {run.color:toString()} {run.glyphs.size} {advances.size} {ids} {hash(
				advances.items,
				0,
				advances.size
			)}`
		)
	end
	return `{table.concat(out, " / ")} = {l:toString()}`
end

local function cacheState(c: any): string
	local out = {
		`{bits(c:getX(), c:getY())} {c:getColor():toString()} {c:usesIntegerPositions()} {c:getLayouts().size}`,
	}
	for i = 0, #c.idx - 1 do
		local v = c:getVertices(i)
		table.insert(out, `{c:getVertexCount(i)} {if v == nil then "none" else `{#v} {hash(v, 0, #v)}`}`)
	end
	return table.concat(out, " / ")
end

local ops: { [string]: (any) -> any } = {
	set3 = function(s)
		s.layout:setText(s.font, s.text)
	end,
	set6 = function(s)
		s.layout:setText(s.font, s.text, s.color, s.a[3], s.halign, s.n[1] < 7)
	end,
	set9 = function(s)
		s.layout:setText(s.font, s.text, s.from, s.to, s.color, s.a[3], s.halign, s.x, s.cut)
	end,
	ignore = function(s)
		s.layout.ignoreMarkup = s.x
	end,
	resetLayout = function(s)
		s.layout:reset()
	end,
	scale1 = function(s)
		s.data:setScale(f32(0.5 + s.a[4]))
	end,
	scale2 = function(s)
		s.data:setScale(f32(0.5 + s.a[4]), f32(0.5 + s.a[5]))
	end,
	scaleBy = function(s)
		s.data:scale(f32(s.a[4] / 4))
	end,
	lineHeight = function(s)
		s.data:setLineHeight(f32(10 + f32(s.a[4] * 20)))
	end,
	markup = function(s)
		s.data.markupEnabled = s.n[1] < 7
	end,
	breaks = function(s)
		s.data.breakChars = if s.x then { string.byte("-,", 1, 2) } else nil
	end,
	missing = function(s)
		s.data.missingGlyph = if s.x then s.data:getFirstGlyph() else nil
	end,
	fixed = function(s)
		if s.n[1] < 3 then
			s.font:setFixedWidthGlyphs("0123456789" .. s.text)
		end
	end,
	blank = function(s)
		s.data.blankLineScale = s.a[4]
	end,
	info = function(s)
		local font, data = s.font, s.data
		return table.concat({
			bits(font:getScaleX(), font:getScaleY(), font:getLineHeight(), font:getSpaceXadvance(), font:getXHeight()),
			bits(font:getCapHeight(), font:getAscent(), font:getDescent()),
			tostring(font:isFlipped()),
			tostring(font:usesIntegerPositions()),
			tostring(font:ownsTexture()),
			tostring(font:isDisposed()),
			font:toString(),
			tostring(data:hasGlyph(string.byte("q"))),
			tostring(data:hasGlyph(string.byte("~"))),
			font:getColor():toString(),
		}, " ")
	end,
	addLayout = function(s)
		s.c:addText(s.layout, s.a[1], s.a[2])
	end,
	textLayout = function(s)
		s.c:setText(s.layout, s.a[1], s.a[2])
	end,
	translate = function(s)
		s.c:translate(s.a[1], s.a[2])
	end,
	position = function(s)
		s.c:setPosition(s.a[1], s.a[2])
	end,
	rotate = function(s)
		s.c:setRotation(s.a[3], s.a[1], s.a[2])
	end,
	tint = function(s)
		s.c:tint(if s.x then s.color else Color.white)
	end,
	retint = function(s)
		s.c:tint(s.color)
		s.c:setColors(Color.white)
		s.c:tint(s.color)
	end,
	slide = function(s)
		if s.x then
			s.c:translate(0, s.a[2])
		else
			s.c:translate(s.a[1], 0)
		end
	end,
	alphas = function(s)
		s.c:setAlphas(s.a[4])
	end,
	colorsFloat = function(s)
		s.c:setColors(s.color:toFloatBits())
	end,
	colorsColor = function(s)
		s.c:setColors(s.color)
	end,
	colors4 = function(s)
		s.c:setColors(s.a[4], s.a[5], s.a[6], s.a[7])
	end,
	colorsRange = function(s)
		s.c:setColors(s.color, s.from, s.to)
	end,
	colorsRangeFloat = function(s)
		s.c:setColors(s.color:toFloatBits(), s.from, s.to)
	end,
	cacheColor = function(s)
		s.c:setColor(s.color)
	end,
	cacheColor4 = function(s)
		s.c:setColor(s.a[4], s.a[5], s.a[6], s.a[7])
	end,
	clear = function(s)
		s.c:clear()
	end,
	draw = function(s)
		s.c:draw()
	end,
	drawAlpha = function(s)
		s.c:draw(if s.x then s.a[4] else 1)
	end,
	drawRange = function(s)
		if s.c:getVertices(0) ~= nil then
			s.c:draw(s.from, s.to)
		end
	end,
	integer = function(s)
		s.c:setUseIntegerPositions(s.x)
	end,
	font3 = function(s)
		return s.font:draw(s.text, s.a[1], s.a[2])
	end,
	font4 = function(s)
		return s.font:draw(s.text, s.a[1], s.a[2], s.halign)
	end,
	font6 = function(s)
		return s.font:draw(s.text, s.a[1], s.a[2], s.a[3], s.halign, s.x)
	end,
	font7 = function(s)
		return s.font:draw(s.text, s.a[1], s.a[2], s.color, f32(0.5 + s.a[4]), s.x, s.halign)
	end,
	font8 = function(s)
		return s.font:draw(s.text, s.a[1], s.a[2], s.from, s.to, s.a[3], s.halign, s.x)
	end,
	font9 = function(s)
		return s.font:draw(s.text, s.a[1], s.a[2], s.from, s.to, s.a[3], s.halign, s.x, s.cut)
	end,
	fontLayout = function(s)
		s.font:draw(s.layout, s.a[1], s.a[2])
	end,
	fontColor = function(s)
		s.font:setColor(s.color)
	end,
	fontColor4 = function(s)
		s.font:setColor(s.a[4], s.a[5], s.a[6], s.a[7])
	end,
	fontInteger = function(s)
		s.font:setUseIntegerPositions(s.x)
	end,
	page = function(s)
		local regions = s.font:getRegions()
		if regions.size < 4 and s.n[1] == 0 then
			regions:add(TextureRegion.new(Texture.new(tostring(regions.size), 64, 64)))
		end
	end,
	newCache = function(s)
		s.caches[2] = if s.x then FontCache.new(s.font) else FontCache.new(s.font, s.n[1] == 7)
	end,
	indexOf = function(s)
		return tostring(Font.indexOf(s.text, string.byte("e"), s.from))
	end,
}
for _, how in { "add", "set" } do
	local name = if how == "add" then "add" else "text"
	local method = how .. "Text"
	ops[name .. 3] = function(s)
		return s.c[method](s.c, s.text, s.a[1], s.a[2])
	end
	ops[name .. 6] = function(s)
		return s.c[method](s.c, s.text, s.a[1], s.a[2], s.a[3], s.halign, s.x)
	end
	ops[name .. 8] = function(s)
		return s.c[method](s.c, s.text, s.a[1], s.a[2], s.from, s.to, s.a[3], s.halign, s.x)
	end
	ops[name .. 9] = function(s)
		return s.c[method](s.c, s.text, s.a[1], s.a[2], s.from, s.to, s.a[3], s.halign, s.x, s.cut)
	end
end

-- What Java throws where the script expects it to.
local EXPECTED = { "Exception: ", "out of bounds", "is empty" }

local function replay(font: any, markup: boolean, steps: any, name: string)
	local data = font:getData()
	data.markupEnabled = markup
	local s: any = { font = font, data = data, layout = GlyphLayout.new() }
	s.caches = { font:getCache(), FontCache.new(font, true) }
	for i, step in steps do
		local op, text, a, n, want = step[1], step[2], step[3], step[4], step[5]
		s.text, s.n = text, n
		s.a = {}
		for k, x in a do
			s.a[k] = float(x)
		end
		s.x = n[1] < 5
		s.c = s.caches[n[6] + 1]
		s.halign, s.cut, s.from, s.to = HALIGNS[n[2] + 1], TRUNCATES[n[3] + 1], n[4], n[5]
		s.color = Color.new(s.a[4], s.a[5], s.a[6], s.a[7])
		scenes.log = {}
		local where = `{name}, step {i - 1} {op}`
		local ok, got = pcall(ops[op], s)
		local failed = ""
		if not ok then
			failed = "failed"
			local known = false
			for _, message in EXPECTED do
				known = known or string.find(got, message, 1, true) ~= nil
			end
			if not known then
				error(`{where}: {got}`, 0)
			end
			got = nil
		end
		local result = ""
		if type(got) == "string" then
			result = got
		elseif got ~= nil then
			result = layoutState(got)
		elseif string.sub(op, 1, 3) == "set" or op == "ignore" or op == "resetLayout" then
			result = layoutState(s.layout)
		end
		local free = {}
		for k, class in { GlyphLayout.GlyphRun, GlyphLayout, Color } :: { any } do
			free[k] = tostring(Pools.get(class, class.new):getFree())
		end
		local parts = {
			result,
			failed,
			table.concat(scenes.log, ";"),
			cacheState(s.caches[1]),
			cacheState(s.caches[2]),
			table.concat(free, " "),
		}
		if string.find(op, "cale") or op == "fixed" or op == "lineHeight" or op == "font7" then
			table.insert(parts, `{told(data)} {if op == "fixed" then Obj.hashCode(quoted(glyphs(data))) else 0}`)
		end
		assert.equal(table.concat(parts, "|"), want, where)
	end
end

local function hosted(run: () -> ())
	scenes.hosted(function()
		local batch: any = Core.batch
		batch.drawVertices = function(_self: any, texture: any, v: { number }, offset: number, count: number)
			scenes.tell(`q{texture:toString()} {count} {hash(v, offset, count)}`)
		end
		run()
	end)
end

local function regions(list: any): any
	local out = Seq.new()
	for i, r in list do
		local texture = Texture.new(tostring(i - 1), r[1], r[2])
		if #r == 6 then
			out:add(TextureRegion.newInt(texture, r[3], r[4], r[5], r[6]))
		else
			local region: any = TextureAtlas.AtlasRegion.new(texture, r[3], r[4], r[5], r[6])
			region.offsetX, region.offsetY = float(r[7]), float(r[8])
			region.packedWidth, region.packedHeight = r[9], r[10]
			region.originalWidth, region.originalHeight = r[11], r[12]
			out:add(region)
		end
	end
	return out
end

-- A font of a file with an a, a b, a space and an m, all at once.
local SMALL = table.concat({
	"info padding=1,2,3,4 spacing=1",
	"common lineHeight=20 base=15 scaleW=64 scaleH=64 pages=1",
	'page id=0 file="a.png"',
	"char id=97 x=1 y=2 width=10 height=12 xoffset=1 yoffset=2 xadvance=11 page=0 chnl=0",
	"char id=98 x=12 y=2 width=9 height=14 xoffset=0 yoffset=1 xadvance=10 page=0 chnl=0",
	"char id=77 x=22 y=2 width=9 height=14 xoffset=0 yoffset=1 xadvance=10 page=0 chnl=0",
}, "\n")

local function region(): any
	return TextureRegion.new(Texture.new("t", 64, 64))
end

local vectors = json.decode(fs.readFile("data/upstream/vectors/fonts.json"))

return {
	["Class knows them as Java's reflection does"] = function()
		for i, class in { Font, FontCache, GlyphLayout } do
			local row = vectors.classes[i]
			local known: any = Class.ofModule(class)
			assert.equal(known:getName(), row[1])
			assert.equal(known.data.kind, row[2], row[1])
			assert.equal(type(row[3]) == "string", false, row[1])
			assert.equal(known.data.super, nil, row[1])
			assert.equal(table.concat(known.data.interfaces or {}, " "), table.concat(row[4], " "), row[1])
			assert.equal(known.data.make, if row[5] then "0" else nil, row[1])
			assert.equal(known.data.opaque, true, row[1])
		end
	end,

	["an empty FontData"] = function()
		assert.equal(told(Font.FontData.new()), vectors.empty)
	end,

	["a font file that is broken, or odd, reads as Java's does"] = function()
		assert.equal(#vectors.broken, 104)
		for i, case in vectors.broken do
			local ok, got = pcall(function(): string
				local d = Font.FontData.new(file(case[1]), case[2])
				return `{told(d)} {quoted(glyphs(d))}`
			end)
			assert.equal(got, case[3], `file {i - 1}, {ok}`)
		end
	end,

	["fonts, their caches and layouts do what Java's do, to the bit"] = function()
		assert.equal(#vectors.fonts, 60)
		hosted(function()
			for i, case in vectors.fonts do
				Pools.clear()
				local data = Font.FontData.new(file(case[1]), case[2])
				assert.equal(told(data), case[3], `font {i - 1}`)
				local images = regions(case[5])
				local font = Font.new(data, if images.size == 1 and i % 2 == 1 then images:first() else images, case[4])
				assert.equal(#glyphs(data), #case[6], `font {i - 1}'s glyphs`)
				for k, g in glyphs(data) do
					assert.equal(g, case[6][k], `font {i - 1}`)
				end
				replay(font, (i - 1) % 4 ~= 0, case[7], `font {i - 1}`)
			end
		end)
	end,

	["the constructors that take a file and a region"] = function()
		local font = Font.new(file(SMALL), region())
		assert.equal(font:isFlipped(), false)
		assert.equal(font:usesIntegerPositions(), true)
		assert.equal(font:ownsTexture(), false)
		assert.equal(font:toString(), "f")
		assert.equal(Font.instanceOf(font), true)
		assert.equal(font:getRegion(), font:getRegion(0))
		assert.equal(Font.new(file(SMALL), region(), true):isFlipped(), true)
		assert.equal(font:getData():getFontFile():name(), "f.fnt")
		assert.equal(font:getData():getImagePath(0), "fonts/a.png")
		assert.equal(font:getData():getGlyph(97):toString(), "a")
		assert.equal(
			GlyphLayout.new(font, "ab").width,
			GlyphLayout.new(font, "ab", Color.white, 0, Align.left, false).width
		)
		assert.equal(GlyphLayout.new(true).ignoreMarkup, true)
		assert.equal(GlyphLayout.new():toString(), "")
	end,

	["a layout that ignores markup keeps its tags, whatever the font does"] = function()
		local font = Font.new(file(SMALL), region())
		font:getData().markupEnabled = true
		font:getData().missingGlyph = font:getData():getGlyph(98)
		assert.equal(GlyphLayout.new(font, "[red]a[[b").runs.size, 1)
		assert.equal(GlyphLayout.new(font, "[red]a[[b").runs:first().glyphs.size, 3)
		local plain = GlyphLayout.new(true)
		plain:setText(font, "[red]a[[b")
		assert.equal(plain.runs:first().glyphs.size, 9)
		assert.equal(font:getData().markupEnabled, true)
	end,

	["a text can be a StringBuilder"] = function()
		local font = Font.new(file(SMALL), region())
		local builder = StringBuilder.new()
		builder:append("ab")
		assert.equal(GlyphLayout.new(font, builder):toString(), GlyphLayout.new(font, "ab"):toString())
	end,

	["a font that owns its textures disposes them"] = function()
		local font = Font.new(file(SMALL), region())
		font:dispose()
		assert.equal(font:getRegion().texture:isDisposed(), false)
		font:setOwnsTexture(true)
		assert.equal(font:isDisposed(), false)
		font:dispose()
		assert.equal(font:getRegion().texture:isDisposed(), true)
		assert.equal(font:isDisposed(), true)
	end,

	["obtain and free go through the pool"] = function()
		Pools.clear()
		local layout = GlyphLayout.obtain()
		layout.ignoreMarkup = true
		layout:free()
		assert.equal(GlyphLayout.obtain(), layout)
		assert.equal(layout.ignoreMarkup, false)
	end,

	["what a font can't do says so"] = function()
		local font = Font.new(file(SMALL), region())
		local data = font:getData()
		assert.errors(function()
			data:load(file(SMALL), false)
		end, "IllegalStateException: Already loaded.")
		assert.errors(function()
			data:setScale(0)
		end, "IllegalArgumentException: scaleX cannot be 0.")
		assert.errors(function()
			data:setScale(1, 0)
		end, "IllegalArgumentException: scaleY cannot be 0.")
		assert.errors(function()
			Font.FontData.new():getFirstGlyph()
		end, "ArcRuntimeException: No glyphs found.")
		assert.errors(function()
			Font.new(Font.FontData.new(), nil, true)
		end, "IllegalArgumentException: If no regions are specified, the font data must have an images path.")
		local core: any = Core
		local files = core.files
		core.files = MockFiles.new()
		for _, make in
			{
				function()
					Font.new(file(SMALL))
				end,
				function()
					Font.new(file(SMALL), true)
				end,
				function()
					Font.new(file(SMALL), Fi.new("fonts/a.png"), false)
				end,
			}
		do
			assert.errors(make, "Font: not yet ported (the image ")
		end
		core.files = files
	end,
}
