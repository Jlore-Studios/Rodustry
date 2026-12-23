--!strict
-- Rodustry: original file (GPL-3.0).
-- ContentLoader (src/core/core/ContentLoader.luau): the base content by type, id and name, in upstream's order, and
-- what it does with names that clash or were renamed.

local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local ColorMapper = require("../../../src/core/world/ColorMapper")
local ContentLoader = require("../../../src/core/core/ContentLoader")
local ContentType = require("../../../src/core/ctype/ContentType")
local Core = require("../../../src/core/arc/Core") :: any
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local Fi = require("../../../src/core/arc/files/Fi")
local FileSystem = require("../../../src/core/java/FileSystem")
local Item = require("../../../src/core/type/Item")
local Items = require("../../../src/core/content/Items")
local Liquid = require("../../../src/core/type/Liquid")
local Liquids = require("../../../src/core/content/Liquids")
local Log = require("../../../src/core/arc/util/Log")
local Mods = require("../../../src/core/mod/Mods") :: any
local ObjectSet = require("../../../src/core/arc/struct/ObjectSet")
local Pixmap = require("../../../src/core/arc/graphics/Pixmap")
local PixmapIO = require("../../../src/core/arc/graphics/PixmapIO")
local Vars = require("../../../src/core/Vars") :: any
local data = require("../../../src/core/content/ContentData")

local function build()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

