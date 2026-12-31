--!strict
-- Rodustry: original file (GPL-3.0).
-- Somebody's first minute in a new campaign of a server's with `straight` (docs/API.md, "A campaign's server"), with the
-- server and the whole client: they are in the first sector at once, and can read what it says to do.

local assert = require("../assert")
local Align = require("../../src/core/arc/util/Align")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local Dialog = require("../../src/core/arc/scene/ui/Dialog") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local fs = require("@lune/fs")
local Fonts = require("../../src/core/ui/Fonts") :: any
local GlyphLayout = require("../../src/core/arc/graphics/g2d/GlyphLayout") :: any
local keep = require("../keep")
local Layer = require("../../src/core/graphics/Layer")
local MapObjectives = require("../../src/core/game/MapObjectives") :: any
local Obj = require("../../src/core/java/Obj") :: any
local OwnedCampaign = require("../../src/core/net/OwnedCampaign")
local owning = require("./owning")
local PropertiesUtils = require("../../src/core/arc/util/io/PropertiesUtils") :: any
local screens = require("./screens")
local Scl = require("../../src/core/arc/scene/ui/layout/Scl") :: any
local Signs = require("../../src/view/Signs") :: any
local StringReader = require("../../src/core/java/StringReader") :: any
local Styles = require("../../src/core/ui/Styles") :: any
local Table = require("../../src/core/arc/scene/ui/layout/Table") :: any
local Touchable = require("../../src/core/arc/scene/event/Touchable")
local UI = require("../../src/core/core/UI") :: any
local Vars = require("../../src/core/Vars") :: any
local WorldLabelComp = require("../../src/core/entities/comp/WorldLabelComp") :: any

local BUNDLES = "upstream/mindustry/core/assets/bundles/"

local served: owning.Moments? = nil
local function moments(): owning.Moments
	local out = served or owning.serve(function(_, _, enter)
		enter("joined")
	end)
	served = out
	return out
end

local WINDOW: owning.Straight = { phone = false, width = 911, height = 416 }
local SMALL: owning.Straight = { phone = true, width = 667, height = 375 }
local WIDE: owning.Straight = { phone = false, width = 1920, height = 1080 }

local function owner(at: owning.Straight, test: (shown: clients.Shown) -> ()): () -> ()
	return function()
		owning.client(moments(), test, at)
	end
end

-- What is drawn of a marker's text, and its box on the screen, as WorldLabel.drawAt has it.
type Drawn = { text: string, box: screens.Box, size: number, layer: number }

local function drawn(run: () -> ()): { Drawn }
	local out: { Drawn } = {}
	local drawAt = WorldLabelComp.drawAt
	WorldLabelComp.drawAt = function(text, x, y, layer, flags, fontSize, align)
		local font = if bit32.btest(flags, WorldLabelComp.flagOutline) then Fonts.outline else Fonts.def
		local layout = GlyphLayout.new()
		font:getData():setScale(1)
		layout:setText(font, text)
		local scene, camera = Core.scene, Core.camera
		local pixels = scene:getWidth() / camera.width
		local each = 0.25 * fontSize / Scl.scl(1) * pixels
		local wide, tall = layout.width * each + 2 * pixels, layout.height * each + 3 * pixels
		local middleX = (x - camera.position.x) * pixels + scene:getWidth() / 2
		local middleY = (y - camera.position.y) * pixels + scene:getHeight() / 2
		if Align.isBottom(align) then
			middleY += tall / 2
		elseif Align.isTop(align) then
			middleY -= tall / 2
		end
		table.insert(out, {
			text = text,
			layer = layer,
			size = 0.25 * fontSize * pixels,
			box = {
				left = middleX - wide / 2,
				right = middleX + wide / 2,
				bottom = middleY - tall / 2,
				top = middleY + tall / 2,
			},
		})
	end
	local ok, err = pcall(run)
	WorldLabelComp.drawAt = drawAt
	if not ok then
		error(err, 0)
	end
	return out
end

-- What the next frame that draws the world has: nothing calls for it here, so it rests in every other one (Stage), and which
-- those are depends on when the floor was whole.
local function drawnNext(shown: clients.Shown): { Drawn }
	if not shown.player.world.load("roblox/client/Turns").draws then
		shown.frame(1)
	end
	return drawn(function()
		shown.frame(1)
	end)
end

