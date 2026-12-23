--!strict
-- Rodustry: original file (GPL-3.0).
-- BasicGenerator's passes and queries (src/core/maps/generators/BasicGenerator.luau) against Java's, from
-- data/upstream/vectors/generators.json (tools/extract/VectorsMaps.java): each pass over two patchy maps, with plain
-- Simplex noise for the abstract one, and the generator's next random number after it.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local keep = require("../../../keep")
local json = require("../../../../tools/json")
local maptiles = require("../../../maptiles")
local Astar = require("../../../../src/core/ai/Astar")
local BasicGenerator = require("../../../../src/core/maps/generators/BasicGenerator")
local Blocks = require("../../../../src/core/content/Blocks")
local Num = require("../../../../src/core/java/Num")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Simplex = require("../../../../src/core/arc/util/noise/Simplex")
local Tiles = require("../../../../src/core/world/Tiles")
local Vars = require("../../../../src/core/Vars")
local World = require("../../../../src/core/core/World")
local WorldParams = require("../../../../src/core/world/WorldParams")

local vectors = json.decode(fs.readFile("data/upstream/vectors/generators.json"))
local f32 = Num.f32

local PassGenerator = setmetatable({}, BasicGenerator) :: any
PassGenerator.__index = PassGenerator

function PassGenerator.noiseAt(
	self: any,
	x: number,
	y: number,
	octaves: number,
	falloff: number,
	scl: number,
	mag: number
): number
	return f32(Simplex.noise2d(self.seed, octaves, falloff, 1 / scl, x, y) * f32(mag))
end

local function passGenerator(tiles: any, seed: number): any
	local self = setmetatable({}, PassGenerator) :: any
	BasicGenerator.construct(self)
	self.tiles = tiles
	self.width = tiles.width
	self.height = tiles.height
	self.seed = seed
	self.rand:setSeed(seed)
	return self
end

-- The case's map, as the world's too: decoration and trimDark ask the world.
local function mapOf(case: any): any
	local tiles = maptiles.tiles(vectors.palette, case)
	Vars.world = World.new() :: any
	Vars.world.tiles = tiles
	return tiles
end

local function argument(value: any): any
	local kind = value[1]
	if kind == "F" then
		return Num.intBitsToFloat(value[2])
	elseif kind == "D" then
		local bytes = buffer.create(8)
		buffer.writeu32(bytes, 4, tonumber(string.sub(value[2], 1, 8), 16) :: number)
		buffer.writeu32(bytes, 0, tonumber(string.sub(value[2], 9, 16), 16) :: number)
		return buffer.readf64(bytes, 0)
	elseif kind == "B" then
		return Vars.content:block(value[2])
	elseif kind == "L" then
		local list = Seq.new()
		for _, name in value[2] do
			list:add(Vars.content:block(name))
		end
		return list
	end
	return value[2]
end

local function check(bad: { string }, label: string, tiles: any, want: any)
	local wrong, first = maptiles.differences(vectors.palette, tiles, want)
	if wrong > 0 then
		table.insert(bad, `{label}: {wrong} tiles differ: {first}`)
	end
end

local spec: { [string]: () -> () } = {}

spec["each pass leaves a map as Java's does"] = function()
	maptiles.withContent()
	local bad: { string } = {}
	local changed: { [string]: boolean } = {}
	for n, case in vectors.passes do
		local label = `pass {n} ({case.op})`
		local tiles = mapOf(case)
		local generator = passGenerator(tiles, case.seed)
		local args = {}
		for i, value in case.args do
			args[i] = argument(value)
		end
		generator[case.op](generator, table.unpack(args))

		check(bad, label, tiles, case.after)
		if case.after.floor ~= case.floor or case.after.overlay ~= case.overlay or case.after.block ~= case.block then
			changed[case.op] = true
		end
		if case.tileData ~= nil then
			for i, data in case.tileData do
				if tiles:geti(i - 1).data ~= data then
					table.insert(bad, `{label}: tile {i - 1} has data {tiles:geti(i - 1).data}, Java {data}`)
				end
			end
		end
		local next = generator.rand:nextInt(1000000)
		if next ~= case.next then
			table.insert(bad, `{label}: draws {next} next, Java {case.next}`)
		end
	end
	assert.none(bad, "passes")
	for _, case in vectors.passes do
		assert.truthy(changed[case.op], `{case.op} changes a map`)
	end
end

spec["tech covers the sections Java's does, over 6000 of them"] = function()
	maptiles.withContent()
	local bad: { string } = {}
	local tiles = Tiles.new(4000, 1)
	for i = 0, 3999 do
		local tile = maptiles.tile(i, 0)
		tile.floorField = Blocks.deepwater
		tile.overlayField = Blocks.air
		tile.blockField = Blocks.air
		tiles:seti(i, tile)
	end
	for _, case in vectors.techs do
		-- one tile of ground in each section is all its noise needs
		for i = 0, 3999, 20 do
			tiles:geti(i).floorField = Blocks.stone
		end
		local generator = passGenerator(tiles, case[1])
		generator:tech()
		local covered = {}
		for i = 0, 3999, 20 do
			table.insert(covered, if tiles:geti(i).floorField == Blocks.stone then "0" else "1")
		end
		if table.concat(covered) ~= case[2] or generator.rand:nextInt(1000000) ~= case[3] then
			table.insert(bad, `seed {case[1]}`)
		end
	end
	assert.none(bad, "maps")
