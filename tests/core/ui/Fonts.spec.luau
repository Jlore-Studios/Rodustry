--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's fonts, the content's icons in them, the interface's icons, and the text the world draws, against Java's by
-- data/upstream/vectors/gamefonts.json (tools/extract/VectorsView.java, fonts). Then src/view/HostFonts, which makes the
-- fonts of what a host measures.
local fs = require("@lune/fs")
local assert = require("../../assert")
local drawn = require("../../drawn")
local gamefonts = require("../../gamefonts")
local json = require("../../../tools/json")
local keep = require("../../keep")
local AssetManager = require("../../../src/core/arc/assets/AssetManager")
local BlockStatus = require("../../../src/core/world/meta/BlockStatus")
local Building: any = require("../../../src/core/entities/Building")
local Color = require("../../../src/core/arc/graphics/Color")
local ContentType = require("../../../src/core/ctype/ContentType")
local Core = require("../../../src/core/arc/Core")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw")
local Drawf = require("../../../src/core/graphics/Drawf")
local Font = require("../../../src/core/arc/graphics/g2d/Font")
local Fonts: any = require("../../../src/core/ui/Fonts")
local HostFonts = require("../../../src/view/HostFonts")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local Icon = require("../../../src/core/gen/Icon")
local ItemModule: any = require("../../../src/core/world/modules/ItemModule")
local LExecutor = require("../../../src/core/logic/LExecutor")
local Locale = require("../../../src/core/java/Locale")
local LogicDisplay = require("../../../src/core/world/blocks/logic/LogicDisplay")
local LVar = require("../../../src/core/logic/LVar")
local MapObjectives: any = require("../../../src/core/game/MapObjectives")
local Num = require("../../../src/core/java/Num")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local Scl = require("../../../src/core/arc/scene/ui/layout/Scl")
local Seq = require("../../../src/core/arc/struct/Seq")
local Sprites = require("../../../src/view/Sprites")
local Team = require("../../../src/core/game/Team")
local Tile: any = require("../../../src/core/world/Tile")
local Tiles: any = require("../../../src/core/world/Tiles")
local Time = require("../../../src/core/arc/util/Time")
local UI = require("../../../src/core/core/UI")
local UnitStance = require("../../../src/core/ai/UnitStance")
local UnitPayload: any = require("../../../src/core/world/blocks/payloads/UnitPayload")
local Vars: any = require("../../../src/core/Vars")
local World: any = require("../../../src/core/core/World")
local WorldLabelComp = require("../../../src/core/entities/comp/WorldLabelComp")
local vectors: any = json.decode(fs.readFile("data/upstream/vectors/gamefonts.json"))

