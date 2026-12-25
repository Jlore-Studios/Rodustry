--!strict
-- Rodustry: original file (GPL-3.0).
-- What a server spends an update of a large base on, all of it, in one table (docs/lanes/update27.md): not only Logic.update, but what
-- the players' clients are sent, and what goes round it.
--
--   lune run tools/bases/table [--length 2] [--as none|server] [--settle 200] [--timed 30] [--units 40] [--clients 1] [--sector serpulo-27]
--
-- After `settle` updates `clients` join, `units` fight (scene.luau), and a second later each stage has a clock for `timed` updates. A stage's own time is
-- without that of the stages in it, so they add up to the update. Below that the buildings by kind, in updates of their own.
local process = require("@lune/process")
local Profiler = require("../../bench/Profiler")
local kinds = require("./kinds")
local landing = require("./landing")
local loader = require("../../bench/loader")
local scene = require("./scene")

local options: { [string]: string } =
	{ length = "2", as = "none", settle = "200", timed = "30", units = "40", clients = "1", sector = "serpulo-27" }
for i = 1, #process.args, 2 do
	local name = string.match(process.args[i], "^%-%-(%l+)$")
	if name == nil or options[name] == nil then
		print(`table: no option {process.args[i]}`)
		process.exit(2)
	end
	options[name :: string] = process.args[i + 1]
end
local function number(name: string): number
	return assert(tonumber(options[name]), `--{name} takes a number`)
end
local length, timed = number("length"), number("timed")

local STAGES: { [string]: boolean } = {}
for _, name in
	{
		"World.step",
		"World.packets",
		"Logic.update",
		"Logic.updateEntities",
		"EntityGroup.update",
		"EntityGroup.updatePhysics",
		"EntityGroup.collide",
		"BuildingComp.update",
		"BuildingComp.dumpLiquid",
		"BuildingComp.moveLiquid",
		"BuildingComp.updateConsumption",
		"BuildingComp.dump",
		"BuildingComp.applyBoost",
		"UnloaderBuild.updateTile",
		"Idle.ask",
		"Idle.more",
		"Idle.settle",
		"Idle.begin",
		"PowerGraph.update",
		"Teams.updateTeamStats",
		"UnitComp.update",
		"BulletComp.update",
		"Flight.fly",
		"Turret.findTarget",
		"TurretBuild.findTarget",
		"Zones.look",
		"AsyncCore.begin",
		"AsyncCore.end_",
		"PhysicsProcess.process",
		"PhysicsProcess.begin",
		"PhysicsProcess.end_",
		"Pathfinder.run",
		"Pathfinder.update",
		"ControlPathfinder.run",
		"NetServer.update",
		"NetServer.sync",
		"NetServer.writeEntitySnapshot",
		"NetServer.writeBlockSnapshots",
		"Campaign.update",
		"Campaign.tell",
		"Universe.update",
		"BlockIndexer.update",
	}
do
	STAGES[name] = true
end

local profiler = Profiler.new()
local load = loader.new(options.as :: any, function(file, value)
	profiler:watch(file, value, STAGES)
end)

local host = load("tests/hostcampaign")
host.closing(function()
	landing.open(load("src/core/ui/dialogs/PlanetDialog"))
	local world = host.create({ campaign = { sector = landing.sector(options.sector) } })
	load("src/api").settleClasses()
	local Groups = load("src/core/gen/Groups")
	for _ = 1, number("settle") do
		world:step(length, length)
	end
	local ids: { string } = {}
	for i = 1, number("clients") do
		ids[i] = `client {i}`
		assert(world:join({ id = ids[i], name = ids[i], client = true, deltas = true, owner = i == 1 }))
	end
	local bytes = 0
	local function step()
		world:step(length, length)
		for _, id in ids do
			for _, packet in world:packets(id) do
				bytes += buffer.len(packet.data)
			end
		end
	end
	step()
	for _, id in ids do
		world:apply(id, { type = "connectConfirm" })
	end
	if number("units") > 0 then
		scene(load, number("units"))
	end
	for _ = 1, 60 // length do
		step()
	end

	bytes = 0
	local longest = 0
	profiler:start()
	local began = os.clock()
	for _ = 1, timed do
		local from = os.clock()
		step()
		longest = math.max(longest, os.clock() - from)
	end
	local all = (os.clock() - began) / timed * 1000
	profiler:stop()
	print(
		string.format(
			"%s, %d ticks an update, --as %s, %d units, %d clients: %.1f ms an update, the longest %.1f. %.1f KB sent in each",
			options.sector,
			length,
			options.as,
			Groups.unit:size(),
			#ids,
			all,
			longest * 1000,
			bytes / timed / 1024
		)
	)
	print(string.format("  %-34s %9s %9s %9s %7s", "by stage", "calls", "own ms", "total ms", "own %"))
	for _, row in profiler:top("own", 40) do
		if row.calls > 0 then
			print(
				string.format(
					"  %-34s %9.1f %9.2f %9.2f %7.1f",
					row.name,
					row.calls / timed,
					row.own / timed * 1000,
					row.total / timed * 1000,
					row.own / timed * 1e5 / all
				)
			)
		end
	end
	kinds.print(
		kinds.measure(Groups.build, function()
			for _ = 1, timed do
				step()
			end
		end),
		timed,
		26
	)
	world:close()
end)()
