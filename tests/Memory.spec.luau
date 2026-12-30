--!strict
-- Rodustry: original file (GPL-3.0).
-- What there are ten thousands of may not grow: a phone has room for some 1 GB, and the largest sector has 360,000 tiles and 45,000
-- buildings. The bytes are those of Luau's own structures (tools/memory/tally). `lune run tools/memory` measures the whole.
local Api = require("../src/api")
local Blocks: any = require("../src/core/content/Blocks")
local EditorTile: any = require("../src/core/editor/EditorTile")
local ByteArrayInputStream: any = require("../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream: any = require("../src/core/java/ByteArrayOutputStream")
local ContentLoader: any = require("../src/core/core/ContentLoader")
local Core: any = require("../src/core/arc/Core")
local DataInputStream: any = require("../src/core/java/DataInputStream")
local DataOutputStream: any = require("../src/core/java/DataOutputStream")
local Draw: any = require("../src/core/arc/graphics/g2d/Draw")
local PlanetGrid: any = require("../src/core/graphics/g3d/PlanetGrid")
local QuadTree: any = require("../src/core/arc/math/geom/QuadTree")
local Reads: any = require("../src/core/arc/util/io/Reads")
local Rect: any = require("../src/core/arc/math/geom/Rect")
local Tally = require("../tools/memory/tally")
local Tile: any = require("../src/core/world/Tile")
local UnitTypes: any = require("../src/core/content/UnitTypes")
local Vars: any = require("../src/core/Vars")
local Writes: any = require("../src/core/arc/util/io/Writes")
local assert = require("./assert")
local drawn = require("./drawn")
local heap = require("../tools/memory/heap")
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

-- What a save has of a building, to be read.
local function written(build: any): any
	local out = ByteArrayOutputStream.new()
	build:writeAll(Writes.new(DataOutputStream.new(out)))
	return Reads.new(DataInputStream.new(ByteArrayInputStream.new(out:toByteArray())))
end

return keep({ Core, Vars }, {
	["the grids of the planets' meshes go once the content is loaded"] = function()
		local seen: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
		-- What a planet has its sectors on stays, and is what the next one gets.
		local planet = { grid = PlanetGrid.create(3) }
		(function()
			seen[PlanetGrid.create(4)], seen[planet.grid] = 4, 3
			assert.truthy(PlanetGrid.create(4) == PlanetGrid.create(4), "one for all meshes")
		end)()
		heap.collect()
		local before = {}
		for _, size in seen do
			before[size] = true
		end
		assert.equal(before, { [3] = true, [4] = true } :: any, "until then they are kept")
		ContentLoader.new():load()
		heap.collect()
		local after = {}
		for _, size in seen do
			after[size] = true
		end
		assert.equal(after, { [3] = true } :: any)
		assert.truthy(PlanetGrid.create(3) == planet.grid, "one that a planet has is shared")
		assert.equal(#PlanetGrid.create(4).tiles, 812)
	end,

	["a tile has room for what it is, and no more"] = function()
		local world = open(40)
		local tiles = Vars.world.tiles
		assert.equal(Tally.table(tiles:get(20, 5)), FOUR)
		assert.equal(Tally.table(tiles:get(5, 5)), FOUR, "one with a building")
		tiles:get(20, 5):setOverlay(Blocks.oreCopper)
		assert.equal(Tally.table(tiles:get(20, 5)), EIGHT, "one with an ore")
		world:close()
	end,

	["nor has a wall, for its darkness"] = function()
		local world = open(40)
		local tiles = Vars.world.tiles
		-- As a map is made.
		Vars.world.generating = true
		for x = 8, 20 do
			for y = 8, 20 do
				tiles:get(x, y):setBlock(Blocks.stoneWall)
			end
		end
		Vars.world.generating = false
		Vars.world:addDarkness(tiles)
		local deep, next_, edge = tiles:get(14, 14), tiles:get(14, 15), tiles:get(8, 14)
		assert.equal({ deep.data, next_.data, edge.data, tiles:get(10, 14).data }, { 5, 5, 0, 2 })
		for _, tile in { deep, next_, edge } do
			assert.equal(Tally.table(tile), FOUR)
			assert.truthy(getmetatable(tile) == Tile, "it is a Tile like any other")
			assert.truthy(tile:block() == Blocks.stoneWall and tile:solid())
		end
		assert.equal(tostring(deep), deep:toString())
		-- What one is given is its own.
		deep.data = 0
		assert.equal({ deep.data, next_.data }, { 0, 5 })
		Vars.world:addDarkness(tiles)
		assert.equal({ deep.data, next_.data }, { 5, 5 })
		tiles:get(14, 16):setBlock(Blocks.air)
		Vars.world:addDarkness(tiles)
		assert.equal({ deep.data, next_.data, tiles:get(14, 17).data }, { 1, 0, 0 })
		world:close()
	end,

	["nor has one under a building, whose ground is its own again when it changes"] = function()
		local world = open(40)
		local tiles = Vars.world.tiles
		local wall, core, last = tiles:get(5, 5), tiles:get(30, 30), tiles:get(31, 31)
		assert.truthy(last.build == core.build and core.build ~= nil)
		for _, tile in { wall, core, last } do
			assert.equal(Tally.table(tile), FOUR)
			assert.truthy(getmetatable(tile) == Tile, "it is a Tile like any other")
			assert.truthy(tile:floor() == Blocks.stone and tile:overlay() == Blocks.air)
		end
		-- One that is built on the way, and with an ore under it.
		local tile, other = tiles:get(10, 10), tiles:get(12, 10)
		tile:setBlock(Blocks.copperWall, Vars.state.rules.defaultTeam)
		assert.equal(Tally.table(tile), FOUR)
		other:setOverlay(Blocks.oreCopper)
		other:setBlock(Blocks.copperWall, Vars.state.rules.defaultTeam)
		assert.truthy(other:overlay() == Blocks.oreCopper and other:floor() == Blocks.stone)
		-- __index is what a tile's class has it look in: one for all with the same ground.
		assert.truthy(rawequal(tile.__index, wall.__index) and rawequal(tile.__index, last.__index))
		assert.truthy(not rawequal(tile.__index, other.__index), "one with an ore has another")
		assert.equal(tile:toString(), tostring(tile))

		tile:setFloor(Blocks.sand)
		assert.truthy(tile:floor() == Blocks.sand and wall:floor() == Blocks.stone, "another has its own")
		other:setOverlay(Blocks.air)
		assert.truthy(other:overlay() == Blocks.air and other:drop() == nil)
		tile:setBlock(Blocks.air)
		other:setBlock(Blocks.air)
		assert.truthy(tile.build == nil and tile:floor() == Blocks.sand and tile:block() == Blocks.air)
		tile:setBlock(Blocks.copperWall, Vars.state.rules.defaultTeam)
		assert.truthy(tile:floor() == Blocks.sand and tile.build ~= nil)

		-- Nor does it take a wall's darkness for its class, having one.
		Tile.shade(other, 3)
		assert.equal({ other.data, wall.data }, { 3, 0 })
		assert.truthy(other:floor() == Blocks.stone)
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

	["a map's floor takes 12 bytes for each of its sprites, and one record for all that look the same"] = function()
		local list = drawn.setup()
		local stamps, into, kept = list:newStamps(), list:newList(), {}
		local region = Core.atlas:find("plain")
		Core.batch = into
		for chunk = 1, 10 do
			Draw.reset()
			for i = 1, 900 do
				Draw.rect(region, i, chunk, 8, if i % 2 == 0 then 8 else 9)
			end
			kept[chunk] = into:pack(stamps)
		end
		Core.batch = list
		local tally = Tally.new()
		tally:pass(list, region.texture, kept[1].order)
		local bytes = 0
		for chunk, one in kept do
			-- To read one doesn't make it larger.
			assert.equal({ one:rect(7) }, { 8, chunk, 8, 8, 0 })
			bytes += tally:of(one)
		end
		assert.equal(stamps.count, 2)
		-- Stamps begin with room for 256.
		assert.truthy(bytes / 9000 < 17, `{bytes / 9000} bytes a sprite`)
	end,

	["a node of a tree takes sixteen fields, a leaf four, a list and nothing else"] = function()
		local bounds = Rect.new(0, 0, 8, 8)
		heap.collect()
		local before, made = gcinfo(), table.create(8000)
		for i = 1, 8000 do
			made[i] = QuadTree.new(bounds)
		end
		-- 176 and the list's 224, and a place in this list. Room for fields that aren't there yet counts too, which a tally can't see.
		local bytes = (gcinfo() - before) * 1024 / #made
		assert.truthy(bytes < 460, `{bytes} bytes a leaf`)

		-- Nor does one grow when it has children.
		local tree = QuadTree.new(Rect.new(0, 0, 800, 800))
		tree.tileSize = 8
		for i = 1, 40 do
			tree:insert({
				hitbox = function(_self: any, out: any)
					out:setCentered(i * 19, i * 17 % 800, 8, 8)
				end,
			})
		end
		assert.truthy(tree.botLeft ~= nil and tree.botLeft.botLeft ~= nil, "it is split")
		assert.equal(Tally.table(tree), 48 + 16 * 32)
		local leaf = tree
		while leaf.botLeft ~= nil do
			leaf = leaf.botLeft
		end
		assert.equal(Tally.table(leaf), FOUR)
	end,

	["a large heap has room for its garbage, and a mistake doesn't take the machine's memory"] = function()
		local GB = 1048576
		for _, had in { 0.1, 1, 2, 2.5, 3 } do
			-- As much as it has, and what a collector that is only begun lets come.
			local most = heap.most(had * GB)
			assert.truthy(most >= (2 * had + 2) * GB, `{had} GB: {most / GB}`)
		end
		for _, had in { 0, 1, 3, 5, 9, 100 } do
			assert.truthy(heap.most(had * GB) <= 8 * GB, `{had} GB`)
		end
		-- And it collects.
		local gone: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
		gone[{}] = true
		heap.collect()
		assert.equal(next(gone), nil)
	end,

	["a building that doesn't update takes half the room of one that does"] = function()
		local world = open(40)
		local wall = Vars.world.tiles:get(5, 5).build
		assert.truthy(not wall.block.update)
		assert.equal(Tally.table(wall), 48 + 16 * 32)
		assert.equal(wall.timerField, nil)
		assert.equal({ wall.hit, wall.autotileBits }, { 0, 0 })
		assert.truthy(rawget(wall, "hit") == nil and rawget(wall, "autotileBits") == nil, "its class's")
		assert.equal({ wall.enabled, wall.efficiency, wall.timeScale, wall.added }, { true, 0, 1, false })

		-- Nor does it grow by being read from a save.
		local read = written(wall)
		wall:readAll(read, wall:version())
		assert.equal(Tally.table(wall), 48 + 16 * 32, "one that was read")
		for _, field in { "enabled", "efficiency", "potentialEfficiency", "optionalEfficiency", "timeScale" } do
			assert.equal(rawget(wall, field), nil, field)
		end

		-- What is another than its class's is its own.
		wall.enabled, wall.efficiency = false, 1
		local other = written(wall)
		wall.enabled, wall.efficiency = nil, nil
		wall:readAll(other, wall:version())
		assert.equal({ wall.enabled, wall.efficiency, wall.potentialEfficiency }, { false, 1, 1 })

		-- Its timers come with the first that it asks.
		assert.equal(wall:timer(0, 0), true)
		assert.equal(#wall.timerField:getTimes(), wall.block.timers)
		world:close()
	end,

	["one whose block updates later has its timers when it is added"] = function()
		local world = open(40)
		local wall = Vars.world.tiles:get(5, 5).build
		wall:add()
		assert.equal(#wall.timerField:getTimes(), wall.block.timers)
		wall:remove()
		assert.equal(wall.index__build, -1)
		world:close()
	end,

	["a turret that never had a target takes 4.2 KB with all that is its own, and no unit"] = function()
		local world = open(50)
		local ok, err = pcall(function()
			local tile = Vars.world:tile(10, 12)
			tile:setNet(Blocks.duo, Vars.state.rules.defaultTeam, 0)
			world:step(30)
			local shared = { tile.build.tile, tile.build.block, tile.build.team }
			local bytes = 0
			local seen: { [any]: boolean } = {}
			local function own(value: any)
				-- All content has a minfo, and none is a turret's own.
				if type(value) ~= "table" or seen[value] or table.find(shared, value) ~= nil or value.minfo ~= nil then
					return
				end
				seen[value] = true
				bytes += Tally.table(value)
				for _, inner in next, value do
					own(inner)
				end
			end
			own(tile.build)
			assert.truthy(bytes <= 4300, `it takes {bytes}`)
		end)
		world:close()
		if not ok then
			error(err, 0)
		end
	end,

	["a turret's unit has what differs from a new one, and no more"] = function()
		local world = open(40)
		local unit = UnitTypes.block:create(Vars.state.rules.defaultTeam)
		assert.equal(Tally.table(unit), 48 + 32 * 32)
		assert.equal({ unit.aimX, unit.isShooting, unit.speedMultiplier, unit.index__unit }, { 0, false, 1, -1 })
		world:close()
	end,
})
