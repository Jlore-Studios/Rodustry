--!strict
-- Rodustry: original file (GPL-3.0).
-- The planets' generators (src/core/maps/planet) against Java's, from data/upstream/vectors/planets.json
-- (tools/extract/VectorsMaps.java): the globe's heights, colors and lights by float bits, the tile each point gives,
-- who may launch where, and whole sectors, each up to where its core goes. Java's stop there too, on a loadout with no
-- core. A sector is compared by a hash of each row, and by the generator's next random number.

local assert = require("../../../assert")
local maptiles = require("../../../maptiles")
local planetmaps = require("../../../planetmaps")
local Color = require("../../../../src/core/arc/graphics/Color")
local GameState = require("../../../../src/core/core/GameState")
local Core = require("../../../../src/core/arc/Core")
local I18NBundle = require("../../../../src/core/arc/util/I18NBundle")
local Num = require("../../../../src/core/java/Num")
local ObjectMap = require("../../../../src/core/arc/struct/ObjectMap")
local Planets = require("../../../../src/core/content/Planets")
local Schematic = require("../../../../src/core/game/Schematic")
local SectorInfo = require("../../../../src/core/game/SectorInfo")
local SerpuloPlanetGenerator = require("../../../../src/core/maps/planet/SerpuloPlanetGenerator")
local Seq = require("../../../../src/core/arc/struct/Seq")
local StringBuilder = require("../../../../src/core/java/StringBuilder")
local StringMap = require("../../../../src/core/arc/struct/StringMap")
local TileGen = require("../../../../src/core/world/TileGen")
local Tiles = require("../../../../src/core/world/Tiles")
local Vars = require("../../../../src/core/Vars")
local Vec3 = require("../../../../src/core/arc/math/geom/Vec3")
local World = require("../../../../src/core/core/World")
local WorldParams = require("../../../../src/core/world/WorldParams")

local vectors = planetmaps.vectors
local generatorOf, rowsOf = planetmaps.generatorOf, planetmaps.rowsOf
local float = Num.intBitsToFloat

local function bits(x: number): number
	return Num.floatToRawIntBits(x) % 4294967296
end

-- Checks a globe's points, each of them [x, y, z, height, color, glow, floor, block, overlay].
local function checkPoints(case: any, bad: { string })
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

-- checkPoints, with a map color for each block that is its own, as the harness gives them: the real ones are the icons'.
local function checkGlobe(case: any, bad: { string })
	local colors = {}
	for _, block in Vars.content:blocks() do
		colors[block] = block.mapColor:cpy()
		block.mapColor:setInt(bit32.band(block.id * 2654435, 0xffffff) * 256 + 0xff)
	end
	local ok, message = pcall(checkPoints, case, bad)
	for block, color in colors do
		block.mapColor:set(color)
	end
	if not ok then
		error(message, 0)
	end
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
	local bundle = Core.bundle
	local told, reason = pcall(function()
		local properties = ObjectMap.new()
		properties:put("locked", "Locked")
		properties:put("sector.shielded", "Shielded")
		properties:put("sector.foundationrequired", " Foundation required")
		local empty = I18NBundle.createEmptyBundle()
		empty:setProperties(properties)
		Core.bundle = empty
		local generator = generatorOf("serpulo")
		for _, text in vectors.texts do
			local sector = sectors:get(text[1])
			local preset = sector.preset
			local required = if preset == nil then false else preset.requireUnlock
			if preset ~= nil then
				preset.requireUnlock = text[2]
			end
			local out = StringBuilder.new()
			generator:getLockedText(sector, out)
			if preset ~= nil then
				preset.requireUnlock = required
			end
			if out:toString() ~= text[3] then
				table.insert(bad, `{text[1]} says {out:toString()}, Java {text[3]}`)
			end
		end
	end)
	Core.bundle = bundle
	for i = 0, sectors.size - 1 do
		sectors:get(i).info = SectorInfo.new()
		sectors:get(i).save = nil
	end
	assert.truthy(ok, tostring(message))
	assert.truthy(told, tostring(reason))
	assert.none(bad, "lights and launches")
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
		-- the launch loadout has no core, as in the Java run
		local universe = Vars.universe;
		(Vars :: any).universe = {
			getLastLoadout = function(_self: any): any
				return Schematic.new(Seq.new(), StringMap.new(), 0, 0)
			end,
		}
		local ok, message = maptiles.quietly(function()
			generator:generateTilesSector(tiles, sector, params)
		end);
		(Vars :: any).universe = universe
		SerpuloPlanetGenerator.indirectPaths = false
		SerpuloPlanetGenerator.genLakes = false
		planet.generator = was
		assert.equal(ok, false, "it can't place the core")
		assert.truthy(
			string.find(tostring(message), "Loadout schematic has no core tile!", 1, true) ~= nil,
			tostring(message)
		)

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

