--!strict
-- Rodustry: original file (GPL-3.0).
-- What a base full of power, liquids, heat and logic costs a server (docs/lanes/flows.md):
--
--   lune run tools/flows [--scene base] [--ticks 60] [--by kind|function] [--as none|server] [--check 1]
--
-- By kind: the parts of a tick, and each kind of building. By function: where the time goes, with the profiler's clocks on.
-- --check has nothing rest, and holds each update that would be passed over to what is made up for it (tools/bases/check).
local process = require("@lune/process")
local check = require("./bases/check")
local kinds = require("./bases/kinds")
local loader = require("../bench/loader")
local Profiler = require("../bench/Profiler")
local stats = require("../bench/stats")

local options: { [string]: string } = { scene = "base", ticks = "60", by = "kind", as = "none", check = "0" }
for i = 1, #process.args, 2 do
	local name = string.match(process.args[i], "^%-%-(%l+)$")
	assert(name and options[name], `no option {process.args[i]}`)
	options[name] = assert(process.args[i + 1], `--{name} takes a value`)
end
local ticks = assert(tonumber(options.ticks), "--ticks takes a number")

local PARTS: { [string]: boolean } = {
	["Logic.update"] = true,
	["PowerGraph.update"] = true,
	["BuildingComp.dumpLiquid"] = true,
	["BuildingComp.moveLiquid"] = true,
	["LogicBuild.updateTile"] = true,
	["PuddleComp.update"] = true,
	["EntityGroup.update"] = true,
}

local profiler = Profiler.new()
local load = loader.new(options.as :: any, function(file, value)
	profiler:watch(file, value, if options.by == "function" then nil else PARTS)
end)
local scene = load(`tools/flows/{options.scene}`)
local world = scene.start(scene.seed)
load("src/api").settleClasses()
local Groups = load("src/core/gen/Groups")

local checked = if options.check ~= "0" then check(load) else nil
local times: { number } = {}
for tick = 1, scene.warm + ticks do
	scene.act(world, tick)
	local began = os.clock()
	world:step()
	if tick > scene.warm then
		table.insert(times, (os.clock() - began) * 1000)
	end
end
print(
	string.format(
		"%s: %d buildings, %d updated. A tick %.2f ms, 95 in 100 within %.2f, 99 within %.2f. %s",
		options.scene,
		scene.standing(),
		Groups.build:size(),
		stats.mean(times),
		stats.percentile(times, 0.95),
		stats.percentile(times, 0.99),
		world:hash()
	)
)
if checked ~= nil then
	checked:print()
	scene.stop(world)
	return
end

-- Each network with more than a few in it.
if options.by == "kind" then
	for _, entity in load("src/core/gen/Groups").powerGraph do
		local graph = entity.graph
		if graph ~= nil and graph.all.size >= 100 then
			print(
				string.format(
					"  a network of %d: %d producers, %d consumers, %d batteries, %.2f in, %.2f out, stored %.0f of %.0f",
					graph.all.size,
					graph.producers.size,
					graph.consumers.size,
					graph.batteries.size,
					graph.lastScaledPowerIn,
					graph.lastScaledPowerOut,
					graph.lastPowerStored,
					graph.lastCapacity
				)
			)
		end
	end
end

local function play()
	for tick = 1, ticks do
		scene.act(world, scene.warm + ticks + tick)
		world:step()
	end
end
profiler:start()
play()
profiler:stop()
for _, by in if options.by == "function" then { "own", "total" } else { "total" } do
	print(string.format("  by %s: %6s %9s %9s", by, "own ms", "total ms", "calls"))
	for _, row in profiler:top(by :: any, if options.by == "function" then 45 else 7) do
		if row.calls > 0 then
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
end
if options.by ~= "function" then
	kinds.print(kinds.measure(Groups.build, play), ticks, 40)
end
scene.stop(world)
