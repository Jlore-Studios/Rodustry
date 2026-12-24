--!strict
-- Rodustry: original file (GPL-3.0).
-- What finding the way costs a server, tick by tick: the flow fields (Pathfinder), the ways of units under orders (ControlPathfinder),
-- what a changed tile costs at once, and what units ask (docs/lanes/paths.md).
--
--   lune run tools/paths <scene> [--ticks 300] [--as none|server] [--rows 6] [--from build/before]
--
-- A scene is one of the bench's (hex, tower, serpulo, fight), "base" (sector 27, 100 units of both sides at its most crowded place, and
-- buildings that fall), or a sector, such as "planetaryTerminal" or "serpulo-54" (its late waves, and buildings that fall).
-- Everything is interpreted, as in Studio, or with --as server native where a file asks for it, as on a Roblox server.
-- With --from another checkout (tools/before.sh) both play the scene in one process, a tick each in turn, and have to end in the same world.
local fs = require("@lune/fs")
local process = require("@lune/process")
local loader = require("../bench/loader")
local scenes = require("@self/scenes")
local stats = require("../bench/stats")

local scene = "hex"
local options: { [string]: string } = { ticks = "300", as = "none", rows = "6", from = "" }
do
	local i = 1
	while i <= #process.args do
		local option = string.match(process.args[i], "^%-%-(%l+)$")
		if option == nil then
			scene = process.args[i]
		else
			assert(options[option], `no option --{option}`)
			i += 1
			options[option] = process.args[i]
		end
		i += 1
	end
end
local ticks, rows = assert(tonumber(options.ticks)), assert(tonumber(options.rows))
assert(options.from == "" or fs.isDir(`{options.from}/src/core`), "--from takes the folder of another checkout")

local PARTS = { "refresh", "fields", "control", "tiles", "asked: fields", "asked: control" }

type Tick = { tick: number, all: number, paths: number, parts: { [string]: number }, about: string }
type Side = { name: string, seen: { Tick }, tick: (tick: number) -> (), hash: () -> string }

-- Plays the scene with the code of a folder, "" for this checkout, and calls body while its world stands.
local function side(name: string, at: string, body: (Side) -> ())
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

	local Vars = own("src/core/Vars")
	scenes.play(own, scene, function(step: (tick: number) -> (), hash: () -> string)
		own("src/api").settleClasses()
		local seen: { Tick } = {}
		body({
			name = name,
			seen = seen,
			hash = hash,
			tick = function(tick: number)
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
			end,
		})
	end)
end

local function values(seen: { Tick }, of: (Tick) -> number): { number }
	local out = {}
	for _, tick in seen do
		table.insert(out, of(tick))
	end
	return out
end
local function all(tick: Tick): number
	return tick.all
end
local function paths(tick: Tick): number
	return tick.paths
end

local function report(played: Side)
	local seen = played.seen
	print(
		string.format(
			"%s, %s, %d ticks\n  %-16s %8s %8s %8s %8s %8s",
			scene,
			played.name,
			ticks,
			"ms",
			"mean",
			"middle",
			"95%",
			"99%",
			"longest"
		)
	)
	local function line(title: string, of: (Tick) -> number)
		local list = values(seen, of)
		print(
			string.format(
				"  %-16s %8.2f %8.2f %8.2f %8.2f %8.2f",
				title,
				stats.mean(list),
				stats.percentile(list, 0.5),
				stats.percentile(list, 0.95),
				stats.percentile(list, 0.99),
				stats.percentile(list, 1)
			)
		)
	end
	line("a tick", all)
	line("finding ways", paths)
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
	local sorted = table.clone(seen)
	table.sort(sorted, function(a, b)
		return a.paths > b.paths
	end)
	for i = 1, math.min(rows, #sorted) do
		local tick = sorted[i]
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
	print(`  the world after it: {played.hash()}`)
end

local other = false
if options.from == "" then
	side("now", "", function(now)
		for tick = 1, ticks do
			now.tick(tick)
		end
		report(now)
	end)
else
	side("before", `{options.from}/`, function(before)
		side("now", "", function(now)
			for tick = 1, ticks do
				for turn = 0, 1 do
					(if (tick + turn) % 2 == 0 then before else now).tick(tick)
				end
			end
			report(before)
			report(now)
			print(
				string.format(
					"now takes %.3f of the time to find ways, and %.3f for a whole tick",
					stats.mean(values(now.seen, paths)) / stats.mean(values(before.seen, paths)),
					stats.mean(values(now.seen, all)) / stats.mean(values(before.seen, all))
				)
			)
			other = before.hash() ~= now.hash()
		end)
	end)
end
if other then
	print("ANOTHER WORLD")
	process.exit(1)
end
