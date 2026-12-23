--!strict
-- Rodustry: original file (GPL-3.0).
-- What mindustry.ui builds against data/upstream/vectors/screens.json (tools/extract/VectorsUiScreens.java): each case's
-- whole tree and drawing after every step. And the links, and how the interface writes amounts and times.

local fs = require("@lune/fs")
local assert = require("../../assert")
local entities = require("../../entities")
local json = require("../../../tools/json")
local screens = require("../../screens")
local Bar = require("../../../src/core/ui/Bar")
local Color = require("../../../src/core/arc/graphics/Color")
local Core = require("../../../src/core/arc/Core")
local CoreItemsDisplay = require("../../../src/core/ui/CoreItemsDisplay")
local Elems = require("../../../src/core/ui/Elems")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local Icon = require("../../../src/core/gen/Icon")
local ItemModule = require("../../../src/core/world/modules/ItemModule")
local ItemSeq = require("../../../src/core/type/ItemSeq")
local Items = require("../../../src/core/content/Items")
local ItemsDisplay = require("../../../src/core/ui/ItemsDisplay")
local Links = require("../../../src/core/ui/Links")
local MobileButton = require("../../../src/core/ui/MobileButton")
local Num = require("../../../src/core/java/Num")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local UI = require("../../../src/core/core/UI")
local Vars = require("../../../src/core/Vars")

local vectors = json.decode(fs.readFile("data/upstream/vectors/screens.json"))
local f32, toInt = Num.f32, Num.toInt

local BUNDLE = {
	["bar.key"] = "a bar",
	globalitems = "bacab",
	["unit.billions"] = "b",
	["unit.millions"] = "m",
	["unit.thousands"] = "k",
	["link.wiki.title"] = "A wiki",
	["link.f-droid.description"] = "abc",
}

-- Runs as the recorder's cases do, then puts back what that set.
local function hosted(run: () -> ())
	local core = Core :: any
	local bundle, player = core.bundle, Vars.player
	local billions, millions, thousands = UI.billions, UI.millions, UI.thousands
	entities.content()
	local items = {}
	for _, item in Vars.content:items() do
		items[item] = { item.uiIcon, item.localizedName }
	end
	local ok, e = pcall(screens.hosted, vectors, function()
		core.bundle = I18NBundle.createEmptyBundle()
		local map = ObjectMap.new()
		for key, text in BUNDLE do
			map:put(key, text)
		end
		core.bundle:setProperties(map)
		UI.loadUnits()
		for item in items do
			item.uiIcon = core.atlas:find("item-" .. item.name)
			item.localizedName = item.name
		end
		run()
	end)
	for item, had in items do
		item.uiIcon, item.localizedName = had[1], had[2]
	end
	core.bundle, Vars.player = bundle, player
	UI.billions, UI.millions, UI.thousands = billions, millions, thousands
	if not ok then
		error(e, 0)
	end
end

