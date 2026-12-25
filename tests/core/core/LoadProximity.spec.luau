--!strict
-- Rodustry: original file (GPL-3.0).
-- A world's load works out a building's neighbors once, where upstream does it again at each of the building's tiles
-- (World.endMapLoad), and tells each building of them once, where that is enough (Neighbors). Every field of every building must come out the
-- same, whatever stands beside what.
local Building: any = require("../../../src/core/entities/Building")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Neighbors: any = require("../../../src/core/entities/Neighbors")
local Rand = require("../../../src/core/arc/math/Rand")
local Team = require("../../../src/core/game/Team") :: any
local Vars = require("../../../src/core/Vars") :: any
local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local pathworlds = require("../../pathworlds")

local worlds: any = json.decode(fs.readFile("data/upstream/vectors/pathfinder.json"))

local SIZE = 60
-- Many of each, so that they meet: those whose method says what it reads, and those that say nothing.
local OFTEN = {
	"conveyor",
	"titanium-conveyor",
	"plastanium-conveyor",
	"junction",
	"bridge-conveyor",
	"conduit",
	"liquid-router",
	"battery-large",
	"diode",
	"power-node",
	"silicon-smelter",
	"mechanical-drill",
	"laser-drill",
	"mechanical-pump",
	"rotary-pump",
	"water-extractor",
	"container",
	"vault",
	"unloader",
	"core-shard",
	"core-foundation",
	"copper-wall-large",
	"thorium-reactor",
	"duo",
	"cyclone",
	"payload-conveyor",
	"door-large",
	"thermal-generator",
	"cultivator",
	"duct",
	"plasma-bore",
	"reinforced-surge-wall",
	"tile-logic-display",
	"canvas",
}
-- And few kinds, wall to wall: what one of them has depends on who heard first.
local CROWDS = {
	{ "unloader", "unloader", "unloader", "container", "vault", "core-shard", "core-foundation" },
	{ "plastanium-conveyor", "plastanium-conveyor", "plastanium-conveyor", "surge-conveyor", "container" },
	{ "payload-conveyor", "payload-router", "door-large", "door", "canvas", "tile-logic-display" },
	{ "power-node", "battery", "battery-large", "diode", "water-extractor", "laser-drill", "surge-wall-large" },
}
local FLOORS = { "stone", "sand-floor", "shallow-water", "deep-water", "hotrock", "tar", "ore-copper" }
-- What goes on from one world to the next.
local COUNTED = { id = true, graphID = true, unitId = true }

-- What a building has, all the way down: another building, a tile or a piece of content by its place or name, and a table that was met before by when.
local function describe(root: any): string
	local out: { string } = {}
	local met: { [any]: number }, count = {}, 0
	local function tell(value: any, path: string, depth: number)
		if type(value) ~= "table" then
			if type(value) ~= "function" and type(value) ~= "buffer" then
				table.insert(out, `{path}={value}`)
			end
			return
		end
		if value ~= root and Building.instanceOf(value) then
			table.insert(out, `{path}=building {value.tile:pos()}`)
			return
		elseif rawget(value, "x") ~= nil and rawget(value, "floorField") ~= nil then
			table.insert(out, `{path}=tile {value:pos()}`)
			return
		elseif value ~= root and type(rawget(value, "name")) == "string" then
			table.insert(out, `{path}=\"{value.name}\"`)
			return
		elseif met[value] ~= nil then
			table.insert(out, `{path}=#{met[value]}`)
			return
		end
		count += 1
		met[value] = count
		assert.truthy(depth < 12, path)
		local keys: { any } = {}
		for key in next, value do
			if not COUNTED[key] then
				table.insert(keys, key)
			end
		end
		table.sort(keys, function(a, b)
			return if type(a) == type(b) and type(a) == "number" then a < b else tostring(a) < tostring(b)
		end)
		for _, key in keys do
			tell(value[key], `{path}.{if type(key) == "table" then "?" else key}`, depth + 1)
		end
	end
	tell(root, "", 0)
	return table.concat(out, " ")