local function same(got: { any }, want: { any }, what: string)
	for i = 1, math.max(#got, #want) do
		local a, b = got[i], want[i]
		if a ~= b and not (type(a) == "number" and type(b) == "number" and drawn.near(a, b)) then
			error(`{what}, entry {i}: got {a}, Java {b}`, 0)
		end
	end
end

-- A color as VectorsView writes it: its packed bits, unsigned.
local function bits(color: any): number
	return bit32.bor(Num.floatToIntBits(color:toFloatBits()), 0)
end

local function told(region: any): { any }
	return { region.texture.name, region.u, region.v, region.u2, region.v2, region.width, region.height }
end

local function told2(g: any): { any }
	local out: { any } = { g.id, g.srcX, g.srcY, g.width, g.height, g.xoffset, g.yoffset, g.xadvance }
	for _, value in { g.fixedWidth, g.page, g.u, g.v, g.u2, g.v2 } :: { any } do
		table.insert(out, value)
	end
	return out
end

local function icons(want: any)
	for name, value in want.names do
		assert.equal(Fonts.getUnicode(name), value[1], name)
		assert.equal(Fonts.getUnicodeStr(name), value[2], name)
		assert.equal(Fonts.hasUnicodeStr(name), true, name)
	end
	assert.equal(Fonts.getUnicode("nothing"), 0)
	assert.equal(Fonts.getUnicodeStr("nothing"), "")
	assert.equal(Fonts.hasUnicodeStr("nothing"), false)
	for i, emoji in want.teams do
		assert.equal(Team.baseTeams[i].emoji, emoji)
	end
end

-- Java's fonts, and the icons of the sprites' atlas in them.
local function client(): any
	local list = drawn.setupRenderer()
	Core.atlas = Sprites.atlas()
	gamefonts.load(vectors.files)
	Fonts.loadContentIcons()
	return list
end

-- A world of 20 by 20 stone tiles, as Vars.world. Returns stone and air.
local function ground(): (any, any)
	local world = World.new()
	Vars.world = world
	world.tiles = Tiles.new(20, 20)
	local stone, air = Vars.content:block("stone"), Vars.content:block("air")
	for x = 0, 19 do
		for y = 0, 19 do
			world.tiles:set(x, y, Tile.new(x, y, stone, air, air))
		end
	end
	return stone, air
end

local own: any

local function test(body: () -> ()): () -> ()
	return function()
		-- Its own content, made once: another spec's may not be initialized.
		if own == nil then
			Vars.init()
			Vars.content:createBaseContent()
			Vars.content:init()
			own = Vars.content
		end
		Vars.content = own
		local lighting, ambient = Vars.state.rules.lighting, Vars.state.rules.ambientLight
		local ok, why = pcall(body)
		Fonts.clearIcons()
		Icon.unload()
		Scl.setProduct(1)
		if Core.batch ~= nil then
			Draw.reset()
			Draw.z(0)
		end
		Vars.state.rules.lighting, Vars.state.rules.ambientLight = lighting, ambient
		if not ok then
			error(why, 0)
		end
	end
end

local function face(): any
	return {
		metrics = function(size: number): any
			return {
				ascender = size * 0.9,
				descender = -size * 0.2,
				height = size * 1.2,
				xHeight = size * 0.5,
				capHeight = size * 0.7,
			}
		end,
		advance = function(code: number, size: number): number?
			return if code >= 0xE000 then nil elseif code == 32 then size / 4 else size / 2 + code % 3
		end,
		kerning = function(first: number, second: number, _size: number): number
			return if first == 65 and second == 86 then -2 else 0
		end,
	}
end

local tests = {
	["a font is asked for by the name, the file and the parameter Java's is"] = function()
		local locale = Locale.getDefault()
		local ok, why = pcall(function()
			for _, case in vectors.loads do
				local loads: { any } = {}
				local loader: any
				Core.assets = {
					setLoader = function(_self: any, type: any, _suffix: any, made: any)
						assert.equal(type, Font)
						loader = made
					end,
					load = function(_self: any, name: string, _type: any, parameter: any): any
						table.insert(loads, { name = name, parameter = parameter })
						return {}
					end,
				} :: any
				Fonts.generator = function(_file: string, parameter: any): any
					return parameter
				end
				Locale.setDefault(if case.japanese then Locale.new("ja") else Locale.ENGLISH)
				Scl.setProduct(case.scale)
				Fonts.loadDefaultFont()
				Fonts.loadFonts()
				Fonts.loadExtraFonts()
				assert.equal(#loads, #case.loads)
				for i, want in case.loads do
					local load = loads[i]
					local p = load.parameter.fontParameters
					assert.equal(load.name, want[1])
					assert.equal(load.parameter.fontFileName, want[2])
					assert.equal(p.characters, want[3], `{load.name}'s characters`)
					for pass = 1, 2 do
						local made = loader:loadSync(nil, load.name, nil, load.parameter)
						assert.equal(made, p)
						local w = want[3 + pass]
						same(
							{ p.size, p.incremental, p.borderWidth, bits(p.borderColor) },
							{ w[1], w[2], w[3], w[4] },
							load.name
						)
						same(
							{ p.shadowOffsetY, bits(p.shadowColor), p.spaceX, #p.fallback },
							{ w[6], w[7], w[8], w[10] },
							load.name
						)
						-- The port has no field for these, which are always 0.
						same({ 0, 0 }, { w[5], w[9] }, load.name)
						assert.equal(p.magFilter.name, w[11])
						assert.equal(p.minFilter.name, w[12])
					end
				end
			end
		end)
		Locale.setDefault(locale)
		assert.truthy(ok, tostring(why))
	end,

	["loading the fonts sets them, and a host has to make them"] = function()
		Core.files = {
			internal = function(_self: any, name: string): any
				return { name = name }
			end,
		} :: any
		Core.assets = AssetManager.new(function(name: string): any
			return { name = name }
		end) :: any
		Fonts.loadDefaultFont()
		local ok, why = pcall(function()
			Core.assets:finishLoading()
		end)
		assert.equal(ok, false)
		assert.truthy(string.find(tostring(why), "a host has to set Fonts.generator", 1, true), tostring(why))

		Core.assets = AssetManager.new(function(name: string): any
			return { name = name }
		end) :: any
		local faces = {}
		for _, name in { "font.woff", "tech.ttf", "monospace.woff", "icon.ttf", "logic.ttf" } do
			faces["fonts/" .. name] = face()
		end
		Fonts.generator = HostFonts.generator(faces)
		Fonts.loadDefaultFont()
		Fonts.loadFonts()
		Core.assets:finishLoading()
		for _, name in { "def", "outline", "icon", "iconLarge", "logic", "monospace", "tech" } do
			assert.truthy(Font.instanceOf(Fonts[name]), name)
		end
		-- 22 a line, and half as much again.
		assert.equal(Fonts.tech.data.down, -33)
		assert.equal(Fonts.def.data.down, -22)
		-- What monospace lacks comes from the default font.
		Fonts.def.data:setGlyph(0xF838, Fonts.def.data:getGlyph(65))
		assert.equal(Fonts.monospace.data:getGlyph(0xF838), Fonts.def.data:getGlyph(65))
	end,

	["a server has the icons as characters"] = test(function()
		Fonts.loadContentIconsHeadless()
		icons(vectors.headless)
		assert.equal(Fonts.unicodeToName(63743), nil)
	end),

	["a client has the interface's icons as glyphs of its fonts"] = test(function()
		client()
		icons(vectors.client)
		for i, want in vectors.glyphs do
			local glyph = Fonts.def:getData():getGlyph(want[1])
			assert.equal(Fonts.outline:getData():getGlyph(want[1]), glyph)
			assert.equal(Fonts.unicodeToName(want[1]), vectors.named[i])
			same(told2(glyph), want, vectors.named[i])
		end
		for _, want in vectors.lookups do
			assert.equal(Fonts.unicodeToName(want[1]), want[2])
		end
		for _, case in vectors.formatted do
			assert.equal(UI.formatIcons(case[1]), case[2])
		end
		for _, case in vectors.times do
			assert.equal(UI.formatTime(case[1]), case[2])
		end
		for _, type in ContentType.all do
			for _, c in Vars.content:getBy(type) do
				if c.emoji == nil or c.minfo ~= nil and c.minfo.mod ~= nil then
					continue
				end
				local want = vectors.emoji[`{type.name} {c.name}`]
				assert.equal(c:hasEmoji(), want ~= nil, c.name)
				assert.equal(c:emojiChar(), if want == nil then 0 else want[1], c.name)
				assert.equal(c:emoji(), if want == nil then "" else want[2], c.name)
			end
		end
	end),

	["the interface's icons are Java's drawables"] = test(function()
		local list = client()
		Icon.load()
		for _, want in vectors.drawables do
			local name, at = want[1], want[6]
			local icon = Icon.icons:get(name)
			assert.equal(Icon[name], icon)
			same(told(icon:getRegion()), want[2], name)
			same({ icon:getMinWidth(), icon:getMinHeight(), icon:imageSize() }, { want[3], want[4], want[5] }, name)
			list:begin()
			icon:draw(at[1], at[2], at[3], at[4])
			list:finish()
			assert.equal(drawn.difference(list, want[7], true), nil, name)
			list:begin()
			icon:draw(at[1], at[2], 3, 4, at[3], at[4], 1.5, -0.75, 30)
			list:finish()
			assert.equal(drawn.difference(list, want[8], true), nil, name)
		end
		for _, want in vectors.large do
			local region = Fonts.getLargeIcon(want[1])
			assert.equal(Fonts.getLargeIcon(want[1]), region)
			same(told(region), want[2], want[1])
		end
		assert.equal(UnitStance.stop:getIcon(), Icon.icons:get(UnitStance.stop.icon))
	end),

	["text in the world is drawn as Java draws it"] = test(function()
		local list = client()
		for i, case in vectors.texts do
			local x, y, size, rotation, layer, camera, factor = table.unpack(case.numbers)
			local align, line, flags, tx, ty = table.unpack(case.ints)
			local color = Color.new(table.unpack(case.color))
			local block = Vars.content:block(case.block)
			Scl.setProduct(case.scl)
			Fonts.outline:setUseIntegerPositions(case.integer)
			Vars.renderer.pixelate = case.pixelate
			Vars.renderer.camerascale = camera
			list:begin()
			Draw.reset()
			Draw.z(5)
			local width: any = 0
			if case.kind == 0 then
				Drawf.text(case.text, x, y, color)
			elseif case.kind == 1 then
				Drawf.text(case.text, x, y, color, size, align)
			elseif case.kind == 2 then
				Drawf.text(case.text, x, y, rotation, color, size, align)
			elseif case.kind == 3 then
				width = block:drawPlaceText(case.text, tx, ty, case.bool)
			elseif case.kind == 4 then
				width = block:drawPlaceText(case.text, tx, ty, color, case.bool)
			elseif case.kind == 5 then
				WorldLabelComp.drawAt(case.text, x, y, layer, flags, size, align, line)
			elseif case.kind == 6 then
				local marker = MapObjectives.TextMarker.new(case.text, x, y, size, flags)
				marker.textAlign, marker.lineAlign = align, line
				marker:draw(factor)
			else
				local marker = MapObjectives.ShapeTextMarker.new(case.text, x, y, 6, rotation, 9, align)
				marker.fontSize, marker.flags, marker.lineAlign, marker.color = size, flags, line, color
				marker:draw(factor)
			end
			list:finish()
			assert.equal(drawn.difference(list, case.drawn), nil, `text {i}`)
			assert.truthy(drawn.near(width, case.width), `text {i}: a width of {width}, Java {case.width}`)
			assert.truthy(drawn.near(Draw.z(), case.after), `text {i}: at {Draw.z()} after, Java {case.after}`)
			assert.equal(Fonts.outline:usesIntegerPositions(), case.integer)
			assert.equal(Fonts.outline:getData().scaleX, 1)
			assert.equal(Fonts.outline:getColor():equals(Color.white), true)
		end
	end),

	["a player's unit says how many items it carries"] = test(function()
		local list = client()
		local UnitTypes = require("../../../src/core/content/UnitTypes") :: any
		local copper = Vars.content:item("copper")
		local copperIcon = copper.fullIcon
		copper.fullIcon = Core.atlas:find("plain")
		local circles = {}
		Time.time = 37.5
		local ok, why = pcall(function()
			for i, case in vectors.stacks do
				local type = UnitTypes[case.type]
				circles[type] = circles[type] or { type.itemCircleRegion }
				type.itemCircleRegion = Core.atlas:find("ring-item")
				local unit: any = type:create(Team.sharded)
				unit.x, unit.y, unit.rotation, unit.itemTime = table.unpack(case.at)
				unit.stack:set(copper, case.amount)
				unit.isLocal = function(): boolean
					return true
				end
				Vars.renderer.pixelate = false
				list:begin()
				Draw.reset()
				Draw.z(5)
				type:drawUnitItems(unit)
				list:finish()
				assert.equal(drawn.difference(list, case.drawn), nil, `stack {i}`)
			end
		end)
		copper.fullIcon = copperIcon
		for type, kept in circles do
			type.itemCircleRegion = kept[1]
		end
		assert.truthy(ok, tostring(why))
	end),

	["a core says why it can't be placed, and a unit factory when it starts"] = test(function()
		local list = client()
		Vars.renderer.pixelate = false
		Core.bundle = I18NBundle.createEmptyBundle()
		Core.bundle:setProperties(
			ObjectMap.of(
				"bar.corefloor",
				"Needs a [accent]floor",
				"bar.corereq",
				"On a core",
				"bar.noresources",
				"Too few\nitems",
				"rules.unitfactoryactivation.objective",
				"Units in [accent]{0}[]!"
			)
		)
		local stone, air = ground()
		-- The core's own tiles.
		for x = 3, 5 do
			for y = 5, 7 do
				Vars.world.tiles:set(x, y, Tile.new(x, y, stone, air, Vars.content:block("core-shard")))
			end
		end
		local rules = Vars.state.rules
		local infinite, cost, delayed, ticks =
			rules.infiniteResources, rules.buildCostMultiplier, rules.unitFactoryActivationDelay, Vars.state.tick
		local ok, why = pcall(function()
			for i, case in vectors.reasons do
				local core: any = { items = ItemModule.new() }
				for _, item in Vars.content:items() do
					core.items:set(item, case.amount)
				end
				Vars.player = {
					team = function(): any
						return {
							core = function(): any
								return if case.core then core else nil
							end,
						}
					end,
				}
				rules.infiniteResources, rules.buildCostMultiplier = case.infinite, case.cost
				list:begin()
				Draw.reset()
				Draw.z(5)
				Vars.content:block(case.block):drawPlace(case.at[1], case.at[2], 0, case.valid)
				list:finish()
				assert.equal(drawn.difference(list, case.drawn), nil, `reason {i}`)
			end
			for i, case in vectors.factories do
				local factory: any = Building.new()
				factory.block, factory.team = Vars.content:block(case.block), Team.sharded
				factory.tile = Tile.new(case.at[1], case.at[2], stone, air, air)
				factory.status = function(): any
					return BlockStatus.inactiveUnitFactory
				end
				rules.unitFactoryActivationDelay, Vars.state.tick = case.wait, case.tick
				list:begin()
				Draw.reset()
				Draw.z(5)
				factory:drawSelect()
				list:finish()
				assert.equal(drawn.difference(list, case.drawn), nil, `factory {i}`)
			end
		end)
		rules.infiniteResources, rules.buildCostMultiplier = infinite, cost
		rules.unitFactoryActivationDelay, Vars.state.tick = delayed, ticks
		assert.truthy(ok, tostring(why))
	end),

	["a payload's warnings and a disabled building's mark are icons"] = test(function()
		local list = client()
		Icon.load()
		local block = Vars.content:block("deconstructor")
		block:load()
		local stone, air = ground()
		for i, case in vectors.marks do
			local unit: any = {
				x = case.unit[1],
				y = case.unit[2],
				elevation = 1,
				type = { draw = function() end },
			}
			local payload = UnitPayload.new(unit)
			local building: any = block:newBuilding()
			building.block, building.team = block, Team.sharded
			building.tile = Tile.new(5, 5, stone, air, air)
			building.x, building.y = table.unpack(case.building)
			Time.delta = case.delta
			payload.overlayTime, building.overlayTime = case.time, case.time
			list:begin()
			Draw.reset()
			Draw.z(5)
			payload:draw()
			assert.equal(unit.elevation, 1)
			building:draw()
			building:drawDisabled()
			list:finish()
			assert.equal(drawn.difference(list, case.drawn), nil, `mark {i}`)
			same(
				{ payload.overlayTime, building.overlayTime, Draw.z() },
				{ case.after[1], case.after[2], case.layer },
				`mark {i}`
			)
		end
	end),

	["a label draws, shows and ends as Java's"] = test(function()
		local list = client()
		for i, case in vectors.labels do
			local text, numbers, flags, parent, expires =
				case.label[1], case.label[2], case.label[3], case.label[4], case.label[5]
			local ends = { 0, 0 }
			local label: any = table.clone(WorldLabelComp.fields)
			if i > 1 then
				label.text = text
				label.fontSize, label.z, label.duration, label.flags = numbers[3], numbers[4], numbers[5], flags
			end
			label.x, label.y = numbers[1], numbers[2]
			label.parent = if parent == nil then nil else { x = parent[1], y = parent[2] }
			label.hide = function()
				ends[1] += 1
			end
			if expires then
				label.expired = function()
					ends[2] += 1
				end
			end
			same({
				label.text or "",
				label.fontSize,
				label.z,
				label.duration,
				label.flags,
				WorldLabelComp.clipSize(label),
			}, { text or "", numbers[3], numbers[4], numbers[5], flags, case.clip }, `label {i}`)
			list:begin()
			Draw.reset()
			Draw.z(5)
			WorldLabelComp.draw(label)
			list:finish()
			assert.equal(drawn.difference(list, case.drawn), nil, `label {i}`)
			Time.delta = case.delta
			for n, want in case.updates do
				WorldLabelComp.update(label)
				same({ label.duration, ends[1], ends[2] }, want, `label {i}, update {n}`)
			end
		end
	end),

	["a processor prints Java's characters on a display"] = test(function()
		client()
		Vars.headless = false
		for i, case in vectors.prints do
			local before, text, x, y, align, commands, left = table.unpack(case)
			local exec: any = LExecutor.new()
			for _ = 1, before do
				exec.graphicsBuffer:add(0, 0)
			end
			exec.textBuffer:append(text)
			local vars = {}
			for n, value in { x, y, align } do
				vars[n] = LVar.new("v")
				vars[n]:setnum(value)
			end
			local a = vars[3]
			LExecutor.DrawI.new(LogicDisplay.commandPrint, vars[1], vars[2], a, a, a, a):run(exec)
			local got = {}
			for n = before, exec.graphicsBuffer.size - 1 do
				table.insert(got, string.format("%08x%08x", exec.graphicsBuffer:get(n)))
			end
			assert.equal(table.concat(got, " "), table.concat(commands, " "), `print {i}`)
			assert.equal(exec.textBuffer:length(), left)
		end
	end),

	["a glyph no font has is an F, or an icon the atlas has"] = test(function()
		client()
		local f = Fonts.icon:getData():getGlyph(string.byte("F"))
		assert.equal(Fonts.getGlyph(Fonts.icon, 0x4E00).glyph, f)
	end),

	["a host's font lays out by what the host measures"] = function()
		local parameter = {
			size = 20,
			characters = "\0AV",
			borderWidth = 2.5,
			spaceX = -1,
			shadowOffsetY = 2,
			fallback = {},
			minFilter = drawn.setup() and Core.atlas:find("white").texture.minFilter,
			magFilter = Core.atlas:find("white").texture.magFilter,
		}
		local font = HostFonts.new("fonts/font.woff", face(), parameter)
		local data = font:getData()
		assert.equal(data.lineHeight, 24)
		assert.equal(data.down, -24)
		assert.equal(data.capHeight, 16)
		assert.equal(data.ascent, 2)
		assert.equal(data.descent, -4)
		assert.equal(data.xHeight, 10)
		assert.equal(data.spaceXadvance, 5)
		local a, v = data:getGlyph(65), data:getGlyph(86)
		-- 10 wide and 2 more, the border's 2 and one less.
		same(
			{ a.width, a.height, a.xoffset, a.yoffset, a.xadvance, v.xadvance },
			{ 12, 22, 0, -22, 13, 13 },
			"the glyphs"
		)
		assert.equal(a:getKerning(86), -2)
		assert.equal(v:getKerning(65), 0)
		assert.equal(data:getGlyph(65), a)
		-- What the host lacks is its box for that.
		assert.equal(data:getGlyph(0xE801), data.missingGlyph)
		assert.equal(data.missingGlyph.id, 0)
		-- A font has no such box unless its characters ask for one.
		local plain = table.clone(parameter)
		plain.characters = "AB"
		assert.equal(HostFonts.new("plain", face(), plain):getData().missingGlyph, nil)
		local other = HostFonts.new("other", face(), parameter)
		other:getData():setGlyph(0xE801, a)
		font:getData():addFallback(font:getData())
		font:getData():addFallback(other:getData())
		assert.equal(data:getGlyph(0xE801), a)
		data:setOverride(other:getData())
		assert.equal(data:getGlyph(66), other:getData():getGlyph(66))
	end,

	["a quad of a host's font says which character or image it shows"] = test(function()
		local list = drawn.setupRenderer()
		Core.atlas = Sprites.atlas()
		local parameter = {
			size = 18,
			characters = "\0",
			borderWidth = 0,
			spaceX = 0,
			shadowOffsetY = 0,
			fallback = {},
			minFilter = Core.atlas:find("white").texture.minFilter,
			magFilter = Core.atlas:find("white").texture.magFilter,
		}
		Fonts.def = HostFonts.new("fonts/font.woff", face(), parameter)
		Fonts.outline = HostFonts.new("fonts/font.woff", face(), parameter)
		Fonts.mergeFontAtlas(Core.atlas)
		Fonts.loadContentIcons()
		local shown = {}
		for _, font in { Fonts.def, Fonts.outline } do
			list:begin()
			font:draw(`Aé{Fonts.getUnicodeStr("copper")}漢{Fonts.getUnicodeStr("duo")}`, 10, 20)
			list:finish()
			for i = 0, list.count - 1 do
				local _, _, _, u, v = list:corner(i, 0)
				local _, _, _, u2, v2 = list:corner(i, 2)
				local code, region = HostFonts.find(list:source(i), u, v, u2, v2)
				table.insert(shown, if region ~= nil then region.name else code)
			end
		end
		local copper, duo = "item-copper-ui", "block-duo-ui"
		same(shown, { 65, 0xE9, copper, 0x6F22, duo, 65, 0xE9, copper, 0x6F22, duo }, "shown")
		assert.equal(HostFonts.find(Core.atlas:find("white").texture, 0, 0, 1, 1), nil)
		-- A character larger than its place on the page is all in it: no quad reaches into the next one's.
		local wide: any = face()
		wide.advance = function(): number?
			return 300
		end
		local large = HostFonts.new("wide", wide, parameter):getData():getGlyph(65)
		assert.equal(large.width > 256, true)
		assert.truthy(drawn.near(large.u2 - large.u, 1 / 256), tostring(large.u2 - large.u))
		assert.equal((HostFonts.find(Fonts.def:getRegion().texture, large.u, large.v, large.u2, large.v2)), 65)
		assert.equal(Seq.instanceOf(Fonts.def:getRegions()), true)
		local message = select(
			2,
			pcall(function()
				HostFonts.generator({})("fonts/none.ttf", parameter)
			end)
		)
		assert.equal(message, "HostFonts: there is no face for fonts/none.ttf")
	end),
}

return keep({ Core, Fonts, Time, Vars }, tests)
