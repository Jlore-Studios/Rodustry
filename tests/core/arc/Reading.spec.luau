--!strict
-- Rodustry: original file (GPL-3.0).
-- What the view lane's second reading of arc.scene and arc.graphics found (docs/lanes/view.md, 14), held to Java's answers
-- in reading.json (tools/extract/VectorsViewReading.java, whose header has the format).
local assert = require("../../assert")
local Actions = require("../../../src/core/arc/scene/actions/Actions")
local Align = require("../../../src/core/arc/util/Align")
local BaseDrawable = require("../../../src/core/arc/scene/style/BaseDrawable")
local Class = require("../../../src/core/java/Class")
local ClickListener = require("../../../src/core/arc/scene/event/ClickListener")
local Color = require("../../../src/core/arc/graphics/Color")
local Core = require("../../../src/core/arc/Core")
local Element = require("../../../src/core/arc/scene/Element")
local Fi = require("../../../src/core/arc/files/Fi")
local Files = require("../../../src/core/arc/Files")
local Font = require("../../../src/core/arc/graphics/g2d/Font")
local GlyphLayout = require("../../../src/core/arc/graphics/g2d/GlyphLayout")
local Group = require("../../../src/core/arc/scene/Group")
local images = require("../../images")
local JavaString = require("../../../src/core/java/JavaString")
local json = require("../../../tools/json")
local keep = require("../../keep")
local KeyCode = require("../../../src/core/arc/input/KeyCode")
local Pixmap = require("../../../src/core/arc/graphics/Pixmap")
local PixmapIO = require("../../../src/core/arc/graphics/PixmapIO")
local Scene = require("../../../src/core/arc/scene/Scene")
local scenes = require("../../scenes")
local Table = require("../../../src/core/arc/scene/ui/layout/Table")
local TextArea = require("../../../src/core/arc/scene/ui/TextArea")
local TextField = require("../../../src/core/arc/scene/ui/TextField")
local Texture = require("../../../src/core/arc/graphics/Texture")
local TextureAtlas = require("../../../src/core/arc/graphics/g2d/TextureAtlas")
local TextureRegion = require("../../../src/core/arc/graphics/g2d/TextureRegion")

local bits, float = scenes.bits, scenes.float
local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/reading.json"))

local function font(): any
	local data = (Font :: any).FontData.new(scenes.fontFile(vectors.font), false)
	return Font.new(data, TextureRegion.new(Texture.new("font", 256, 256)), true)
end

-- A font that says which part of a text it draws, and where.
local function toldFont(): any
	local one: any = font()
	function one.draw(self: any, str: any, x: number, y: number, a: any, b: any, c: any, ...: any): any
		local units = JavaString.toChars(str)
		scenes.tell("text", buffer.readstring(buffer.fromstring(str), a, b - a), bits(x, y))
		assert.equal(buffer.len(units) >= b * 2, true)
		return (Font :: any).draw(self, str, x, y, a, b, c, ...)
	end
	return one
end

local function told(name: string): any
	local class: any = setmetatable({}, BaseDrawable :: any)
	class.__index = class
	function class.draw(_self: any, x: number, y: number, width: number, height: number)
		scenes.tell(name, bits(x, y, width, height))
	end
	local one = setmetatable({}, class)
	BaseDrawable.construct(one)
	return one
end

-- What Java's exception says, as the recorder writes it. A NullPointerException's own text isn't compared.
local function answer(job: () -> any): string
	local ok, result = pcall(job)
	if ok then
		return tostring(result)
	end
	local text = tostring(result)
	return if string.find(text, "^NullPointerException") ~= nil then "NullPointerException" else text
end

local function play(height: number, steps: { any }, name: string)
	local scene: any = Scene.new()
	Core.scene = scene
	local style = (TextField :: any).TextFieldStyle.new()
	style.font = toldFont()
	style.fontColor = Color.white
	style.cursor, style.selection = told("cursor"), told("selection")
	local area: any = TextArea.new("", style)
	scene:add(area)
	area:setBounds(10, 20, 200, height)
	scene:setKeyboardFocus(area)
	for i, step in steps do
		local op, with, want = step[1], step[2], step[3]
		scenes.log = {}
		local ok, why = pcall(function()
			if op == "type" then
				scene:keyTyped(string.byte(with))
			elseif op == "append" then
				area:appendText(with)
			elseif op == "height" then
				area:setHeight(tonumber(with))
			elseif op == "key" then
				local key = if with == "up" then KeyCode.up else KeyCode.down
				scene:keyDown(key)
				scene:keyUp(key)
			elseif op == "draw" then
				area:draw()
			else
				local two = string.split(with, " ")
				local a, b = tonumber(two[1]), tonumber(two[2])
				if op == "select" then
					area:setSelection(a, b)
				else
					area:getDefaultInputListener():touchDown({}, a, b, 0, KeyCode.mouseLeft)
				end
			end
		end)
		local fails = want[6] == "fails"
		assert.truthy(ok ~= fails, `{name}, step {i}, {op}: {why}`)
		assert.equal({
			area:getCursorLine(),
			area:getFirstLineShowing(),
			area:getLinesShowing(),
			bits(area:getCursorY()),
			table.concat(scenes.log, ";"),
		}, { want[1], want[2], want[3], want[4], want[5] }, `{name}, step {i}, {op}`)
	end
