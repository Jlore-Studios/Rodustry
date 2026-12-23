--!strict
-- Rodustry: original file (GPL-3.0).
-- Whole sectors, generated to their ends by the planets' generators (src/core/maps/planet) with the core, the waves and
-- the enemy's base (src/core/maps/generators/BaseGenerator), against Java's from data/upstream/vectors/planets.json
-- (tools/extract/VectorsMaps.java): a hash of each row, every building with a hash of its bytes, the rules, each group
-- of the waves, and the next random numbers. Each is made with a host that rests as the client's does: whatever runs
-- meanwhile uses the shared temporaries (Tmp), and the sector is the same.

local assert = require("../../../assert")
local baseparts = require("../../../baseparts")
local maptiles = require("../../../maptiles")
local planetmaps = require("../../../planetmaps")
local BaseRegistry = require("../../../../src/core/ai/BaseRegistry")
local BlockIndexer = require("../../../../src/core/ai/BlockIndexer")
local Door: any = require("../../../../src/core/world/blocks/defense/Door")
local ItemSeq = require("../../../../src/core/type/ItemSeq")
local ItemStack = require("../../../../src/core/type/ItemStack")
local Items = require("../../../../src/core/content/Items")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Num = require("../../../../src/core/java/Num")
local Planets = require("../../../../src/core/content/Planets")
local SectorInfo = require("../../../../src/core/game/SectorInfo")
local Threads = require("../../../../src/core/arc/util/Threads")
local Tmp: any = require("../../../../src/core/arc/util/Tmp")
local Vars = require("../../../../src/core/Vars")
local WaveSpawner = require("../../../../src/core/ai/WaveSpawner")
local World = require("../../../../src/core/core/World")
local WorldParams = require("../../../../src/core/world/WorldParams")

local vectors = planetmaps.vectors
local generatorOf, hashOf, rowsOf = planetmaps.generatorOf, planetmaps.hashOf, planetmaps.rowsOf
local float = Num.intBitsToFloat

local function bits(x: number): number
	return Num.floatToRawIntBits(x) % 4294967296
end

-- What a frame that goes by in between may leave in the shared temporaries.
local function useTemporaries()
	for _, name in { "v1", "v2", "v3", "v4", "v5", "v6", "p1", "p2", "p3" } do
		Tmp[name].x, Tmp[name].y = -12345, 54321
	end
	for _, name in { "r1", "r2", "r3" } do
		Tmp[name]:set(-1, -2, 30000, 40000)
	end
	Tmp.v31:set(7, 8, 9)
	Tmp.c1:set(1, 0, 1, 0.5)
end

local spec: { [string]: () -> () } = {}

for n, case in vectors.wholes do
	local base = if case.base then ", with an enemy base" else ""
	local label = `all of {case.planet}'s sector {case.sector}, {case.size} wide{base} (case {n})`
	spec[label] = function()
		maptiles.withContent()
		local vars = Vars :: any
		local universe, spawner, indexer, bases = vars.universe, vars.spawner, vars.indexer, vars.bases
		vars.world = World.new()
		vars.spawner = WaveSpawner.new()
		vars.indexer = BlockIndexer.new()
		vars.bases = BaseRegistry.new()
		baseparts.use(function()
			vars.bases:load()
		end)
		local planet = Planets[case.planet]
		local sector = planet.sectors:get(case.sector)
		local generator = generatorOf(case.planet)
		local threat, enemy, info, was = sector.threat, sector.generateEnemyBase, sector.info, planet.generator
		vars.universe = {
			getLastLoadout = function(_self: any): any
				return generator.defaultLoadout
			end,
			getLaunchResources = function(_self: any): any
				return ItemSeq.new(ItemStack.list(Items.copper, 321, Items.lead, 45, Items.beryllium, 67))
			end,
		}
		sector.threat, sector.generateEnemyBase, sector.info = float(case.threat), case.base, SectorInfo.new()
		planet.generator = generator
		local rules = vars.state.rules
		rules.sector = sector
		Mathf.rand:setSeed(case.sector * 7 + case.size)
		local tiles: any
		local sectorInfo = sector.info
		local headless = vars.headless
		vars.headless = true
		local rests = 0
		Threads.setRest(function()
			rests += 1
			useTemporaries()
		end)
		local ok, message = pcall(function()
			vars.world:setGenerating(true)
			tiles = vars.world:resize(case.size, case.size)
			generator:generateTilesSector(tiles, sector, WorldParams.new())
			vars.world:setGenerating(false)
			vars.spawner:reset()
			generator:postGenerate(tiles)
		end)
		Threads.setRest(nil)
		sector.threat, sector.generateEnemyBase, sector.info = threat, enemy, info
		planet.generator = was
		vars.headless = headless
		vars.universe, vars.spawner, vars.indexer, vars.bases = universe, spawner, indexer, bases
		-- A base's doors were set, and the queue of the doors that go together keeps the last.
		Door.doorQueue:clear()
		assert.truthy(ok, tostring(message))
		-- At each row of each pass, so that no row of a pass is done twice between two.
		assert.truthy(rests >= 2 * case.size, `{rests} rests`)

		local wrong = 0
		for y, hash in rowsOf(tiles) do
			if hash ~= case.rows[y] then
				wrong += 1
			end
		end
		assert.equal(wrong, 0, "rows that differ")
		assert.equal(generator.rand:nextInt(1000000), case.next, "the next random number")
		assert.equal(Mathf.rand:nextInt(1000000), case.nextStatic, "Mathf's next random number")
		assert.equal(
			{
				rules.winWave,
				sectorInfo.winWave,
				rules.attackMode,
				sectorInfo.attack,
				bits(rules.waveSpacing),
				rules.waves,
				rules.env,
				bits(rules.enemyCoreBuildRadius),
				rules.hideSpawns,
				rules.placeRangeCheck,
				bits(rules.dragMultiplier),
				rules.borderDarkness,
			} :: { any },
			case.rules,
			"rules"
		)
		local background: any = rules.planetBackground
		assert.equal(
			if background == nil
				then {}
				else {
					background.planet.name,
					bits(background.zoom),
					bits(background.camPos.x),
					bits(background.camPos.y),
					bits(background.camPos.z),
				},
			case.background,
			"background"
		)
		for i, want in case.spawns do
			local g = rules.spawns:get(i - 1)
			assert.equal(
				{
					g.type.name,
					g.begin,
					g["end"],
					g.spacing,
					g.max,
					bits(g.unitScaling),
					bits(g.shields),
					bits(g.shieldScaling),
					g.unitAmount,
					if g.effect == nil then "" else g.effect.name,
					g.spawn,
				} :: { any },
				want,
				`group {i}`
			)
		end
		assert.equal(rules.spawns.size, #case.spawns, "groups")
		local bad: { string } = {}
		local found = 0
		for _, tile in tiles do
			local b = tile.build
			if b == nil or b.tile ~= tile then
				continue
			end
			found += 1
			local want = case.builds[found] or { 0, 0, "nothing", 0, 0, 0 }
			local got = { tile.x, tile.y, b.block.name, b.team.id, b.rotation, hashOf(b) } :: { any }
			for k, value in got do
				if value ~= want[k] then
					table.insert(bad, `building {found}: {table.concat(got, " ")}, Java {table.concat(want, " ")}`)
					break
				end
			end
		end
		assert.equal(found, #case.builds, "buildings")
		assert.none(bad, "buildings that differ")
	end
end

return maptiles.spec(spec)