-- What the interface has over the world.
local function boxes(): { screens.Box }
	local out = {}
	for _, name in { "statustable", "inputTable", "minimap", "blockinfo" } do
		local element = Vars.ui.hudGroup:find(name)
		if element ~= nil and element.visibleField then
			table.insert(out, screens.boxOf(element))
		end
	end
	return out
end

local function over(a: screens.Box, b: screens.Box): boolean
	return a.left < b.right - 1 and b.left < a.right - 1 and a.bottom < b.top - 1 and b.bottom < a.top - 1
end

-- Nothing, or what is wrong with where a text is.
local function fault(it: Drawn): string?
	local scene, box = Core.scene, it.box
	if
		box.left < scene.marginLeft - 1
		or box.bottom < scene.marginBottom - 1
		or box.right > scene:getWidth() - scene.marginRight + 1
		or box.top > scene:getHeight() - scene.marginTop + 1
	then
		return "off the screen"
	end
	for _, other in boxes() do
		if over(box, other) then
			return "under the interface"
		end
	end
	return nil
end

-- They are in Ground Zero, with nothing to answer first.
local function begins(shown: clients.Shown)
	shown.frame(60)
	assert.equal({ Vars.state:isGame(), Vars.net:client(), OwnedCampaign.ask ~= nil }, { true, true, true })
	assert.equal(Vars.state.rules.sector.preset.name, "groundZero")
	assert.equal(Vars.player:dead(), false)
	for _, element in Core.scene.root:getChildren() do
		assert.equal(element.visibleField and Obj.instanceOf(element, Dialog), false)
	end
	assert.truthy(shown.reads("Obtain:"))
	assert.equal(Core.settings:getBool("hints", true), true)
	local texts = drawnNext(shown)
	assert.equal(#texts, 1)
	assert.equal(fault(texts[1]), nil)
	assert.equal((string.find(texts[1].text, "WASD", 1, true)), nil)
end

-- The texts of the first two sectors' markers, but for those with a shape and those in large letters.
local TEXTS = {
	"gz.conveyors",
	"gz.drills",
	"gz.lead",
	"gz.moveup",
	"gz.turrets",
	"gz.duoammo",
	"gz.walls",
	"gz.defend",
	"gz.scatterammo",
	"gz.finish",
	"ff.coal",
	"ff.graphitepress",
	"ff.craft",
	"ff.generator",
	"ff.coalpower",
	"ff.node",
	"ff.battery",
	"ff.arc",
}
local SHAPES = { "gz.mine", "gz.research", "gz.aa" }
local LARGE = { "gz.zone1", "gz.zone2", "gz.zone3" }

-- Where a marker is, from the middle of the screen, in parts of its size.
local PLACES = { { 0, 0 }, { -0.45, 0 }, { 0.45, 0 }, { 0, 0.4 }, { 0.45, -0.45 }, { -0.45, 0.4 } }

local function markers(): { any }
	local out = {}
	for _, key in TEXTS do
		table.insert(out, MapObjectives.TextMarker.new("@" .. key, 0, 0))
	end
	for _, key in SHAPES do
		table.insert(out, MapObjectives.ShapeTextMarker.new("@" .. key, 0, 0))
	end
	for _, key in LARGE do
		table.insert(out, MapObjectives.TextMarker.new("@" .. key, 0, 0, 3))
	end
	return out
end

-- Each of them in every language, with its marker at PLACES of the screen: all of it is on the screen, beside the
-- interface, and in letters no smaller than the others'.
local function readable(shown: clients.Shown)
	shown.frame(60)
	local graphics, camera = Core.graphics, Core.camera
	local all = markers()
	Vars.state.rules.objectives:eachRunning(function(objective: any)
		objective.markers = all
	end)
	-- For the interface to be looked at, which is every few frames.
	shown.frame(20)
	local mine = Core.bundle:getProperties()
	local x, y = camera.position.x, camera.position.y
	local faults, count, least, languages = {}, 0, math.huge, 0
	local frame = graphics:getFrameId()
	for _, file in fs.readDir(BUNDLES) do
		if string.sub(file, 1, 6) ~= "bundle" then
			continue
		end
		languages += 1
		local texts = mine:copy()
		PropertiesUtils.load(texts, StringReader.new(fs.readFile(BUNDLES .. file)))
		Core.bundle:setProperties(texts)
		for _, marker in all do
			marker.fetchedText = nil
			for i, at in PLACES do
				marker.pos:set(x + at[1] * camera.width, y + at[2] * camera.height)
				-- As if it came into view just now: it doesn't glide.
				frame += 2
				local now = frame
				graphics.getFrameId = function(): number
					return now
				end
				for _, it in
					drawn(function()
						marker:draw(1)
					end)
				do
					count += 1
					least = math.min(least, it.size)
					local wrong = fault(it)
					if wrong ~= nil then
						table.insert(faults, `{file} {marker.text} {i}: {wrong}`)
					end
				end
			end
		end
	end
	graphics.getFrameId = nil
	Core.bundle:setProperties(mine)
	assert.none(faults, "texts that can't be read")
	assert.equal(count, languages * #all * #PLACES)
	assert.truthy(languages > 30)
	-- 18 pixels high at 1, as everything in the interface.
	assert.truthy(least > 0.5)
end

-- What a marker of the game itself says: nothing of it is lost with the lines, and on a phone it tells of the menu, where
-- the tech tree is.
local function researches(shown: clients.Shown)
	shown.frame(60)
	local text = "@gz.research"
	local marker = MapObjectives.ShapeTextMarker.new(text, Core.camera.position.x, Core.camera.position.y)
	Vars.state.rules.objectives:eachRunning(function(objective: any)
		objective.markers = { marker }
	end)
	shown.frame(20)
	local now = drawnNext(shown)[1].text
	local function words(of: string): string
		return (string.gsub(of, "%s+", " "))
	end
	local all = MapObjectives.ObjectiveMarker.fetchText(text)
	if Vars.mobile then
		local hint = UI.formatIcons(Core.bundle:get("hint.research.mobile"))
		assert.equal(words(now), words(string.gsub(all, "^[^\n]*", (string.gsub(hint, "%%", "%%%%")))))
		assert.truthy(string.find(now, "Menu", 1, true) ~= nil)
	else
		assert.equal(words(now), words(all))
	end
end

-- Two markers beside each other: each text is on the free part of the screen, and neither lies on the other.
local function both(shown: clients.Shown)
	shown.frame(60)
	local x, y = Core.camera.position.x, Core.camera.position.y
	Vars.state.rules.objectives:eachRunning(function(objective: any)
		objective.markers = {
			MapObjectives.ShapeTextMarker.new("@gz.mine", x, y),
			MapObjectives.TextMarker.new("@gz.moveup", x + 8, y + 12),
		}
	end)
	shown.frame(40)
	local texts = drawnNext(shown)
	assert.equal(#texts, 2)
	assert.equal({ fault(texts[1]) or "", fault(texts[2]) or "" }, { "", "" })
	assert.equal(over(texts[1].box, texts[2].box), false)
end

-- What is under the pointer has a box in the corner for as long as that, often two frames. A text gives way to it, and is broken into lines once for
-- each place that it finds, not at each box that comes and goes.
local function passing(shown: clients.Shown)
	shown.frame(60)
	local text = string.rep("one of its many words ", 10)
	Vars.state.rules.objectives:eachRunning(function(objective: any)
		objective.markers = { MapObjectives.TextMarker.new(text, Core.camera.position.x, Core.camera.position.y) }
	end)
	local hud = Vars.ui.hudGroup
	local breaks, wrap = 0, Signs.wrap
	Signs.wrap = function(...: any): string
		breaks += 1
		return wrap(...)
	end
	local ok, err = pcall(function()
		local box = Table.new(Styles.black5)
		box.touchableField = Touchable.disabled
		-- The interface is looked at every ten frames.
		local function with(width: number, height: number): (Drawn, number)
			box:setBounds((hud:getWidth() - width) / 2, (hud:getHeight() - height) / 2, width, height)
			hud:addChild(box)
			breaks = 0
			shown.frame(40)
			local there = drawnNext(shown)[1]
			assert.equal(over(there.box, screens.boxOf(box)), false)
			box:remove()
			shown.frame(40)
			return there, breaks
		end
		shown.frame(40)
		local before = drawnNext(shown)[1]
		for i = 1, 3 do
			local there, times = with(60, 40)
			assert.equal({ there.text, times } :: { any }, { before.text, 0 }, `a small one, {i}`)
		end
		-- One that leaves room for shorter lines alone.
		local tall, times = with(hud:getWidth() * 0.3, hud:getHeight())
		assert.truthy(tall.text ~= before.text and times > 0, "the lines are as long")
		local again, more = with(hud:getWidth() * 0.3, hud:getHeight())
		assert.equal({ again.text, more } :: { any }, { tall.text, 0 })
		assert.equal(drawnNext(shown)[1].text, before.text)
	end)
	Signs.wrap = wrap
	if not ok then
		error(err, 0)
	end
end

-- Frozen Forest's texts are 15 tiles beside the core and 12 below it, which isn't on every screen, and Ground Zero's turrets are 126 tiles
-- up. The nearest marker's text stays on the screen, in the usual letters and over the dark, for as long as none is there itself.
local function away(shown: clients.Shown)
	shown.frame(60)
	local x, y = Core.camera.position.x, Core.camera.position.y
	local objective: any
	Vars.state.rules.objectives:eachRunning(function(it: any)
		objective = it
	end)
	local function now(...: any): { Drawn }
		objective.markers = { ... }
		shown.frame(120)
		local out = {}
		for _, it in drawnNext(shown) do
			if
				it.box.right > 0
				and it.box.left < Core.scene:getWidth()
				and it.box.top > 0
				and it.box.bottom < Core.scene:getHeight()
			then
				table.insert(out, it)
			end
		end
		return out
	end
	local Text = MapObjectives.TextMarker
	for _, at in { { 15, -12 }, { 5, 126 }, { -60, 0 }, { 200, -200 } } do
		local texts = now(Text.new("@ff.coal", x + at[1] * 8, y + at[2] * 8))
		assert.equal(#texts, 1)
		assert.equal(fault(texts[1]), nil)
		assert.truthy(texts[1].layer > Layer.light, "the dark is over it")
	end
	local usual = now(Text.new("@ff.coal", x, y))[1].size
	local large = now(Text.new("@gz.zone1", x, y + 126 * 8, 3))
	assert.equal({ #large, fault(large[1]) or "" } :: { any }, { 1, "" })
	assert.truthy(large[1].size <= usual + 0.01, "large letters are for who looks at the place")
	-- Of two the nearer, and none of a marker that isn't there while one is.
	local texts = now(Text.new("one", x, y + 100 * 8), Text.new("two", x, y - 90 * 8))
	assert.equal({ #texts, texts[1].text } :: { any }, { 1, "two" })
	texts = now(Text.new("one", x, y), Text.new("two", x, y - 90 * 8))
	assert.equal({ #texts, texts[1].text } :: { any }, { 1, "one" })
	-- One that a map hides stays hidden.
	local hidden = Text.new("one", x, y - 90 * 8)
	hidden.world = -1
	texts = now(hidden, Text.new("two", x, y + 100 * 8))
	assert.equal({ #texts, texts[1].text } :: { any }, { 1, "two" })
end

-- As one who lost their only sector: the planets are the place's to choose, so the map asks for none.
local function lost(shown: clients.Shown)
	shown.frame(30)
	local sector = Vars.state.rules.sector
	assert.equal(sector:hasBase(), true)
	local info = sector.info
	info.hasCore = false
	assert.equal(sector:hasBase(), false)
	Vars.ui.planet:show()
	shown.frame(30)
	assert.equal(rawequal(screens.top(), Vars.ui.planet), true)
	Vars.ui.planet:hide()
	info.hasCore = true
	shown.frame(30)
end

return keep({ Core, Vars, FileSystem, OwnedCampaign, WorldLabelComp, MapObjectives }, {
	["who begins a campaign on a server is in its first sector at once, in a small window"] = owner(WINDOW, begins),
	["who begins a campaign on a server is in its first sector at once, on a phone"] = owner(SMALL, begins),
	["the text of a marker that isn't on the screen is, in a small window"] = owner(WINDOW, away),
	["the text of a marker that isn't on the screen is, on a phone"] = owner(SMALL, away),
	["the texts of two markers don't lie on each other"] = owner(SMALL, both),
	["a text goes beside a box that comes and goes, and isn't broken anew for it"] = owner(WIDE, passing),
	["the map of the planets asks an owner on a server for no planet"] = owner(WINDOW, lost),
	["what the first sectors' markers say can be read in a small window"] = owner(WINDOW, readable),
	["what the first sectors' markers say can be read on a phone"] = owner(SMALL, readable),
	["a marker tells who is at a computer of the tech tree's button"] = owner(WINDOW, researches),
	["a marker tells who is on a phone that the tech tree is in the menu"] = owner(SMALL, researches),
	["what the first sectors' markers say can be read on a wide screen"] = owner(WIDE, readable),
})
