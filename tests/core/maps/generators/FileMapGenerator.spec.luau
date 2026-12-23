--!strict
-- Rodustry: original file (GPL-3.0).
-- FileMapGenerator (src/core/maps/generators/FileMapGenerator.luau) against Java's: data/upstream/vectors/filemaps.json
-- (tools/extract/VectorsMaps.java). Small maps, which each side writes with its own SaveIO, loads and generates from;
-- the file a name finds; and presets' own maps, from upstream's assets, filters and all. And LogicFilter's scripts.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local savefiles = require("../../../savefiles")
local maptiles = require("../../../maptiles")
local planetmaps = require("../../../planetmaps")
local BlockIndexer = require("../../../../src/core/ai/BlockIndexer")
local ContentType = require("../../../../src/core/ctype/ContentType")
local Core = require("../../../../src/core/arc/Core")
local Events = require("../../../../src/core/arc/Events")
local EventType = require("../../../../src/core/game/EventType")
local Fi = require("../../../../src/core/arc/files/Fi")
local FileMapGenerator = require("../../../../src/core/maps/generators/FileMapGenerator")
local FileSystem = require("../../../../src/core/java/FileSystem")
local FileTree = require("../../../../src/core/core/FileTree")
local GameState = require("../../../../src/core/core/GameState")
local GenerateFilter = require("../../../../src/core/maps/filters/GenerateFilter")
local GlobalVars = require("../../../../src/core/logic/GlobalVars")
local Items = require("../../../../src/core/content/Items")
local ItemSeq = require("../../../../src/core/type/ItemSeq")
local ItemStack = require("../../../../src/core/type/ItemStack")
local Logic = require("../../../../src/core/core/Logic")
local LogicFilter = require("../../../../src/core/maps/filters/LogicFilter")
local Map = require("../../../../src/core/maps/Map")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Num = require("../../../../src/core/java/Num")
local SaveIO = require("../../../../src/core/io/SaveIO")
local SaveOptions = require("../../../../src/core/io/SaveOptions")
local StringMap = require("../../../../src/core/arc/struct/StringMap")
local Team = require("../../../../src/core/game/Team")
local Throwable = require("../../../../src/core/java/Throwable")
local Vars = require("../../../../src/core/Vars")
local WaveSpawner = require("../../../../src/core/ai/WaveSpawner")
local World = require("../../../../src/core/core/World")
local WorldParams = require("../../../../src/core/world/WorldParams")

local vectors = json.decode(fs.readFile("data/upstream/vectors/filemaps.json"))
local hashOf = planetmaps.hashOf

-- The map of `case` on the port's own tiles, without its buildings.
local function lay(palette: { string }, case: any, built: { [string]: boolean }): any
	local tiles = Vars.world:resize(case.w, case.h)
	tiles:fill()
	for i = 0, case.w * case.h - 1 do
		local tile = tiles:geti(i)
		local block = maptiles.block(palette, case.block, i)
		tile:setFloor(maptiles.block(palette, case.floor, i))
		tile:setOverlay(maptiles.block(palette, case.overlay, i))
		if not built[block.name] then
			tile:setBlock(block)
		end
	end
	return tiles
end

local function buildings(tiles: any): { any }
	local out = {}
	for _, tile in tiles do
		local b = tile.build
		if b ~= nil and b.tile == tile then
			local copper = if b.items == nil then 0 else b.items:get(Items.copper)
			table.insert(out, { tile.x, tile.y, b.block.name, b.team.id, b.rotation, hashOf(b), copper } :: { any })
		end
	end
	return out
end

local function cores(): { number }
	local out = {}
	for _, core in Vars.state.rules.defaultTeam:cores() do
		table.insert(out, core:pos())
	end
	return out
end

local STATICS = { "universe", "spawner", "indexer", "headless", "logicVars", "maps", "tree", "world", "state", "logic" }

