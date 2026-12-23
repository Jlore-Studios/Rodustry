--!strict
-- Rodustry: original file (GPL-3.0).
-- One of data/upstream/vectors/world-sectors.json's sectors (tools/extract/VectorsWorldMaps.java) loaded by
-- World.loadSector, and what it ends with held to Java's. tests/core/core/Sectors.spec.luau and SectorMaps.spec.luau
-- share them.

local fs = require("@lune/fs")
local json = require("../tools/json")
local BaseRegistry = require("../src/core/ai/BaseRegistry")
local Core = require("../src/core/arc/Core")
local Door = require("../src/core/world/blocks/defense/Door") :: any
local EventType = require("../src/core/game/EventType")
local Events = require("../src/core/arc/Events")
local FileTree = require("../src/core/core/FileTree")
local JsonIO = require("../src/core/io/JsonIO")
local Mathf = require("../src/core/arc/math/Mathf")
local Planets = require("../src/core/content/Planets") :: any
local SectorInfo = require("../src/core/game/SectorInfo")
local Settings = require("../src/core/arc/Settings")
local Universe = require("../src/core/game/Universe")
local Vars = require("../src/core/Vars") :: any
local WorldParams = require("../src/core/world/WorldParams")
local assert = require("./assert")
local baseparts = require("./baseparts")
local planetmaps = require("./planetmaps")
local savefiles = require("./savefiles")

local sectorcases = {}

sectorcases.vectors = json.decode(fs.readFile("data/upstream/vectors/world-sectors.json"))

function sectorcases.check(case: any)
	Core.files = savefiles.assets()
	Vars.tree = FileTree.new()
	-- as loadSettings gives them
	Core.settings = Settings.new()
	Core.settings:setJson(JsonIO.json)
	Vars.universe = Universe.new()
	local planet = Planets[case.planet]
	local sector = planet.sectors:get(case.sector)
	local was = { planet.generator, sector.info, sector.generateEnemyBase, Vars.bases }
	if sector.preset ~= nil then
		-- which puts it there
		Core.files:internal(sector.preset.generator.map.file:path())
	end
	if case.size > 0 then
		planet.generator = planetmaps.generatorOf(case.planet)
		planet.generator.getSectorSize = function()
			return case.size
		end
	end
	if case.base then
		Vars.bases = BaseRegistry.new()
		baseparts.use(function()
			Vars.bases:load()
		end)
	end
	local key = `{planet.name}-s-{sector.id}-info`
	Core.settings:remove(key)
	sector.info, sector.generateEnemyBase = SectorInfo.new(), case.base
	Vars.logic:reset()
	Mathf.rand:setSeed(case.seed)
	local loads = 0
	local function count()
		loads += 1
	end
	Events.on(EventType.WorldLoadEvent, count)
	local params = WorldParams.new()
	-- Without any, loadSector has these: the default ones.
	local default = params.saveInfo == case.saveInfo and case.seedOffset == 0 and case.core == 0 and case.seed % 2 == 0
	params.saveInfo, params.seedOffset, params.corePositionOverride = case.saveInfo, case.seedOffset, case.core
	local ok, message = pcall(function()
		Vars.world:loadSector(sector, if default then nil else params)

		local wrong = 0
		for y, hash in planetmaps.rowsOf(Vars.world.tiles) do
			if hash ~= case.rows[y] then
				wrong += 1
			end
		end
		assert.equal(wrong, 0, "rows that differ")
		assert.equal(Vars.world.tiles.height, #case.rows, "height")
		local builds = {}
		for _, tile in Vars.world.tiles do
			local b = tile.build
			if b ~= nil and b.tile == tile then
				table.insert(
					builds,
					{ tile.x, tile.y, b.block.name, b.team.id, b.rotation, planetmaps.hashOf(b) } :: { any }
				)
			end
		end
		for i, build in builds do
			assert.equal(build, case.builds[i], `building {i}`)
		end
		assert.equal(#builds, #case.builds, "buildings")
		assert.equal(savefiles.ordered(JsonIO.write(Vars.state.rules)), savefiles.ordered(case.rules), "rules")
		assert.equal(savefiles.ordered(JsonIO.write(sector.info)), savefiles.ordered(case.info), "info")
		assert.equal(
			{
				name = Vars.state.map:name(),
				loads = loads,
				saved = Core.settings:has(key),
				next = Mathf.rand:nextInt(1000000),
				generating = Vars.world:isGenerating(),
				cores = Vars.state.rules.defaultTeam:cores().size,
			} :: any,
			{
				name = case.name,
				loads = case.loads,
				saved = case.saved,
				next = case.next,
				generating = case.generating,
				cores = case.cores,
			}
		)
		assert.truthy(Vars.state.rules.sector == sector, "the rules' sector")
	end)
	Events.remove(EventType.WorldLoadEvent, count)
	Vars.logic:reset()
	planet.generator, sector.info, sector.generateEnemyBase, Vars.bases = table.unpack(was)
	-- A base's doors were set, and the queue of the doors that go together keeps the last.
	Door.doorQueue:clear()
	if not ok then
		error(message, 0)
	end
end

-- The cases of one kind, presets or generated sectors, as tests.
function sectorcases.tests(preset: boolean): { [string]: () -> () }
	local tests = {}
	for n, case in sectorcases.vectors.sectors do
		if (case.size == 0) == preset then
			tests[`{case.planet}'s sector {case.sector}, {case.name} (case {n})`] = function()
				sectorcases.check(case)
			end
		end
	end
	return tests
end

return sectorcases
