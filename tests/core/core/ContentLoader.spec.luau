--!strict
-- Rodustry: original file (GPL-3.0).
-- ContentLoader (src/core/core/ContentLoader.luau): the base content by type, id and name, in upstream's order, and
-- what it does with names that clash or were renamed.

local assert = require("../../assert")
local ContentLoader = require("../../../src/core/core/ContentLoader")
local ContentType = require("../../../src/core/ctype/ContentType")
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local Item = require("../../../src/core/type/Item")
local Items = require("../../../src/core/content/Items")
local Liquid = require("../../../src/core/type/Liquid")
local Liquids = require("../../../src/core/content/Liquids")
local Log = require("../../../src/core/arc/util/Log")
local Vars = require("../../../src/core/Vars")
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
					assert.equal(self, item)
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
			assert.equal(Vars.emptyTile:block(), Vars.content:block("air"))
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

	["what a mod's content raises is logged, and waits for Mods"] = function()
		Vars.init()
		local item = Item.new("modded") :: any
		item.minfo.mod = { name = "a mod" }
		item.init = function()
			error("Bad: a mod's", 0)
		end
		local logger = Log.logger
		local logged = {} :: { string }
		Log.logger = function(_, text: string)
			table.insert(logged, text)
		end
		local ok, err = pcall(function()
			Vars.content:initialize("init")
		end)
		Log.logger = logger
		assert.equal(ok, false)
		assert.truthy(string.find(tostring(err), "not yet ported (Mods.handleContentError)", 1, true), tostring(err))
		assert.equal(#logged, 1)
		assert.truthy(string.find(logged[1], "Bad: a mod's", 1, true), logged[1])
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

	["what isn't ported errors"] = function()
		local loader = ContentLoader.new()
		assert.errors(function()
			loader:loadColors()
		end, "not yet ported (Pixmap)")
	end,
}
