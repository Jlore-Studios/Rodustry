--!strict
-- Rodustry: original file (GPL-3.0).
-- Item (src/core/type/Item.luau): its constructors, defaults, setStats (held to Java's contentstats
-- vectors, stats.json) and what it says of itself. Its base content's values
-- after init are the content check's (tests/ContentParity.spec.luau).

local LAccess = require("../../../src/core/logic/LAccess")
local Senseable = require("../../../src/core/logic/Senseable")
local assert = require("../../assert")
local Color = require("../../../src/core/arc/graphics/Color")
local ContentType = require("../../../src/core/ctype/ContentType")
local Core = require("../../../src/core/arc/Core")
local drawn = require("../../drawn")
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local Item = require("../../../src/core/type/Item")
local Num = require("../../../src/core/java/Num")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local statshape = require("../../statshape")

local f32 = Num.f32

return {
	["Item(name) is a new black, and Item(name, color) keeps the color it's given"] = function()
		Vars.init()
		local plain = Item.new("plain")
		assert.equal(plain.color:toString(), "000000ff")
		assert.truthy(plain.color ~= Color.black, "a new color")
		local color = Color.valueOf("d99d73")
		assert.equal(Item.new("colored", color).color, color)
	end,

	["an item starts with upstream's defaults"] = function()
		Vars.init()
		local item = Item.new("item")
		assert.equal(item.cost, 1)
		assert.equal(item.frameTime, 5)
		assert.equal(item.hardness, 0)
		assert.equal(item.buildable, true)
		assert.equal(item.hidden, false)
		assert.equal(item.lowPriority, false)
		assert.equal(item.localizedName, "item")
		assert.equal(item.id, 0)
		assert.equal(Vars.content:item("item"), item)
	end,

	["it is an item, named by its localized name, hidden when it says so"] = function()
		Vars.init()
		local item = Item.new("thing")
		assert.equal(item:getContentType(), ContentType.item)
		assert.equal(item:toString(), "thing")
		item.localizedName = "Thing"
		assert.equal(item:toString(), "Thing")
		assert.equal(item:isHidden(), false)
		item.hidden = true
		assert.equal(item:isHidden(), true)
		assert.truthy(Item.instanceOf(item))
		assert.truthy(not Item.instanceOf({}))
		assert.truthy(not Item.instanceOf("thing"))
	end,

	["setStats adds Java's entries"] = function()
		Vars.init()
		-- Vectors.java's contentstats: the item allocated with the four percents set.
		local item = Item.new("statshape-item")
		item.explosiveness = f32(0.5)
		item.flammability = f32(0.25)
		item.radioactivity = 1
		item.charge = f32(0.75)

		local vectors = json.decode(fs.readFile("data/upstream/vectors/stats.json"))
		local seen = 0
		for _, want in vectors.contentstats do
			if want.name ~= "item" then
				continue -- the other types' cases are their own specs'
			end
			item:setStats()
			assert.equal(statshape.shape(item.stats), want.shape, want.name)
			seen += 1
		end
		assert.equal(seen, 1, "the Java item case replayed")
	end,

	["what isn't ported errors"] = function()
		Vars.init()
		local item = Item.new("thing")
		assert.equal(item:isOnPlanet(nil), true, "no planet: on it, as upstream has it")
		assert.errors(function()
			item:createIcons(nil)
		end, "not yet ported (Pixmap)")
	end,

	["an item's icon goes through its frames as Java's does"] = function()
		Vars.init()
		local vectors: any = json.decode(fs.readFile("data/upstream/vectors/buildingdraws.json"))
		for _, want in vectors.items do
			local names = { want.name }
			for i = 1, want.frames do
				table.insert(names, want.name .. i)
			end
			for i = 1, want.frames * (want.transitionFrames + 1) - 1 do
				table.insert(names, `{want.name}-t{i}`)
			end
			local globalTime = Time.globalTime
			drawn.withAtlas(names, function()
				local item = Item.new(want.name)
				item.frames, item.transitionFrames = want.frames, want.transitionFrames
				item.frameTime = Num.f32(want.frameTime)
				local stop = Events.collect(function()
					item:loadIcon()
				end)
				local ok, err = pcall(function()
					for i, case in want.shown do
						Time.globalTime = Num.f32(case[1])
						Events.fire(EventType.Trigger.update)
						local got = { item.fullIcon.texture.name, item.uiIcon.texture.name }
						assert.equal(got, { case[2], case[3] }, `{want.name}, {i}`)
					end
					assert.equal(Core.atlas:find(want.name).texture.name, want.name, "the atlas keeps its own region")
				end)
				stop()
				Time.globalTime = globalTime
				if not ok then
					error(err, 0)
				end
			end)
		end
	end,

	["logic senses its color and name"] = function()
		Vars.init()
		local item = Item.new("thing", Color.white)
		assert.equal(item:sense(LAccess.color), Color.white:toDoubleBits())
		assert.truthy(item:sense(LAccess.health) ~= item:sense(LAccess.health), "NaN for what an item hasn't")
		assert.equal(item:senseObject(LAccess.name), "thing")
		assert.truthy(rawequal(item:senseObject(LAccess.color), Senseable.noSensed))
		assert.equal(item:senseContent(item), 0)
	end,
}
