--!strict
-- Rodustry: original file (GPL-3.0).
-- The planets' generators (src/core/maps/planet) against Java's, from data/upstream/vectors/planets.json
-- (tools/extract/VectorsMaps.java): the globe's heights, colors and lights by float bits, the tile each point gives,
-- who may launch where, and whole sectors, each up to where its core goes. Java's stop there too, on a loadout with no
-- core. A sector is compared by a hash of each row, and by the generator's next random number.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local maptiles = require("../../../maptiles")
local AsteroidGenerator = require("../../../../src/core/maps/planet/AsteroidGenerator")
local Color = require("../../../../src/core/arc/graphics/Color")
local ErekirPlanetGenerator = require("../../../../src/core/maps/planet/ErekirPlanetGenerator")
local GameState = require("../../../../src/core/core/GameState")
local Num = require("../../../../src/core/java/Num")
local Planets = require("../../../../src/core/content/Planets")
local SectorInfo = require("../../../../src/core/game/SectorInfo")
local SerpuloPlanetGenerator = require("../../../../src/core/maps/planet/SerpuloPlanetGenerator")
local Seq = require("../../../../src/core/arc/struct/Seq")
local TantrosPlanetGenerator = require("../../../../src/core/maps/planet/TantrosPlanetGenerator")
local TileGen = require("../../../../src/core/world/TileGen")
local Tiles = require("../../../../src/core/world/Tiles")
local Vars = require("../../../../src/core/Vars")
local Vec3 = require("../../../../src/core/arc/math/geom/Vec3")
local World = require("../../../../src/core/core/World")
local WorldParams = require("../../../../src/core/world/WorldParams")

local vectors = json.decode(fs.readFile("data/upstream/vectors/planets.json"))
local float = Num.intBitsToFloat

local function bits(x: number): number
	return Num.floatToRawIntBits(x) % 4294967296
end

local function generatorOf(planet: string): any
	if planet == "serpulo" then
		return SerpuloPlanetGenerator.new()
	elseif planet == "erekir" then
		return ErekirPlanetGenerator.new()
	elseif planet == "tantros" then
		return TantrosPlanetGenerator.new()
	end
	local generator = AsteroidGenerator.new()
	for name, value in vectors.asteroids[planet] do
		generator[name] = if value[1] == "F" then float(value[2]) else value[2]
	end
	return generator
end

