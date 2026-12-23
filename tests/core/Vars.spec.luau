--!strict
-- Rodustry: original file (GPL-3.0).
-- Vars.init() and initWorld() (src/core/Vars.luau): a process can hold one game after another, and an earlier game's
-- world must not hear a later one's events.

local Core: any = require("../../src/core/arc/Core")
local Items = require("../../src/core/content/Items")
local Settings: any = require("../../src/core/arc/Settings")
local Team = require("../../src/core/game/Team")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")

return {
	["each initWorld replaces the last one's world, and init drops it"] = function()
		Vars.headless = true
		local first, firstPath
		for _ = 1, 2 do
			Vars.init()
			assert.equal(Vars.world, nil)
			assert.equal(Vars.indexer, nil)
			assert.equal(Vars.controlPath, nil)
			Vars.content:createBaseContent()
			Vars.initWorld()
			first = first or Vars.indexer
			firstPath = firstPath or Vars.controlPath
		end
		Vars.initWorld()
		assert.truthy(not rawequal(first, Vars.indexer))

		local path = Vars.controlPath
		assert.truthy(not rawequal(firstPath, path))

		local content = Vars.content
		Vars.world:loadGenerator(6, 6, function(tiles: any)
			tiles:fill()
			for _, tile in tiles do
				tile:setFloor(content:block("stone"))
			end
			tiles:get(1, 1):setOverlay(content:block("ore-copper"))
		end)
		local router = content:block("router")
		assert.equal(Vars.indexer:hasOre(Items.copper), true)
		assert.equal(first.floorMap, nil, "the first game's indexer heard of no world")
		assert.equal(Vars.indexer:isBlockPresent(router), false)
		assert.truthy(Vars.spawner ~= nil and Vars.pathfinder ~= nil and Vars.fogControl ~= nil)
		assert.equal(Vars.universe, nil, "there are no settings to read its time from")
		-- Loading a world makes a new unit pathfinder, once, and it alone hears of a changed tile.
		local loaded = Vars.controlPath
		assert.truthy(not rawequal(path, loaded))
		assert.equal({ loaded.running, loaded.cwidth, path.running, firstPath.running }, { true, 1, false, false })
		Vars.world:tile(3, 3):setBlock(content:block("stone-wall"), Team.derelict)
		assert.truthy(loaded.queue:size() > 0)
		assert.equal({ path.queue:size(), firstPath.queue:size() }, { 0, 0 })
		assert.equal(Team.sharded:data().buildings.size, 0)
		Vars.headless = false
		Vars.init()
		assert.equal(Vars.pathfinder, nil)
		assert.equal(Vars.fogControl, nil)

		local settings = Core.settings
		Core.settings = Settings.new()
		Vars.initWorld()
		assert.equal(Vars.universe:seconds(), 0)
		Core.settings = settings
		Vars.init()
		assert.equal(Vars.universe, nil)
	end,
}