spec["the sectors that glow, found once for a mesh, give each point the color of upstream's loop"] = function()
	local f32 = Num.f32
	local generator = generatorOf("serpulo")
	local serpulo: any = Planets.serpulo
	-- Upstream's getEmissiveColor asks this of every sector.
	local function upstreams(position: any): (number, number, number)
		local dst, captureDst, lightScl = 999, 999, 0
		for _, sector in serpulo.sectors do
			if sector:hasEnemyBase() and not sector:isCaptured() then
				local offset = if sector.preset ~= nil
					then f32(f32(f32(sector.preset.difficulty / 10) * f32(0.03)) - f32(0.03))
					else 0
				dst = math.min(dst, f32(position:dst(sector.tile.v) - offset))
			elseif sector:hasBase() then
				local cdst = position:dst(sector.tile.v)
				if cdst < captureDst then
					captureDst, lightScl = cdst, sector.info.lightCoverage
				end
			end
		end
		return dst, captureDst, lightScl
	end
	local infos, saves = {}, {}
	local ok, message = maptiles.quietly(function()
		-- Some of a player's own, beside the enemies' that are there.
		for i, sector in serpulo.sectors do
			infos[i], saves[i] = sector.info, sector.save
			if i % 40 == 7 then
				sector.save, sector.info = {}, SectorInfo.new()
				sector.info.hasCore, sector.info.lightCoverage = true, i * 3
			end
		end
		local glows = generator:glows()
		assert.equal(#glows.enemies > 0 and #glows.bases > 0, true, "both kinds of glow are in the test")
		local lit = 0
		for i = 0, 400 do
			local at = Vec3.new(0, 1, 0):rotate(Vec3.X, i * 7.3):rotate(Vec3.Y, i * 13.1)
			local dst, captureDst, lightScl = 999, 999, 0
			for k = 1, #glows.enemies, 2 do
				dst = math.min(dst, f32(at:dst(glows.enemies[k]) - glows.enemies[k + 1]))
			end
			for k = 1, #glows.bases, 2 do
				local cdst = at:dst(glows.bases[k])
				if cdst < captureDst then
					captureDst, lightScl = cdst, glows.bases[k + 1]
				end
			end
			assert.equal({ dst, captureDst, lightScl }, { upstreams(at) }, `point {i}`)
			local alone, together = Color.new(0, 0, 0, 0), Color.new(0, 0, 0, 0)
			generator:getEmissiveColor(Vec3.new(at.x, at.y, at.z), alone)
			generator:getEmissiveColor(Vec3.new(at.x, at.y, at.z), together, glows)
			assert.equal({ together.r, together.g, together.b, together.a }, { alone.r, alone.g, alone.b, alone.a })
			lit += if alone.r > 0 then 1 else 0
		end
		assert.equal(lit > 0, true, "some points glow")
	end)
	for i, sector in serpulo.sectors do
		sector.info, sector.save = infos[i], saves[i]
	end
	if not ok then
		error(message, 0)
	end
end

return maptiles.spec(spec)