end

local others: { [string]: () -> any } = {
	["null text"] = function()
		return GlyphLayout.new(font(), nil)
	end,
	["null cache text"] = function()
		return font():newFontCache():addText(nil, 0, 0)
	end,
	["glyph -5"] = function()
		local data = font():getData()
		local glyph = (Font :: any).Glyph.new()
		data:setGlyph(-5, glyph)
		return data:getGlyph(507) == glyph
	end,
	["glyph -512"] = function()
		font():getData():setGlyph(-512, (Font :: any).Glyph.new())
	end,
	["find null"] = function()
		local group: any = Group.new()
		group:addChild(Element.new())
		return group:find(nil)
	end,
	["findVisible null"] = function()
		local group: any = Group.new()
		group:addChild(Element.new())
		return group:findVisible(nil)
	end,
	["find null in none"] = function()
		return if (Group.new() :: any):find(nil) == nil then "null" else "found"
	end,
	["over null"] = function()
		return (ClickListener.new() :: any):isOver(nil, 1, 1)
	end,
	["touch 20"] = function()
		return Scene.new():touchDown(10, 10, 20, KeyCode.mouseLeft)
	end,
	["touch -1"] = function()
		return Scene.new():touchDown(10, 10, -1, KeyCode.mouseLeft)
	end,
	["drag 20"] = function()
		return Scene.new():touchDragged(10, 10, 20)
	end,
	["lift 20"] = function()
		return Scene.new():touchUp(10, 10, 20, KeyCode.mouseLeft)
	end,
	["touch 19"] = function()
		return Scene.new():touchDown(10, 10, 19, KeyCode.mouseLeft)
	end,
	["write inside"] = function()
		PixmapIO.writePng(Fi.new("x.png", (Files :: any).FileType.internal), Pixmap.new(1, 1))
	end,
	["fields"] = function()
		local disableable = Class.forName("arc.scene.utils.Disableable")
		local field, area = Class.ofModule(TextField), Class.ofModule(TextArea)
		return `{disableable:isAssignableFrom(field)} {disableable:isAssignableFrom(area)}`
	end,
	["blank"] = function()
		local atlas = TextureAtlas.blankAtlas()
		local white = atlas:white()
		-- The host draws it by its name.
		assert.equal(white.texture.name, "white")
		return `{white.texture.uWrap.name} {white.texture.vWrap.name} {atlas
			:getPixmap(white)
			:get(0, 0)}`
	end,
	["atlas disposed"] = function()
		return TextureAtlas.new():isDisposed()
	end,
	["removed"] = function()
		local atlas: any = TextureAtlas.new()
		for _, name in { "a", "b", "c" } do
			atlas:addRegion(name, Texture.new(name, 4, 4), 0, 0, 4, 4)
		end
		local left = {}
		for _, kind in { "values", "entries", "keys" } do
			local iterator = atlas:getRegionMap()[kind](atlas:getRegionMap()):iterator()
			iterator:next()
			iterator:remove()
			for _, name in { "a", "b", "c" } do
				table.insert(left, tostring(atlas:has(name)))
			end
		end
		return table.concat(left, " ")
	end,
}

