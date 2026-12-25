--!strict
-- Rodustry: original file (GPL-3.0).
-- A fight in a large base on a server: what is awake in it, second by second, who woke it, and what of it does anything
-- (docs/lanes/bigfights.md).
--
--   lune run tools/bases/battle [--by seconds|kind|wakes|nothing|function|stages] [--settle 240] [--seconds 4] [--units 100]
--     [--mortal 0] [--length 1] [--late 0] [--sector serpulo-27] [--rows 30]
--
-- The scene is that of tools/bases/fight.txt: `units` of them at the most crowded place, two of five the player's, among turrets that shoot
-- at them. None dies and nothing is destroyed, unless --mortal is 1. The world is the same in every run, and its hash is printed.
--
-- With --units 0 nobody comes and no rule is changed: the sector as it is by itself after `settle` ticks (tools/bases/long.luau).
--
-- With --late 1 every third update is two ticks long, as a server's are that has 45 a second.
--
-- seconds: ms a tick in each second, the long ones too, and how many rest. It has no clock but the one around a tick, and interprets everything.
-- The others say where to look: kind has a clock around each update; wakes counts who woke whom, by the function that did; nothing compares each
-- building before and after its update, in every nineteenth tick (turrets look in every twentieth, all at once), and counts those that are the same but for what goes by itself.
local process = require("@lune/process")
local Profiler = require("../../bench/Profiler")
local kinds = require("./kinds")
local landing = require("./landing")
local loader = require("../../bench/loader")
local scene = require("./scene")
local stats = require("../../bench/stats")

local options: { [string]: string } = {
	by = "seconds",
	settle = "240",
	seconds = "4",
	units = "100",
	mortal = "0",
	length = "1",
	late = "0",
	sector = "serpulo-27",
	rows = "30",
}
do
	local i = 1
	while i <= #process.args do
		local name = string.match(process.args[i], "^%-%-(%l+)$")
		if name == nil or options[name] == nil then
			print(`battle: no option {process.args[i]}`)
			process.exit(2)
		end
		options[name :: string] = process.args[i + 1]
		i += 2
	end
end
local function number(name: string): number
	return assert(tonumber(options[name]), `--{name} takes a number`)
end
local by, length, rows = options.by, number("length"), number("rows")

if by == "wakes" then
	-- Idle's own stand says who wakes, but not to anybody. Here it does.
	local run = loader.run
	loader.run = function(file: string, text: string, native: boolean, names: { string }, values: { any }): any
		if file == "src/core/entities/Idle.luau" then
			local count
			text, count = string.gsub(
				text,
				"\nlocal function stand%(([^\n]*)%)\n",
				"\nlocal function stand(%1)\n\tif (Idle :: any).woken ~= nil then (Idle :: any).woken(idle, place, soon) end\n"
			)
			assert(count == 1, "Idle.stand isn't where it was")
		end
		return run(file, text, native, names, values)
	end
end

local STAGES: { [string]: boolean } = {
	["Logic.update"] = true,
	["EntityGroup.update"] = true,
	["PowerGraph.update"] = true,
	["Teams.updateTeamStats"] = true,
	["EntityGroup.collide"] = true,
	["PhysicsProcess.process"] = true,
	["Zones.look"] = true,
	["Turret.findTarget"] = true,
	["BulletComp.update"] = true,
	["BuildingComp.update"] = true,
	["UnitComp.update"] = true,
	["AsyncCore.begin"] = true,
	["AsyncCore.end_"] = true,
	["Pathfinder.run"] = true,
	["ControlPathfinder.run"] = true,
	["EntityGroup.updatePhysics"] = true,
	["Idle.begin"] = true,
	["Idle.ask"] = true,
	["Idle.more"] = true,
	["Idle.settle"] = true,
	["Idle.cheating"] = true,
}
local profiler = Profiler.new()
-- What only counts may as well be native.
local load = loader.new(
	if by == "wakes" or by == "nothing" then "native" else "none",
	if by == "function" or by == "stages"
		then function(file, value)
			profiler:watch(file, value, if by == "stages" then STAGES else nil)
		end
		else nil
)
local pulse: () -> number = loader.new("none")("bench/pulse")

-- The most first.
local function sorted(counts: { [string]: number }): { string }
	local names = {}
	for name in counts do
		table.insert(names, name)
	end
	table.sort(names, function(a, b): boolean
		return if counts[a] == counts[b] then a < b else counts[a] > counts[b]
	end)
	return names
end
local function show(title: string, counts: { [string]: number }, per: number)
	local all = 0
	for _, count in counts do
		all += count
	end
	print(string.format("  %-60s %9.1f a tick", title, all / per))
	for i, name in sorted(counts) do
		if i > rows then
			break
		end
		print(string.format("    %-58s %9.1f", name, counts[name] / per))
	end
end