-- Runs a test in a headless game with a world, a spawner, an indexer and files of its own.
local function inGame(body: (vars: any) -> ())
	maptiles.withContent()
	local vars = Vars :: any
	local before = {}
	for _, name in STATICS do
		before[name] = vars[name]
	end
	local files, system = Core.files, FileSystem.current
	FileSystem.current = FileSystem.memory()
	Core.files = savefiles.assets()
	vars.tree = FileTree.new()
	vars.world = World.new()
	vars.logic = Logic.new()
	vars.spawner = WaveSpawner.new()
	vars.indexer = BlockIndexer.new()
	vars.headless = true
	vars.universe = {
		getLastLoadout = function(_self: any): any
			return vars.state.rules.sector.planet.generator.defaultLoadout
		end,
		getLaunchResources = function(_self: any): any
			return ItemSeq.new(ItemStack.list(Items.copper, 321, Items.lead, 45, Items.beryllium, 67))
		end,
	}
	local ok, message = pcall(body, vars)
	for _, name in STATICS do
		vars[name] = before[name]
	end
	Core.files, FileSystem.current = files, system
	if not ok then
		error(message, 0)
	end
end

local spec: { [string]: () -> () } = {}

for n, case in vectors.maps.cases do
	local where = if case.override == 0 then "" else ", landing elsewhere"
	spec[`map {n}, for {case.preset}{where}`] = function()
		inGame(function(vars)
			local preset = Vars.content:getByName(ContentType.sector, case.preset)
			local planet, sector = preset.planet, preset.sector

			-- The map as Java loaded it, written and loaded here.
			local built = {}
			for _, b in case.loaded do
				built[b[3]] = true
			end
			vars.world:setGenerating(true)
			local laid = lay(vectors.maps.palette, case, built)
			for _, b in case.loaded do
				local tile = laid:getn(b[1], b[2])
				tile:setBlock(Vars.content:block(b[3]), Team.get(b[4]), b[5])
				if b[7] > 0 then
					tile.build.items:add(Items.copper, b[7])
				end
			end
			vars.world:setGenerating(false)
			vars.state.rules.loadout = ItemStack.list(Items.copper, case.copper, Items.graphite, 7)
			local file = Fi.new("map.msav")
			SaveIO.write(file, SaveOptions.new())
			local map = Map.new(file, case.w, case.h, StringMap.of("build", "1"), true)

			vars.state = GameState.new()
			local context = vars.world:filterContext(map)
			context.finish = context.applyFilters
			SaveIO.load(file, context)
			assert.equal(buildings(vars.world.tiles), case.loaded, "the map as it is loaded")
			assert.equal(cores(), case.cores, "its cores")

			vars.state = GameState.new()
			vars.state.rules.sector = if case.sector then sector else nil
			local params = WorldParams.new()
			params.corePositionOverride = case.override
			local launch, starting = planet.allowLaunchLoadout, preset.addStartingItems
			planet.allowLaunchLoadout, preset.addStartingItems = case.launch, case.starting
			local generator = FileMapGenerator.new(map, preset)
			vars.world:setGenerating(true)
			local ok, message = pcall(function()
				generator:generate(vars.world.tiles, params)
			end)
			local tiles = vars.world.tiles
			vars.world:setGenerating(false)
			planet.allowLaunchLoadout, preset.addStartingItems = launch, starting

			assert.equal(ok, case.error == "", tostring(message))
			if case.error ~= "" and case.error ~= "null" then
				assert.truthy(string.find(tostring(message), case.error, 1, true) ~= nil, tostring(message))
			end
			local wrong, first = maptiles.differences(vectors.maps.palette, tiles, case.after)
			assert.equal(wrong, 0, first)
			assert.equal(buildings(tiles), case.builds, "buildings")
			assert.equal(cores(), case.coresAfter, "cores")
			assert.equal(vars.state.map == map, case.kept, "the state has the map")
			assert.equal(vars.state.rules.sector == sector, case.sectorAfter, "the state has the sector")
		end)
	end
end

