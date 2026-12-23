--!strict
-- Rodustry: original file (GPL-3.0).
-- For the interface's specs: upstream's styles, icons and fonts as tools/extract/VectorsUiStyles.java makes them, and the
-- replay of what tools/extract/VectorsUiScreens.java's cases build, step by step.
local assert = require("./assert")
local entities = require("./entities")
local scenes = require("./scenes")
local Application = require("../src/core/arc/Application")
local Button = require("../src/core/arc/scene/ui/Button")
local Class = require("../src/core/java/Class")
local Collapser = require("../src/core/arc/scene/ui/layout/Collapser")
local Color = require("../src/core/arc/graphics/Color")
local Core = require("../src/core/arc/Core")
local Draw = require("../src/core/arc/graphics/g2d/Draw")
local Font = require("../src/core/arc/graphics/g2d/Font")
local Fonts = require("../src/core/ui/Fonts")
local Group = require("../src/core/arc/scene/Group")
local I18NBundle = require("../src/core/arc/util/I18NBundle")
local Icon = require("../src/core/gen/Icon")
local Image = require("../src/core/arc/scene/ui/Image")
local InputEvent = require("../src/core/arc/scene/event/InputEvent")
local Label = require("../src/core/arc/scene/ui/Label")
local Links = require("../src/core/ui/Links")
local Log = require("../src/core/arc/util/Log")
local Num = require("../src/core/java/Num")
local Obj = require("../src/core/java/Obj")
local ObjectMap = require("../src/core/arc/struct/ObjectMap")
local Scene = require("../src/core/arc/scene/Scene")
local Scl = require("../src/core/arc/scene/ui/layout/Scl")
local ScrollPane = require("../src/core/arc/scene/ui/ScrollPane")
local Slider = require("../src/core/arc/scene/ui/Slider")
local Styles = require("../src/core/ui/Styles")
local Table = require("../src/core/arc/scene/ui/layout/Table")
local Team = require("../src/core/game/Team")
local Tex = require("../src/core/gen/Tex")
local TextField = require("../src/core/arc/scene/ui/TextField")
local Texture = require("../src/core/arc/graphics/Texture")
local TextureAtlas = require("../src/core/arc/graphics/g2d/TextureAtlas")
local TextureRegion = require("../src/core/arc/graphics/g2d/TextureRegion")
local TextureRegionDrawable = require("../src/core/arc/scene/style/TextureRegionDrawable")
local Time = require("../src/core/arc/util/Time")
local Tooltip = require("../src/core/arc/scene/ui/Tooltip")
local UI = require("../src/core/core/UI")
local Vars = require("../src/core/Vars")

local f32 = Num.f32

local screens = {} :: any

-- How many warnings loading gave.
screens.warned = 0

-- Floats' bits, each rounded to a float first.
local function bits(...: number): string
	local out = {}
	for i = 1, select("#", ...) do
		out[i] = string.format("%d", Num.floatToIntBits(f32((select(i, ...)))) % 4294967296)
	end
	return table.concat(out, " ")
end

screens.bits = bits

local function atlas(vectors: any, pages: { any }): any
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

-- Runs with upstream's fonts, atlas and icons as the recorder has them, then puts back what that set.
--
-- vectors: the recorder's, for its regions and its fonts' text. record: gives the batch its draw and drawVertices.
function screens.loaded(vectors: any, record: (any) -> (), run: () -> ())
	local core = Core :: any
	local atlasBefore, logger = core.atlas, Log.logger
	screens.warned = 0
	Log.logger = function()
		screens.warned += 1
	end
	local statics = {}
	for _, module in { Fonts, Icon, Links, Styles, Tex } :: { any } do
		statics[module] = table.clone(module)
	end
	-- Icon.load fills the map there is, so it gets one of its own.
	Icon.icons = ObjectMap.new()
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
			core.atlas = atlas(vectors, pages)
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
	Fonts.clearIcons()
	Icon.unload()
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