return keep({ Core }, {
	["an area too low for a line looks for its cursor's as long as Java's int takes to wrap, and no longer"] = function()
		scenes.hosted(function()
			for i, case in vectors.areas do
				play(case[1], case[2], `area {i}`)
			end
		end)
	end,

	["a PNG is read as far as its image goes, whatever comes after"] = function()
		for i, case in vectors.pngs do
			local ok, read = pcall(PixmapIO.readPNG, images.fromHex(case[1]))
			local got = tostring(read)
			if ok then
				local pixmap: any = read
				local pixels = { tostring(pixmap.width), tostring(pixmap.height) }
				for y = 0, pixmap.height - 1 do
					for x = 0, pixmap.width - 1 do
						table.insert(pixels, tostring(pixmap:get(x, y) % 4294967296))
					end
				end
				got = table.concat(pixels, " ")
			else
				-- Ours says why after it.
				got = string.match(got, "^ArcRuntimeException: Error reading PNG") or got
			end
			assert.equal(got, case[2], `png {i}`)
		end
	end,

	["a font's scale is a float, whatever number it's given"] = function()
		for _, case in vectors.widths do
			local one = font()
			local data = one:getData()
			data:setScale(1 / float(case[1]))
			local layout: any = GlyphLayout.new(one, "100x100 (10000)")
			assert.equal(bits(data.scaleX, data.scaleY, layout.width, layout.height), case[2])
		end
	end,

	["a text laid out past its end fails"] = function()
		for _, case in vectors.layouts do
			local got = answer(function()
				local layout: any = GlyphLayout.new()
				layout:setText(font(), case[1], case[2], case[3], Color.white, 0, Align.left, false, nil)
				return bits(layout.width)
			end)
			assert.equal(got, case[4], `"{case[1]}" from {case[2]} to {case[3]}`)
		end
	end,

	["an action's numbers are floats, whatever they're given as"] = function()
		-- The recorder's, as a script would write them.
		local cases = {
			{ 0.7, 0.7, 0.2, 1, 1 / 144 },
			{ 0.7, 0.3, 0.7, 0.9, 0.7 },
			{ 1.1, 0.9, 0.35, 0.35, 0.35 },
			{ 0.1, 0.2, 0.9, 0.6, 0.1 },
			{ 0.6, 1.3, 0.06, 0.1, 0.03 },
		}
		assert.equal(#cases, #vectors.frames)
		scenes.hosted(function()
			for i, case in vectors.frames do
				local c = cases[i]
				local e: any = Element.new()
				e:setScale(c[2])
				assert.equal(bits(e.scaleX, e.scaleY), case[2][1])
				e.color.a = 0
				e:actions({
					Actions.parallel(Actions.scaleTo(c[1], c[2], c[3]), Actions.alpha(c[4], c[3])),
					Actions.delay(c[3]),
					Actions.scaleBy(c[1], c[2], c[3]),
				})
				local delta = float(tonumber(string.split(case[1], " ")[5]) :: number)
				for frame = 2, #case[2] do
					assert.truthy(e:hasActions(), `case {i}, frame {frame}`)
					e:act(delta)
					assert.equal(bits(e.scaleX, e.scaleY, e.color.a), case[2][frame], `case {i}, frame {frame}`)
				end
				assert.truthy(not e:hasActions(), `case {i} ends`)
			end
		end)
	end,

	["a cell's fill is a float"] = function()
		scenes.hosted(function()
			for i, by in { 0.7, 0.3, 0.9 } do
				local t: any = Table.new()
				local e: any = Element.new()
				t:setRound(false)
				t:add(e):expand():fill(by, by)
				t:setSize(9, 9)
				t:layout()
				assert.equal(bits(e.x, e.y, e:getWidth(), e:getHeight()), vectors.fills[i][2], `fill {by}`)
			end
		end)
	end,

	["what Java refuses, and the rest"] = function()
		scenes.hosted(function()
			local count = 0
			for name, want in vectors.others do
				assert.equal(answer(others[name]), want, name)
				count += 1
			end
			for _ in others do
				count -= 1
			end
			assert.equal(count, 0)
		end)
	end,

	["atlases of the same data have textures of their own, and a pack file is found by its name"] = function()
		local data: any = (TextureAtlas :: any).TextureAtlasData.new()
		local page = {
			textureFile = Fi.new("page.png"),
			width = 4,
			height = 4,
			minFilter = Texture.TextureFilter.nearest,
			magFilter = Texture.TextureFilter.nearest,
			uWrap = Texture.TextureWrap.clampToEdge,
			vWrap = Texture.TextureWrap.clampToEdge,
		}
		data.pages:add(page)
		local a: any, b: any = TextureAtlas.new(data), TextureAtlas.new(data)
		a:dispose()
		assert.truthy(not b:texture():isDisposed())

		local asked = {}
		Core.files = {
			internal = function(_self: any, name: string): any
				table.insert(asked, name)
				return Fi.new(name)
			end,
		} :: any
		assert.errors(function()
			TextureAtlas.new("nothere.aatls")
		end, "Error reading pack file: nothere.aatls")
		assert.equal(asked, { "nothere.aatls" })
	end,
})
