--!strict
-- Rodustry: original file (GPL-3.0).
-- What one unit costs in a tick on a server, kind by kind and component by component (docs/lanes/unitcost.md):
--
--   lune run tools/unitcost                          the kinds of late waves, 100 of each. A minute and a half
--   lune run tools/unitcost --kinds dagger,zenith --units 100,300,600
--
-- --kinds   which, with commas between them. `mix` is a wave's usual mix
-- --units   how many: 100
-- --ticks   how many are timed: 60
-- --warm    ticks before that, in which they meet: 120
-- --as      server (what says --!native is native) or none (all interpreted)
-- --jobs    how many run at once: 2. The shares are good to a tenth that way; with 1 so are the times
-- --rows    how many rows: 40
-- --by      part, or function: every function has a row, whose clocks cost more than what they time. calls: how often each is called
--
-- The scene is bench/crowd's late wave, all of whose units are of one kind. The numbers are microseconds for each unit and tick, a row's own
-- time: without what stands in another row. So the rows of a column add up to all of the units' updates.
local process = require("@lune/process") :: any
local serde = require("@lune/serde") :: any
local task = require("@lune/task") :: any

local loader = require("../bench/loader")
local Profiler = require("../bench/Profiler")

local LATE =
	"mix,dagger,mace,fortress,scepter,nova,quasar,atrax,spiroct,arkyid,crawler,flare,horizon,zenith,antumbra,poly"

local given: { [string]: string } = {
	kinds = LATE,
	units = "100",
	ticks = "60",
	warm = "120",
	as = "server",
	jobs = "2",
	rows = "40",
	by = "part",
}
local one = false
do
	local i = 1
	while i <= #process.args do
		local name = string.match(process.args[i], "^%-%-(%l+)$")
		if name == nil then
			one = process.args[i] == "one"
		else
			i += 1
			assert(given[name], `no option --{name}`)
			given[name] = assert(process.args[i], `--{name} takes a value`)
		end
		i += 1
	end
end

-- What has a row besides the components' updates. A part without a row counts for whoever calls it.
local PARTS = {
	"UnitType.update",
	"UnitComp.updateDrowning",
	"UnitComp.moveAt",
	"AIController.updateVisuals",
	"AIController.updateWeapons",
	"AIController.faceTarget",
	"AIController.pathfind",
	"AIController.moveTo",
	"AIController.circleAttack",
	"AIController.checkTarget",
	"Predict.intercept",
	"Units.closestTarget",
	"Units.closestEnemyCore",
	"Teams.closestEnemyCore",
	"FlyingAI.findMainTarget",
	"CommandAI.updateUnit",
	"GroundAI.updateMovement",
	"FlyingAI.updateMovement",
	"SuicideAI.updateMovement",
	"BuilderAI.updateMovement",
	"MinerAI.updateMovement",
	"RepairAI.updateMovement",
	"ControlPathfinder.getPathPosition",
	"EntityCollisions.move",
	"Weapon.update",
	"Weapon.shootUnit",
	"Bits.clear",
}

local function measure()
	local only: { [string]: boolean } = {}
	for _, name in PARTS do
		only[name] = true
	end
	local profiler = Profiler.new()
	local load = loader.new(given.as :: any, function(file: string, module: any)
		local comp = string.match(file, "/comp/(%w+)%.luau$")
		if comp ~= nil then
			only[`{comp}.update`] = true
		end
		local ability = string.match(file, "/abilities/(%w+)%.luau$")
		if ability ~= nil then
			only[`{ability}.update`] = true
		end
		profiler:watch(file, module, if given.by == "part" then only else nil)
	end)
	local scenario = load("bench/crowd")
	local world = scenario.start(scenario.seed)
	load("src/api").settleClasses()
	local Logic, Groups = load("src/core/core/Logic"), load("src/core/gen/Groups")
	local ticks = assert(tonumber(given.ticks))
	local timing = false
	local spent = 0
	Logic.updateUnits = function()
		profiler.on = timing
		local began = os.clock()
		Groups.unit:update()
		spent += if timing then os.clock() - began else 0
		profiler.on = false
	end
	for at = 1, scenario.warm + ticks do
		if at == scenario.warm + 1 then
			profiler:start()
			profiler.on = false
			timing = true
		end
		scenario.act(world, at)
		world:step()
	end
	local units = Groups.unit:size()
	local rows = {}
	for _, row in profiler.rows do
		if row.calls > 0 then
			table.insert(rows, {
				name = row.name,
				us = row.own * 1e6 / ticks / units,
				calls = row.calls / ticks / units,
			})
		end
	end
	print(
		`RUN {serde.encode(
			"json",
			{ units = units, whole = spent * 1e6 / ticks / units, rows = rows, hash = world:hash() }
		)}`
	)
	scenario.stop(world)
end

if one then
	measure()
	return
end

type Run = { units: number, whole: number, rows: { { name: string, us: number, calls: number } }, hash: string }
type Column = { kind: string, units: string, run: Run? }

local columns: { Column } = {}
for _, kind in string.split(given.kinds, ",") do
	for _, units in string.split(given.units, ",") do
		table.insert(columns, { kind = kind, units = units })
	end
end

local at = 0
local function work()
	while at < #columns do
		at += 1
		local column = columns[at]
		local env = table.clone(process.env)
		env.UNITS, env.WARM = column.units, given.warm
		env.KINDS = if column.kind == "mix" then "" else column.kind
		local args = { "run", "tools/unitcost", "one", "--as", given.as, "--ticks", given.ticks, "--by", given.by }
		local result = process.exec("lune", args, { env = env })
		local text = string.match(result.stdout, "RUN (%b{})")
		if text == nil then
			print(`{column.units} of {column.kind} broke\n{result.stdout}{result.stderr}`)
			process.exit(1)
		end
		column.run = serde.decode("json", text :: string)
	end
end
local busy = 0
for _ = 1, assert(tonumber(given.jobs)) do
	busy += 1
	task.spawn(function()
		work()
		busy -= 1
	end)
end
while busy > 0 do
	task.wait(0.05)
end

local names: { string } = {}
local most: { [string]: number } = {}
for _, column in columns do
	for _, row in (column.run :: Run).rows do
		if most[row.name] == nil then
			most[row.name] = 0
			table.insert(names, row.name)
		end
		most[row.name] += if given.by == "calls" then row.calls else row.us
	end
end
table.sort(names, function(a, b)
	return if most[a] == most[b] then a < b else most[a] > most[b]
end)

local function line(name: string, value: (Column) -> string)
	local cells = {}
	for _, column in columns do
		table.insert(cells, string.format("%8s", value(column)))
	end
	print(string.format("%-32s%s", name, table.concat(cells, " ")))
end
line("us a unit and tick", function(column)
	return string.sub(column.kind, 1, 8)
end)
line("units", function(column)
	return tostring((column.run :: Run).units)
end)
line("the rows together", function(column)
	local sum = 0
	for _, row in (column.run :: Run).rows do
		sum += row.us
	end
	return string.format("%.1f", sum)
end)
for i = 1, math.min(#names, assert(tonumber(given.rows))) do
	line(names[i], function(column)
		local us = 0
		for _, row in (column.run :: Run).rows do
			us += if row.name ~= names[i] then 0 elseif given.by == "calls" then row.calls else row.us
		end
		return if us == 0 then "" else string.format("%.2f", us)
	end)
end