spec["the file that a name finds, for a mod's preset too"] = function()
	inGame(function(vars)
		vars.tree:addFile("maps/both.msav", vars.tree:get("maps/default/triad.msav"))
		vars.tree:addFile("maps/serpulo/both.msav", vars.tree:get("maps/default/maze.msav"))
		for _, row in vectors.named do
			local preset = Vars.content:getByName(ContentType.sector, row[1])
			local kept = preset.minfo.mod
			preset.minfo.mod = if row[3] == "" then nil else { name = row[3] }
			local ok, generator = pcall(FileMapGenerator.new, row[2], preset)
			preset.minfo.mod = kept
			local found: { any }
			if ok then
				local map = generator.map
				found = { map.file:path(), map:name(), map.width, map.height, generator.preset == preset }
			else
				found = { "raised", Throwable.of(generator).className }
			end
			assert.equal(found, table.move(row, 4, #row, 1, {}), `{row[2]} for {row[1]}, mod "{row[3]}"`)
		end
	end)
end

for _, case in vectors.real do
	spec[`{case.preset}'s own map`] = function()
		inGame(function(vars)
			local preset = Vars.content:getByName(ContentType.sector, case.preset)
			local generator = FileMapGenerator.new(preset.fileName or preset.name, preset)
			vars.state = GameState.new()
			vars.state.rules.sector = preset.sector
			Mathf.rand:setSeed(#case.preset)
			vars.world:setGenerating(true)
			local loads = 0
			local function listener()
				loads += 1
			end
			Events.on(EventType.WorldLoadEvent, listener)
			local ok, message = pcall(function()
				generator:generate(vars.world.tiles, WorldParams.new())
			end)
			Events.remove(EventType.WorldLoadEvent, listener)
			assert.truthy(ok, tostring(message))
			local tiles = vars.world.tiles
			assert.equal(vars.world:isGenerating(), case.generating, "generating")
			vars.world:setGenerating(false)

			assert.equal({ tiles.width, tiles.height, generator.map:filters().size, loads }, {
				case.w,
				case.h,
				case.filters,
				case.loads,
			}, "size, filters and loads")
			assert.equal(Mathf.rand:nextInt(1000000), case.next, "Mathf's next random number")
			local rules = vars.state.rules
			assert.equal(
				{
					rules.winWave,
					rules.waves,
					Num.floatToRawIntBits(rules.waveSpacing),
					rules.spawns.size,
					rules.attackMode,
					rules.sector == preset.sector,
					vars.state.map == generator.map,
					rules.planet.name,
					rules.env,
					rules.coreIncinerates,
					rules.fog,
					rules.showOtherTeamPings,
				} :: { any },
				case.rules,
				"rules"
			)
			local wrong = 0
			for y, hash in planetmaps.rowsOf(tiles) do
				if hash ~= case.rows[y] then
					wrong += 1
				end
			end
			assert.equal(wrong, 0, "rows that differ")
			assert.equal(buildings(tiles), case.builds, "buildings")
			assert.equal(cores(), case.cores, "cores")
		end)
	end
end

spec["a generator without a map can't generate, and a preset alone has the empty one"] = function()
	inGame(function(vars)
		local preset = Vars.content:getByName(ContentType.sector, "groundZero")
		assert.truthy(getmetatable(preset.generator) == FileMapGenerator)
		assert.truthy(preset.generator.preset == preset)
		local alone = FileMapGenerator.new(preset)
		assert.truthy(alone.map == vars.emptyMap and alone.preset == preset)
		-- Before Vars.init makes them, it has no map.
		vars.maps = nil
		assert.equal(FileMapGenerator.new("groundZero", preset).map, nil)
		assert.errors(function()
			FileMapGenerator.new("groundZero", preset):generate(nil, WorldParams.new())
		end, "Generator has null map, cannot be used.")
	end)
end

for n, case in vectors.scripts.cases do
	spec[`script {n}{if case.loop then ", in a loop" else ""}`] = function()
		inGame(function(vars)
			vars.logicVars = GlobalVars.new()
			vars.logicVars:init()
			Vars.world:setGenerating(true)
			local tiles = lay(vectors.scripts.palette, case, {})
			local filter = LogicFilter.new()
			filter.code, filter.loop = case.code, case.loop
			filter:apply(tiles, GenerateFilter.GenerateInput.new())
			Vars.world:setGenerating(false)
			local wrong, first = maptiles.differences(vectors.scripts.palette, tiles, case.after)
			assert.equal(wrong, 0, first)
		end)
	end
end

return maptiles.spec(spec)