end

spec["trimDark walls off what Java's does around walls that carry their darkness"] = function()
	maptiles.withContent()
	local bad: { string } = {}
	for n, case in vectors.trims do
		local tiles = mapOf(case)
		for i = 0, case.w * case.h - 1 do
			tiles:geti(i).data = tonumber(string.sub(case.data, i + 1, i + 1)) :: number
		end
		passGenerator(tiles, 0):trimDark()
		check(bad, `map {n}`, tiles, case.after)
	end
	assert.none(bad, "maps")
end

spec["the queries, removeWall, inverseFloodFill and brush give Java's"] = function()
	maptiles.withContent()
	local bad: { string } = {}
	for n, case in vectors.queries do
		local tiles = mapOf(case)
		local generator = passGenerator(tiles, case.seed)
		local wall, air, near = {}, {}, {}
		for i = 0, case.w * case.h - 1 do
			local x, y = i % case.w, i // case.w
			wall[i + 1] = if generator:nearWall(x, y) then "1" else "0"
			air[i + 1] = if generator:nearAir(x, y) then "1" else "0"
			near[i + 1] = if generator:near(x, y, 2, Blocks.stoneWall) then "1" else "0"
		end
		assert.equal(table.concat(wall), case.nearWall, `nearWall {n}`)
		assert.equal(table.concat(air), case.nearAir, `nearAir {n}`)
		assert.equal(table.concat(near), case.near, `near {n}`)

		generator:removeWall(12, 9, 5, function(b: any): boolean
			return b == Blocks.stoneWall or b == Blocks.boulder
		end)
		check(bad, `removeWall {n}`, tiles, case.removed)
		generator:inverseFloodFill(tiles:getn(case.start[1], case.start[2]))
		check(bad, `inverseFloodFill {n}`, tiles, case.filled)
		generator:brush(Seq.with(tiles:getn(2, 2), tiles:getn(3, 3), tiles:getn(24, 20)), 3)
		check(bad, `brush {n}`, tiles, case.brushed)

		for i, bits in case.noise do
			local k = i - 1
			local noise = generator:noise(f32(f32(k * f32(3.3)) - 9), f32(k * f32(7.1)), 0.2 + k, 1 + k * 0.3)
			if Num.floatToRawIntBits(noise) % 4294967296 ~= bits then
				table.insert(bad, `noise {n}.{i}: {noise}, Java {Num.intBitsToFloat(bits)}`)
			end
		end
	end
	assert.none(bad, "queries")
end

spec["generate(tiles, params) sets the map up and runs the generator's own"] = function()
	maptiles.withContent()
	local tiles = mapOf(vectors.queries[1])
	local generator = passGenerator(tiles, 0)
	generator.tiles, generator.width, generator.height = nil, 0, 0
	local ran = 0
	generator.generate_ = function(self: any)
		ran += 1
		assert.equal(self.tiles, tiles)
		assert.equal(self.width, 25)
		assert.equal(self.height, 21)
	end
	generator:generate(tiles, WorldParams.new())
	assert.equal(ran, 1)

	-- a generator without one of its own does nothing
	passGenerator(tiles, 0):generate(tiles, WorldParams.new())
	assert.none(
		(function(): { string }
			local bad: { string } = {}
			check(bad, "nothing", tiles, vectors.queries[1])
			return bad
		end)(),
		"generate"
	)

	local seen = {}
	generator:each(function(x: number, y: number)
		table.insert(seen, x * 100 + y)
	end)
	assert.equal(#seen, 25 * 21)
	assert.equal(seen[2], 1, "each goes down a column first")
	assert.equal(seen[22], 100)
end

spec["pathfind takes Java's paths, and stays out of the dark edge"] = function()
	maptiles.withContent()
	local bad: { string } = {}
	for n, case in vectors.paths do
		local tiles = mapOf(case)
		local generator = passGenerator(tiles, n - 1)
		for _, found in case.found do
			local path = generator:pathfind(found[1], found[2], found[3], found[4], function(tile: any): number
				return f32((if tile:solid() then 70 else 0) + f32(if tile:floor().isLiquid then f32(3.3) else 1))
			end, Astar.manhattan)
			local got: { string } = {}
			for _, tile in path do
				table.insert(got, tostring(tile.x + tile.y * case.w))
			end
			if table.concat(got, " ") ~= table.concat(found[5], " ") then
				table.insert(bad, `map {n}, ({found[1]}, {found[2]}) to ({found[3]}, {found[4]})`)
			end
		end
	end
	assert.none(bad, "paths")
end

return keep({}, maptiles.spec(spec))
