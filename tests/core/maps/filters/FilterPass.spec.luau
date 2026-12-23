--!strict
-- Rodustry: original file (GPL-3.0).
-- The short pass of a filter over a world that is being made (GenerateFilter's applyMaking) against the general one,
-- which sets every tile. WorldFilters.spec holds the short one to Java's maps; these have what those lack: buildings,
-- blocks of several tiles, tiles with data, blocks with a color of their own, and ores where none can stay.
local Blocks = require("../../../../src/core/content/Blocks") :: any
local GenerateFilter = require("../../../../src/core/maps/filters/GenerateFilter") :: any
local Mathf = require("../../../../src/core/arc/math/Mathf") :: any
local Rand = require("../../../../src/core/arc/math/Rand")
local Team = require("../../../../src/core/game/Team") :: any
local Tile = require("../../../../src/core/world/Tile") :: any
local Tiles = require("../../../../src/core/world/Tiles") :: any
local Vars = require("../../../../src/core/Vars") :: any
local World = require("../../../../src/core/core/World") :: any
local assert = require("../../../assert")
local keep = require("../../../keep")
local maptiles = require("../../../maptiles")

local function filterOf(name: string, fields: { [string]: any }): any
	local filter = (require :: any)(`../../../../src/core/maps/filters/{name}`).new()
	for key, value in fields do
		filter[key] = value
	end
	filter.seed = 7
	return filter
end

local SIZE = 40

-- The same odd map each time, as the world that is being made.
local function build(): any
	local world = Vars.world
	world.tiles = Tiles.new(SIZE, SIZE)
	local tiles, rand = world.tiles, Rand.new(5)
	local floors = { Blocks.stone, Blocks.sand, Blocks.water, Blocks.deepwater, Blocks.coloredFloor, Blocks.space }
	local overlays =
		{ Blocks.air, Blocks.air, Blocks.oreCopper, Blocks.oreScrap, Blocks.spawn, Blocks.wallOreBeryllium }
	local walls = { Blocks.air, Blocks.air, Blocks.stoneWall, Blocks.coloredWall, Blocks.boulder, Blocks.sandWall }
	local function one(list: { any }): any
		return list[rand:randomInt(#list - 1) + 1]
	end
	for i = 0, SIZE * SIZE - 1 do
		tiles:seti(i, Tile.new(i % SIZE, i // SIZE, one(floors), one(overlays), one(walls)))
	end
	for i = 0, SIZE * SIZE - 1 do
		local tile, what = tiles:geti(i), rand:randomInt(19)
		if what == 0 then
			tile:setBlock(Blocks.router, Team.sharded)
		elseif what == 1 and tile.x < SIZE - 2 and tile.y < SIZE - 2 then
			tile:setBlock(Blocks.siliconSmelter, Team.crux)
		elseif what < 8 then
			tile.data, tile.floorData, tile.overlayData = rand:randomInt(255) - 128, what, -what
			tile.extraData = if what < 5 then 0 else rand:nextInt()
		elseif what < 12 then
			-- all that a painted wall has
			tile.extraData = rand:nextInt()
		end
	end
	return tiles
end

local function state(tiles: any): { string }
	local out = {}
	for i = 0, SIZE * SIZE - 1 do
		local t = tiles:geti(i)
		local built = if t.build == nil then "-" else `{t.build.block.name} {t.build.team.id} {t.build.tile:pos()}`
		out[i + 1] = `{t.floorField.name} {t.overlayField.name} {t.blockField.name} `
			.. `{t.data} {t.floorData} {t.overlayData} {t.extraData} {built}`
	end
	return out
end

return keep(
	{ Vars },
	maptiles.spec({
		["a world that is being made gets the same from a filter as other tiles do"] = function()
			Vars.headless = true
			maptiles.withContent()
			Vars.world = World.new()
			Vars.world:setGenerating(true)

			local filters = {
				{ "ScatterFilter", { flooronto = Blocks.stone, block = Blocks.boulder, chance = 0.4 } },
				{ "ScatterFilter", { floor = Blocks.water, chance = 0.3 } },
				{ "ScatterFilter", { block = Blocks.spawn, chance = 0.2 } },
				{ "ScatterFilter", { chance = 0 } },
				{ "NoiseFilter", { floor = Blocks.deepwater, block = Blocks.coloredWall, scl = 3 } },
				{ "RiverNoiseFilter", { scl = 5, target = Blocks.stone } },
				{ "TerrainFilter", { scl = 6 } },
				{ "OreFilter", { ore = Blocks.oreLead, scl = 3, threshold = 0.5 } },
				{ "ClearFilter", { target = Blocks.stoneWall, replace = Blocks.air } },
				{ "ClearFilter", { target = Blocks.oreCopper, replace = Blocks.air } },
				{ "ClearFilter", { target = Blocks.sand, replace = Blocks.space } },
				{ "MirrorFilter", {} },
			}
			for number, case in filters do
				local label = `{number}: {case[1]}`
				local results = {}
				for _, short in { true, false } do
					local tiles = build()
					local before = state(tiles)
					-- The general pass takes these, since they aren't the world's own: they only stand before them.
					local given = if short
						then tiles
						else setmetatable({}, {
							__index = tiles,
							__iter = function(): any
								return Tiles.__iter(tiles)
							end,
						})
					local input = GenerateFilter.GenerateInput.new()
					input:begin(SIZE, SIZE, function(x: number, y: number): any
						return tiles:getn(x, y)
					end)
					filterOf(case[1] :: string, case[2] :: any):apply(given, input)
					local after = state(tiles)
					table.insert(results, after)

					local changes = 0
					for i, was in before do
						changes += if after[i] ~= was then 1 else 0
					end
					assert.truthy(changes > 0 and changes < SIZE * SIZE, `{label} changes some of the map: {changes}`)
				end
				assert.equal(results[1], results[2], label)
			end
		end,

		["filters applied together leave what they do one after another"] = function()
			Vars.headless = true
			maptiles.withContent()
			Vars.world = World.new()
			Vars.world:setGenerating(true)

			-- Later ones find what the earlier ones made, and one in the middle can't go with the others.
			local lists = {
				{
					{ "ScatterFilter", { flooronto = Blocks.stone, block = Blocks.boulder, chance = 0.4 } },
					{ "ScatterFilter", { flooronto = Blocks.stone, floor = Blocks.sand, chance = 0.3 } },
					{ "ScatterFilter", { flooronto = Blocks.sand, floor = Blocks.water, chance = 0.5 } },
					{ "ClearFilter", { target = Blocks.water, replace = Blocks.space } },
					{ "ScatterFilter", { chance = 1 } },
				},
				{
					{ "NoiseFilter", { floor = Blocks.sand, block = Blocks.sandWall, target = Blocks.stone, scl = 3 } },
					{ "OreFilter", { ore = Blocks.oreLead, target = Blocks.sand, scl = 3, threshold = 0.5 } },
					{ "MirrorFilter", {} },
					{ "RiverNoiseFilter", { scl = 5, target = Blocks.sandWall } },
					{ "ClearFilter", { target = Blocks.oreLead, replace = Blocks.air } },
					{ "OreFilter", { ore = Blocks.oreTitanium, target = Blocks.oreScrap, scl = 3, threshold = 0.4 } },
				},
				{
					{ "OreFilter", { ore = Blocks.oreCoal, scl = 3, threshold = 0.5 } },
					{ "ClearFilter", { target = Blocks.stone, replace = Blocks.deepwater, ignore = Blocks.oreCoal } },
					{ "ClearFilter", { target = Blocks.coloredWall, replace = Blocks.stoneWall } },
					{ "NoiseFilter", { floor = Blocks.air, block = Blocks.coloredWall, scl = 4 } },
				},
			}
			for number, list in lists do
				local results, draws = {}, {}
				for _, together in { true, false } do
					local tiles = build()
					local before = state(tiles)
					local input = GenerateFilter.GenerateInput.new()
					input:begin(SIZE, SIZE, function(x: number, y: number): any
						return tiles:getn(x, y)
					end)
					local filters = {}
					for i, case in list do
						filters[i] = filterOf(case[1] :: string, case[2] :: any)
					end
					Mathf.rand:setSeed(number)
					if together then
						GenerateFilter.applyAll(filters, tiles, input)
					else
						for _, filter in filters do
							filter:randomize()
							filter:apply(tiles, input)
						end
					end
					local after = state(tiles)
					assert.truthy(table.concat(after) ~= table.concat(before), `list {number} changes the map`)
					table.insert(results, after)
					table.insert(draws, Mathf.randomInt(999999999))
				end
				assert.equal(results[1], results[2], `list {number}`)
				assert.equal(draws[1], draws[2], `list {number}: what was drawn`)
			end
		end,
	})
)
