--!strict
-- Rodustry: original file (GPL-3.0).
-- What making a sector costs: `lune run tools/frame/sector <id> [planet] [top]`. World.loadSector generates it, and this
-- prints how long that takes, the longest stretch without a call of Threads.rest, where the client shows a frame, and
-- with top as many of the functions that take the most (which makes it all slower).
local process = require("@lune/process")

local Profiler = require("../../bench/Profiler")
local profiler = Profiler.new()
local top = tonumber(process.args[3])
if top ~= nil then
	for _, name in
		{
			"ai/Astar",
			"ai/BlockIndexer",
			"arc/math/Angles",
			"arc/math/Mathf",
			"arc/math/Rand",
			"arc/math/geom/Geometry",
			"arc/struct/GridBits",
			"arc/struct/IntSeq",
			"arc/struct/PQueue",
			"arc/struct/Seq",
			"arc/util/noise/Noise",
			"arc/util/noise/Ridged",
			"arc/util/noise/Simplex",
			"core/World",
			"game/SectorInfo",
			"game/Waves",
			"maps/generators/BaseGenerator",
			"maps/generators/BasicGenerator",
			"maps/generators/PlanetGenerator",
			"maps/planet/ErekirPlanetGenerator",
			"maps/planet/SerpuloPlanetGenerator",
			"world/Block",
			"world/Tile",
			"world/Tiles",
		}
	do
		profiler:watch(name, (require :: any)(`../../src/core/{name}`))
	end
end

local BaseRegistry = require("../../src/core/ai/BaseRegistry") :: any
local Core = require("../../src/core/arc/Core") :: any
local FileTree = require("../../src/core/core/FileTree") :: any
local JsonIO = require("../../src/core/io/JsonIO") :: any
local Planets = require("../../src/core/content/Planets") :: any
local savefiles = require("../../tests/savefiles")
local Settings = require("../../src/core/arc/Settings") :: any
local baseparts = require("../../tests/baseparts")
local Threads = require("../../src/core/arc/util/Threads") :: any
local Universe = require("../../src/core/game/Universe") :: any
local Vars = require("../../src/core/Vars") :: any

local function measure()
	Core.files = savefiles.assets()
	Vars.tree = FileTree.new()
	Core.settings = Settings.new()
	Core.settings:setJson(JsonIO.json)
	Vars.universe = Universe.new()
	Vars.bases = BaseRegistry.new()
	baseparts.use(function()
		Vars.bases:load()
	end)

	local sector = Planets[process.args[2] or "serpulo"].sectors:get(assert(tonumber(process.args[1]), "which sector?"))
	local began = os.clock()
	local last, from = began, "the start"
	local long: { { seconds: number, from: string, to: string } } = {}
	local function could(to: string)
		local now = os.clock()
		table.insert(long, { seconds = now - last, from = from, to = to })
	end
	Threads.setRest(function()
		local file, line = debug.info(3, "sl")
		local place = `{string.match(file, "[^/]*/[^/]*$") or file}:{line}`
		could(place)
		last, from = os.clock(), place
	end)
	if top ~= nil then
		profiler:start()
	end
	Vars.world:loadSector(sector)
	could("the end")
	profiler:stop()
	Threads.setRest(nil)
	print(
		string.format(
			"%s %d, %d by %d%s: %.1f s",
			sector.planet.name,
			sector.id,
			Vars.world:width(),
			Vars.world:height(),
			if sector.preset ~= nil then `, {sector.preset.name}` else "",
			os.clock() - began
		)
	)
	table.sort(long, function(a, b): boolean
		return a.seconds > b.seconds
	end)
	for i = 1, math.min(6, #long) do
		print(string.format("  %6.0f ms  %s to %s", long[i].seconds * 1000, long[i].from, long[i].to))
	end
	if top ~= nil then
		for _, row in profiler:top("own", top) do
			print(string.format("  %-54s %9d %8.0f ms %8.0f ms", row.name, row.calls, row.own * 1000, row.total * 1000))
		end
	end
end

savefiles.inGame({ measure = measure }).measure()