return {
	["the bars draw what Java's do"] = function()
		hosted(function()
			local f = { 0.5, 0.25, 0.75 }
			local name = "abc"
			local color = Color.new(0.25, 0.5, 1, 1)
			local bars: { any } = {}
			screens.play(vectors.cases.bars, function(root)
				bars[1] = Bar.new("bar.key", Color.scarlet, function()
					return f[1]
				end)
				bars[2] = Bar.new(function()
					return name
				end, function()
					return color
				end, function()
					return f[2]
				end):outline(Color.new(f32(0.1), f32(0.2), f32(0.3), 1), 3)
				bars[3] = Bar.new()
				bars[4] = Bar.new("no key", Color.sky, function()
					return f[3]
				end):blink(Color.white)
				for _, bar in bars do
					root:add(bar):size(200, 18):pad(4):row()
				end
			end, {
				first = function(v)
					f[1] = v
				end,
				second = function(v)
					f[2] = v
				end,
				third = function(v)
					f[3] = v
				end,
				nan = function(v)
					f[v + 1] = 0 / 0
				end,
				infinite = function(v)
					f[v + 1] = math.huge
				end,
				name = function(v)
					name = "bcab"
					color:set(v, v, 0, 1)
				end,
				alpha = function(v)
					bars[4].color.a = v
				end,
				flash = function(v)
					bars[v + 1]:flash()
				end,
				snap = function(v)
					bars[v + 1]:snap()
				end,
				reset = function(v)
					bars[1]:reset(v)
				end,
				set = function()
					bars[3]:set(function()
						return name .. "x"
					end, function()
						return f[3]
					end, Color.lime)
				end,
			})
		end)
	end,

	["a list of items is Java's"] = function()
		hosted(function()
			local display: any
			screens.play(vectors.cases.items, function(root)
				display = ItemsDisplay.new()
				root:add(display)
			end, {
				some = function(v)
					local seq = ItemSeq.new()
					local i = 0
					for _, item in Vars.content:items() do
						if i % 3 == 0 then
							local n = i + 1
							seq:add(item, toInt(f32(f32(f32(v * n) * n) * n)))
						end
						i += 1
					end
					display:rebuild(seq)
				end,
				shine = function(v)
					local seq = ItemSeq.new()
					local shine = {}
					for _, item in Vars.content:items() do
						if item.id < v then
							seq:add(item, 1 + item.id * 700)
						end
						shine[item.id + 1] = item.id % 2 == 1
					end
					display:rebuild(seq, shine)
				end,
				none = function()
					display:rebuild(nil)
				end,
			})
		end)
	end,

	["a core's items are Java's"] = function()
		hosted(function()
			local display: any
			local core: any
			local build = { items = ItemModule.new() }
			local team = {
				core = function()
					return core
				end,
			}
			Vars.player = {
				team = function()
					return team
				end,
			}
			screens.play(vectors.cases.core, function(root)
				display = CoreItemsDisplay.new()
				root:add(display)
			end, {
				core = function()
					core = build
				end,
				gone = function()
					core = nil
				end,
				copper = function(v)
					build.items:set(Items.copper, v)
				end,
				more = function(v)
					for _, item in Vars.content:items() do
						if item.id < v then
							build.items:set(item, 1 + item.id * 1700)
						end
					end
				end,
				reset = function()
					display:resetUsed()
				end,
			})
		end)
	end,

	["the buttons are Java's"] = function()
		hosted(function()
			local on = true
			local told: { string } = {}
			local function tell(name: string): (boolean) -> ()
				return function(checked)
					table.insert(told, `{name} {checked} `)
				end
			end
			local function isOn(): boolean
				return on
			end
			screens.play(vectors.cases.buttons, function(root)
				root:defaults():pad(3)
				root:add(MobileButton.new(Icon.play, "abc bca cab abc", function()
					table.insert(told, "mobile ")
				end)):size(90, 100)
				root:add(Elems.check("a", true, tell("a")))
				root:add(Elems.check("b", isOn, tell("b")))
				root:row()
				root:add(Elems.check("c", nil, tell("c")))
				root:add(Elems.check("bc", false, isOn, tell("bc")))
				root:add(Elems.check("abc", true, nil, tell("abc")))
			end, {
				on = function(v)
					on = v > 0
				end,
			}, told)
		end)
	end,

	["the links are Java's"] = function()
		hosted(function()
			local names = screens.names()
			local links = Links.getLinks()
			assert.equal(#links, #vectors.links)
			for i, want in vectors.links do
				local link = links[i]
				assert.equal(link.name, want[1])
				assert.equal(link.title, want[2])
				assert.equal(link.description, want[3])
				assert.equal(link.link, want[4])
				assert.equal(names[link.icon], want[5])
				assert.equal(screens.value(names, link.color), want[6], link.name)
			end
			assert.equal(Links.getLinks() == links, true)
		end)
	end,

	["amounts and times are written as Java writes them"] = function()
		hosted(function()
			for _, want in vectors.amounts do
				assert.equal(UI.formatAmount(want[1]), want[2], tostring(want[1]))
			end
			assert.equal(UI.formatAmount(2 ^ 63), vectors.ends[1])
			assert.equal(UI.formatAmount(-(2 ^ 63)), vectors.ends[2])
			for _, want in vectors.times do
				local ticks = Num.intBitsToFloat(Num.int32(tonumber(want[1]) :: number))
				assert.equal(UI.formatTime(ticks), want[2], tostring(ticks))
			end
		end)
	end,
}