-- What each thing is called.
function screens.names(): { [any]: string }
	local names = {}
	for from, module in { Fonts = Fonts, Tex = Tex, Icon = Icon, Styles = Styles } :: { [string]: any } do
		for name, x in module do
			if type(x) == "table" and getmetatable(x) ~= nil and name ~= "icons" then
				names[x] = `{from}.{name}`
			end
		end
	end
	return names
end

function screens.value(names: { [any]: string }, x: any): string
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

-- The same words, a float within a hair of Java's where it isn't Java's. A color, the last word of what was drawn, has to
-- be Java's: as a float it can be so near 0 that a hair is any other color.
function screens.same(got: string, want: string, where: string)
	if got == want then
		return
	end
	local parts = string.split(want, ";")
	for n, part in string.split(got, ";") do
		assert.truthy(parts[n], `{where}: {got}`)
		local a, b = string.split(part, " "), string.split(parts[n], " ")
		assert.equal(#a, #b, `{where}: {got}`)
		local drew = b[1] == "region" or b[1] == "vertices"
		for i, word in b do
			local x, y = tonumber(a[i]), tonumber(word)
			if a[i] ~= word then
				assert.equal(x ~= nil and y ~= nil, true, `{where}: {a[i]} for {word}`)
				if drew and i == #b then
					assert.equal(
						string.format("%08x", x :: number),
						string.format("%08x", y :: number),
						`{where}: color`
					)
				end
				local p, q = Num.intBitsToFloat(Num.int32(x :: number)), Num.intBitsToFloat(Num.int32(y :: number))
				local near = math.abs(p - q) <= 1e-5 * math.max(1, math.abs(q))
				assert.equal(near, true, `{where}: {p} for {q} of {parts[n]}`)
			end
		end
	end
	assert.equal(#string.split(got, ";"), #parts, `{where}: {got}`)
end

-- A page's number, or the size of a texture that is none.
local function page(texture: any): string
	return if texture.page ~= nil then tostring(texture.page) else `{texture.width}x{texture.height}`
end

function screens.named(names: any, x: any): string?
	if x == nil then
		return nil
	elseif names[x] == nil and Obj.instanceOf(x, TextureRegionDrawable) then
		local t = x:getRegion()
		return `region {page(t.texture)} {bits(t.u, t.v, t.u2, t.v2)} {screens.value(names, x.tintField)}`
	end
	return screens.value(names, x)
end

local function style(names: any, got: any, want: any, where: string)
	if type(want) ~= "table" then
		assert.equal(screens.named(names, got), want, where)
		return
	end
	assert.equal(names[got], nil, where)
	for field, x in want do
		assert.equal(screens.named(names, got[field]), x, `{where}.{field}`)
	end
end

-- The elements of the last tree, in its order, from 0.
local order: { [number]: any } = {}
local count = 0

local function follow(e: any)
	order[count] = e
	count += 1
	if Obj.instanceOf(e, Group) then
		for _, child in e:getChildren() do
			follow(child)
		end
	end
end

-- An element, and all in it, against the tree that Java wrote.
local function tree(names: any, e: any, want: any, where: string)
	where ..= "/" .. want.class
	order[count] = e
	count += 1
	assert.equal(string.match((Class.of(e) :: any):getName(), "[^.$]+$"), want.class, where)
	assert.equal(bits(e.x, e.y, e:getWidth(), e:getHeight(), e.scaleX, e.scaleY), want.at, `{where}: at`)
	assert.equal(bits(e.color.r, e.color.g, e.color.b, e.color.a), want.color, `{where}: color`)
	assert.equal(`{e.visibleField} {e.touchableField.name}`, want.seen, `{where}: visible and touchable`)
	assert.equal(e.name, want.name, `{where}: name`)
	if Obj.instanceOf(e, Label) then
		assert.equal(Obj.toString(e:getText()), want.text, `{where}: text`)
		assert.equal(bits(e:getFontScaleX()), want.scale, `{where}: scale`)
		style(names, e:getStyle(), want.style, `{where}: style`)
	end
	if Obj.instanceOf(e, Image) then
		assert.equal(screens.named(names, e:getDrawable()), want.image, `{where}: image`)
	end
	if Obj.instanceOf(e, Button) then
		assert.equal(`{e:isChecked()} {e:isDisabled()} {e:isOver()}`, want.button, `{where}: checked, disabled, over`)
		style(names, e:getStyle(), want.style, `{where}: style`)
	end
	if Obj.instanceOf(e, Table) then
		assert.equal(screens.named(names, e:getBackground()), want.background, `{where}: background`)
	end
	if Obj.instanceOf(e, ScrollPane) then
		assert.equal(bits(e:getScrollX(), e:getScrollY(), e:getMaxX(), e:getMaxY()), want.scroll, `{where}: scroll`)
		style(names, e:getStyle(), want.style, `{where}: style`)
	end
	if Obj.instanceOf(e, TextField) then
		assert.equal(e:getText(), want.text, `{where}: text`)
		assert.equal(e:getMessageText(), want.message, `{where}: message`)
		style(names, e:getStyle(), want.style, `{where}: style`)
	end
	if Obj.instanceOf(e, Slider) then
		assert.equal(bits(e:getValue()), want.value, `{where}: value`)
	end
	if Obj.instanceOf(e, Collapser) then
		assert.equal(e:isCollapsed(), want.collapsed, `{where}: collapsed`)
	end
	local tooltips = 0
	for _, listener in e:getListeners() do
		if Obj.instanceOf(listener, Tooltip) then
			tooltips += 1
			local shown = listener:getContainer()
			shown:pack()
			shown:act(0)
			local before = count
			tree(names, shown, want.tooltip, `{where}: tooltip`)
			count = before
		end
	end
	assert.equal(tooltips > 0, want.tooltip ~= nil, `{where}: a tooltip`)
	if want.children ~= nil then
		local children = e:getChildren()
		for i, child in want.children do
			assert.truthy(i <= children.size, `{where}: {children.size} children, Java {#want.children}`)
			tree(names, children:get(i - 1), child, `{where}[{i - 1}]`)
		end
		-- Counted last, as the recorder's loop ends: the act above can take a tooltip that has faded out of the scene.
		assert.equal(children.size, #want.children, `{where}: children`)
	end
end

local drawn: { string } = {}

-- What VectorsUiScreens' Recorder writes.
function screens.record(batch: any)
	function batch.draw(_self: any, t: any, ...: number)
		table.insert(
			drawn,
			`region {page(t.texture)} {bits(t.u, t.v, t.u2, t.v2)} {bits(...)} {bits(Draw.getColor():toFloatBits())}`
		)
	end
	function batch.drawVertices(_self: any, texture: any, v: { number }, offset: number, amount: number)
		local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
		for i = offset + 1, offset + amount, 6 do
			x1, x2 = math.min(x1, v[i]), math.max(x2, v[i])
			y1, y2 = math.min(y1, v[i + 1]), math.max(y2, v[i + 1])
		end
		table.insert(
			drawn,
			`vertices {page(texture)} {amount}{if amount == 0 then "" else " " .. bits(x1, y1, x2, y2, v[offset + 3])}`
		)
	end
end

-- For tests/dialogs.luau, which plays its own steps: compares a whole tree, and numbers its elements.
function screens.compare(names: { [any]: string }, root: any, want: any, where: string)
	table.clear(order)
	count = 0
	tree(names, root, want, where)
end

-- Numbers a tree's elements.
function screens.follow(root: any)
	table.clear(order)
	count = 0
	follow(root)
end

-- The element with a number.
function screens.element(number: number): any
	return order[number]
end

-- How many elements the last tree has.
function screens.count(): number
	return count
end

-- What was drawn since the last call.
function screens.takeDrawn(): string
	local all = table.concat(drawn, ";")
	table.clear(drawn)
	return all
end

local function pointer(e: any, kind: any)
	local event = InputEvent.new()
	event.type = kind
	event.pointer = -1
	e:fire(event)
end
screens.pointer = pointer

-- What was posted to the application, which runs it before it updates.
local posted: { () -> () } = {}

-- A case's steps. build(root) builds it, and ops are its own steps, each given a number. told: what its listeners told.
-- whole: whether its trees are the whole scene's, dialogs and all, as its Case's whole says.
function screens.play(
	steps: { any },
	build: (any) -> (),
	ops: { [string]: (number) -> () },
	told: { string }?,
	whole: boolean?
)
	local core = Core :: any
	local names = screens.names()
	core.scene = Scene.new()
	Tex.loadStyles()
	core.scene:resize(800, 600)
	local root = Table.new()
	root:setFillParent(true)
	core.scene:add(root)
	build(root)
	local top = if whole then core.scene.root else root
	table.clear(order)
	count = 0
	follow(top)
	for i, step in steps do
		local name, n = step[1], Num.intBitsToFloat(Num.int32(tonumber(step[2]) :: number))
		local where = `step {i - 1}, {name} {n}`
		table.clear(drawn)
		if told ~= nil then
			table.clear(told)
		end
		if name == "act" then
			local now = table.clone(posted)
			table.clear(posted)
			for _, run in now do
				run()
			end
			core.scene:act(n)
		elseif name == "draw" then
			core.scene:draw()
		elseif name == "click" then
			order[n]:fireClick()
		elseif name == "hover" then
			pointer(order[n], InputEvent.InputEventType.enter)
		elseif name == "leave" then
			pointer(order[n], InputEvent.InputEventType.exit)
		else
			ops[name](n)
		end
		-- A number is an earlier step's, whose tree this is again.
		local want = if type(step[3]) == "number" then steps[step[3] + 1][3] else step[3]
		if type(want) == "table" and want.class ~= nil then
			count = 0
			tree(names, top, want, where)
		end
		screens.same(table.concat(drawn, ";"), step[4], `{where}: drawn`)
		assert.equal(table.concat(told or {}), step[5], `{where}: told`)
	end
end

-- Runs as VectorsUiScreens' cases do, then puts back what that set. texts: the bundle's, as record() is given. Without
-- them the bundle, the units' letters and the items' icons and names are the caller's to set.
function screens.hosted(vectors: any, run: () -> (), texts: { [string]: string }?)
	local core = Core :: any
	local bundle, player, delta = core.bundle, Vars.player, Time.delta
	local billions, millions, thousands = UI.billions, UI.millions, UI.thousands
	entities.content()
	local items = {}
	for _, item in Vars.content:items() do
		items[item] = { item.uiIcon, item.localizedName }
	end
	table.clear(posted)
	local ok, e = pcall(screens.loaded, vectors, screens.record, function()
		Time.delta = 1.5
		-- As the recorder's: no pointer is over anything, and what's posted waits.
		scenes.app.type = Application.ApplicationType.headless
		function scenes.app.post(_self: any, runnable: () -> ())
			table.insert(posted, runnable)
		end
		if texts ~= nil then
			core.bundle = I18NBundle.createEmptyBundle()
			local map = ObjectMap.new()
			for key, text in texts do
				map:put(key, text)
			end
			core.bundle:setProperties(map)
			UI.loadUnits()
			for item in items do
				item.uiIcon = core.atlas:find("item-" .. item.name)
				item.localizedName = item.name
			end
		end
		run()
	end)
	for item, had in items do
		item.uiIcon, item.localizedName = had[1], had[2]
	end
	core.bundle, Vars.player, Time.delta = bundle, player, delta
	UI.billions, UI.millions, UI.thousands = billions, millions, thousands
	if not ok then
		error(e, 0)
	end
end

return screens
