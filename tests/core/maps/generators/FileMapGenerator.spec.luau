--!strict
-- Rodustry: original file (GPL-3.0).
-- FileMapGenerator (src/core/maps/generators/FileMapGenerator.luau) on maps that Java's SaveIO wrote, against Java's:
-- data/upstream/vectors/filemaps.json (tools/extract/VectorsMaps.java). The port can't read the file yet, so what Java
-- had once it was loaded is laid out here in its place, checked, and generated from. And LogicFilter's scripts.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local maptiles = require("../../../maptiles")
local planetmaps = require("../../../planetmaps")
local BlockIndexer = require("../../../../src/core/ai/BlockIndexer")
local ContentType = require("../../../../src/core/ctype/ContentType")
local FileMapGenerator = require("../../../../src/core/maps/generators/FileMapGenerator")
local GenerateFilter = require("../../../../src/core/maps/filters/GenerateFilter")
local GlobalVars = require("../../../../src/core/logic/GlobalVars")
local ItemSeq = require("../../../../src/core/type/ItemSeq")
local ItemStack = require("../../../../src/core/type/ItemStack")
local Items = require("../../../../src/core/content/Items")
local LogicFilter = require("../../../../src/core/maps/filters/LogicFilter")
local Rules = require("../../../../src/core/game/Rules")
local Team = require("../../../../src/core/game/Team")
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

-- Runs a test in a headless game with a world, a spawner and an indexer of its own.
local function inGame(body: (vars: any) -> ())
	maptiles.withContent()
	local vars = Vars :: any
	local before = {}
	for _, name in { "universe", "spawner", "indexer", "headless", "logicVars" } do
		before[name] = vars[name]
	end
	vars.world = World.new()
	vars.spawner = WaveSpawner.new()
	vars.indexer = BlockIndexer.new()
	vars.headless = true
	local ok, message = pcall(body, vars)
	for _, name in { "universe", "spawner", "indexer", "headless", "logicVars" } do
		vars[name] = before[name]
	end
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
			vars.universe = {
				getLastLoadout = function(_self: any): any
					return Vars.state.rules.sector.planet.generator.defaultLoadout
				end,
				getLaunchResources = function(_self: any): any
					return ItemSeq.new(ItemStack.list(Items.copper, 321, Items.lead, 45, Items.beryllium, 67))
				end,
			}
			local map: any = { file = "a file" }
			Vars.state.rules.sector = if case.sector then sector else nil

			local built = {}
			for _, b in case.loaded do
				built[b[3]] = true
			end
			local kept = FileMapGenerator.load
			local loads = 0
			function FileMapGenerator.load(of: any, landing: any?)
				loads += 1
				assert.truthy(of == map and landing == Vars.state.rules.sector, "what it loads")
				assert.equal(Vars.world:isGenerating(), false, "the world isn't generating as it loads")
				Vars.world:setGenerating(true)
				-- a load starts from rules of its own
				vars.state.rules = Rules.new()
				vars.state.rules.loadout = ItemStack.list(Items.copper, case.copper, Items.graphite, 7)
				local tiles = lay(vectors.maps.palette, case, built)
				for _, b in case.loaded do
					local tile = tiles:getn(b[1], b[2])
					tile:setBlock(Vars.content:block(b[3]), Team.get(b[4]), b[5])
					if b[7] > 0 then
						tile.build.items:add(Items.copper, b[7])
					end
				end
				assert.equal(buildings(tiles), case.loaded, "the map as it is loaded")
				assert.equal(cores(), case.cores, "its cores")
				Vars.world:setGenerating(false)
			end

			local params = WorldParams.new()
			params.corePositionOverride = case.override
			local launch, starting = planet.allowLaunchLoadout, preset.addStartingItems
			planet.allowLaunchLoadout, preset.addStartingItems = case.launch, case.starting
			Vars.world:setGenerating(true)
			local generator = FileMapGenerator.new(map, preset)
			local ok, message = pcall(function()
				generator:generate(Vars.world.tiles, params)
			end)
			local tiles = Vars.world.tiles
			Vars.world:setGenerating(false)
			planet.allowLaunchLoadout, preset.addStartingItems = launch, starting
			FileMapGenerator.load = kept

			assert.equal(loads, 1, "loads")
			assert.equal(ok, case.error == "", tostring(message))
			if case.error ~= "" and case.error ~= "null" then
				assert.truthy(string.find(tostring(message), case.error, 1, true) ~= nil, tostring(message))
			end
			local wrong, first = maptiles.differences(vectors.maps.palette, tiles, case.after)
			assert.equal(wrong, 0, first)
			assert.equal(buildings(tiles), case.builds, "buildings")
			assert.equal(cores(), case.coresAfter, "cores")
			assert.equal((Vars.state :: any).map == map, case.kept, "the state has the map")
			assert.equal(Vars.state.rules.sector == sector, case.sectorAfter, "the state has the sector")
		end)
	end
end

spec["a generator without a map can't generate, and a preset has one of its own"] = function()
	inGame(function(vars)
		local preset = Vars.content:getByName(ContentType.sector, "groundZero")
		assert.truthy(getmetatable(preset.generator) == FileMapGenerator)
		assert.truthy(preset.generator.preset == preset)
		-- With the maps there, it asks them for its file.
		local maps, tree = vars.maps, vars.tree
		local asked, theirs = nil, {}
		vars.tree = {
			get = function(_: any, _path: string): any
				return {
					exists = function(): boolean
						return false
					end,
				}
			end,
		}
		vars.maps = {
			loadInternalMap = function(_: any, name: string): any
				asked = name
				return theirs
			end,
		}
		local found = FileMapGenerator.new("groundZero", preset)
		assert.truthy(found.map == theirs)
		assert.equal(asked, "serpulo/groundZero")
		vars.tree = tree
		-- Before Vars.init makes them, it has no map.
		vars.maps = nil
		assert.equal(FileMapGenerator.new("groundZero", preset).map, nil)
		assert.errors(function()
			FileMapGenerator.new("groundZero", preset):generate(nil, WorldParams.new())
		end, "Generator has null map, cannot be used.")
		vars.maps = maps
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