local host = load("tests/hostcampaign")
host.closing(function()
	landing.open(load("src/core/ui/dialogs/PlanetDialog"))
	local world = host.create({ campaign = { sector = landing.sector(options.sector) } })
	load("src/api").settleClasses()
	local Groups, Idle = load("src/core/gen/Groups"), load("src/core/entities/Idle")
	local builds = Groups.build

	local function resting(): number
		local idle, rest = builds.idle, 0
		for place = 1, builds:size() do
			rest += if idle.untils[place] > idle.clock then 1 else 0
		end
		return rest
	end

	local late, updates: number = number("late") ~= 0, 0
	local function step()
		updates += 1
		local ticks = if late and updates % 3 == 0 then length + 1 else length
		world:step(ticks, ticks)
	end
	for _ = 1, number("settle") // length do
		step()
	end

	local a_second = 60 // length
	-- One second of ticks, and a line about it.
	local function second(name: string, each: ((tick: number) -> ())?)
		local took, pulses = {}, {}
		for tick = 1, a_second do
			if each ~= nil then
				each(tick)
			end
			local began = os.clock()
			step()
			table.insert(took, (os.clock() - began) * 1000)
			table.insert(pulses, pulse())
		end
		local speed = stats.percentile(pulses, 0.5)
		print(
			string.format(
				"%-10s %6.1f ms a tick, %5.1f pulses; the middle one %5.1f, 95 in 100 %5.1f, the longest %5.1f. %d of %d don't rest, %d units, %d bullets",
				name,
				stats.mean(took),
				stats.mean(took) / speed,
				stats.percentile(took, 0.5) / speed,
				stats.percentile(took, 0.95) / speed,
				stats.percentile(took, 1) / speed,
				builds:size() - resting(),
				builds:size(),
				Groups.unit:size(),
				Groups.bullet:size()
			)
		)
	end

	second("before")
	if number("units") > 0 then
		scene(load, number("units"), number("mortal") ~= 0)
	end
	local seconds = number("seconds")
	-- The first one says what comes at once, the others what stays. Whoever needs clocks has them after that.
	if by == "seconds" then
		for i = 1, seconds do
			second(`second {i}`)
		end
	else
		second("second 1")
		local ticks = (seconds - 1) * a_second
		if by == "kind" then
			kinds.print(
				kinds.measure(builds, function()
					for _ = 1, ticks do
						step()
					end
				end),
				ticks,
				rows
			)
		elseif by == "function" or by == "stages" then
			profiler:start()
			for _ = 1, ticks do
				step()
			end
			profiler:stop()
			for _, order in if by == "stages" then { "total" } else { "own", "total" } do
				print(string.format("  by %s: %6s %9s %9s", order, "own ms", "total ms", "calls"))
				for _, row in profiler:top(order :: any, rows) do
					print(
						string.format(
							"  %10.3f %9.3f %9.1f  %s",
							row.own / ticks * 1000,
							row.total / ticks * 1000,
							row.calls / ticks,
							row.name
						)
					)
				end
			end
		elseif by == "wakes" then
			local woken, causes, both, asked = {}, {}, {}, {}
			Idle.woken = function(idle: any, place: number, soon: boolean?)
				local build = builds.array.items[place]
				if build == nil or idle.untils[place] <= 0 then
					return
				end
				local name = build.block.name
				if soon then
					asked[name] = (asked[name] or 0) + 1
					return
				end
				-- the first that isn't of what only passes it on
				local cause = "?"
				for level = 3, 14 do
					local file, line, called = debug.info(level, "sln")
					if file == nil then
						break
					elseif
						string.find(file, "/Idle", 1, true) == nil
						and string.find(file, "/modules/", 1, true) == nil
						and string.find(file, "tools/", 1, true) == nil
					then
						cause = `{called} {string.match(file, "([%w_]+)[^/]*$")}:{line}`
						break
					end
				end
				woken[name] = (woken[name] or 0) + 1
				causes[cause] = (causes[cause] or 0) + 1
				local key = `{name} by {cause}`
				both[key] = (both[key] or 0) + 1
			end
			-- Those whose rest is over, by why, and whether they go on: an answer that is the same again is work for nothing.
			local again, more = {}, Idle.more
			Idle.more = function(idle: any, build: any, place: number): boolean
				local till, forever = idle.untils[place], idle.forever[place]
				local left = build.timeScaleDuration - load("src/core/arc/util/Time").delta
				local why = if till < 1
					then "it is asked anew (tidy, a greater boost)"
					elseif build.timeScale ~= 1 and left > 1 then "its boost would have ended, and was renewed"
					elseif build.timeScale ~= 1 and left > -1 then "its boost ends"
					else "its own time is up"
				local on = more(idle, build, place)
				local key = `{why}{if forever then ", for ever" else ""}: {if on then "rests on" else "awake"}`
				again[key] = (again[key] or 0) + 1
				return on
			end
			for _ = 1, ticks do
				step()
			end
			Idle.more = more
			Idle.woken = nil
			show("rests that were over", again, ticks)
			show("woken, by kind", woken, ticks)
			show("woken, by who did it", causes, ticks)
			show("both", both, ticks)
			show("rests that ended by their own clock", asked, ticks)
		else
			local nothing = require("./nothing")(load)
			for tick = 1, ticks do
				if tick % 19 == 0 then
					nothing:watch(step)
				else
					step()
				end
			end
			show("updates", nothing.updates, ticks // 19)
			show("of these, that changed nothing", nothing.same, ticks // 19)
			show("and what those say", nothing.says, ticks // 19)
			show("that changed only this", nothing.little, ticks // 19)
		end
	end
	print(`the world after it: {world:hash()}`)
	world:close()
end)()
