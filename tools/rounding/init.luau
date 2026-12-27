--!strict
-- Rodustry: original file (GPL-3.0).
-- How many roundings to a 32-bit float an update of a server has, and where they are:
--
--   lune run tools/rounding serpulo-27 [--ticks 60] [--warm 200] [--rows 30] [--by line]
--   lune run tools/rounding fight           any of the bench's worlds, or `crowd` with UNITS=401
--
-- It counts Num.f32 and each module's own f32, by the file or the line that asks. Modules are compiled without inlining for that, so
-- its times say nothing: ways.luau says what one takes, and bench/pair and tools/bases/pair what a change saves.
local process = require("@lune/process")
local loader = require("../bench/loader")
local start = require("./bases/start")

local options: { [string]: any } = { ticks = 60, warm = 200, rows = 30, by = "file", length = 1 }
local name: string? = nil
do
	local i = 1
	while i <= #process.args do
		local key = string.match(process.args[i], "^%-%-(%l+)$")
		if key == nil then
			name = process.args[i]
		else
			i += 1
			assert(options[key] ~= nil, `no option --{key}`)
			options[key] = if key == "by" then process.args[i] else assert(tonumber(process.args[i]))
		end
		i += 1
	end
end
assert(name, "rounding takes a world")

local count = require("@self/count")
local load = loader.new("none")
count.install()

local function play(step: (tick: number) -> ())
	for tick = 1, options.warm do
		step(tick)
	end
	count.start()
	for tick = options.warm + 1, options.warm + options.ticks do
		step(tick)
	end
	count.stop()
	count.print(options.ticks, options.rows, options.by)
end

if string.find(name :: string, "^%l+%-%d+$") then
	local host = load("tests/hostcampaign")
	host.closing(function()
		local world = start(load, host, name :: string)
		play(function()
			world:step(options.length, options.length)
		end)
	end)()
else
	local scenario = load(if name == "crowd" then "bench/crowd" else `bench/scenarios/{name}`)
	local world = scenario.start(scenario.seed)
	load("src/api").settleClasses()
	play(function(tick)
		scenario.act(world, tick)
		world:step()
	end)
	scenario.stop(world)
end
