--!strict
-- Rodustry: original file (GPL-3.0).
-- Building and breaking against Java: tools/extract/VectorsWorld.java's 4,000 random operations on a small world
-- (placing over anything, building up and tearing down from a core's stock, rotating, repairing derelicts, saving),
-- replayed by tests/worldreplay.luau. Every result, event and changed building matches, floats to the bit.

local Block = require("../../../../src/core/world/Block")
local Build = require("../../../../src/core/world/Build")
local Category = require("../../../../src/core/type/Category")
local ConstructBlock: any = require("../../../../src/core/world/blocks/ConstructBlock")
local ItemModule = require("../../../../src/core/world/modules/ItemModule")
local ItemStack = require("../../../../src/core/type/ItemStack")
local Items = require("../../../../src/core/content/Items")
local Team = require("../../../../src/core/game/Team")
local Vars: any = require("../../../../src/core/Vars")
local World = require("../../../../src/core/core/World")
local assert = require("../../../assert")
local keep = require("../../../keep")
local worldreplay = require("../../../worldreplay")

local builder: any = {
	team = Team.sharded,
	isPlayer = function(): boolean
		return false
	end,
	getControllerName = function(): string?
		return nil
	end,
}

-- Runs fn in a small world of stone, with a block that costs 10 copper and 4 lead and whatever fields it is given.
local function within(fields: { [string]: any }, fn: (world: any, block: any) -> ())
	Vars.headless = true
	Vars.init()
	Vars.content:createBaseContent()
	local block: any = Block.new("construct-world")
	block.update = true
	block:setRequirements(Category.crafting, ItemStack.with(Items.copper, 10, Items.lead, 4))
	for key, value in fields do
		block[key] = value
	end
	block:init()
	local world = World.new()
	Vars.world = world
	world:loadGenerator(8, 8, function(tiles: any)
		tiles:fill()
		for _, tile in tiles do
			tile:setFloor(Vars.content:block("stone"))
		end
	end)
	local ok, err = pcall(fn, world, block)
	Vars.world = nil
	Vars.headless = false
	Vars.init()
	if not ok then
		error(err, 0)
	end
end

local function stock(copper: number, lead: number): any
	local core = { items = ItemModule.new(), storageCapacity = 100 }
	core.items:set(Items.copper, copper)
	core.items:set(Items.lead, lead)
	return core
end

return keep({}, {
	["a site is as solid as what it becomes or what it was"] = function()
		within({}, function(world: any, block: any)
			local wall = Vars.content:block("copper-wall")
			Build.beginPlace(nil, block, Team.sharded, 2, 2, 0)
			local site = world:build(2, 2)
			assert.equal(site:checkSolid(), false)
			site:setConstruct(wall, block)
			assert.equal(site:checkSolid(), true)
			site:setConstruct(block, wall)
			assert.equal(site:checkSolid(), true)
		end)
	end,

	["a site whose accounts don't fit its block starts them again"] = function()
		within({}, function(world: any, block: any)
			Build.beginPlace(nil, block, Team.sharded, 2, 2, 0)
			local site = world:build(2, 2)
			site.accumulator, site.totalAccumulator, site.itemsLeft = { 0 }, { 0 }, { 0 }
			site:constructUnit(builder, stock(50, 50), 0.5, nil)
			assert.equal(site.itemsLeft, { 5, 2 }, "half of each is still to pay")
			assert.equal(site.totalAccumulator, { 5, 2 })

			site.accumulator, site.totalAccumulator, site.itemsLeft = { 0 }, { 0 }, { 0 }
			site:deconstruct(builder, nil, 0.25)
			assert.equal(#site.accumulator, 2)
			assert.equal(site.progressField, 0.75, "and breaking starts from a whole block")
		end)
	end,

	["a site at its block's limit is paid for but doesn't finish"] = function()
		within({}, function(world: any, block: any)
			Build.beginPlace(nil, block, Team.sharded, 2, 2, 0)
			local site, full = world:build(2, 2), true
			function block.isOverPlacementLimit(_self: any, team: any): boolean
				assert.truthy(rawequal(team, Team.sharded))
				return full
			end
			local core = stock(10, 4)
			site:constructUnit(builder, core, 1, nil)
			assert.equal(site.progressField, 1)
			assert.equal(core.items:total(), 0)
			assert.truthy(rawequal(world:build(2, 2), site))
			full = false
			site:constructUnit(builder, core, 0, nil)
			assert.truthy(rawequal(world:tile(2, 2):block(), block))
		end)
	end,

	["a core gets no refund of an item that isn't unlocked"] = function()
		within({}, function(world: any, block: any)
			world:tile(2, 2):setBlock(block, Team.sharded, 0)
			Build.beginBreak(nil, Team.sharded, 2, 2)
			local locked: any = Items.lead
			locked.unlockedNowHost = function(): boolean
				return false
			end
			local core = stock(0, 0)
			world:build(2, 2):deconstruct(builder, core, 0.5)
			assert.equal(core.items:get(Items.copper), 2, "half of half of 10, whole ones only")
			assert.equal(core.items:get(Items.lead), 0)
			world:build(2, 2):deconstruct(builder, core, 0.5)
			assert.equal(core.items:get(Items.copper), 5)
			assert.equal(core.items:get(Items.lead), 0)
			assert.equal(world:tile(2, 2):block().name, "air")
		end)
	end,

	["a new floor clears an overlay that isn't an OverlayFloor"] = function()
		within({}, function(world: any)
			local tile = world:tile(2, 2)
			for overlay, kept in { ["salt"] = "air", ["ore-copper"] = "ore-copper" } do
				tile:setOverlay(Vars.content:block(overlay))
				ConstructBlock.constructFinish(tile, Vars.content:block("stone"), nil, 0, Team.sharded, nil)
				assert.equal(tile:overlay().name, kept, overlay)
			end
		end)
	end,

	["a derelict that can't be repaired is built over, and isn't told as a previous building"] = function()
		within({ allowDerelictRepair = false }, function(world: any, block: any)
			world:tile(2, 2):setBlock(block, Team.derelict, 0)
			Build.beginPlace(nil, block, Team.sharded, 2, 2, 0)
			local site = world:build(2, 2)
			assert.truthy(rawequal(site.current, block))
			assert.truthy(rawequal(site.previous, block))
			assert.equal(site.prevBuild.size, 0)
		end)
	end,

	["repairing a derelict cuts its power links and wakes it if it may run"] = function()
		-- connectedPower is off, since placed() would link the building to the nodes around it.
		within({ hasPower = true, consumesPower = true, connectedPower = false }, function(world: any, block: any)
			for x = 2, 3 do
				world:tile(x, 2):setBlock(block, Team.derelict, 0)
			end
			local build, other = world:build(2, 2), world:build(3, 2)
			build.power.links:add(other:pos())
			other.power.links:add(build:pos())
			build.power.graph:addGraph(other.power.graph)
			-- changeTeam cuts the link above; one to a building of the new team is the repair's to cut.
			world:tile(2, 5):setBlock(block, Team.sharded, 0)
			local far = world:build(2, 5)
			build.power.links:add(far:pos())
			far.power.links:add(build:pos())
			build.enabled = false
			local changes = world.tileChanges
			Build.beginPlace(nil, block, Team.sharded, 2, 2, 1)
			assert.truthy(rawequal(world:build(2, 2), build), "it is the same building")
			assert.truthy(rawequal(build.team, Team.sharded))
			assert.equal(build.rotation, 1)
			assert.equal(build.power.links.size, 0)
			assert.equal(far.power.links.size, 1, "upstream clears its links first, so the far end keeps its own")
			assert.equal(build.enabled, true)
			assert.equal(world.tileChanges, changes + 1)

			-- The wave team may build what the planet's environment doesn't support, and it stays off.
			local rules = Vars.state.rules
			rules.waves = true
			block.envEnabled = 0
			Build.beginPlace(nil, block, rules.waveTeam, 3, 2, 0)
			assert.truthy(rawequal(other.team, rules.waveTeam))
			assert.equal(other.enabled, false)
		end)
	end,

	["4,000 operations on a world of construction sites do what Java's do"] = function()
		worldreplay.run("world-construct")
	end,

	["the build sounds' pitches are Java's"] = function()
		local ours, java = worldreplay.pitches()
		assert.equal(#java, 82)
		assert.equal(ours, java)
	end,
})
