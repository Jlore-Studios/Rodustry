--!strict
-- Rodustry: original file (GPL-3.0).
-- What there are ten thousands of may not grow: a phone has room for some 1 GB, and the largest sector has 360,000 tiles and 45,000
-- buildings. The bytes are those of Luau's own structures (tools/memory/tally). `lune run tools/memory` measures the whole.
local Api = require("../src/api")
local Blocks: any = require("../src/core/content/Blocks")
local EditorTile: any = require("../src/core/editor/EditorTile")
local Core: any = require("../src/core/arc/Core")
local Draw: any = require("../src/core/arc/graphics/g2d/Draw")
local Tally = require("../tools/memory/tally")
local Tile: any = require("../src/core/world/Tile")
local Vars: any = require("../src/core/Vars")
local assert = require("./assert")
local drawn = require("./drawn")
local keep = require("./keep")

-- A table with room for four fields, and for eight.
local FOUR, EIGHT = 176, 304

local function open(size: number): any
	local world = Api.createWorld({
		map = {
			width = size,
			height = size,
			blocks = {
				{ block = "core-shard", x = 30, y = 30, team = "sharded" },
				{ block = "copper-wall", x = 5, y = 5, team = "sharded" },
			},
		},
		mode = "sandbox",
		seed = 1,
	})
	world:step(1)
	return world
end

return keep({ Core, Vars }, {
	["a tile has room for what it is, and no more"] = function()
		local world = open(40)
		local tiles = Vars.world.tiles
		assert.equal(Tally.table(tiles:get(20, 5)), FOUR)
		assert.equal(Tally.table(tiles:get(5, 5)), EIGHT, "one with a building")
		tiles:get(20, 5):setOverlay(Blocks.oreCopper)
		assert.equal(Tally.table(tiles:get(20, 5)), EIGHT, "one with an ore")
		world:close()
	end,

	["nor has one that is made by itself, or for the editor"] = function()
		local world = open(40)
		assert.equal(Tally.table(Tile.new(3, 4, Blocks.stone, Blocks.air, Blocks.air)), FOUR)
		assert.equal(Tally.table(Tile.new(3, 4)), FOUR)
		assert.equal(Tally.table(EditorTile.new(3, 4, Blocks.stone.id, Blocks.air.id, Blocks.air.id)), FOUR)
		world:close()
	end,

	["nor have those that a save makes in runs"] = function()
		local world = open(40)
		local made: { any } = {}
		Vars.world.generating = true
		local ok = Tile.newRun(made, 40, 0, 20, Blocks.stone, Blocks.air, Blocks.air)
			and Tile.newRun(made, 40, 20, 20, Blocks.stone, Blocks.oreCopper, Blocks.air)
		Vars.world.generating = false
		assert.truthy(ok)
		assert.equal(Tally.table(made[7]), FOUR)
		assert.equal({ made[7].x, made[7].y, made[7].data }, { 6, 0, 0 })
		assert.truthy(made[7]:overlay() == Blocks.air)
		assert.equal(Tally.table(made[30]), EIGHT, "one with an ore")
		assert.truthy(made[30]:overlay() == Blocks.oreCopper)
		world:close()
	end,

	["a map takes no more than its tiles and one place in a list for each"] = function()
		local world = open(100)
		local tiles, bytes = Vars.world.tiles, 0
		for _, tile in tiles do
			bytes += Tally.table(tile)
		end
		for _, list in { tiles.array, tiles.puddles, tiles.fires } do
			bytes += Tally.table(list)
		end
		-- 200 is a tile and its place, and what the core's nine have.
		assert.truthy(bytes / 10000 < 200, `{bytes / 10000} bytes a tile`)
		world:close()
	end,

	["what a tile has none of reads as before, and goes when it is set"] = function()
		local world = open(40)
		local tile, other = Vars.world.tiles:get(20, 5), Vars.world.tiles:get(21, 5)
		assert.equal(
			{ tile.data, tile.floorData, tile.overlayData, tile.extraData, tile.changing },
			{ 0, 0, 0, 0, false } :: { any }
		)
		assert.truthy(tile:overlay() == Blocks.air)
		tile.data = 3
		tile:setOverlay(Blocks.oreLead)
		assert.equal({ tile.data, other.data }, { 3, 0 })
		assert.truthy(tile:overlay() == Blocks.oreLead)
		assert.truthy(other:overlay() == Blocks.air, "another tile has its own")
		tile:setOverlay(Blocks.air)
		assert.truthy(tile:overlay() == Blocks.air and tile:drop() == nil)
		world:close()
	end,

	["what is drawn once and kept takes its records and their textures"] = function()
		local list = drawn.setup()
		local kept = list:newList()
		local texture = Core.atlas:find("plain").texture
		Core.batch = kept
		Draw.reset()
		for i = 1, 900 do
			Draw.rect(Core.atlas:find("plain"), i, 0, 8, 8)
		end
		Core.batch = list
		kept = kept:seal()
		local tally = Tally.new()
		-- The numbers that say the order are for all lists.
		tally:pass(list, texture, kept.order)
		local bytes = tally:of(kept)
		-- 92 for the record and 16 for its texture, and the list itself.
		assert.truthy(bytes / 900 < 110, `{bytes / 900} bytes a record`)
	end,
})
