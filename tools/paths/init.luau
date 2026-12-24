--!strict
-- Rodustry: original file (GPL-3.0).
-- What finding the way costs a server, tick by tick: the flow fields (Pathfinder), the ways of units under orders (ControlPathfinder),
-- what a changed tile costs at once, and what units ask (docs/lanes/paths.md).
--
--   lune run tools/paths <scene> [--ticks 600] [--as none|server] [--rows 8] [--from build/before]
--
-- A scene is one of the bench's (hex, tower, serpulo, fight), "base" (sector 27, 100 units of both sides at its most crowded place, and
-- buildings that fall), or a map's file name, such as "origin" (its own waves, and buildings that fall).
-- Everything is interpreted, as in Studio, or with --as server native where a file asks for it, as on a Roblox server.
local fs = require("@lune/fs")
local process = require("@lune/process")
local loader = require("../bench/loader")
local scenes = require("@self/scenes")
local stats = require("../bench/stats")

local name = "hex"
local options: { [string]: string } = { ticks = "600", as = "none", rows = "8", from = "" }
do
	local i = 1
	while i <= #process.args do
		local option = string.match(process.args[i], "^%-%-(%l+)$")
		if option == nil then
			name = process.args[i]
		else
			assert(options[option], `no option --{option}`)
			i += 1
			options[option] = process.args[i]
		end
		i += 1
	end
end
local ticks, rows = assert(tonumber(options.ticks)), assert(tonumber(options.rows))
local at = if options.from == "" then "" else `{options.from}/`
assert(at == "" or fs.isDir(`{at}src/core`), "--from takes the folder of another checkout")

local PARTS = { "refresh", "fields", "control", "tiles", "asked: fields", "asked: control" }
-- ms of the tick under way, by part
local now: { [string]: number } = {}
local inside = 0
local function clocked(part: string, fn: any): any
	return function(...)
		inside += 1
		local began = os.clock()
		local results = table.pack(fn(...))
		inside -= 1
		if inside == 0 then
			now[part] = (now[part] or 0) + (os.clock() - began) * 1000
		end
		return table.unpack(results, 1, results.n)
	end
end

local load = loader.new(options.as :: any)
local function own(path: string): any
	return load(at .. path)
end
-- Both pathfinders do their passes as listeners of one trigger: Pathfinder has two, ControlPathfinder one.
local Events, EventType = own("src/core/arc/Events"), own("src/core/game/EventType")
local passes = 0
local run = Events.run
function Events.run(trigger: any, listener: any)
	if trigger == EventType.Trigger.afterGameUpdate then
		local file = debug.info(2, "s")
		if string.find(file, "ControlPathfinder", 1, true) ~= nil then
			listener = clocked("control", listener)
		elseif string.find(file, "ai/Pathfinder", 1, true) ~= nil then
			passes += 1
			listener = clocked(if passes % 2 == 1 then "refresh" else "fields", listener)
		end
	end
	run(trigger, listener)
end
local Pathfinder, ControlPathfinder = own("src/core/ai/Pathfinder"), own("src/core/ai/ControlPathfinder")
Pathfinder.updateTile = clocked("tiles", Pathfinder.updateTile)
Pathfinder.getTargetTile = clocked("asked: fields", Pathfinder.getTargetTile)
ControlPathfinder.getPathPosition = clocked("asked: control", ControlPathfinder.getPathPosition)

type Tick = { tick: number, all: number, paths: number, parts: { [string]: number }, about: string }
local Vars = own("src/core/Vars")

scenes.play(own, name, function(step: (tick: number) -> (), hash: () -> string)
	own("src/api").settleClasses()
	local seen: { Tick } = {}
	for tick = 1, ticks do
		now = {}
		local began = os.clock()
		step(tick)
		local all = (os.clock() - began) * 1000
		local paths = 0
		for _, ms in now do
			paths += ms
		end
		local flow, control = 0, 0
		for _, field in Vars.pathfinder.threadList do
			flow += if field.frontier.size > 0 then 1 else 0
		end
		for _, field in Vars.controlPath.fieldList do
			control += if field.frontier.size > 0 then 1 else 0
		end
		table.insert(seen, {
			tick = tick,
			all = all,
			paths = paths,
			parts = now,
			about = `{flow} of {Vars.pathfinder.threadList.size} fields under way, {control} of {Vars.controlPath.fieldList.size} of orders`,
		})
	end

	local function line(title: string, of: (Tick) -> number)
		local values = {}
		for _, tick in seen do
			table.insert(values, of(tick))
		end
		print(
			string.format(
				"  %-16s %8.2f %8.2f %8.2f %8.2f %8.2f",
				title,
				stats.mean(values),
				stats.percentile(values, 0.5),
				stats.percentile(values, 0.95),
				stats.percentile(values, 0.99),
				stats.percentile(values, 1)
			)
		)
	end
	print(
		string.format(
			"%s, %d ticks\n  %-16s %8s %8s %8s %8s %8s",
			name,
			ticks,
			"ms",
			"mean",
			"middle",
			"95%",
			"99%",
			"longest"
		)
	)
	line("a tick", function(tick)
		return tick.all
	end)
	line("finding ways", function(tick)
		return tick.paths
	end)
	for _, part in PARTS do
		line(`- {part}`, function(tick)
			return tick.parts[part] or 0
		end)
	end
	local over = 0
	for _, tick in seen do
		over += if tick.paths > 2 then 1 else 0
	end
	print(`  {over} of {ticks} ticks have more than 2 ms of it. The longest:`)
	table.sort(seen, function(a, b)
		return a.paths > b.paths
	end)
	for i = 1, math.min(rows, #seen) do
		local tick = seen[i]
		local parts = {}
		for _, part in PARTS do
			if (tick.parts[part] or 0) >= 0.1 then
				table.insert(parts, string.format("%s %.1f", part, tick.parts[part]))
			end
		end
		print(
			string.format(
				"  tick %4d: %6.1f of %6.1f ms: %s. %s",
				tick.tick,
				tick.paths,
				tick.all,
				table.concat(parts, ", "),
				tick.about
			)
		)
	end
	print(`the world after it: {hash()}`)
end)