-- Checks a globe's points, each of them [x, y, z, height, color, glow, floor, block, overlay].
local function checkGlobe(case: any, bad: { string })
	local generator = generatorOf(case.planet)
	generator.seed = case.seed
	generator.rand:setSeed(case.seed + 5)
	for i, point in case.points do
		local function at(): any
			return Vec3.new(float(point[1]), float(point[2]), float(point[3]))
		end
		local label = `{case.planet} (seed {case.seed}) point {i}`
		local height = generator:getHeight(at())
		if bits(height) ~= point[4] then
			table.insert(bad, `{label}: height {height}, Java {float(point[4])}`)
		end
		local color, glow = Color.new(), Color.new()
		generator:getColor(at(), color)
		generator:getEmissiveColor(at(), glow)
		for k, got in { color.r, color.g, color.b, color.a, glow.r, glow.g, glow.b, glow.a } do
			if bits(got) ~= point[4 + k] then
				table.insert(bad, `{label}: color part {k} is {got}, Java {float(point[4 + k])}`)
			end
		end
		local tile = TileGen.new()
		generator:genTile(at(), tile)
		if tile.floor.name ~= point[13] or tile.block.name ~= point[14] or tile.overlay.name ~= point[15] then
			table.insert(bad, `{label}: {tile.floor.name}/{tile.block.name}, Java {point[13]}/{point[14]}`)
		end
	end
	assert.equal(generator.rand:nextInt(1000000), case.next, `{case.planet}'s next random number`)
	assert.equal(generator:isEmissive(), case.emissive, `{case.planet}.isEmissive`)
	assert.equal(bits(generator:getSizeScl()), case.scl, `{case.planet}.getSizeScl`)
	local sectors = Planets[case.planet].sectors
	assert.equal(generator:getSectorSize(sectors:get(sectors.size // 2)), case.size, `{case.planet}.getSectorSize`)
end

local spec: { [string]: () -> () } = {}

spec["the globes: heights, colors and the tile at each point"] = function()
	maptiles.withContent()
	local bad: { string } = {}
	for _, case in vectors.globes do
		checkGlobe(case, bad)
	end
	assert.none(bad, "globes")
end

spec["Serpulo's lights and launches, with bases on half its sectors"] = function()
	maptiles.withContent()
	local sectors = Planets.serpulo.sectors
	for _, base in vectors.bases do
		local sector = sectors:get(base[1])
		sector.save = {}
		sector.info = SectorInfo.new()
		sector.info.hasCore = base[2]
		sector.info.waves = base[3]
		sector.info.attack = base[4]
		sector.info.lightCoverage = float(base[5])
		sector.info.bestCoreType = Vars.content:block(base[6])
	end
	local bad: { string } = {}
	local ok, message = pcall(function()
		checkGlobe(vectors.lit, bad)
		local generator = generatorOf("serpulo")
		for _, asked in vectors.asked do
			local to = sectors:get(asked[1])
			local from = if asked[2] == -1 then nil else sectors:get(asked[2])
			local found = generator:findLaunchCandidate(to, from)
			local id = if found == nil then -1 else found.id
			if id ~= asked[3] then
				table.insert(bad, `{asked[2]} to {asked[1]} launches from {id}, Java {asked[3]}`)
			end
			if generator:allowLanding(to) ~= asked[4] then
				table.insert(bad, `landing on {asked[1]}, Java {asked[4]}`)
			end
		end
	end)
	for i = 0, sectors.size - 1 do
		sectors:get(i).info = SectorInfo.new()
		sectors:get(i).save = nil
	end
	assert.truthy(ok, tostring(message))
	assert.none(bad, "lights and launches")
end

-- The rows of a map as Java hashes them, by the ids of its floors, overlays and blocks.
local function rowsOf(tiles: any): { number }
	local rows = {}
	for y = 0, tiles.height - 1 do
		local hash = 1
		for x = 0, tiles.width - 1 do
			local tile = tiles:getn(x, y)
			hash = (hash * 31 + tile:floorID()) % 4294967296
			hash = (hash * 31 + tile:overlayID()) % 4294967296
			hash = (hash * 31 + tile:blockID()) % 4294967296
		end
		rows[y + 1] = Num.int32(hash)
	end
	return rows
end

for n, case in vectors.sectors do
	local label = `{case.planet}'s sector {case.sector}, {case.size} wide (case {n})`
	spec[label] = function()
		maptiles.withContent()
		Vars.state = GameState.new()
		Vars.world = World.new() :: any
		Vars.world:setGenerating(true);
		-- no base parts, as in the Java run
		(Vars :: any).bases = {
			cores = Seq.new(),
			parts = Seq.new(),
			forResource = function(_self: any, _item: any): any
				return Seq.new()
			end,
		}
		local sector = Planets[case.planet].sectors:get(case.sector)
		Vars.state.rules.sector = sector
		local tiles = Tiles.new(case.size, case.size)
		Vars.world.tiles = tiles
		local params = WorldParams.new()
		params.seedOffset = case.seedOffset
		SerpuloPlanetGenerator.indirectPaths = case.indirectPaths
		SerpuloPlanetGenerator.genLakes = case.genLakes
		local generator = generatorOf(case.planet)
		-- the world's darkness asks the sector's planet how large a sector is
		local planet = Planets[case.planet]
		local was = planet.generator
		planet.generator = generator
		local ok, message = maptiles.quietly(function()
			generator:generateTilesSector(tiles, sector, params)
		end)
		SerpuloPlanetGenerator.indirectPaths = false
		SerpuloPlanetGenerator.genLakes = false
		planet.generator = was
		assert.equal(ok, false, "it can't place the core")
		assert.truthy(string.find(tostring(message), "not yet ported (Schematics)", 1, true) ~= nil, tostring(message))

		local wrong = 0
		for y, hash in rowsOf(tiles) do
			if hash ~= case.rows[y] then
				wrong += 1
			end
		end
		assert.equal(wrong, 0, "rows that differ")
		assert.equal(generator.rand:nextInt(1000000), case.next, "the next random number")
	end
end

return maptiles.spec(spec)
