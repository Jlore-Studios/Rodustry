--!strict
-- Rodustry: original file (GPL-3.0).
-- What a sector with a large base costs a server (docs/lanes/bases.md):
--
--   lune run tools/bases [--sector serpulo-27] [--ticks 40] [--by stages|kind|function] [--as none|server] [--stir] [--check] [--length 1]
--
-- A campaign's world lands there with a core alone, as a player's does, and runs. First `ticks` with no clock but the one
-- around a tick: what they took, over the bench's fixed work timed between them (bench/pulse), and the world's hash after
-- them. Then a few more with clocks: by stages (Logic.update and the groups in it) and kind of building, or by function. --as none
-- interprets everything, as Studio does, and is what counts here; server is native where a file says --!native.
--
-- --length is how many ticks pass in each update, 4 at most: what a server has that can't keep up with 60 in a second. Studio's, for
-- one, whose updates are 300 ms apart here. Then `ticks` counts updates.
--
-- --stir has things happen to the base meanwhile (stir.luau), and prints the hash every ten ticks. What makes the updates
-- faster has to leave every hash of both as it was. --check has no building rest (src/core/entities/Idle.luau), and holds
-- each update that would have been passed over to what is made up for it (check.luau). `sh tools/bases/client.sh` measures a client of the same sector.
local process = require("@lune/process")
local check = require("@self/check")
local kinds = require("@self/kinds")
local landing = require("@self/landing")
local loader = require("../bench/loader")
local Profiler = require("../bench/Profiler")
local stats = require("../bench/stats")
local stir = require("@self/stir")

local options = {
	sector = "serpulo-27",
	ticks = "40",
	by = "stages",
	as = "none",
	stir = "no",
	timed = "10",
	check = "no",
	length = "1",
}
do
	local i = 1
	while i <= #process.args do
		local name = string.match(process.args[i], "^%-%-(%l+)$")
		if name == nil or (options :: any)[name] == nil then
			print(`bases: no option {process.args[i]}`)
			process.exit(2)
		end
		if name == "stir" or name == "check" then
			(options :: any)[name] = "yes"
		else
			i += 1
			(options :: any)[name :: string] = process.args[i]
		end
		i += 1
	end
end

-- What a tick is made of. EntityGroup.update is all of the groups'.
local STAGES: { [string]: boolean } = {
	["Logic.update"] = true,
	["Logic.updateEntities"] = true,
	["EntityGroup.update"] = true,
	["PowerGraph.update"] = true,
	["NetServer.update"] = true,
	["Teams.updateTeamStats"] = true,
}

local profiler = Profiler.new()
local only = if options.by == "function" then nil else STAGES
local load = loader.new(
	options.as :: any,
	if options.by == "kind"
		then nil
		else function(file, value)
			profiler:watch(file, value, only)
		end
)
local pulse: () -> number = loader.new("none")("bench/pulse")

local host = load("tests/hostcampaign")
host.closing(function()
	landing.open(load("src/core/ui/dialogs/PlanetDialog"))
	local began = os.clock()
	local world = host.create({ campaign = { sector = landing.sector(options.sector) } })
	load("src/api").settleClasses()
	local Groups, Vars = load("src/core/gen/Groups"), load("src/core/Vars")
	local standing = 0
	for _, tile in Vars.world.tiles do
		standing += if tile.build ~= nil and tile.build.tile == tile then 1 else 0
	end
	print(
		string.format(
			"%s, %d by %d: %d buildings, %d of them updated. Made in %.1f s",
			options.sector,
			Vars.world:width(),
			Vars.world:height(),
			standing,
			Groups.build:size(),
			os.clock() - began
		)
	)

	local checked = if options.check == "yes" then check(load) else nil
	local act = if options.stir == "yes" then stir(load, 27) else function() end
	local ticks = assert(tonumber(options.ticks), "--ticks takes a number")
	local length = assert(tonumber(options.length), "--length takes a number")
	local times, pulses = {}, {}
	for tick = 1, ticks do
		act(tick)
		local started = os.clock()
		world:step(length, length)
		table.insert(times, (os.clock() - started) * 1000)
		table.insert(pulses, pulse())
		if options.stir == "yes" and tick % 10 == 0 then
			print(`  after {tick} ticks: {world:hash()}, {Groups.build:size()} updated`)
		end
	end
	if ticks > 0 then
		local middle, speed = stats.percentile(times, 0.5), stats.percentile(pulses, 0.5)
		print(
			string.format(
				"%d ticks: %.1f ms each, the middle one %.1f, the worst %.1f. %.1f pulses of %.2f ms",
				ticks,
				stats.mean(times),
				middle,
				stats.percentile(times, 1),
				middle / speed,
				speed
			)
		)
		if ticks > 40 then
			-- What a base settles into. Much of it only comes to rest some hundred ticks after a landing.
			local late, lately = {}, {}
			table.move(times, ticks - 19, ticks, 1, late)
			table.move(pulses, ticks - 19, ticks, 1, lately)
			local took = stats.percentile(late, 0.5)
			local of = stats.percentile(lately, 0.5)
			print(
				string.format(
					"the last 20 of them: the middle one %.1f ms, %.1f pulses of %.2f ms",
					took,
					took / of,
					of
				)
			)
		end
		local idle = Groups.build.idle
		local rest = 0
		for place = 1, Groups.build:size() do
			if idle.untils[place] > idle.clock then
				rest += 1
			end
		end
		print(`the world after them: {world:hash()}. {rest} buildings rest, {Groups.build:size() - rest} don't`)
	end

	if checked ~= nil then
		-- Nothing rested, so its time says nothing.
		checked:print()
		world:close()
		return
	end

	local timed = assert(tonumber(options.timed), "--timed takes a number")
	if timed == 0 then
		world:close()
		return
	end
	if options.by == "function" then
		profiler:start()
		world:step(timed * length, length)
		profiler:stop()
		for _, by in { "own", "total" } do
			print(string.format("  by %s: %6s %9s %9s", by, "own ms", "total ms", "calls"))
			for _, row in profiler:top(by :: any, 45) do
				print(
					string.format(
						"  %10.3f %9.3f %9.1f  %s",
						row.own / timed * 1000,
						row.total / timed * 1000,
						row.calls / timed,
						row.name
					)
				)
			end
		end
	else
		if options.by == "stages" then
			profiler:start()
			world:step(timed * length, length)
			profiler:stop()
			for _, row in profiler:top("total", 6) do
				if row.calls > 0 then
					print(
						string.format("  %-26s %9.1f %9.2f ms", row.name, row.calls / timed, row.total / timed * 1000)
					)
				end
			end
		end
		kinds.print(
			kinds.measure(Groups.build, function()
				world:step(timed * length, length)
			end),
			timed,
			32
		)
	end
	world:close()
end)()