return {
	["the base content has upstream's ids and names, each type from 0"] = function()
		build()
		for _, typeName in { "item", "liquid", "status", "bullet", "unit", "block", "weather", "planet", "sector" } do
			local entries = data.entries(typeName)
			local seq = Vars.content:getBy(ContentType[typeName])
			-- the build tower's init makes the last unit type, which the content's own files don't declare
			local made = if typeName == "unit" then 1 else 0
			assert.equal(seq.size, #entries + made, `{typeName} count`)
			for i, entry in entries do
				local content = seq:get(i - 1)
				assert.equal(content.id, i - 1, `{typeName} {i - 1}'s id`)
				if entry.name ~= nil and typeName ~= "bullet" then
					assert.equal(content.name, entry.name, `{typeName} {i - 1}'s name`)
				end
			end
		end
		assert.equal(Vars.content:units():peek().name, "turret-unit-build-tower")
		assert.equal(Vars.content:item(0), Items.copper)
		assert.equal(Vars.content:item("copper"), Items.copper)
		assert.equal(Vars.content:liquid("water"), Liquids.water)
		assert.equal(Vars.content:liquid(Liquids.water.id), Liquids.water)
		assert.equal(Vars.content:items().size, 22)
		assert.equal(Vars.content:liquids().size, 11)
	end,

	["getByName finds a renamed block by its old name, and only a block"] = function()
		build()
		local crater = Vars.content:getByName(ContentType.block, "crater-stone")
		assert.truthy(crater ~= nil)
		assert.equal(Vars.content:getByName(ContentType.block, "craters"), crater)
		assert.equal(
			Vars.content:getByName(ContentType.block, "water"),
			Vars.content:getByName(ContentType.block, "shallow-water")
		)
		assert.equal(Vars.content:getByName(ContentType.liquid, "water"), Liquids.water, "not renamed for a liquid")
		assert.equal(Vars.content:getByName(ContentType.item, nil), nil)
		assert.equal(Vars.content:getByName(ContentType.item, "nothing"), nil)
	end,

	["getByID is nil out of range"] = function()
		build()
		assert.equal(Vars.content:getByID(ContentType.item, -1), nil)
		assert.equal(Vars.content:getByID(ContentType.item, 22), nil)
		assert.equal(Vars.content:getByID(ContentType.item, 21), Vars.content:items():peek())
	end,

	["two content objects of a type can't share a name, and the second isn't kept"] = function()
		build()
		local count = Vars.content:items().size
		assert.errors(function()
			Item.new("copper")
		end, "Two content objects defined with the same name: 'copper'")
		assert.equal(Vars.content:items().size, count)
		assert.equal(Vars.content:item("copper"), Items.copper)
	end,

	["byName gives the last content registered under a name, of any type"] = function()
		build()
		assert.equal(Vars.content:byName("copper"), Items.copper)
		assert.equal(Vars.content:byName("nothing"), nil)
		assert.equal(Vars.content:byName("water"), Liquids.water)
		Vars.init()
		local item = Item.new("thing")
		assert.equal(Vars.content:byName("thing"), item)
		local liquid = Liquid.new("thing")
		assert.equal(Vars.content:byName("thing"), liquid)
		assert.equal(Vars.content:item("thing"), item)
	end,

	["init and postInit run once each, init first"] = function()
		Vars.init()
		local calls = {}
		local probe = Item.new("probe") :: any
		probe.init = function()
			table.insert(calls, "init")
		end
		probe.postInit = function()
			table.insert(calls, "postInit")
		end
		Vars.content:init()
		Vars.content:init()
		assert.equal(table.concat(calls, ","), "init,postInit")
		assert.equal(Vars.content:getLastAdded(), probe)
	end,

	["each method runs once on everything, in order, and what one raises goes on"] = function()
		Vars.init()
		local calls = {}
		for _, name in { "one", "two" } do
			local item = Item.new(name) :: any
			for _, method in { "init", "postInit", "loadIcon", "load" } do
				item[method] = function(self: any)
					assert.truthy(rawequal(self, item))
					table.insert(calls, `{method} {name}`)
				end
			end
		end
		local fired = 0
		local function listener()
			fired += 1
			table.insert(calls, "event")
		end
		Events.on(EventType.ContentInitEvent, listener)
		local logicVars = Vars.logicVars
		Vars.logicVars = {
			init = function()
				table.insert(calls, "logicVars")
			end,
		}
		local ok, err = pcall(function()
			-- Another Vars.init()'s empty tile, whose blocks are another game's.
			assert.equal(Vars.emptyTile, nil)
			Vars.content:setCurrentMod(nil)
			local Block = require("../../../src/core/world/Block")
			local air = Block.new("air") :: any
			for _, method in { "init", "postInit", "loadIcon", "load" } do
				air[method] = function() end
			end
			Vars.content:init()
			Vars.content:load()
			assert.equal(fired, 1)
			Vars.content:load()
			Vars.content:initialize("init")
			assert.equal(calls, {
				"init one",
				"init two",
				"postInit one",
				"postInit two",
				"logicVars",
				"event",
				"loadIcon one",
				"loadIcon two",
				"load one",
				"load two",
			})
			assert.equal({ Vars.emptyTile.x, Vars.emptyTile.y }, { 32747, 32747 })
			assert.equal(Vars.emptyTile:block().name, "air")
		end)
		Vars.logicVars = logicVars
		Events.remove(EventType.ContentInitEvent, listener)
		if not ok then
			error(err, 0)
		end

		Vars.init()
		assert.equal(Vars.emptyTile, nil, "a new game's content isn't there yet")
		local worse = Item.new("worse") :: any
		worse.init = function()
			error("Bad: not yet ported (test)", 0)
		end
		assert.errors(function()
			Vars.content:initialize("init")
		end, "Bad: not yet ported (test)")
		assert.equal(Vars.content.initialization:contains("init"), false)
	end,

	["what a mod's content raises is logged, and marks the content"] = function()
		Vars.init()
		local mod: any = { name = "a mod", erroredContent = ObjectSet.new() }
		local item, other, broken = Item.new("modded") :: any, Item.new("other") :: any, "Bad: a mod's"
		item.minfo.mod, item.minfo.sourceFile = mod, Fi.new("modded.json")
		item.init = function()
			error(broken, 0)
		end
		local inits = 0
		other.init = function()
			inits += 1
		end
		local logger, mods = Log.logger, Vars.mods
		local logged = {} :: { string }
		Log.logger = function(_, text: string)
			table.insert(logged, text)
		end
		local ok, err = pcall(function()
			Vars.mods = Mods.new()
			Vars.content:initialize("init")
			assert.equal(inits, 1, "the rest goes on")
			assert.truthy(Vars.content.initialization:contains("init"))
			assert.truthy(item:hasErrored())
			assert.truthy(mod.erroredContent:contains(item))
			assert.equal(#logged, 2)
			assert.truthy(string.find(logged[1], broken, 1, true), logged[1])
			assert.truthy(string.find(logged[2], "Error loading content: modded.json", 1, true), logged[2])

			Vars.content.initialization:clear()
			broken = "Bad: not yet ported (test)"
			assert.errors(function()
				Vars.content:initialize("init")
			end, broken)
		end)
		Log.logger, Vars.mods = logger, mods
		if not ok then
			error(err, 0)
		end
	end,

	["copy keeps the content and what has been initialized"] = function()
		Vars.init()
		local probe = Item.new("probe")
		Vars.content:initialize("init")
		local copy = Vars.content:copy()
		assert.equal(copy:item("probe"), probe)
		assert.equal(copy:items().size, 1)
		assert.truthy(copy.initialization:contains("init"))
		assert.equal(copy:byName("probe"), probe)
		copy:items():clear()
		assert.equal(Vars.content:items().size, 1, "the copy's lists are its own")
	end,

	["a temporary mapper gives a save's ids, for the types it has"] = function()
		build()
		local loader = Vars.content
		local mapper = {}
		for _, type in ContentType.all do
			mapper[type.ordinal + 1] = { n = 0 }
		end
		mapper[ContentType.item.ordinal + 1] = { n = 3, [1] = Items.lead, [3] = Items.coal }
		loader:setTemporaryMapper(mapper)
		assert.equal(loader:item(0), Items.lead)
		assert.equal(loader:item(1), Items.copper, "content the game no longer has is id 0's")
		assert.equal(loader:item(2), Items.coal)
		assert.equal(loader:item(3), Items.copper, "an id past the save's is id 0's")
		assert.equal(loader:item(-1), nil)
		assert.equal(loader:liquid(0), Liquids.water, "a type the save has none of keeps its ids")
		assert.equal(loader:copy():item(0), Items.lead)
		loader:setTemporaryMapper(nil)
		assert.equal(loader:item(0), Items.copper)
		assert.equal(loader:statusEffect("boss").name, "boss")
	end,

	["transformName prefixes the current mod's name"] = function()
		local loader = ContentLoader.new()
		assert.equal(loader:transformName("thing"), "thing")
		loader:setCurrentMod({ name = "mod" })
		assert.equal(loader:transformName("thing"), "mod-thing")
	end,

	["a mod's content knows its mod and its file"] = function()
		Vars.init()
		local mod: any = { name = "mod" }
		Vars.content:setCurrentMod(mod)
		local probe: any = Item.new("probe")
		Vars.content:setCurrentMod(nil)
		assert.equal(probe.name, "mod-probe")
		assert.equal(probe.minfo.mod, mod)
		assert.equal(probe.minfo.sourceFile:path(), "mod-probe")
		assert.equal((Item.new("other") :: any).minfo.mod, nil)
	end,

	["removeLast takes out the last content added, once, and leaves nameMap as Java does"] = function()
		Vars.init()
		local content = Vars.content
		content:removeLast()
		local first = Item.new("first")
		local last = Item.new("last")
		content:removeLast()
		assert.equal(content:items():toString(), "[first]")
		assert.equal(content:item("last"), nil)
		assert.equal(content:byName("last"), last)
		content:removeLast()
		assert.equal(content:items():peek(), first, "the last added isn't the last item now")
	end,

	["remove takes out content by its type and name, and tells it"] = function()
		Vars.init()
		local content = Vars.content
		local item: any, liquid: any = Item.new("same"), Liquid.new("same")
		local told = 0
		item.removeContent = function()
			told += 1
		end
		content:remove(nil)
		content:remove(item)
		assert.equal(told, 1)
		assert.equal(content:items().size, 0)
		assert.equal(content:item("same"), nil)
		assert.equal(content:liquid("same"), liquid)
		assert.equal(content:byName("same"), liquid, "the name was the liquid's by then")
		content:remove(liquid)
		assert.equal(content:byName("same"), nil)
	end,

	["logContent counts each type, and finds an id out of order"] = function()
		build()
		local lines = {}
		local logger, level = Log.logger, Log.level
		Log.logger = function(_, text: string)
			table.insert(lines, Log.removeColors(text))
		end
		Log.level = Log.LogLevel.debug
		local ok, thrown = pcall(function()
			Vars.content:createModContent()
			Vars.content:logContent()
			assert.equal(lines[1], "--- CONTENT INFO ---")
			assert.truthy(table.find(lines, "[item]: loaded 22"))
			local items = Vars.content:items()
			local copper = items:get(0)
			items:set(0, items:get(1))
			assert.errors(function()
				Vars.content:logContent()
			end, "Out-of-order IDs for content 'lead' (expected 0 but got 1)")
			items:set(0, copper)
		end)
		Log.logger, Log.level = logger, level
		if not ok then
			error(thrown, 0)
		end
	end,

	["block colors come from an image's pixels, as Java's do"] = function()
		build()
		local cases = json.decode(fs.readFile("data/upstream/vectors/mods-colors.json"), { null = false })
		local image = Pixmap.new(#cases, 1)
		for i, case in cases do
			image:setRaw(i - 1, 0, case[1])
		end
		local files, system = Core.files, FileSystem.current
		local asked = {}
		FileSystem.current = FileSystem.memory()
		local file = Fi.new("block_colors.png")
		file:writeBytes(PixmapIO.writePngBytes(image))
		Core.files = {
			internal = function(_: any, path: string): any
				table.insert(asked, path)
				return file
			end,
		}
		local ok, thrown = pcall(function()
			Vars.content:loadColors()
		end)
		Core.files, FileSystem.current = files, system
		assert.truthy(ok, tostring(thrown))
		assert.equal(asked, { "sprites/block_colors.png" })
		for i, case in cases do
			local block = Vars.content:block(i - 1)
			if not case[2] then
				assert.equal(block, nil)
				continue
			end
			assert.equal(
				{
					block.name,
					block.mapColor:rgba() % 4294967296,
					block.squareSprite,
					block.hasColor,
					ColorMapper.get(block.mapColor:rgba()).name,
				} :: { any },
				{ case[2], case[3], case[4], case[5], case[6] },
				case[2]
			)
		end
		-- The specs after this one start without colors, as before it: with these, black would be this game's air and not
		-- theirs. load() empties the map first, and here it gets no further.
		local content = Vars.content
		Vars.content = nil
		local loaded = pcall(ColorMapper.load)
		Vars.content = content
		assert.equal(loaded, false)
	end,
}
