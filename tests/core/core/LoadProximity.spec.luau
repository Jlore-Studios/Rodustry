--!strict
-- Rodustry: original file (GPL-3.0).
-- A world's load works out a building's neighbors once, where upstream does it again at each of the building's tiles
-- (World.endMapLoad and Building.repeatProximity). What the buildings know of each other must come out the same.
local Building: any = require("../../../src/core/entities/Building")
local Rand = require("../../../src/core/arc/math/Rand")
local Team = require("../../../src/core/game/Team") :: any
local Vars = require("../../../src/core/Vars") :: any
local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local pathworlds = require("../../pathworlds")

local worlds: any = json.decode(fs.readFile("data/upstream/vectors/pathfinder.json"))

local SIZE = 48
local BLOCKS = {
	"conveyor",
	"titanium-conveyor",
	"junction",
	"router",
	"bridge-conveyor",
	"conduit",
	"liquid-router",
	"battery",
	"battery-large",
	"solar-panel-large",
	"diode",
	"power-node",
	"silicon-smelter",
	"mechanical-drill",
	"container",
	"unloader",
	"copper-wall-large",
	"thorium-reactor",
}

-- Loads a crowded world of a seed, and tells what each of its buildings knows.
local function load(seed: number): ({ string }, number)
	pathworlds.load(worlds[1])
	local rand = Rand.new(seed)
	Vars.world:loadGenerator(SIZE, SIZE, function(tiles: any)
		tiles:fill()
		for i = 0, SIZE * SIZE - 1 do
			tiles:geti(i):setFloor(Vars.content:block("stone"))
		end
		for _ = 1, 900 do
			local tile = tiles:get(rand:randomInt(3, SIZE - 4), rand:randomInt(3, SIZE - 4))
			local block = Vars.content:block(BLOCKS[rand:randomInt(#BLOCKS - 1) + 1])
			tile:setBlock(block, Team.baseTeams[rand:randomInt(1) + 1], rand:randomInt(3))
		end
	end)

	local out, large = {}, 0
	for i = 0, SIZE * SIZE - 1 do
		local tile = Vars.world.tiles:geti(i)
		local build = tile.build
		if build == nil or build.tile ~= tile then
			continue
		end
		large += if build.block.size > 1 then 1 else 0
		local parts = { `{tile.x},{tile.y} {build.block.name} {build.team.id}:` }
		for _, other in build.proximity do
			table.insert(parts, tostring(other.tile:pos()))
		end
		if build.power ~= nil then
			local all = {}
			for _, other in build.power.graph.all do
				table.insert(all, other.tile:pos())
			end
			table.sort(all)
			table.insert(parts, `graph {table.concat(all, " ")}`)
		end
		local own = {}
		for key, value in build do
			-- Ids go on from one world to the next, and so do the passes a drill's ores were counted in.
			if key ~= "id" and key ~= "countedIn" and (type(value) == "number" or type(value) == "boolean") then
				table.insert(own, `{key}={value}`)
			end
		end
		table.sort(own)
		table.insert(parts, table.concat(own, " "))
		table.insert(out, table.concat(parts, " "))
	end
	return out, large
end

return pathworlds.tests({
	["a building's neighbors come out as they do when each of its tiles looks for them"] = function()
		for seed = 1, 4 do
			local once, large = load(seed)
			assert.truthy(#once > 200 and large > 40, `seed {seed}: {#once} buildings, {large} of several tiles`)

			local repeated, calls = Building.repeatProximity, 0
			Building.repeatProximity = function(build: any)
				calls += 1
				build:updateProximity()
			end
			local ok, each = pcall(load, seed)
			Building.repeatProximity = repeated
			if not ok then
				error(each, 0)
			end
			assert.truthy(calls > 100, `seed {seed}: {calls} further tiles`)
			assert.equal(#once, #each, `seed {seed}`)
			for i, was in once do
				assert.equal(was, each[i], `seed {seed}`)
			end
		end
	end,
})