end

-- Loads a crowded world of a seed, and tells what each of its buildings knows, and what each team's cores and containers share.
local function load(seed: number): ({ string }, number)
	Mathf.rand:setSeed(seed)
	pathworlds.load(worlds[1])
	local rand = Rand.new(seed)
	local all: { any } = {}
	for _, block in Vars.content:blocks() do
		if
			block:hasBuilding()
			and block.size <= 4
			and block.category ~= nil
			and not string.find(block.name, "legacy")
		then
			table.insert(all, block)
		end
	end
	Vars.world:loadGenerator(SIZE, SIZE, function(tiles: any)
		tiles:fill()
		for y = 0, SIZE - 1 do
			for x = 0, SIZE - 1 do
				local kind = FLOORS[(x // 7 * 3 + y // 5 * 5 + seed) % #FLOORS + 1]
				local tile = tiles:get(x, y)
				local block = Vars.content:block(kind)
				if block:isOverlay() then
					tile:setFloor(Vars.content:block("stone"))
					tile:setOverlay(block)
				else
					tile:setFloor(block)
				end
			end
		end
		local crowd = CROWDS[seed]
		for i = 1, if crowd == nil then 1200 else 4000 do
			local tile = tiles:get(rand:randomInt(4, SIZE - 5), rand:randomInt(4, SIZE - 5))
			local block = if crowd ~= nil
				then Vars.content:block(crowd[rand:randomInt(#crowd - 1) + 1])
				elseif i % 4 == 0 then all[rand:randomInt(#all - 1) + 1]
				else Vars.content:block(OFTEN[rand:randomInt(#OFTEN - 1) + 1])
			local team = if crowd ~= nil and i % 9 ~= 0 then Team.sharded else Team.baseTeams[rand:randomInt(1) + 1]
			tile:setBlock(block, team, rand:randomInt(3))
		end
	end)

	local out, large = {}, 0
	for i = 0, SIZE * SIZE - 1 do
		local tile = Vars.world.tiles:geti(i)
		local build = tile.build
		if build ~= nil and build.tile == tile then
			large += if build.block.size > 1 then 1 else 0
			table.insert(out, `{tile.x},{tile.y} {build.block.name} {build.team.id}: {describe(build)}`)
		end
	end
	return out, large
end

-- As upstream does it: `calls` counts the further tiles.
local function asUpstream(run: () -> ()): number
	local calls = 0
	local isOwn, isSettled, rest, repeated =
		Neighbors.isOwn, Neighbors.isSettled, Neighbors.rest, Building.repeatProximity
	local function never(): boolean
		return false
	end
	Neighbors.isOwn, Neighbors.isSettled = never, never
	Neighbors.rest = function(): { any }
		return {}
	end
	Building.repeatProximity = function(build: any)
		calls += 1
		build:updateProximity()
	end
	local ok, problem = pcall(run)
	Neighbors.isOwn, Neighbors.isSettled, Neighbors.rest, Building.repeatProximity = isOwn, isSettled, rest, repeated
	if not ok then
		error(problem, 0)
	end
	return calls
end

return pathworlds.tests({
	["every building comes out as it does when each of its tiles looks for its neighbors and tells them all"] = function()
		for seed = 1, #CROWDS + 4 do
			local once, large = load(seed)
			assert.truthy(#once > 200 and large > 80, `seed {seed}: {#once} buildings, {large} of several tiles`)
			local each: { string } = {}
			local calls = asUpstream(function()
				each = load(seed)
			end)
			assert.truthy(calls > 100, `seed {seed}: {calls} further tiles`)
			assert.equal(#once, #each, `seed {seed}`)
			for i, was in once do
				if was ~= each[i] then
					local a, b = string.split(was, " "), string.split(each[i], " ")
					for k, part in a do
						assert.equal(part, b[k], `seed {seed}: {a[1]} {a[2]}`)
					end
					assert.equal(#a, #b, `seed {seed}: {a[1]} {a[2]}`)
				end
			end
		end
	end,
})
