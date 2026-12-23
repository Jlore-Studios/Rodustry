--!strict
-- Rodustry: original file (GPL-3.0).
-- Vars.init() and initWorld() (src/core/Vars.luau): a process can hold one game after another, and an earlier game's
-- world must not hear a later one's events.

local Items = require("../../src/core/content/Items")
local Team = require("../../src/core/game/Team")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")

return {
	["each initWorld replaces the last one's world, and init drops it"] = function()
		Vars.headless = true
		local first
		for _ = 1, 2 do
			Vars.init()
			assert.equal(Vars.world, nil)
			assert.equal(Vars.indexer, nil)
			Vars.content:createBaseContent()
			Vars.initWorld()
			first = first or Vars.indexer
		end
		Vars.initWorld()
		assert.truthy(not rawequal(first, Vars.indexer))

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
		assert.truthy(Vars.spawner ~= nil and Vars.pathfinder ~= nil)
		assert.equal(Team.sharded:data().buildings.size, 0)
		Vars.headless = false
		Vars.init()
		assert.equal(Vars.pathfinder, nil)
	end,
}
