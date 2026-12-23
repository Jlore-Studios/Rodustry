--!strict
-- Rodustry: original file (GPL-3.0).
-- BaseGenerator (src/core/maps/generators/BaseGenerator.luau) against Java's, from data/upstream/vectors/planets.json
-- (tools/extract/VectorsMaps.java): the wall for a difficulty, the places it finds taken around a player's core, and
-- the ores it lays under a drill. Placing parts needs Schematics.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local maptiles = require("../../../maptiles")
local BaseGenerator = require("../../../../src/core/maps/generators/BaseGenerator")
local Blocks = require("../../../../src/core/content/Blocks")
local Items = require("../../../../src/core/content/Items")
local Num = require("../../../../src/core/java/Num")
local ObjectMap = require("../../../../src/core/arc/struct/ObjectMap")
local Planets = require("../../../../src/core/content/Planets")
local Rand = require("../../../../src/core/arc/math/Rand")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Team = require("../../../../src/core/game/Team")
local Vars = require("../../../../src/core/Vars")
local World = require("../../../../src/core/core/World")

local all = json.decode(fs.readFile("data/upstream/vectors/planets.json"))
local vectors = all.baseGenerator

local function map(): any
	maptiles.withContent()
	local tiles = maptiles.tiles(all.palette, vectors)
	Vars.world = World.new() :: any
	Vars.world.tiles = tiles
	return tiles
end

-- Runs f with these bases, and puts back what was there.
local function withBases(bases: any, f: () -> ())
	local vars = Vars :: any
	local was = vars.bases
	vars.bases = bases
	local ok, message = pcall(f)
	vars.bases = was
	if not ok then
		error(message, 0)
	end
end

local spec: { [string]: () -> () } = {}

spec["the walls get stronger with the difficulty"] = function()
	maptiles.withContent()
	for _, case in vectors.walls do
		Vars.state.rules.planet = Planets[case[1]]
		local difficulty = Num.intBitsToFloat(case[3])
		local wall = BaseGenerator.getDifficultyWall(case[2], difficulty)
		assert.equal(wall.name, case[4], `{case[1]}, size {case[2]}, difficulty {difficulty}`)
	end
end

spec["the places that are taken: walls, the dark edge and near a player's core"] = function()
	map()
	local core = {
		x = 5 * 8,
		y = 7 * 8,
		within = function(self: any, x: number, y: number, radius: number): boolean
			return (self.x - x) ^ 2 + (self.y - y) ^ 2 < radius ^ 2
		end,
	}
	Vars.state.teams.active:add({ team = Team.sharded, cores = Seq.with(core) } :: any)
	for _, case in vectors.taken do
		local block = Vars.content:block(case[1])
		local got = table.create(6000, "0")
		for i = 0, 5999 do
			if BaseGenerator.isTaken(block, i % 100, i // 100) then
				got[i + 1] = "1"
			end
		end
		assert.equal(table.concat(got), case[2], case[1])
		assert.truthy(string.find(case[2], "0", 1, true) ~= nil, "some places are free")
	end
end

spec["an item's ore, or its floor where it has none"] = function()
	local tiles = map()
	local bases = { ores = ObjectMap.new(), oreFloors = ObjectMap.new() }
	bases.ores:put(Items.copper, Blocks.oreCopper)
	bases.oreFloors:put(Items.copper, Blocks.grass)
	bases.oreFloors:put(Items.sand, Blocks.sand)
	withBases(bases, function()
		local items = { Items.copper, Items.sand, Items.scrap }
		for i = 0, 299 do
			BaseGenerator.set(tiles:getn(60 + i % 30, i // 30), items[i % 3 + 1])
		end
	end)
	local wrong, first = maptiles.differences(all.palette, tiles, vectors.after)
	assert.equal(wrong, 0, first)
end

spec["with no parts it does nothing, and with one it needs Schematics"] = function()
	local tiles = map()
	local cores = Seq.with(tiles:getn(70, 30))
	local generator = BaseGenerator.new()
	generator:postGenerate()
	local sector = Planets.serpulo.sectors:get(3)
	withBases({ cores = Seq.new() }, function()
		generator:generate(tiles, cores, tiles:getn(90, 50), Team.crux, sector, 0.5)
	end)
	assert.equal(maptiles.differences(all.palette, tiles, vectors), 0, "nothing changed")
	assert.errors(function()
		withBases({ cores = Seq.with({ schematic = {} } :: any) }, function()
			generator:generate(tiles, cores, tiles:getn(90, 50), Team.crux, sector, 0.5)
		end)
	end, "not yet ported (Schematics)")
	assert.errors(function()
		BaseGenerator.tryPlace({ schematic = { width = 3, height = 3 } }, 70, 30, Team.crux, Rand.new(1))
	end, "not yet ported (Schematics)")
end

return maptiles.spec(spec)
