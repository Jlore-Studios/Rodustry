--!strict
-- Rodustry: original file (GPL-3.0).
-- Helpers for the entity specs: Java's vectors (tools/extract/VectorsEntities.java), and small entities made of the
-- ported components.

local fs = require("@lune/fs")
local json = require("../tools/json")
local Blocks = require("../src/core/content/Blocks")
local ContentLoader = require("../src/core/core/ContentLoader")
local Num = require("../src/core/java/Num")
local Tile = require("../src/core/world/Tile")
local Time = require("../src/core/arc/util/Time")
local Vars = require("../src/core/Vars")
local World = require("../src/core/core/World")
local latest = require("./latest")

local entities = {}

local scratch = buffer.create(4)

-- A float from its bits, as Float.floatToRawIntBits gives them.
function entities.float(bits: number): number
	buffer.writei32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end

function entities.floats(row: { number }): ...number
	local out = table.create(#row)
	for i, bits in row do
		out[i] = entities.float(bits)
	end
	return table.unpack(out)
end

-- a + b as Java's float addition.
function entities.add(a: number, b: number): number
	return Num.f32(a + b)
end

-- data/upstream/vectors/entity-<name>.json.
function entities.vectors(name: string): any
	return json.decode(fs.readFile(`data/upstream/vectors/entity-{name}.json`))
end

-- Values are Java's to the bit: a float against its bits, a boolean against 0 or 1. NaN is any NaN.
function entities.same(actual: { any }, expected: { number }, label: string)
	if #actual ~= #expected then
		error(`{label}: {#actual} values, Java has {#expected}`, 2)
	end
	for i, value in actual do
		if type(value) == "boolean" then
			if (if value then 1 else 0) ~= expected[i] then
				error(`{label}, value {i}: got {value}, Java {expected[i]}`, 2)
			end
			continue
		end
		local want = entities.float(expected[i])
		local equal = value == want and (value ~= 0 or 1 / value == 1 / want)
		if not equal and not (value ~= value and want ~= want) then
			error(`{label}, value {i}: got {value}, Java {want}`, 2)
		end
	end
end

-- Runs with Time.delta set, and puts it back.
function entities.withDelta(delta: number, run: () -> ())
	local before = Time.delta
	Time.delta = delta
	local ok, err = pcall(run)
	Time.delta = before
	if not ok then
		error(err, 0)
	end
end

-- Loads the game's content, unless what a spec before this one loaded is still there.
function entities.content()
	if not latest(Vars.content) then
		Vars.content = ContentLoader.new()
		Vars.content:createBaseContent()
	end
end

-- Runs with Vars.world a new world, and puts the old one back. It is stone floor, except each { x, y, floor, wall }.
-- Each tile's fields are set as they are: Tile's own setters wait for the world lane.
function entities.withWorld(width: number, height: number, others: { { any } }, run: (world: any) -> ())
	entities.content()
	local before = Vars.world
	local world: any = World.new()
	Vars.world = world
	local function put(x: number, y: number, floor: any, wall: any)
		local tile = Tile.new(x, y)
		tile.floorField = floor
		tile.blockField = wall
		world.tiles:set(x, y, tile)
	end
	local ok, err = pcall(function()
		world:resize(width, height)
		for y = 0, height - 1 do
			for x = 0, width - 1 do
				put(x, y, Blocks.stone, Blocks.air)
			end
		end
		for _, tile in others do
			put(tile[1], tile[2], tile[3], tile[4])
		end
		run(world)
	end)
	Vars.world = before
	if not ok then
		error(err, 0)
	end
end

return entities
